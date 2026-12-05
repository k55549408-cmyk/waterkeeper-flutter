import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter/services.dart';
import 'services/sound_service.dart';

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
    double? height,
  }) =>
      GoogleFonts.tajawal(fontSize: fontSize, fontWeight: fontWeight, color: color, height: height);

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


  /// عنوان الشاشة الرئيسية — لون فحمي مسطّح (بدون تدرّج).
  static Widget gradientTitle(String text, {double fontSize = 34}) {
    return Text(
      text,
      style: GoogleFonts.amiri(
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
        color: AppColors.ivory,
        letterSpacing: .5,
      ),
    );
  }
}

/// لوحة ألوان التطبيق (قاعدة 60/30/10):
/// 60% أبيض (الخلفية والبطاقات) — 30% تركوازي غامق (الأزرار والبلاطات) —
/// 10% فحمي (النصوص والعناوين والتفاصيل). لا يوجد أي لون آخر بالتطبيق.
/// أسماء الثوابت القديمة (gold/goldBright/sage/ivory/panel...) بقيت كما هي
/// حتى لا تنكسر الشاشات، لكن قيمها صارت من اللوحة الجديدة فقط.
class AppColors {
  static const teal = Color(0xFF0A5555);
  static const tealDeep = Color(0xFF063A3A);
  static const charcoal = Color(0xFF2A2C2E);
  static const white = Color(0xFFFFFFFF);
  static const line = Color(0xFFD9DBD8);

  // الخلفيات والبطاقات (أبيض مسطّح).
  static const ink = Color(0xFFFAFAF7);
  static const bgGradientTop = ink;
  static const bgGradientMid = ink;
  static const bgGradientBottom = ink;
  static const panel = Color(0xFFFFFFFF);
  static const panel2 = Color(0xFFF1F2EF);
  static const panelHighlight = Color(0xFFFFFFFF);

  // خلفية المحادثات (نمط واتساب الداكن): أسود فحمي أغمق من الفحمي.
  static const chatBg = Color(0xFF161718);

  // "الذهبي" سابقًا → تركوازي غامق الآن.
  static const gold = teal;
  static const goldBright = teal;
  static const goldSoft = teal;
  static const goldDeep = tealDeep;
  static const goldPale = Color(0xFFD9DBD8);
  static const champagne = Color(0xFFE6E8E5);

  // النصوص.
  static const ivory = charcoal; // النص الأساسي
  static const sage = Color(0xFF6B6E70); // النص الثانوي
  static const danger = charcoal; // التحذير/الحذف بالفحمي (بدون أحمر)
}

/// بطاقة بحدّ رفيع مسطّح (بدل الحدّ الذهبي المعدني). نفس الاسم القديم
/// حتى لا تتغيّر استدعاءات الشاشات.
class GoldGradientBorder extends StatelessWidget {
  final Widget child;
  final double radius;
  final double width;
  final Color innerColor;
  final Gradient? innerGradient;
  final bool glass; // قديم: بقي للتوافق، لا يؤثر (بدون blur)
  final Color borderColor;
  const GoldGradientBorder({
    super.key,
    required this.child,
    this.radius = 18,
    this.width = 1.2,
    this.innerColor = AppColors.panel,
    this.innerGradient,
    this.glass = false,
    this.borderColor = AppColors.line,
  });

  @override
  Widget build(BuildContext context) {
    final innerRadius = radius - width;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        color: borderColor,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: EdgeInsets.all(width),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(innerRadius),
          color: innerGradient == null ? innerColor : null,
          gradient: innerGradient,
        ),
        child: child,
      ),
    );
  }
}

/// زر/أيقونة دائرية مسطّحة (بدون blur). الافتراضي أبيض بحدّ فحمي؛
/// للأزرار العلوية يُمرَّر لون فحمي ممتلئ.
class GlassCircle extends StatelessWidget {
  final double size;
  final Widget child;
  final double borderWidth;
  final Color color;
  final Color borderColor;
  const GlassCircle({
    super.key,
    required this.child,
    this.size = 44,
    this.borderWidth = 1.5,
    this.color = AppColors.panel,
    this.borderColor = AppColors.charcoal,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: Border.all(color: borderColor, width: borderWidth),
      ),
      child: child,
    );
  }
}

