import 'dart:convert';
import 'package:crypto/crypto.dart';

/// رمز التجديد الخاص بكل حساب.
///
/// الرمز بيتولّد من (مفتاح الحساب + الرقم التسلسلي للتجديد) بمفتاح سري مخفي
/// بالتطبيق، يعني:
///  - رمز عميل ما بيشتغل لأي عميل تاني (حتى لو انتشر).
///  - الرقم التسلسلي بيزيد 1 بعد كل تجديد ناجح ولا بيرجع للخلف أبدًا، فالرمز
///    المستخدم بيموت للأبد (مرة وحدة) — حتى لو انعمل "إيقاف" ورجع تاريخ
///    الانتهاء لنفس القيمة القديمة. (سابقًا كان مبني على تاريخ الانتهاء، وهاد
///    كان يخلّي أول رمز يرجع يشتغل بعد الإيقاف.)
///  - الرقم التسلسلي محفوظ بفايرستور (renewal_serial) + نسخة محلية بتزيد بس.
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

  /// "yyyy-MM-dd" من نص تاريخ (ISO كامل أو يوم فقط). null/غلط → التاريخ الافتراضي.
  static String dayOf(String? iso) {
    final d = DateTime.tryParse(iso ?? '') ?? DateTime.parse('2000-01-01');
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  /// الرمز الصحيح (بدون شرطات) لحساب ورقم تسلسلي. البادئة renew2 تفصل هالنظام
  /// عن النظام القديم، فكل الرموز القديمة (غير المستخدمة) بتبطل.
  static String _raw(String accountKey, int serial) {
    final msg = utf8.encode('renew2|$accountKey|$serial');
    final mac = Hmac(sha256, _key).convert(msg).bytes;
    return String.fromCharCodes(
        [for (var i = 0; i < length; i++) _alphabet.codeUnitAt(mac[i] & 31)]);
  }

  /// الرمز بصيغة العرض XXXX-XXXX-XXXX — يُستخدم بلوحة الأدمن.
  static String generate(String accountKey, int serial) {
    final r = _raw(accountKey, serial);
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

  static bool matches(String input, String accountKey, int serial) {
    final given = normalize(input);
    if (given.length != length) return false;
    final want = _raw(accountKey, serial);
    var diff = 0;
    for (var i = 0; i < length; i++) {
      diff |= given.codeUnitAt(i) ^ want.codeUnitAt(i);
    }
    return diff == 0;
  }
}
