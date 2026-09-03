import 'dart:convert';
import 'dart:async';
import 'package:http/http.dart' as http;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'assistant_tools_service.dart';
import 'subscription_service.dart';

/// يطابق منطق CHAT_AI_WORKER_URL بالأصل: كل الاتصال بالذكاء الاصطناعي يمرّ
/// عبر Worker وسيط — المفتاح الحقيقي (Groq) يضل مخبّى سيرفر-سايد بالكامل.
/// حلقة استدعاء الأدوات (tool_calls) مربوطة فعليًا عبر [AssistantToolsService]
/// — عدا أدوات سلة "الزبون" الحيّة (add_to_cart, checkout_paid...) التي
/// تحتاج حالة واجهة مباشرة ولم تُربط بعد.
class SuperAssistantService {
  SuperAssistantService._();
  static final SuperAssistantService instance = SuperAssistantService._();

  static const workerUrl = 'https://polished-tooth-7844.k55549408.workers.dev';
  static const dailyLimit = 10;

  // ---------- تخزين مؤقت محلي لحصة اليوم ----------
  // بدل ما نقرا Firestore بكل مرة يفتح فيها المستخدم دليل الاستخدام أو يبعت
  // سؤال، منقرا مرة وحدة بس أول استخدام باليوم، وبعدها منعتمد على العدّاد
  // المحلي (ومنزامن الكتابة بالخلفية بـ FieldValue.increment بدون قراءة).
  // هيك بننزل قراءات "assistant_ai_usage" من ~10-13 قراءة/يوم لكل جهاز نشط
  // إلى قراءة وحدة تقريبًا، بدون ما نأثر على صحة سقف الـ 10 أسئلة.
  String? _cachedDay;
  int? _cachedUsed;

  Future<bool> checkConnectivity() async {
    try {
      final resp = await http
          .head(Uri.parse(workerUrl))
          .timeout(const Duration(seconds: 5));
      return resp.statusCode < 500;
    } catch (_) {
      // بعض الـWorkers ما بتقبل HEAD — أي رد (حتى خطأ 4xx) يعني الرابط حيّ.
      try {
        final resp = await http
            .post(Uri.parse(workerUrl),
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode({'messages': []}))
            .timeout(const Duration(seconds: 5));
        return resp.statusCode < 500;
      } catch (_) {
        return false;
      }
    }
  }

  String _todayKey() => DateTime.now().toUtc().toIso8601String().substring(0, 10);

  /// يرجع عدد الأسئلة المستهلكة اليوم — من الكاش المحلي لو متوفر ومطابق
  /// لليوم الحالي، وإلا بقراءة واحدة من Firestore (أول استخدام باليوم فقط).
  Future<int?> _getUsedCount(String deviceId, String today) async {
    if (_cachedDay == today && _cachedUsed != null) return _cachedUsed;
    try {
      final docId = '${today}_$deviceId';
      final snap = await FirebaseFirestore.instance
          .collection('assistant_ai_usage')
          .doc(docId)
          .get();
      final used = snap.exists ? (snap.data()?['count'] ?? 0) as int : 0;
      _cachedDay = today;
      _cachedUsed = used;
      return used;
    } catch (_) {
      return null;
    }
  }

  /// يرجع (remaining, limit) أو null لو تعذّر التأكد (بدون إنترنت مثلًا) —
  /// fail-open زي الأصل تمامًا: ما نعطّل الاستخدام لمجرد فشل الفحص.
  Future<({int remaining, int limit})?> remainingQuota() async {
    final deviceId = await SubscriptionService.instance.getDeviceId();
    final used = await _getUsedCount(deviceId, _todayKey());
    if (used == null) return null;
    final remaining = (dailyLimit - used).clamp(0, dailyLimit);
    return (remaining: remaining, limit: dailyLimit);
  }

