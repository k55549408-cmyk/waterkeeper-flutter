import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../theme.dart';
import '../widgets/crest_icon.dart';

/// بوابة تسجيل دخول إجبارية بحساب جوجل — أول شيء يشوفه صاحب المتجر قبل
/// أي شاشة أخرى (قبل حتى قفل PIN). إذا كان مسجّل دخوله مسبقًا (نفس الجلسة
/// محفوظة من فايربيس) بتعبر هاي الشاشة تلقائيًا بدون ما يشوفها المستخدم.
///
/// هاي الشاشة تتعامل فقط مع تسجيل الدخول بجوجل نفسه. أما ترحيل الحالة
/// الإدارية القديمة (لو موجودة) وفحص حظر الحساب فمنفّذين بشكل مركزي بعد
/// النجاح، عبر widget.onSignedIn (بمين.دارت)، حتى ينطبقوا بالتساوي على
/// حالة "أول تسجيل دخول" وحالة "الجلسة محفوظة من قبل" سوا.
class GoogleSignInScreen extends StatefulWidget {
  final Future<void> Function() onSignedIn;
  const GoogleSignInScreen({super.key, required this.onSignedIn});

  @override
  State<GoogleSignInScreen> createState() => _GoogleSignInScreenState();
}

class _GoogleSignInScreenState extends State<GoogleSignInScreen> {
  bool _checking = true;
  bool _signingIn = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _bootCheck();
  }

  Future<void> _bootCheck() async {
    if (AuthService.instance.isSignedIn) {
      // مسجّل دخوله من قبل (الجلسة محفوظة) — نكمل مباشرة بدون ما يشوف
      // المستخدم هاي الشاشة إطلاقًا.
      await widget.onSignedIn();
      return;
    }
    setState(() => _checking = false);
  }

  Future<void> _signIn() async {
    setState(() {
      _signingIn = true;
      _error = null;
    });
    try {
      final user = await AuthService.instance.signInWithGoogle();
      if (user == null) {
        // المستخدم ألغى الاختيار من نافذة جوجل
        setState(() => _signingIn = false);
        return;
      }
      await widget.onSignedIn();
    } catch (e) {
      setState(() {
        _signingIn = false;
        _error = 'تعذّر تسجيل الدخول. تأكد من الإنترنت وحاول مرة أخرى';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(
        backgroundColor: AppColors.ink,
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return LuxuryBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const CrestIcon.gold(size: 72),
                const SizedBox(height: 24),
                AppFonts.gradientTitle('تسجيل دخول صاحب المتجر', fontSize: 24),
                const SizedBox(height: 10),
                const LuxuryDivider(width: 120),
                const SizedBox(height: 14),
                Text(
                  'سجّل دخولك بحساب جوجل حتى تقدر تتابع متجرك من أي جهاز، وحتى تبقى بياناتك محفوظة بأمان مرتبطة بحسابك.',
                  textAlign: TextAlign.center,
                  style: AppFonts.tajawal(color: AppColors.sage, fontSize: 13, height: 1.6),
                ),
                const SizedBox(height: 36),
                if (_error != null) ...[
                  Text(_error!,
                      textAlign: TextAlign.center,
                      style: AppFonts.tajawal(color: AppColors.danger, fontSize: 12.5)),
                  const SizedBox(height: 14),
                ],
                SizedBox(
                  width: double.infinity,
                  child: AppButton(
                    height: 54,
                    onPressed: _signingIn ? null : _signIn,
                    child: _signingIn
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF241705)))
                        : const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _GoogleGlyph(),
                              SizedBox(width: 10),
                              Text('تسجيل الدخول بحساب جوجل'),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'التسجيل إجباري ولا يمكن استخدام التطبيق بدونه.',
                  textAlign: TextAlign.center,
                  style: AppFonts.tajawal(color: AppColors.sage.withOpacity(.7), fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// أيقونة جوجل الملوّنة الصغيرة داخل الزر (بدون الاعتماد على أصول شبكة).
class _GoogleGlyph extends StatelessWidget {
  const _GoogleGlyph();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 18,
      height: 18,
      child: CustomPaint(painter: _GoogleGlyphPainter()),
    );
  }
}

class _GoogleGlyphPainter extends CustomPainter {
  const _GoogleGlyphPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final center = Offset(r, r);
    final stroke = size.width * 0.24;
    final radius = r - stroke / 2;

    void arc(double startDeg, double sweepDeg, Color color) {
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        startDeg * 3.1415926535 / 180,
        sweepDeg * 3.1415926535 / 180,
        false,
        paint,
      );
    }

    // أربعة أقواس بألوان جوجل الأربعة (تقريب مبسّط لشعار G).
    arc(-90, 90, const Color(0xFF4285F4));
    arc(0, 90, const Color(0xFF34A853));
    arc(90, 90, const Color(0xFFFBBC05));
    arc(180, 80, const Color(0xFFEA4335));

    // الخط الأفقي القصير بنص الحرف G.
    final barPaint = Paint()..color = const Color(0xFF4285F4);
    canvas.drawRect(
      Rect.fromLTWH(r * 0.92, r - stroke * 0.42, r * 0.85, stroke * 0.84),
      barPaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
