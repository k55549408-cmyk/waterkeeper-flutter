import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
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

  /// عنوان الشاشة الرئيسية بتدرّج ذهبي، يطابق h1 بالأصل.
  static Widget gradientTitle(String text, {double fontSize = 34}) {
    return ShaderMask(
      shaderCallback: (bounds) => const LinearGradient(
        colors: [
          AppColors.goldDeep,
          AppColors.gold,
          AppColors.champagne,
          AppColors.goldPale,
          AppColors.champagne,
          AppColors.gold,
          AppColors.goldDeep,
        ],
        stops: [0, 0.2, 0.42, 0.5, 0.58, 0.8, 1],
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
  // خلفية أعمق وأغنى (كحلي-زمرّدي شبه أسود) بدل الأخضر التركوازي المسطّح —
  // إحساس "مجوهرات على مخمل غامق" بدل تطبيق عادي.
  static const ink = Color(0xFF020F12);
  static const bgGradientTop = Color(0xFF11282A);
  static const bgGradientMid = Color(0xFF0A1B1D);
  static const bgGradientBottom = Color(0xFF040E10);
  static const panel = Color(0xFF0A3038);
  static const panel2 = Color(0xFF12464E);
  static const panelHighlight = Color(0xFF1B5A62);

  // ذهب أغنى وأكثر "معدنية" (أقرب لذهب عيار 21 حقيقي) بدل الذهب الباهت.
  static const gold = Color(0xFFC29A56);
  static const goldBright = Color(0xFFF0CE8A);
  static const goldSoft = Color(0xFFD6B378);
  static const goldDeep = Color(0xFF5B441E);
  static const goldPale = Color(0xFFFBEDCE);
  static const champagne = Color(0xFFF3E6C8);

  static const ivory = Color(0xFFF8F4E9);
  static const sage = Color(0xFF8FCFC4);
  static const danger = Color(0xFFD07566);

  /// التدرّج المعدني الرئيسي للحواف والفواصل — خمس درجات بدل خمس مسطّحة:
  /// برونزي غامق → ذهب → لمعة بيضاء ذهبية بالمنتصف (عاكس ضوء حقيقي) →
  /// ذهب → برونزي غامق. يعطي إحساس معدن مصقول لا تدرّج لوني بسيط.
  static const List<Color> metallicGold = [
    goldDeep,
    gold,
    goldPale,
    champagne,
    goldBright,
    gold,
    goldDeep,
  ];
  static const List<double> metallicGoldStops = [0, 0.22, 0.45, 0.5, 0.55, 0.78, 1];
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
              filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
              child: Stack(
                children: [
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.white.withOpacity(.16),
                          AppColors.goldSoft.withOpacity(.06),
                          Colors.black.withOpacity(.22),
                        ],
                      ),
                    ),
                  ),
                  // لمعة زجاج علوية ناعمة (Specular highlight) تعطي إحساس
                  // سطح زجاجي حقيقي منحني بدل تدرّج مسطّح.
                  Positioned(
                    top: -innerRadius * .6,
                    left: -innerRadius * .3,
                    right: -innerRadius * .3,
                    height: innerRadius * 1.4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            Colors.white.withOpacity(.22),
                            Colors.white.withOpacity(0),
                          ],
                        ),
                      ),
                    ),
                  ),
                  child,
                ],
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
            color: AppColors.goldBright.withOpacity(.18),
            blurRadius: 10,
            offset: const Offset(0, -1),
          ),
          BoxShadow(
            color: AppColors.goldDeep.withOpacity(.4),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: Colors.black.withOpacity(.4),
            blurRadius: 26,
            offset: const Offset(0, 12),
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
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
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
                Colors.white.withOpacity(.20),
                AppColors.goldSoft.withOpacity(.08),
                Colors.black.withOpacity(.18),
              ],
            ),
            border: Border.all(color: AppColors.goldPale.withOpacity(.6), width: borderWidth),
            boxShadow: [
              BoxShadow(color: AppColors.goldBright.withOpacity(.15), blurRadius: 14, spreadRadius: 1),
              BoxShadow(color: Colors.black.withOpacity(.3), blurRadius: 14, offset: const Offset(0, 5)),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // لمعة زجاج دائرية أعلى الزر — تحاكي انعكاس الضوء على سطح
              // محدّب، فيصير شكل الزر "كرة زجاجية" فاخرة بدل دائرة مسطّحة.
              Positioned(
                top: size * .1,
                child: Container(
                  width: size * .5,
                  height: size * .22,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(size),
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white.withOpacity(.35),
                        Colors.white.withOpacity(0),
                      ],
                    ),
                  ),
                ),
              ),
              child,
            ],
          ),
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
      child: Stack(
        children: [
          // توهّج ذهبي خافت جدًا أعلى الشاشة — يعطي إحساس إضاءة استوديو
          // فاخرة بدل خلفية تدرّج مسطّحة بالكامل.
          Positioned(
            top: -120,
            left: -60,
            right: -60,
            height: 320,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.goldDeep.withOpacity(.16),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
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

/// زر أساسي فاخر بتدرّج معدني حقيقي (بدل ElevatedButton بخلفية مسطّحة
/// AppColors.goldBright) — نفس فكرة GoldGradientBorder لكن كزر مليان
/// (Fill) مع لمعة زجاج علوية وظل مزدوج. يُستخدم لكل أزرار "الحفظ/الدخول/
/// الإرسال" الرئيسية بالتطبيق عشان يصير إحساس واحد فاخر بكل شاشة.
class AppButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget child;
  final List<Color>? colors;
  final Color textColor;
  final double height;
  final double radius;
  final EdgeInsetsGeometry padding;
  const AppButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.colors,
    this.textColor = const Color(0xFF241705),
    this.height = 52,
    this.radius = 999,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
  });

  /// زر ثانوي بألوان مخصّصة (نجاح أخضر، خطر أحمر...) بنفس اللمسة الفاخرة.
  factory AppButton.tinted({
    required VoidCallback? onPressed,
    required Widget child,
    required List<Color> colors,
    Color textColor = Colors.white,
    double height = 48,
  }) =>
      AppButton(
        onPressed: onPressed,
        colors: colors,
        textColor: textColor,
        height: height,
        child: child,
      );

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null;
    final grad = colors ?? const [
      AppColors.goldDeep,
      AppColors.gold,
      AppColors.champagne,
      AppColors.goldBright,
      AppColors.gold,
    ];
    return Opacity(
      opacity: disabled ? .45 : 1,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(radius),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: grad,
            stops: grad.length == 5 ? const [0, 0.3, 0.5, 0.7, 1] : null,
          ),
          boxShadow: disabled
              ? null
              : [
                  BoxShadow(
                    color: grad.last.withOpacity(.35),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                  BoxShadow(
                    color: Colors.black.withOpacity(.3),
                    blurRadius: 14,
                    offset: const Offset(0, 4),
                  ),
                ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(radius),
          child: InkWell(
            borderRadius: BorderRadius.circular(radius),
            onTap: onPressed == null
                ? null
                : () {
                    SoundService.instance.click();
                    onPressed!();
                  },
            splashColor: Colors.white.withOpacity(.18),
            highlightColor: Colors.white.withOpacity(.08),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // لمعة زجاج علوية رفيعة تمتد بعرض الزر — تعطي إحساس سطح
                // مصقول محدّب بدل تعبئة لونية مسطّحة.
                Positioned(
                  top: 2,
                  left: height * .3,
                  right: height * .3,
                  height: height * .32,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(radius),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.white.withOpacity(.32),
                          Colors.white.withOpacity(0),
                        ],
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: padding,
                  child: DefaultTextStyle.merge(
                    style: TextStyle(color: textColor, fontWeight: FontWeight.w800, fontSize: 15),
                    child: IconTheme.merge(
                      data: IconThemeData(color: textColor),
                      child: child,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// زر ثانوي زجاجي بحافة ذهبية (بدل OutlinedButton العادي) — لأزرار
/// الإجراءات الثانوية (فتح رابط، إلغاء...) بنفس هوية الزجاج الفاخر.
class GlassButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final Widget child;
  final double height;
  const GlassButton({super.key, required this.onPressed, required this.child, this.height = 48});

  @override
  Widget build(BuildContext context) {
    return GoldGradientBorder(
      radius: 999,
      width: 1.2,
      glass: true,
      child: SizedBox(
        height: height - 2.4,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onPressed == null
                ? null
                : () {
                    SoundService.instance.click();
                    onPressed!();
                  },
            splashColor: AppColors.goldBright.withOpacity(.15),
            child: Center(
              // نص/أيقونة غامقة بدل الذهبي الفاتح: اللمعة الزجاجية العلوية
              // بيضاء وكانت تبهت الخط الفاتح فوقها؛ الدرجة الغامقة هون هي
              // نفس درجة نص AppButton فبتضل مقروءة فوق اللمعة وفوق الزجاج.
              child: DefaultTextStyle.merge(
                style: const TextStyle(color: Color(0xFF241705), fontWeight: FontWeight.w700, fontSize: 14),
                child: IconTheme.merge(
                  data: const IconThemeData(color: Color(0xFF241705), size: 18),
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
