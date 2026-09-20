import 'dart:ui';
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
  static const ink = Color(0xFF04262B);
  static const bgGradientTop = Color(0xFF1B3E43);
  static const bgGradientMid = Color(0xFF11302F);
  static const bgGradientBottom = Color(0xFF081A1D);
  static const panel = Color(0xFF0C3F47);
  static const panel2 = Color(0xFF175860);
  static const panelHighlight = Color(0xFF1F6B72);
  static const gold = Color(0xFFB4915A);
  static const goldBright = Color(0xFFD9BD84);
  static const goldSoft = Color(0xFFC9A96E);
  static const goldDeep = Color(0xFF6E5326);
  static const goldPale = Color(0xFFEFE0BE);
  static const ivory = Color(0xFFF6F1E6);
  static const sage = Color(0xFF8FCFC4);
  static const danger = Color(0xFFC6685B);

  /// التدرّج المعدني الرئيسي للحواف والفواصل — من برونزي غامق لذهبي فاتح
  /// شبه أبيض بالمنتصف (لمعة معدن حقيقية) ورجوع للغامق، مش تدرّج مسطّح.
  static const List<Color> metallicGold = [
    goldDeep,
    gold,
    goldPale,
    goldBright,
    goldDeep,
  ];
  static const List<double> metallicGoldStops = [0, 0.35, 0.5, 0.7, 1];
}

/// حدّ بتدرّج معدني (Flutter ما بيدعم gradient على Border مباشرة)، عبر
/// حيلة: Container خارجي متلوّن بالتدرّج + طبقة داخلية بلون الخلفية العادي
/// بمسافة `width` تعمل الحدّ. يُستخدم بدل `Border.all(color: gold...)`
/// المسطّح بأي مكان بدنا فيه لمعة فاخرة حقيقية.
class GoldGradientBorder extends StatelessWidget {
  final Widget child;
  final double radius;
  final double width;
  final Color innerColor;
  final Gradient? innerGradient;
  final bool glass;
  const GoldGradientBorder({
    super.key,
    required this.child,
    this.radius = 18,
    this.width = 1.4,
    this.innerColor = AppColors.panel,
    this.innerGradient,
    this.glass = false,
  });

  @override
  Widget build(BuildContext context) {
    final innerRadius = radius - width;
    final Widget inner = glass
        ? ClipRRect(
            borderRadius: BorderRadius.circular(innerRadius),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Colors.white.withOpacity(.14),
                      AppColors.goldSoft.withOpacity(.07),
                      Colors.black.withOpacity(.16),
                    ],
                  ),
                ),
                child: child,
              ),
            ),
          )
        : Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(innerRadius),
              color: innerGradient == null ? innerColor : null,
              gradient: innerGradient,
            ),
            child: child,
          );
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: const LinearGradient(
          begin: Alignment(-0.7, -1),
          end: Alignment(0.7, 1),
          colors: AppColors.metallicGold,
          stops: AppColors.metallicGoldStops,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.goldDeep.withOpacity(.35),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.black.withOpacity(.35),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      padding: EdgeInsets.all(width),
      child: inner,
    );
  }
}

/// زر/أيقونة دائرية بزجاج مصنفر حقيقي (Backdrop blur) وحافة ذهبية ناعمة —
/// للاستخدام بأزرار الأيقونات المختارة (مثل أزرار الدردشة/المساعدة والزر
/// العائم) عشان يبيّن السطح شفاف يعكس اللي وراه، مش لون معدني صلب.
class GlassCircle extends StatelessWidget {
  final double size;
  final Widget child;
  final double borderWidth;
  const GlassCircle({
    super.key,
    required this.child,
    this.size = 44,
    this.borderWidth = 1.1,
  });

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withOpacity(.16),
                AppColors.goldSoft.withOpacity(.08),
                Colors.black.withOpacity(.14),
              ],
            ),
            border: Border.all(color: AppColors.goldPale.withOpacity(.55), width: borderWidth),
            boxShadow: [
              BoxShadow(color: Colors.black.withOpacity(.25), blurRadius: 12, offset: const Offset(0, 4)),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

/// خط شعرية معدني رفيع (فاصل فاخر) — بدل الخط الذهبي المسطّح البسيط.
class LuxuryDivider extends StatelessWidget {
  final double width;
  final double height;
  const LuxuryDivider({super.key, this.width = 220, this.height = 2.4});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(height),
        gradient: LinearGradient(
          colors: [
            AppColors.gold.withOpacity(0),
            AppColors.goldDeep.withOpacity(.7),
            AppColors.goldPale,
            AppColors.goldDeep.withOpacity(.7),
            AppColors.gold.withOpacity(0),
          ],
          stops: const [0, 0.25, 0.5, 0.75, 1],
        ),
      ),
    );
  }
}

/// خلفية التطبيق الفاخرة الموحّدة (تدرّج أخضر-كحلي غامق بثلاث درجات) —
/// تُستخدم بدل خلفية Scaffold المسطّحة اللون الواحد (AppColors.ink) بكل
/// الشاشات. الاستخدام: `LuxuryBackground(child: Scaffold(backgroundColor:
/// Colors.transparent, ...))`.
class LuxuryBackground extends StatelessWidget {
  final Widget child;
  const LuxuryBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.bgGradientTop,
            AppColors.bgGradientMid,
            AppColors.bgGradientBottom,
          ],
          stops: [0, 0.45, 1],
        ),
      ),
      child: child,
    );
  }
}

String fmtPrice(num price) {
  final rounded = double.parse(price.toStringAsFixed(2));
  final formatted = rounded == rounded.truncateToDouble()
      ? rounded.truncate().toString()
      : rounded.toString();
  return '$formatted ل.س';
}
