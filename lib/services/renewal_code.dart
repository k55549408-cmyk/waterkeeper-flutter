import 'dart:convert';
import 'package:crypto/crypto.dart';

/// رمز التجديد الخاص بكل حساب.
///
/// الرمز بيتولّد من (مفتاح الحساب + "حالة" الاشتراك الحالية) بمفتاح سري مخفي
/// بالتطبيق، يعني:
///  - رمز عميل ما بيشتغل لأي عميل تاني (حتى لو انتشر).
///  - بعد التجديد تتغيّر الحالة، فنفس الرمز ما بيعود يشتغل (مرة وحدة).
///  - ما في كود ثابت ولا مزامنة ولا أي قراءة/كتابة بـ Firestore للتحقق.
///
/// ⚠️ "الحالة" = نص active_until **كامل** مثل ما هو مخزّن (مو بس اليوم).
/// سابقًا كانت اليوم فقط، وزر "إيقاف" كان يكتب null فيرجع تاريخ العميل
/// لـ 2000-01-01 (نفس حالة أول تفعيل) فنفس الرمز القديم كان يرجع يشتغل.
/// هلق "إيقاف" بيكتب وقت فريد (بالميكروثانية) فكل إيقاف = حالة جديدة
/// ورمز جديد، وأي رمز انصرف مرة ما بيرجع يصلح أبدًا.
/// الرمز 12 خانة من أحرف إنكليزية كبيرة وأرقام (بدون 0/1/O/I للوضوح) = 60 بت.
class RenewalCode {
  RenewalCode._();

  // المفتاح السري مخفي بـ XOR (مو نص صريح بالـAPK). نفس مفتاح الأدمن والعميل.
  static const _cipher = [
    104, 195, 177, 92, 207, 251, 67, 240, 236, 72, 36, 125, 177, 99, 153, 69,
    69, 241, 9, 240, 180, 111, 166, 99, 106, 24, 241, 250, 154, 47, 196, 102,
  ];
  static const _mask = [
    65, 82, 147, 192, 136, 2, 79, 186, 172, 178, 42, 168, 190, 101, 41, 19,
    142, 126, 161, 226, 182, 101, 31, 219, 231, 29, 14, 89, 75, 46, 115, 24,
  ];
  static const _alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  static const length = 12;

  static List<int> get _key =>
      List<int>.generate(_cipher.length, (i) => _cipher[i] ^ _mask[i % _mask.length]);

  /// حالة الاشتراك المعتمدة بتوليد/فحص الرمز: النص الكامل لـ active_until كما
  /// هو (بعد trim). فاضي/null → حالة التسجيل الأولى (2000-01-01).
  static String stateOf(String? iso) {
    final t = (iso ?? '').trim();
    return t.isEmpty ? '2000-01-01' : t;
  }

  /// "yyyy-MM-dd" من نص تاريخ (ISO كامل أو يوم فقط). للعرض فقط — مو أساس الرمز.
  static String dayOf(String? iso) {
    final d = DateTime.tryParse(iso ?? '') ?? DateTime.parse('2000-01-01');
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  /// الرمز الصحيح (بدون شرطات) لحساب وحالة اشتراك حالية.
  static String _raw(String accountKey, String state) {
    final msg = utf8.encode('renew|$accountKey|$state');
    final mac = Hmac(sha256, _key).convert(msg).bytes;
    return String.fromCharCodes(
        [for (var i = 0; i < length; i++) _alphabet.codeUnitAt(mac[i] & 31)]);
  }

  /// الرمز بصيغة العرض XXXX-XXXX-XXXX — يُستخدم بلوحة الأدمن.
  static String generate(String accountKey, String? currentExpiryIso) {
    final r = _raw(accountKey, stateOf(currentExpiryIso));
    return '${r.substring(0, 4)}-${r.substring(4, 8)}-${r.substring(8, 12)}';
  }

  /// يوحّد إدخال العميل: أرقام عربية/فارسية → إنكليزية، أحرف كبيرة، بدون فواصل.
  static String normalize(String input) {
    final b = StringBuffer();
    for (final u in input.runes) {
      var c = u;
      if (c >= 0x0660 && c <= 0x0669) c = c - 0x0660 + 0x30; // ٠-٩
      if (c >= 0x06F0 && c <= 0x06F9) c = c - 0x06F0 + 0x30; // ۰-۹
      final ch = String.fromCharCode(c).toUpperCase();
      if (RegExp(r'[A-Z0-9]').hasMatch(ch)) b.write(ch);
    }
    return b.toString();
  }

  static bool matches(String input, String accountKey, String? currentExpiryIso) {
    final given = normalize(input);
    if (given.length != length) return false;
    final want = _raw(accountKey, stateOf(currentExpiryIso));
    var diff = 0;
    for (var i = 0; i < length; i++) {
      diff |= given.codeUnitAt(i) ^ want.codeUnitAt(i);
    }
    return diff == 0;
  }
}
