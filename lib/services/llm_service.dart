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
import 'background_download.dart';

/// مرحلة تنزيل المساعد (بتنعرض بشاشة المساعد، وبتضل محفوظة بالخدمة حتى لو
/// التاجر طلع من الشاشة ورجع).
enum LlmInstallPhase { idle, downloading, verifying, done, failed }

class LlmInstallState {
  final LlmInstallPhase phase;
  final int progress; // 0-100
  final int stage;
  final int verifyPct;
  final String? error;
  const LlmInstallState(this.phase,
      {this.progress = 0, this.stage = 1, this.verifyPct = 0, this.error});

  bool get running =>
      phase == LlmInstallPhase.downloading || phase == LlmInstallPhase.verifying;
}

/// السيرفر ما دعم طلبات Range (فنرجع للتنزيل العادي).
class _RangeUnsupported implements Exception {}

/// المستخدم طلع من الشاشة أثناء التنزيل (الجزء المنزّل بيضل محفوظ)، أو بدأ
/// تنزيل جديد فأوقفنا القديم.
class LlmInstallCancelled implements Exception {
  const LlmInstallCancelled();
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

  // ---------- التنزيل على مراحل (قابل للاستئناف) ----------
  //
  // تنزيل flutter_gemma العادي ملف واحد بدون استئناف: أي انقطاع بيرجّعه من
  // الصفر (1.6 جيجا!). هون منقسمه لـ [stages] مراحل بطلبات Range، والملف
  // بيتكتب تدريجيًا بمجلد التطبيق — فلو انقطع النت أو انقفل التطبيق بيكمّل
  // من آخر بايت انكتب. كل مرحلة بتعيد المحاولة لحالها عدة مرات.
  static const stages = 8;
  static const _retriesPerStage = 8;

  bool _cancel = false;
  String? _expectedSha;
  Future<void>? _active;

  /// يوقف التنزيل الحالي (الجزء المنزّل بيضل محفوظ ويكمّل منه لاحقًا).
  void cancelInstall() => _cancel = true;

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

  /// تنزيل مرة وحدة. [onProgress]: (بايتات منزّلة، الحجم الكلي، رقم المرحلة
  /// من 1 لـ [stages]).
  ///
  /// بعد ما تخلص المراحل الـ 8: [onVerify] (نسبة الفحص 0-100) أثناء تجميع الملف
  /// وفحصه، وبعدها بيتسجّل الموديل. إذا الفحص فشل بنحذف الملف التالف ونرمي خطأ.
  Future<void> install({
    required void Function(int done, int total, int stage) onProgress,
    void Function(int percent)? onVerify,
  }) async {
    await _init();
    // ⚠️ تنزيل واحد بس بنفس الوقت. لو في تنزيل قديم لسا شغّال (الشاشة انعاد
    // بناؤها، أو التاجر طلع ورجع)، لازم ننتظره يوقف تمامًا قبل ما نبدأ. قبل
    // هيك كان `_cancel = false` بيلغي طلب الإيقاف فبيضل التنزيلين (القديم
    // والجديد) شغّالين ويكتبوا بنفس ملف .part → ملف تالف → فشل الفحص بعد
    // 100% → حذف 1.6 جيجا → بداية من الصفر.
    while (true) {
      final prev = _active;
      if (prev == null) break;
      _cancel = true;
      try {
        await prev;
      } catch (_) {}
    }
    _cancel = false;
    _expectedSha = null;
    final run = _runInstall(onProgress, onVerify);
    _active = run;
    try {
      await run;
    } finally {
      if (identical(_active, run)) _active = null;
    }
  }

  // ---------- تنزيل مستقل عن الشاشة (يكمل بالخلفية) ----------

  /// حالة التنزيل الحالية. الشاشة بتسمع عليها، والتنزيل نفسه ما بيتأثر لو
  /// الشاشة انسكّرت.
  final installState =
      ValueNotifier<LlmInstallState>(const LlmInstallState(LlmInstallPhase.idle));

  /// بيبدأ التنزيل بخدمة أمامية (إشعار) حتى يكمل لو طلع التاجر من التطبيق.
  /// إذا في تنزيل شغّال ما بيعمل شي.
  Future<void> startInstall() async {
    if (installState.value.running) return;
    var stage = 1;
    var lastPct = -1;
    installState.value = const LlmInstallState(LlmInstallPhase.downloading);
    await BackgroundDownload.start();
    try {
      await install(
        onProgress: (done, total, st) {
          stage = st;
          final pct = total <= 0 ? 0 : (done * 100 ~/ total).clamp(0, 100).toInt();
          installState.value = LlmInstallState(LlmInstallPhase.downloading,
              progress: pct, stage: st);
          if (pct != lastPct) {
            lastPct = pct;
            BackgroundDownload.update('المرحلة $st من $stages — $pct%');
          }
        },
        onVerify: (pct) {
          installState.value = LlmInstallState(LlmInstallPhase.verifying,
              progress: 100, stage: stages, verifyPct: pct);
          BackgroundDownload.update('جاري فحص الملفات…');
        },
      );
      installState.value = const LlmInstallState(LlmInstallPhase.done,
          progress: 100, stage: stages);
    } on LlmInstallCancelled {
      installState.value = const LlmInstallState(LlmInstallPhase.idle);
    } on LlmInstallException catch (e) {
      final String msg;
      if (!e.fileKept) {
        msg = 'الملف المنزّل طلع تالف وانحذف. اضغط الزر لإعادة التنزيل.';
      } else if (e.stage == LlmInstallStage.download) {
        msg = 'توقف التنزيل. اضغط الزر وبيكمّل من وين وقف (المرحلة $stage من $stages).';
      } else {
        msg = 'الملف منزّل بالكامل ومحفوظ — اضغط الزر وبيكمّل بدون ما ينزّل من جديد.';
      }
      installState.value = LlmInstallState(LlmInstallPhase.failed, error: msg);
    } catch (_) {
      installState.value = LlmInstallState(LlmInstallPhase.failed,
          error: 'توقف التنزيل. اضغط الزر وبيكمّل من وين وقف (المرحلة $stage من $stages).');
    } finally {
      await BackgroundDownload.stop();
    }
  }

