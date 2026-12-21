import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:flutter_gemma_mediapipe/flutter_gemma_mediapipe.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'abuse_guard.dart';
import 'assistant_tools.dart';
import 'model_downloader.dart';

/// مرحلة تنزيل المساعد (بتنعرض بشاشة المساعد، وبتضل محفوظة بالخدمة حتى لو
/// التاجر طلع من الشاشة ورجع).
enum LlmInstallPhase { idle, downloading, paused, verifying, done, failed }

class LlmInstallState {
  final LlmInstallPhase phase;
  final int progress; // 0-100
  final int stage;
  final int verifyPct;
  final String? error;
  const LlmInstallState(this.phase,
      {this.progress = 0, this.stage = 1, this.verifyPct = 0, this.error});

  bool get running =>
      phase == LlmInstallPhase.downloading ||
      phase == LlmInstallPhase.paused ||
      phase == LlmInstallPhase.verifying;
}

/// أي مرحلة فشلت.
enum LlmInstallStage { download, verify, register }

/// خطأ تنزيل/تجهيز المساعد، مع المرحلة اللي فشلت وتفاصيل الخطأ الحقيقية (قبل
/// كان الخطأ بيتبلع وبتطلع رسالة عامة). [fileKept] = الملف المنزّل ما انحذف،
/// فالمحاولة الجاية ما رح تنزّل من جديد.
class LlmInstallException implements Exception {
  final LlmInstallStage stage;
  final String detail;
  final bool fileKept;
  const LlmInstallException(this.stage, this.detail, {this.fileKept = false});
  @override
  String toString() => 'LlmInstallException($stage): $detail';
}

/// الملف المنزّل فعلًا تالف (حجم أو بصمة غلط) — الحالة الوحيدة اللي بنحذفه فيها.
class _VerifyMismatch implements Exception {
  final String why;
  const _VerifyMismatch(this.why);
}

/// الموديل اللغوي المحلي (Qwen2.5 1.5B) — مجاني، بيشتغل على جهاز التاجر
/// بدون إنترنت وبدون حد للأسئلة. بيتنزّل مرة وحدة بس لما التاجر يفعّله.
/// بيانات المتجر ما بتطلع من الجهاز أبدًا.
/// عملية بانتظار جواب التاجر على سؤال (معلومة ناقصة).
class _Pending {
  final String tool;
  final Map<String, dynamic> args;
  final String text; // كلام التاجر المتراكم (الطلب الأصلي + أجوبته)
  final NeedInfo need;
  _Pending(this.tool, this.args, this.text, this.need);
}

class LlmService {
  LlmService._();
  static final instance = LlmService._();

  static const modelFile =
      'Qwen2.5-1.5B-Instruct_multi-prefill-seq_q8_ekv1280.task';
  static const modelUrl =
      'https://huggingface.co/litert-community/Qwen2.5-1.5B-Instruct/resolve/main/$modelFile';
  static const modelSizeLabel = '1.6 جيجا';

  /// نافذة السياق للموديل (ekv1280): تشمل التعليمات + الطلب + الجواب.
  static const contextTokens = 1280;

  _Pending? _pending;

  /// بينسي أي سؤال معلّق (عند مسح المحادثة أو الخروج).
  void clearPending() => _pending = null;

  bool _inited = false;
  InferenceModel? _model;

  Future<void> _init() async {
    if (_inited) return;
    await FlutterGemma.initialize(inferenceEngines: const [MediaPipeEngine()]);
    _inited = true;
  }

