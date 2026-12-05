import 'package:flutter_gemma/flutter_gemma.dart';
import 'package:flutter_gemma_mediapipe/flutter_gemma_mediapipe.dart';
import 'dart:convert';
import 'assistant_tools.dart';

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
      return await FlutterGemma.isModelInstalled(modelFile);
    } catch (_) {
      return false;
    }
  }

  /// تنزيل مرة وحدة. [onProgress] من 0 لـ 100.
  Future<void> install({required void Function(int percent) onProgress}) async {
    await _init();
    await FlutterGemma.installModel(
      modelType: ModelType.qwen,
      fileType: ModelFileType.task,
    ).fromNetwork(modelUrl).withProgress(onProgress).install();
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
