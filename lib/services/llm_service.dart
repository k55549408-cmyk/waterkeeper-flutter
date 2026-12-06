import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:flutter_gemma_mediapipe/flutter_gemma_mediapipe.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'assistant_tools.dart';

/// السيرفر ما دعم طلبات Range (فنرجع للتنزيل العادي).
class _RangeUnsupported implements Exception {}

/// المستخدم طلع من الشاشة أثناء التنزيل (الجزء المنزّل بيضل محفوظ).
class _InstallCancelled implements Exception {}

/// الموديل اللغوي المحلي (Qwen2.5 1.5B) — مجاني، بيشتغل على جهاز التاجر
/// بدون إنترنت وبدون حد للأسئلة. بيتنزّل مرة وحدة بس لما التاجر يفعّله.
/// بيانات المتجر ما بتطلع من الجهاز أبدًا.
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
    _cancel = false;
    _expectedSha = null;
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

  /// تجميع وفحص كامل للملف المنزّل (بالترتيب):
  /// 1) الحجم مطابق للحجم الكلي، 2) بصمة SHA-256 مطابقة لبصمة السيرفر (إذا
  /// السيرفر أعطاها). عند الفشل بيرجّع false.
  Future<bool> _verifyFile(File f, int total, void Function(int percent)? onVerify) async {
    try {
      if (await f.length() != total) return false;
      final want = _expectedSha;
      if (want == null) {
        onVerify?.call(100);
        return true;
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
      return digest.toString() == want;
    } catch (_) {
      return false;
    }
  }

  Future<void> _installStaged(
      void Function(int done, int total, int stage) onProgress,
      void Function(int percent)? onVerify) async {
    final client = http.Client();
    try {
      final total = await _probeTotal(client);
      if (total == null || total <= 0) throw _RangeUnsupported();

      final done = File(await _finalPath());
      if (await done.exists() && await done.length() == total) {
        if (!await _verifyFile(done, total, onVerify)) {
          await done.delete();
          throw const HttpException('الملف تالف، لازم يتنزّل من جديد');
        }
        await _register(done.path);
        onProgress(total, total, stages);
        return;
      }
      if (await done.exists()) await done.delete(); // ملف ناقص/تالف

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
        if (_cancel) throw _InstallCancelled();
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
          final sink = part.openWrite(mode: FileMode.append);
          var cur = have;
          try {
            await for (final chunk
                in res.stream.timeout(const Duration(seconds: 30))) {
              if (_cancel) throw _InstallCancelled();
              sink.add(chunk);
              cur += chunk.length;
              emit(cur);
            }
          } finally {
            await sink.flush();
            await sink.close();
          }
          attempts = 0; // المرحلة (أو جزء منها) نجحت
        } on _InstallCancelled {
          rethrow;
        } catch (_) {
          attempts++;
          if (attempts > _retriesPerStage) rethrow;
          final wait = 2 << attempts; // 4، 8، 16، 32...
          await Future.delayed(Duration(seconds: wait > 30 ? 30 : wait));
        }
        // نعتمد على الحجم الفعلي للملف (مش على العدّاد) عشان الاستئناف.
        have = await part.length();
        emit(have, force: true);
      }

      if (have != total) throw const HttpException('حجم الملف غير مطابق');
      // تجميع + فحص كامل قبل ما نعتمد الملف.
      if (!await _verifyFile(part, total, onVerify)) {
        await part.delete();
        throw const HttpException('فشل فحص الملف، لازم يتنزّل من جديد');
      }
      await part.rename(done.path);
      await _register(done.path);
      if (!await FlutterGemma.isModelInstalled(modelFile)) {
        throw const HttpException('تعذّر تسجيل الموديل');
      }
      onProgress(total, total, stages);
    } finally {
      client.close();
    }
  }

  Future<InferenceModel> _load() async {
    await _init();
    return _model ??= await FlutterGemma.getActiveModel(
      maxTokens: contextTokens,
      preferredBackend: PreferredBackend.cpu,
    );
  }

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
    final model = await _load();
    final chat = await model.createChat(
      modelType: ModelType.qwen,
      systemInstruction: AssistantTools.instance.systemFor(question),
      temperature: 0.1,
    );
    try {
      await chat.addQueryChunk(Message.text(text: question, isUser: true));
      final buf = StringBuffer();
      await for (final r in chat.generateChatResponseAsync()) {
        if (r is TextResponse) {
          buf.write(r.token);
          final t = buf.toString().trimLeft();
          if (!t.startsWith('{') && !t.startsWith('`')) onText(t);
        }
      }
      final out = buf.toString().trim();
      final call = _parseCall(out);
      if (call == null) {
        if (out.isEmpty || out.startsWith('{') || out.startsWith('`')) {
          onText('ما فهمت طلبك. جرّب صياغة تانية.');
        }
        return;
      }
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
    } finally {
      await chat.close();
    }
  }

  /// يحرّر ذاكرة الموديل (يُستدعى عند الخروج من شاشة المساعد).
  Future<void> release() async {
    final m = _model;
    _model = null;
    if (m != null) {
      try {
        await m.close();
      } catch (_) {}
    }
  }
}