  Future<bool> _checkAndIncrementQuota() async {
    try {
      final deviceId = await SubscriptionService.instance.getDeviceId();
      final today = _todayKey();
      final used = await _getUsedCount(deviceId, today);
      if (used == null) return true; // تعذّر التأكد: fail-open
      if (used >= dailyLimit) return false;

      // تحديث الكاش المحلي فورًا (بدون قراءة لاحقة)، والكتابة الفعلية
      // بالخلفية عبر increment ذرّي — ما بيحتاج قراءة قبلها.
      _cachedDay = today;
      _cachedUsed = used + 1;
      final docId = '${today}_$deviceId';
      unawaited(FirebaseFirestore.instance
          .collection('assistant_ai_usage')
          .doc(docId)
          .set({'count': FieldValue.increment(1)}, SetOptions(merge: true))
          .catchError((_) {}));
      return true;
    } catch (_) {
      return true; // fail-open
    }
  }

  /// يرسل السؤال + سياق المحادثة السابق، وينفّذ أي أدوات يطلبها الموديل
  /// فعليًا على بيانات المتجر (نفس حلقة chatAskAI بالأصل)، ويرجع الرد
  /// النصي النهائي أو null لو تعذّر.
  Future<String?> ask(String question, List<Map<String, String>> history) async {
    final withinQuota = await _checkAndIncrementQuota();
    if (!withinQuota) return null;

    const systemPrompt =
        'أنت مساعد داخل تطبيق "المتجر الافتراضي" لإدارة متجر صغير. تقدر تجاوب '
        'أسئلة عن أقسام التطبيق، وكمان تنفّذ إجراءات فعلية (إضافة منتج، تسجيل '
        'دين، فتح شاشة...) عبر الأدوات المتاحة لك فقط. تكلّم بالعامية المبسّطة '
        'وبإيجاز. قبل أي حذف منتج اسأل المستخدم للتأكيد الصريح أولًا، ولا '
        'تنفّذه إلا بعد موافقته الصريحة برسالته التالية. لو احتجت اسم منتج أو '
        'دين بالضبط، استخدم search_products أو list_debts أولًا بدل التخمين. '
        'لا تختلق بيانات أو أسعار — استخدم فقط ما ترجعه الأدوات فعليًا. لو '
        'طلب المستخدم تنفيذ إجراء مباشرة، نفّذه فورًا عبر الأداة المناسبة بدل '
        'ما تشرحله كيف يسوّيها يدويًا.';

    final messages = <Map<String, dynamic>>[
      {'role': 'system', 'content': systemPrompt},
      ...history,
      {'role': 'user', 'content': question},
    ];

    const maxTurns = 6;
    try {
      for (var turn = 0; turn < maxTurns; turn++) {
        final resp = await http
            .post(
              Uri.parse(workerUrl),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({'messages': messages, 'tools': AssistantToolsService.schemas}),
            )
            .timeout(const Duration(seconds: 25));
        if (resp.statusCode != 200) return null;
        final data = jsonDecode(resp.body);
        final message = data is Map ? data['message'] : null;
        if (message == null) return null;

        final toolCalls = message['tool_calls'];
        if (toolCalls is List && toolCalls.isNotEmpty) {
          messages.add({
            'role': 'assistant',
            'content': message['content'],
            'tool_calls': toolCalls,
          });
          for (final call in toolCalls) {
            final fn = call['function'] ?? {};
            Map<String, dynamic> args = {};
            try {
              final raw = fn['arguments'];
              if (raw is String && raw.isNotEmpty) {
                args = Map<String, dynamic>.from(jsonDecode(raw));
              }
            } catch (_) {}
            final result = await AssistantToolsService.instance.execute(fn['name'] ?? '', args);
            messages.add({
              'role': 'tool',
              'tool_call_id': call['id'],
              'content': jsonEncode(result),
            });
          }
          continue;
        }

        final content = message['content'];
        if (content == null || (content is String && content.trim().isEmpty)) return null;
        return content.toString().trim();
      }
      return 'تم تنفيذ الإجراء المطلوب.';
    } catch (_) {
      return null;
    }
  }
}