  Future<bool> isInstalled() async {
    try {
      await _init();
      if (await FlutterGemma.isModelInstalled(modelFile)) return true;
      // الملف كامل ومحفوظ عندنا بس سجل المكتبة ضايع (مثلًا بعد تصفير بيانات
      // التطبيق): منعيد تسجيله بدون أي تنزيل.
      final f = File(await _finalPath());
      if (await f.exists()) {
        await _register(f.path);
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  // ---------- التنزيل (مدير تنزيل أصلي، بيكمل بالخلفية) ----------
  //
  // الملف بينزّل بمدير تنزيل أندرويد (WorkManager) جوّا ملف مؤقت `.dl`، فبيكمل
  // حتى لو التاجر طلع من الشاشة أو من التطبيق أو سحبه من قائمة التطبيقات
  // الأخيرة، وإشعار التقدّم فيه إيقاف مؤقت واستئناف. لما يخلص: بنفحص الحجم
  // والبصمة، وبعدها بنسمّيه للاسم النهائي ونسجّله بالمكتبة.
  static const stages = 8; // عدد شرائح شريط التقدّم بالشاشة (للشكل بس)

  String? _expectedSha;
  bool _finishing = false;
  bool _tracking = false;

  Future<String> _dirPath() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/llm');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir.path;
  }

  Future<String> _finalPath() async => '${await _dirPath()}/$modelFile';
  Future<String> _partPath() async => '${await _dirPath()}/$modelFile.part';

  Future<void> _register(String path) async {
    await FlutterGemma.installModel(
      modelType: ModelType.qwen,
      fileType: ModelFileType.task,
    ).fromFile(path).install();
  }

  Future<String> _dlPath() async => '${await _dirPath()}/$modelFile.dl';

  /// GET بنطاق بايتات [from]-[to]، مع تتبّع التحويلات (redirects) يدويًا
  /// حتى يضل هيدر Range محفوظ عبر كل التحويلات.
  Future<http.StreamedResponse> _get(http.Client c, int from, int to) async {
    var url = Uri.parse(modelUrl);
    for (var hop = 0; hop < 6; hop++) {
      final req = http.Request('GET', url)..followRedirects = false;
      req.headers['Range'] = 'bytes=$from-$to';
      final res = await c.send(req).timeout(const Duration(seconds: 30));
      // HuggingFace بيرجّع SHA-256 للملف بهيدر x-linked-etag (على رد التحويل).
      final le = res.headers['x-linked-etag']?.replaceAll('"', '').toLowerCase();
      if (le != null && RegExp(r'^[0-9a-f]{64}$').hasMatch(le)) _expectedSha = le;
      if (res.statusCode >= 300 && res.statusCode < 400) {
        final loc = res.headers['location'];
        try {
          await res.stream.drain<void>();
        } catch (_) {}
        if (loc == null) throw const HttpException('redirect بدون location');
        url = url.resolve(loc);
        continue;
      }
      return res;
    }
    throw const HttpException('تحويلات كتيرة');
  }

  /// الحجم الكلي للملف، أو null إذا السيرفر ما بيدعم Range.
  Future<int?> _probeTotal(http.Client c) async {
    Object? last;
    for (var i = 0; i < 3; i++) {
      try {
        final res = await _get(c, 0, 0);
        try {
          await res.stream.drain<void>();
        } catch (_) {}
        if (res.statusCode != 206) return null;
        final m = RegExp(r'/(\d+)$').firstMatch(res.headers['content-range'] ?? '');
        return m == null ? null : int.parse(m.group(1)!);
      } catch (e) {
        last = e;
        await Future.delayed(const Duration(seconds: 2));
      }
    }
    throw last ?? const HttpException('تعذّر الاتصال');
  }

  /// فحص كامل للملف المنزّل (بالترتيب):
  /// 1) الحجم مطابق للحجم الكلي، 2) بصمة SHA-256 مطابقة لبصمة السيرفر (إذا
  /// السيرفر أعطاها).
  /// بيرجع عادي إذا الملف سليم، وبيرمي [_VerifyMismatch] فقط لو الملف فعلًا
  /// تالف. أي خطأ تاني (قراءة/نظام) بيطلع كما هو — وما بنحذف الملف بسببه
  /// (قبل كان أي استثناء بيعتبر "تالف" وبينحذف الملف كله).
  Future<void> _verifyFile(File f, int total, void Function(int percent)? onVerify) async {
    final size = await f.length();
    if (size != total) throw _VerifyMismatch('الحجم $size بدل $total');
    final want = _expectedSha;
    if (want == null) {
      onVerify?.call(100);
      return;
    }
    var read = 0;
    var last = -1;
    final digest = await sha256.bind(f.openRead().map((chunk) {
      read += chunk.length;
      final pct = read * 100 ~/ total;
      if (pct != last) {
        last = pct;
        onVerify?.call(pct);
      }
      return chunk;
    })).first;
    if (digest.toString() != want) throw const _VerifyMismatch('البصمة غير مطابقة');
  }

  /// يفحص الملف؛ بيحذفه فقط إذا طلع تالف فعلًا.
  Future<void> _verifyOrDelete(
      File f, int total, void Function(int percent)? onVerify) async {
    try {
      await _verifyFile(f, total, onVerify);
    } on _VerifyMismatch catch (e) {
      try {
        await f.delete();
      } catch (_) {}
      throw LlmInstallException(LlmInstallStage.verify,
          'الملف المنزّل تالف (${e.why}) وانحذف، لازم يتنزّل من جديد');
    } catch (e) {
      throw LlmInstallException(LlmInstallStage.verify, 'تعذّر فحص الملف: $e',
          fileKept: true);
    }
  }

  /// تسجيل الموديل بالمكتبة. إذا فشل، الملف المنزّل بيضل محفوظ.
  Future<void> _registerChecked(String path) async {
    try {
      await _register(path);
    } catch (e) {
      throw LlmInstallException(LlmInstallStage.register, 'تعذّر تجهيز الموديل: $e',
          fileKept: true);
    }
  }

  /// علامة بتعني "الملف النهائي انفحص وطلع سليم" — حتى ما نعيد فحص 1.6 جيجا
  /// (ولا نعيد التنزيل) لو فشل التسجيل بعدها وجرّب التاجر مرة تانية.
  Future<File> _okMarker() async => File('${await _finalPath()}.ok');

  /// حالة التنزيل الحالية. الشاشة بتسمع عليها، والتنزيل نفسه مستقل عنها.
  final installState =
      ValueNotifier<LlmInstallState>(const LlmInstallState(LlmInstallPhase.idle));

  void _set(LlmInstallPhase ph, {int? progress, int verify = 0, String? error}) {
    final p = (progress ?? installState.value.progress).clamp(0, 100).toInt();
    installState.value = LlmInstallState(ph,
        progress: p,
        stage: (p * stages ~/ 100 + 1).clamp(1, stages).toInt(),
        verifyPct: verify,
        error: error);
  }

  Future<void> _track() async {
    if (_tracking) return;
    _tracking = true;
    await ModelDownloader.start(_onDl);
  }

  void _onDl(ModelDlEvent e) {
    final pr = e.progress;
    if (pr != null) {
      final cur = installState.value.phase;
      if (cur == LlmInstallPhase.downloading || cur == LlmInstallPhase.paused) {
        _set(cur, progress: (pr * 100).round());
      }
    }
    switch (e.status) {
      case ModelDlStatus.running:
        _set(LlmInstallPhase.downloading);
        break;
      case ModelDlStatus.paused:
        _set(LlmInstallPhase.paused);
        break;
      case ModelDlStatus.complete:
        _finish();
        break;
      case ModelDlStatus.failed:
        _set(LlmInstallPhase.failed,
            error: 'توقف التنزيل. اضغط الزر وبيكمّل من وين وقف.');
        break;
      case ModelDlStatus.canceled:
        _set(LlmInstallPhase.idle, progress: 0);
        break;
      case null:
        break;
    }
  }

  /// بيلتقط تنزيل شغّال/موقوف/منتهي من قبل (مثلًا التاجر سكّر التطبيق وفتحه)
  /// ويعرض حالته. بيتنادى لما تنفتح شاشة المساعد.
  Future<void> attach() async {
    if (installState.value.running) return;
    try {
      await _track();
      final snap = await ModelDownloader.snapshot();
      if (snap == null) return;
      final pct = ((snap.progress ?? 0) * 100).round();
      switch (snap.status) {
        case ModelDlStatus.running:
          _set(LlmInstallPhase.downloading, progress: pct);
          break;
        case ModelDlStatus.paused:
          _set(LlmInstallPhase.paused, progress: pct);
          break;
        case ModelDlStatus.complete:
          if (await File(await _dlPath()).exists()) _finish();
          break;
        default:
          break;
      }
    } catch (_) {}
  }

  /// بيبدأ التنزيل (أو بيكمّل الموقوف). بيكمل بالخلفية بإشعار.
  Future<void> startInstall() async {
    if (installState.value.phase == LlmInstallPhase.downloading ||
        installState.value.phase == LlmInstallPhase.verifying) {
      return;
    }
    _set(LlmInstallPhase.downloading, progress: 0);
    try {
      await _init();
      await _track();
      // مخلّفات النسخ القديمة (التنزيل على مراحل): بتاخد مساحة وما منستفيد منها.
      final old = File(await _partPath());
      if (await old.exists()) await old.delete();

      int? total;
      final client = http.Client();
      try {
        total = await _probeTotal(client);
      } finally {
        client.close();
      }
      final done = File(await _finalPath());
      final dl = File(await _dlPath());
      if (total != null &&
          total > 0 &&
          ((await done.exists() && await done.length() == total) ||
              (await dl.exists() && await dl.length() == total))) {
        // الملف كامل من قبل: ما منحتاج ننزّل شي.
        await _finish();
        return;
      }
      // تنزيل موقوف مؤقتًا من قبل: منكمّله بدل ما نبدأ من الصفر.
      final snap = await ModelDownloader.snapshot();
      if (snap?.status == ModelDlStatus.paused) {
        await ModelDownloader.resume();
        return;
      }
      if (snap?.status == ModelDlStatus.running) {
        _set(LlmInstallPhase.downloading, progress: ((snap?.progress ?? 0) * 100).round());
        return;
      }
      if (await dl.exists()) await dl.delete();
      final ok = await ModelDownloader.enqueue(
        url: modelUrl,
        directory: 'llm',
        filename: '$modelFile.dl',
      );
      if (!ok) {
        _set(LlmInstallPhase.failed,
            error: 'تعذّر بدء التنزيل. اضغط الزر وجرّب مرة تانية.');
      }
    } catch (_) {
      _set(LlmInstallPhase.failed,
          error: 'تعذّر الاتصال. تأكد من الإنترنت واضغط الزر وبيكمّل من وين وقف.');
    }
  }

  Future<void> pauseInstall() async {
    try {
      await ModelDownloader.pause();
    } catch (_) {}
  }

  Future<void> resumeInstall() async {
    try {
      await ModelDownloader.resume();
    } catch (_) {}
  }

  /// بعد ما يكتمل التنزيل: فحص الحجم والبصمة، تسمية الملف، وتسجيل الموديل.
  Future<void> _finish() async {
    if (_finishing) return;
    _finishing = true;
    try {
      await _init();
      _set(LlmInstallPhase.verifying, progress: 100);
      int? total;
      final client = http.Client();
      try {
        total = await _probeTotal(client);
      } finally {
        client.close();
      }
      if (total == null || total <= 0) {
        throw const LlmInstallException(
            LlmInstallStage.verify, 'تعذّر معرفة الحجم الكلي للفحص',
            fileKept: true);
      }
      final done = File(await _finalPath());
      final marker = await _okMarker();
      void onV(int pct) =>
          _set(LlmInstallPhase.verifying, progress: 100, verify: pct);
      if (await done.exists() && await done.length() == total) {
        if (!await marker.exists()) {
          await _verifyOrDelete(done, total, onV);
          await marker.writeAsString('$total');
        }
      } else {
        var dl = File(await _dlPath());
        if (!await dl.exists()) {
          final alt = await ModelDownloader.filePath();
          if (alt != null && await File(alt).exists()) dl = File(alt);
        }
        if (!await dl.exists()) {
          throw const LlmInstallException(
              LlmInstallStage.download, 'الملف المنزّل غير موجود');
        }
        await _verifyOrDelete(dl, total, onV);
        if (await done.exists()) await done.delete();
        await dl.rename(done.path);
        await marker.writeAsString('$total');
      }
      await _registerChecked(done.path);
      _set(LlmInstallPhase.done, progress: 100);
    } on LlmInstallException catch (e) {
      final String msg;
      if (!e.fileKept) {
        msg = 'الملف المنزّل طلع تالف وانحذف. اضغط الزر لإعادة التنزيل.';
      } else if (e.stage == LlmInstallStage.download) {
        msg = 'توقف التنزيل. اضغط الزر وبيكمّل من وين وقف.';
      } else {
        msg = 'الملف منزّل بالكامل ومحفوظ — اضغط الزر وبيكمّل بدون ما ينزّل من جديد.';
      }
      _set(LlmInstallPhase.failed, error: msg);
    } catch (_) {
      _set(LlmInstallPhase.failed,
          error: 'الملف منزّل بالكامل ومحفوظ — اضغط الزر وبيكمّل بدون ما ينزّل من جديد.');
    } finally {
      _finishing = false;
    }
  }

  Future<InferenceModel>? _loading;

  /// تحميل الموديل بالذاكرة مسبقًا (بيتنادى أول ما التاجر يبدأ يكتب) حتى ما
  /// يستنى تحميله بعد ما يبعت السؤال. أي فشل هون بينتجاهل؛ التحميل الفعلي
  /// بيعيد المحاولة عند الإرسال.
  Future<void> warmUp() async {
    try {
      await _load();
    } catch (_) {}
  }

  /// طلب تحميل واحد بنفس الوقت (التسخين المسبق والسؤال بيشاركوا نفس التحميل).
  Future<InferenceModel> _load() {
    final m = _model;
    if (m != null) return Future.value(m);
    return _loading ??= _loadSlow().whenComplete(() => _loading = null);
  }

  Future<InferenceModel> _loadSlow() async {
    await _init();
    final cached = _model;
    if (cached != null) return cached;
    try {
      return _model = await _openModel();
    } catch (_) {
      // ممكن الموديل يكون مسجّل بالمكتبة بس مو "فعّال" (مثلًا بعد تصفير
      // بياناتها). الملف كامل عندنا: منعيد تسجيله منه ونجرّب مرة تانية.
      final f = File(await _finalPath());
      if (!await f.exists()) rethrow;
      await _register(f.path);
      return _model = await _openModel();
    }
  }

  Future<InferenceModel> _openModel() => FlutterGemma.getActiveModel(
        maxTokens: contextTokens,
        preferredBackend: PreferredBackend.cpu,
      );

  static Map<String, dynamic>? _parseCall(String text) {
    final a = text.indexOf('{');
    final b = text.lastIndexOf('}');
    if (a == -1 || b <= a) return null;
    try {
      final m = jsonDecode(text.substring(a, b + 1));
      if (m is Map && m['tool'] is String) {
        final args = m['args'];
        return {
          'tool': m['tool'],
          'args': args is Map ? Map<String, dynamic>.from(args) : <String, dynamic>{},
        };
      }
    } catch (_) {}
    return null;
  }

  /// يعالج طلب التاجر: الموديل بيختار الأداة، والكود بينفّذها. العمليات اللي
  /// بتغيّر بيانات (إضافة/تعديل) بتنعرض للتأكيد عبر [confirm] قبل التنفيذ.
  /// [onText] بيحدّث نص الرد بالشاشة (بشكل تدريجي للردود النصية).
  Future<void> handle(
    String question, {
    required void Function(String text) onText,
    required Future<bool> Function(String summary) confirm,
  }) async {
    Future<void> execute(Map<String, dynamic> call) async {
      final plan = await AssistantTools.instance
          .plan(call['tool'] as String, call['args'] as Map<String, dynamic>);
      if (plan.error != null) {
        onText(plan.error!);
        return;
      }
      if (plan.isWrite) {
        onText('بانتظار تأكيدك...');
        if (!await confirm(plan.summary)) {
          onText('تمام، ما نفّذت شي.');
          return;
        }
      }
      onText(await plan.run());
    }

    // قبل أي تنفيذ: القيم الحساسة (سعر/كمية/مبلغ) لازم يكون التاجر كاتبها
    // فعلًا. إذا ناقصة منسأله بدل ما نخمّن، وبننتظر جوابه بالرسالة الجاية.
    Future<void> run(Map<String, dynamic> call, String said) async {
      final tool = call['tool'] as String;
      final args = call['args'] as Map<String, dynamic>;
      final need = AssistantTools.instance.needInfo(tool, args, said);
      if (need != null && need.bail) {
        onText(need.question);
        return;
      }
      if (need != null) {
        _pending = _Pending(tool, args, said, need);
        onText(need.question);
        return;
      }
      await execute(call);
    }

    // المساعد موقوف مؤقتًا بسبب إساءة سابقة.
    final locked = await AbuseGuard.instance.lockedMessage();
    if (locked != null) {
      onText(locked);
      return;
    }
    // إساءة: الكشف بالكود (مو بالموديل). الطلبات اللي إلها قاعدة واضحة منتجاوزها.
    if (AbuseGuard.instance.isAbusive(question) &&
        AssistantTools.instance.quickRoute(question) == null) {
      _pending = null;
      onText(await AbuseGuard.instance.strike());
      return;
    }

    // جواب على سؤال سألناه قبل شوي.
    final pend = _pending;
    if (pend != null) {
      _pending = null;
      if (AssistantTools.isCancel(question)) {
        onText('تمام، لغيت العملية.');
        return;
      }
      final args = AssistantTools.instance.applyAnswer(pend.need, pend.args, question);
      if (args != null) {
        await run({'tool': pend.tool, 'args': args}, '${pend.text} $question');
        return;
      }
      // مو جواب على السؤال: بنعامله كطلب جديد.
    }

    // الطلبات الواضحة بتنحل بقواعد ثابتة بدون الموديل (أدق وأسرع).
    final quick = AssistantTools.instance.quickRoute(question);
    if (quick != null) {
      await run(quick, question);
      return;
    }

    // المجاملات (مرحبا/شكرًا...) بنردّ عليها بجمل جاهزة بدون الموديل.
    final talk = AssistantTools.instance.smallTalk(question);
    if (talk != null) {
      onText(talk);
      return;
    }

    onText('أفكر بطلبك...');
    final model = await _load();
    final chat = await model.createChat(
      modelType: ModelType.qwen,
      systemInstruction: AssistantTools.instance.systemFor(question) +
          await AssistantTools.instance.contextHints(question),
      temperature: 0.1,
    );
    try {
      await chat.addQueryChunk(Message.text(text: question, isUser: true));
      final buf = StringBuffer();
      await for (final r in chat.generateChatResponseAsync()) {
        if (r is TextResponse) buf.write(r.token);
      }
      // الموديل بيختار الأداة بس: أي نص حرّ بيكتبه (عربي ضعيف أو مألّف) ما
      // بنعرضه للتاجر أبدًا.
      final call = _parseCall(buf.toString().trim());
      if (call == null) {
        onText(AssistantTools.noToolReply);
        return;
      }
      await run(call, question);
    } finally {
      await chat.close();
    }
  }

  /// يحرّر ذاكرة الموديل (يُستدعى عند الخروج من شاشة المساعد).
  Future<void> release() async {
    _pending = null;
    final m = _model;
    _model = null;
    if (m != null) {
      try {
        await m.close();
      } catch (_) {}
    }
  }
}
