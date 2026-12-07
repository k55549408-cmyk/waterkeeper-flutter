import 'dart:convert';
import 'local_store_service.dart';

/// حماية المساعد من الإساءة: الكشف بقائمة كلمات (بالكود، مو بالموديل لأنو
/// الموديل الصغير بيغلط بالتصنيف). تحذير أول مرتين، وبالمرة التالتة بيوقف
/// المساعد 24 ساعة على هالجهاز. باقي التطبيق ما بيتأثر.
class AbuseGuard {
  AbuseGuard._();
  static final instance = AbuseGuard._();

  static const _key = 'waterkeeper_assistant_abuse_v1';
  static const _maxStrikes = 3;
  static const _lockHours = 24;
  static const _strikeMemoryDays = 3; // التحذيرات القديمة بتنمسح بعد هالمدة

  // كلمات مسيئة (بعد التطبيع: بدون تشكيل، ة→ه، أ/إ→ا، ى→ي).
  static const _insults = {
    'غبي', 'غبيه', 'حمار', 'حماره', 'كلب', 'كلبه', 'احمق', 'ابله', 'معتوه',
    'تافه', 'حقير', 'حقيره', 'سخيف', 'سخيفه', 'خرا', 'زفت', 'تفو', 'يلعن',
    'عرص', 'شرموط', 'شرموطه', 'منيك', 'كسمك', 'كسختك', 'بهيم',
  };

  static const _storeWords = {'ضيف', 'اضف', 'سجل', 'منتج', 'سعر', 'مخزون', 'بضاعه', 'صنف'};

  static String _norm(String s) => s
      .replaceAll(RegExp(r'[ً-ٟـ]'), '')
      .replaceAll(RegExp('[إأآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .toLowerCase();

  /// هل الرسالة فيها إساءة؟ بنتجاهل الرسائل اللي فيها أرقام (غالبًا اسم منتج
  /// أو سعر) والطويلة، حتى ما نظلم طلب عادي.
  bool isAbusive(String text) {
    final t = _norm(text);
    if (RegExp(r'[0-9٠-٩]').hasMatch(t)) return false;
    final tokens = t
        .replaceAll(RegExp(r'[؟?!.،,]'), ' ')
        .split(' ')
        .where((e) => e.isNotEmpty)
        .toList();
    if (tokens.isEmpty || tokens.length > 12) return false;
    // كلام عن منتجات (مثلًا "طعام كلب" بمتجر حيوانات): مو إساءة.
    if (tokens.any(_storeWords.contains)) return false;
    for (final w in tokens) {
      final cand = <String>{w};
      final noYa = w.startsWith('يا') && w.length > 3 ? w.substring(2) : w;
      cand.add(noYa);
      for (final x in [w, noYa]) {
        if (x.startsWith('ال') && x.length > 3) cand.add(x.substring(2));
        if (x.startsWith('و') && x.length > 3) cand.add(x.substring(1));
      }
      if (cand.any(_insults.contains)) return true;
    }
    return false;
  }

  Future<Map<String, dynamic>> _load() async {
    try {
      final raw = await LocalStoreService.instance.getString(_key);
      if (raw == null) return {};
      final m = jsonDecode(raw);
      return m is Map ? Map<String, dynamic>.from(m) : {};
    } catch (_) {
      return {};
    }
  }

  Future<void> _save(Map<String, dynamic> m) async {
    try {
      await LocalStoreService.instance.setString(_key, jsonEncode(m));
    } catch (_) {}
  }

  /// رسالة الإيقاف إذا المساعد موقوف حاليًا، وإلا null.
  Future<String?> lockedMessage() async {
    final m = await _load();
    final until = (m['lockUntil'] as num?)?.toInt() ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (until <= now) return null;
    final hours = ((until - now) / 3600000).ceil();
    return 'المساعد موقوف مؤقتًا بسبب الأسلوب المسيء، وبيرجع بعد حوالي $hours ساعة. باقي التطبيق شغّال عادي.';
  }

  /// بيسجّل إساءة جديدة وبيرجّع الرد المناسب (تحذير أول/تاني، أو إيقاف).
  Future<String> strike() async {
    final m = await _load();
    final now = DateTime.now().millisecondsSinceEpoch;
    final last = (m['last'] as num?)?.toInt() ?? 0;
    var n = (m['strikes'] as num?)?.toInt() ?? 0;
    if (now - last > _strikeMemoryDays * 86400000) n = 0;
    n++;
    final lock = n >= _maxStrikes;
    await _save({
      'strikes': lock ? 0 : n,
      'last': now,
      'lockUntil': lock ? now + _lockHours * 3600000 : 0,
    });
    if (lock) {
      return 'وقّفت المساعد 24 ساعة بسبب الأسلوب المسيء. باقي التطبيق شغّال عادي، والمساعد بيرجع بعد انتهاء المدة.';
    }
    if (n == 1) {
      return 'أنا هون لأساعدك بشغل متجرك، فيك تحكي معي باحترام؟ إذا تكرر الأسلوب رح يتوقف المساعد مؤقتًا.';
    }
    return 'هاد التنبيه التاني. لو تكرر مرة كمان رح يتوقف المساعد 24 ساعة على هالجهاز.';
  }
}