/// خط فاصل تركوازي مسطّح.
class LuxuryDivider extends StatelessWidget {
  final double width;
  final double height;
  final Color color;
  const LuxuryDivider(
      {super.key, this.width = 220, this.height = 2.4, this.color = AppColors.teal});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(height),
        color: color.withOpacity(.55),
      ),
    );
  }
}

/// خلفية التطبيق: أبيض مسطّح موحّد (بدل التدرّج الداكن).
class LuxuryBackground extends StatelessWidget {
  final Widget child;
  const LuxuryBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(color: AppColors.ink, child: child);
  }
}

/// رفع شارة التوثيق ليحاذي الاسم (قيمة واحدة لكل التطبيق؛ سالب = للأعلى).
const double kBadgeLift = -3;

String fmtPrice(num price) {
  final rounded = double.parse(price.toStringAsFixed(2));
  final formatted = rounded == rounded.truncateToDouble()
      ? rounded.truncate().toString()
      : rounded.toString();
  return '$formatted ل.س';
}

/// زر أساسي مسطّح تركوازي غامق بظل سفلي صلب (بدون تدرّج ولا blur).
/// [loading] يعرض مؤشر دوران ويمنع الضغط المزدوج.
class AppButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget child;
  final List<Color>? colors;
  final Color textColor;
  final double height;
  final double radius;
  final EdgeInsetsGeometry padding;
  final bool loading;
  const AppButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.colors,
    this.textColor = Colors.white,
    this.height = 52,
    this.radius = 999,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
    this.loading = false,
  });

  /// زر ثانوي بلون مخصّص (يُؤخذ اللون الأوسط من القائمة).
  factory AppButton.tinted({
    required VoidCallback? onPressed,
    required Widget child,
    required List<Color> colors,
    Color textColor = Colors.white,
    double height = 48,
    bool loading = false,
  }) =>
      AppButton(
        onPressed: onPressed,
        colors: colors,
        textColor: textColor,
        height: height,
        loading: loading,
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final inactive = onPressed == null || loading;
    final Color base = (colors == null || colors!.isEmpty)
        ? AppColors.teal
        : colors![colors!.length > 1 ? 1 : 0];
    final hsl = HSLColor.fromColor(base);
    final shade = hsl.withLightness((hsl.lightness * .6).clamp(0.0, 1.0).toDouble()).toColor();
    return Opacity(
      opacity: onPressed == null ? .45 : 1,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          color: base,
          boxShadow: inactive ? null : [BoxShadow(color: shade, offset: const Offset(0, 3))],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(radius),
          child: InkWell(
            borderRadius: BorderRadius.circular(radius),
            onTap: inactive
                ? null
                : () {
                    SoundService.instance.click();
                    HapticFeedback.selectionClick();
                    onPressed!();
                  },
            splashColor: Colors.white.withOpacity(.22),
            highlightColor: Colors.white.withOpacity(.10),
            child: Center(
              child: Padding(
                padding: padding,
                child: loading
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.2, color: textColor),
                      )
                    : DefaultTextStyle.merge(
                        style: TextStyle(color: textColor, fontWeight: FontWeight.w800, fontSize: 15),
                        child: IconTheme.merge(
                          data: IconThemeData(color: textColor),
                          child: child,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// زر ثانوي: أبيض بحدّ تركوازي ونص تركوازي (بدون blur).
class GlassButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget child;
  final double height;
  const GlassButton({super.key, required this.onPressed, required this.child, this.height = 48});

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onPressed == null ? .45 : 1,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: AppColors.panel,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.teal, width: 1.4),
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: onPressed == null
                ? null
                : () {
                    SoundService.instance.click();
                    HapticFeedback.selectionClick();
                    onPressed!();
                  },
            splashColor: AppColors.teal.withOpacity(.12),
            child: Center(
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: AppColors.teal, fontWeight: FontWeight.w700, fontSize: 14),
                child: IconTheme.merge(
                  data: const IconThemeData(color: AppColors.teal, size: 18),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