  Future<void> _runInstall(
      void Function(int done, int total, int stage) onProgress,
      void Function(int percent)? onVerify) async {
    try {
      await _installStaged(onProgress, onVerify);
    } on _RangeUnsupported {
      // السيرفر ما بيدعم Range: منرجع للتنزيل العادي بالمكتبة (بدون استئناف).
      await FlutterGemma.installModel(
        modelType: ModelType.qwen,
        fileType: ModelFileType.task,
      ).fromNetwork(modelUrl).withProgress((p) {
        onProgress(p, 100, (p * stages ~/ 100 + 1).clamp(1, stages).toInt());
      }).install();
    }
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

  /// انتظار قابل للإلغاء (قبل كان الانتظار بين المحاولات بيتجاهل طلب الإيقاف).
  Future<void> _sleep(int seconds) async {
    for (var i = 0; i < seconds; i++) {
      if (_cancel) throw const LlmInstallCancelled();
      await Future.delayed(const Duration(seconds: 1));
    }
    if (_cancel) throw const LlmInstallCancelled();
  }

  Future<void> _installStaged(
      void Function(int done, int total, int stage) onProgress,
      void Function(int percent)? onVerify) async {
    final client = http.Client();
    try {
      final total = await _probeTotal(client);
      if (total == null || total <= 0) throw _RangeUnsupported();

      final done = File(await _finalPath());
      final marker = await _okMarker();
      if (await done.exists() && await done.length() == total) {
        // الملف كامل من قبل: ما منحتاج ننزّل شي، وما منعيد الفحص إذا انفحص.
        onProgress(total, total, stages);
        if (!await marker.exists()) {
          await _verifyOrDelete(done, total, onVerify);
          await marker.writeAsString('$total');
        }
        await _registerChecked(done.path);
        return;
      }
      if (await done.exists()) await done.delete(); // ملف ناقص/تالف
      if (await marker.exists()) await marker.delete();

      final part = File(await _partPath());
      var have = await part.exists() ? await part.length() : 0;
      if (have > total) {
        await part.delete();
        have = 0;
      }
      final stageSize = (total / stages).ceil();
      final clock = Stopwatch()..start();
      var lastEmit = -1000;

      void emit(int d, {bool force = false}) {
        if (!force && clock.elapsedMilliseconds - lastEmit < 200) return;
        lastEmit = clock.elapsedMilliseconds;
        onProgress(d, total, (d ~/ stageSize + 1).clamp(1, stages).toInt());
      }

      emit(have, force: true);
      var attempts = 0;
      while (have < total) {
        if (_cancel) throw const LlmInstallCancelled();
        final stage = have ~/ stageSize;
        final end = (stage + 1) * stageSize < total ? (stage + 1) * stageSize - 1 : total - 1;
        try {
          final res = await _get(client, have, end);
          if (res.statusCode != 206) {
            try {
              await res.stream.drain<void>();
            } catch (_) {}
            throw HttpException('status ${res.statusCode}');
          }
          // لازم الرد يبدأ بالضبط من البايت اللي طلبناه، وإلا منكتب بيانات
          // بمكان غلط ويطلع الملف تالف بالنهاية.
          final cr = RegExp(r'bytes (\d+)-(\d+)/')
              .firstMatch(res.headers['content-range'] ?? '');
          if (cr == null || int.parse(cr.group(1)!) != have) {
            try {
              await res.stream.drain<void>();
            } catch (_) {}
            throw HttpException(
                'Content-Range غير متوقع: ${res.headers['content-range']} (المطلوب من $have)');
          }
          final sink = part.openWrite(mode: FileMode.append);
          var cur = have;
          try {
            await for (final chunk
                in res.stream.timeout(const Duration(seconds: 30))) {
              if (_cancel) throw const LlmInstallCancelled();
              sink.add(chunk);
              cur += chunk.length;
              emit(cur);
            }
          } finally {
            await sink.flush();
            await sink.close();
          }
          attempts = 0; // المرحلة (أو جزء منها) نجحت
        } on LlmInstallCancelled {
          rethrow;
        } catch (e) {
          attempts++;
          if (attempts > _retriesPerStage) {
            throw LlmInstallException(LlmInstallStage.download, '$e', fileKept: true);
          }
          final wait = 2 << attempts; // 4، 8، 16، 32...
          await _sleep(wait > 30 ? 30 : wait);
        }
        // نعتمد على الحجم الفعلي للملف (مش على العدّاد) عشان الاستئناف.
        have = await part.length();
        emit(have, force: true);
      }

      if (have != total) {
        throw LlmInstallException(
            LlmInstallStage.download, 'حجم الملف غير مطابق ($have من $total)',
            fileKept: true);
      }
      // تجميع + فحص كامل قبل ما نعتمد الملف (بيحذفه فقط لو تالف فعلًا).
      await _verifyOrDelete(part, total, onVerify);
      await part.rename(done.path);
      await marker.writeAsString('$total');
      await _registerChecked(done.path);
      onProgress(total, total, stages);
    } finally {
      client.close();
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
