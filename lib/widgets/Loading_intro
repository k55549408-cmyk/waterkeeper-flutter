import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme.dart';

/// شاشة "جاري التأكد من حسابك": قطرة ذهبية بتنزل، بتنحط جوّا إطار ذهبي،
/// بتلمع مرة وحدة، وبعدها الشكل بيضل ثابت (مع نبض خفيف جدًا بالهالة بس حتى
/// ما تبين الشاشة معلّقة) لحد ما يخلص فحص الحساب وتتبدّل الشاشة.
///
/// ما فيها أي وقت انتظار إضافي: الأنيميشن بيشتغل بالتوازي مع الفحص، ولما
/// الفحص يخلص المرحلة بتتبدّل فورًا.
class LoadingIntro extends StatefulWidget {
  final String message;
  const LoadingIntro({super.key, this.message = 'جاري التأكد من حسابك...'});

  @override
  State<LoadingIntro> createState() => _LoadingIntroState();
}

class _LoadingIntroState extends State<LoadingIntro>
    with TickerProviderStateMixin {
  late final AnimationController _c; // التسلسل الرئيسي (مرة وحدة)
  late final AnimationController _breath; // نبض الهالة بعد الاستقرار

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..forward();
    _breath = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    _breath.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shortest = MediaQuery.of(context).size.shortestSide;
    final artSize = math.min(shortest * 0.58, 280.0);
    return Scaffold(
      backgroundColor: AppColors.ink,
      body: Center(
        child: AnimatedBuilder(
          animation: Listenable.merge([_c, _breath]),
          builder: (context, _) {
            final t = _c.value;
            final textT = ((t - 0.7) / 0.3).clamp(0.0, 1.0);
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: artSize,
                  height: artSize,
                  child: CustomPaint(
                    painter: _DropFramePainter(t, _breath.value),
                  ),
                ),
                const SizedBox(height: 22),
                Opacity(
                  opacity: Curves.easeOut.transform(textT),
                  child: Text(
                    widget.message,
                    style: AppFonts.tajawal(fontSize: 14, color: AppColors.sage),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// مربع منطقي 560×560، المركز (280,280).
class _DropFramePainter extends CustomPainter {
  final double t;
  final double breath;
  _DropFramePainter(this.t, this.breath);

  static const _gold1 = Color(0xFFF6E2AC);
  static const _gold2 = Color(0xFFC8963E);
  static const _gold3 = Color(0xFF8A6322);

  double _seg(double a, double b, [Curve curve = Curves.linear]) =>
      curve.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  Path _dropPath() => Path()
    ..moveTo(0, -98)
    ..cubicTo(0, -98, -64, -16, -64, 28)
    ..arcToPoint(const Offset(64, 28),
        radius: const Radius.circular(64), clockwise: false)
    ..cubicTo(64, -16, 0, -98, 0, -98)
    ..close();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 560.0);
    const c = Offset(280, 280);
    const frameR = 205.0;

    final fall = _seg(0.0, 0.36, Curves.easeIn);
    final land = _seg(0.36, 0.62);
    final frameT = _seg(0.30, 0.66, Curves.easeOutCubic);
    final glintT = _seg(0.62, 0.92, Curves.easeInOut);
    final glowT = _seg(0.3, 0.8, Curves.easeOut);

    // هالة ذهبية خلف الإطار (بتنبض نبض خفيف بعد الاستقرار)
    final pulse = 0.85 + 0.15 * Curves.easeInOut.transform(breath);
    final glowRect = Rect.fromCircle(center: c, radius: 270);
    canvas.drawCircle(
      c,
      270,
      Paint()
        ..shader = RadialGradient(colors: [
          _gold2.withOpacity(0.26 * glowT * pulse),
          _gold2.withOpacity(0.0),
        ]).createShader(glowRect),
    );

    // ---- الإطار: حلقة ذهبية بتنرسم حوالين مكان القطرة ----
    final frameRect = Rect.fromCircle(center: c, radius: frameR);
    if (frameT > 0) {
      canvas.drawArc(
        frameRect,
        -math.pi / 2,
        2 * math.pi * frameT,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 16
          ..strokeCap = StrokeCap.round
          ..shader = const SweepGradient(
            colors: [_gold1, _gold2, _gold3, _gold2, _gold1],
          ).createShader(frameRect),
      );
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: frameR - 20),
        -math.pi / 2,
        2 * math.pi * frameT,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xFFFFF3CC).withOpacity(0.35),
      );
    }

    // ---- القطرة ----
    // نزول من فوق الإطار لمركزه، ثم ارتداد خفيف (squash) لحظة الاستقرار.
    final squash = 0.09 * math.sin(land * math.pi) * (1 - land);
    final startY = -260.0;
    final dy = startY * (1 - fall);
    final stretch = 0.10 * (1 - fall) * (fall > 0 ? 1 : 0); // تمدد أثناء السقوط
    const scale = 1.3;
    canvas.save();
    canvas.translate(c.dx, c.dy + 14 + dy);
    canvas.scale(scale * (1 + squash - stretch), scale * (1 - squash + stretch));
    canvas.translate(0, -14);

    final drop = _dropPath();
    final dropRect = drop.getBounds();
    final appear = _seg(0.0, 0.08);
    canvas.drawPath(
      drop,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            const Color(0xFFFFEFB8).withOpacity(appear),
            const Color(0xFFC08A33).withOpacity(appear),
          ],
        ).createShader(dropRect),
    );
    canvas.drawPath(
      drop,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = const Color(0xFFFFF3CC).withOpacity(0.6 * appear),
    );
    // لمعة ثابتة صغيرة على القطرة
    canvas.save();
    canvas.translate(-26, 24);
    canvas.rotate(0.26);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 18, height: 34),
      Paint()..color = Colors.white.withOpacity(0.7 * appear),
    );
    canvas.restore();

    // لمعة عابرة قطرية مقصوصة بشكل القطرة
    if (glintT > 0 && glintT < 1) {
      canvas.save();
      canvas.clipPath(drop);
      canvas.rotate(-math.pi / 4);
      final x = -170 + 340 * glintT;
      final band = Rect.fromLTWH(x - 24, -200, 48, 400);
      canvas.drawRect(
        band,
        Paint()
          ..shader = LinearGradient(colors: [
            Colors.white.withOpacity(0.0),
            Colors.white.withOpacity(0.85),
            Colors.white.withOpacity(0.0),
          ]).createShader(band),
      );
      canvas.restore();
    }
    canvas.restore();

    // تموّج ذهبي صغير عند الاستقرار
    final ripple = _seg(0.36, 0.7, Curves.easeOut);
    if (ripple > 0 && ripple < 1) {
      canvas.drawCircle(
        c.translate(0, 20),
        60 + 130 * ripple,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..color = const Color(0xFFFFE9A8).withOpacity(0.5 * (1 - ripple)),
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _DropFramePainter old) =>
      old.t != t || old.breath != breath;
}
