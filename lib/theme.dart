import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppFonts {
  static TextStyle amiri({
    double fontSize = 22,
    FontWeight fontWeight = FontWeight.w700,
    Color color = AppColors.ivory,
  }) =>
      GoogleFonts.amiri(fontSize: fontSize, fontWeight: fontWeight, color: color);

  static TextStyle tajawal({
    double fontSize = 14,
    FontWeight fontWeight = FontWeight.w500,
    Color color = AppColors.ivory,
  }) =>
      GoogleFonts.tajawal(fontSize: fontSize, fontWeight: fontWeight, color: color);

  /// تسلسل هرمي موحّد للخطوط: يُستخدم بدل كتابة TextStyle متفرقة بكل شاشة،
  /// عشان يصير في فرق واضح ومتّسق بين العناوين والنصوص الثانوية بكل التطبيق.
  static TextStyle screenTitle({Color color = AppColors.ivory}) =>
      GoogleFonts.tajawal(fontSize: 22, fontWeight: FontWeight.w800, color: color);

  static TextStyle sectionLabel({Color color = AppColors.goldBright}) =>
      GoogleFonts.tajawal(fontSize: 13, fontWeight: FontWeight.w700, color: color, letterSpacing: .2);

  static TextStyle body({Color color = AppColors.ivory}) =>
      GoogleFonts.tajawal(fontSize: 14, fontWeight: FontWeight.w500, color: color);

  static TextStyle caption({Color color = AppColors.sage}) =>
      GoogleFonts.tajawal(fontSize: 11, fontWeight: FontWeight.w400, color: color);

  /// عنوان الشاشة الرئيسية بتدرّج ذهبي، يطابق h1 بالأصل.
  static Widget gradientTitle(String text, {double fontSize = 34}) {
    return ShaderMask(
      shaderCallback: (bounds) => const LinearGradient(
        colors: [
          AppColors.goldDeep,
          AppColors.goldBright,
          AppColors.ivory,
          AppColors.goldBright,
          AppColors.goldDeep,
        ],
        stops: [0, 0.3, 0.5, 0.7, 1],
      ).createShader(bounds),
      child: Text(
        text,
        style: GoogleFonts.amiri(
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
          color: Colors.white,
          letterSpacing: .5,
        ),
      ),
    );
  }
}

class AppColors {
  static const ink = Color(0xFF053B42);
  static const bgGradientTop = Color(0xFF244C51);
  static const bgGradientBottom = Color(0xFF0F272B);
  static const panel = Color(0xFF0E4D55);
  static const panel2 = Color(0xFF146069);
  static const gold = Color(0xFFB4915A);
  static const goldBright = Color(0xFFC9A96E);
  static const goldDeep = Color(0xFF7A5F30);
  static const ivory = Color(0xFFF3EFE6);
  static const sage = Color(0xFF8FCFC4);
  static const danger = Color(0xFFC6685B);
}

String fmtPrice(num price) {
  final rounded = double.parse(price.toStringAsFixed(2));
  final formatted = rounded == rounded.truncateToDouble()
      ? rounded.truncate().toString()
      : rounded.toString();
  return '$formatted ل.س';
}
