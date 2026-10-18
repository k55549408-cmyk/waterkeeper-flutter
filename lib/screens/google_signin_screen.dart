import 'package:flutter/material.dart';
import '../services/auth_service.dart';
import '../services/local_store_service.dart';
import '../widgets/crest_icon.dart';

/// بوابة تسجيل دخول إجبارية بحساب جوجل — أول شيء يشوفه صاحب المتجر قبل
/// أي شاشة أخرى (قبل حتى قفل PIN). إذا كان مسجّل دخوله مسبقًا (نفس الجلسة
/// محفوظة من فايربيس) بتعبر هاي الشاشة تلقائيًا بدون ما يشوفها المستخدم —
/// بس هاد التجاوز شغال فقط بعد ما ظهرت هاي الشاشة وصار فيها ضغط فعلي على
/// الزر مرة واحدة من قبل على هذا الجهاز (StorageKeys.signinScreenShown).
/// هيك لو جوجل بلاي سيرفس سجّلت دخول صامت تلقائيًا بالخلفية (بيصير على
/// أجهزة فيها حساب جوجل واحد بس عبر Credential Manager/One Tap) قبل ما
/// صاحب المحل يشوف الشاشة إطلاقًا، أول فتح للتطبيق برضو بيفرض ظهورها.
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
  // ⚠️ ما عاد في مرحلة "فحص" داخل هالشاشة: قرار (تجاوزها أو عرضها) صار كله
  // بالـ _StartupGate (_bootDecideSignIn) قبل ما تنبني. سابقًا كان _bootCheck
  // هون يعمل فحص تاني ويستنى onSignedIn() — ولو انعلق أو رمى خطأ كانت تضل
  // شاشة دوّارة فاتحة للأبد (الحالة اللي ظهرت بعد الحذف النهائي).
  final bool _checking = false;
  bool _signingIn = false;
  String? _error;

  Future<void> _signIn() async {
    setState(() {
      _signingIn = true;
      _error = null;
    });
    // خطوة 1: تسجيل الدخول بجوجل نفسه. أي فشل هون هو فعلاً "فشل تسجيل
    // دخول" — ونعرض سببه الحقيقي (كود الخطأ) بسطر صغير تحت الرسالة، بدل
    // ما نكتفي بجملة عامة "تأكد من الإنترنت" يلي كانت تخبّي السبب الحقيقي
    // (مثلاً SHA-1 غير مسجّل بفايربيس = ApiException 10).
    try {
      final user = await AuthService.instance.signInWithGoogle();
      if (user == null) {
        // المستخدم ألغى الاختيار من نافذة جوجل — أو جوجل رجّعت "إلغاء" بدون
        // حساب (بتصير أحيانًا مع إعداد SHA-1 غلط). منعرض رسالة بدل الصمت.
        if (mounted) {
          setState(() {
            _signingIn = false;
            _error = 'ما اكتمل تسجيل الدخول (نافذة جوجل أُغلقت أو رجعت بدون حساب). حاول مرة تانية.';
          });
        }
        return;
      }
    } catch (e) {
      final raw = e.toString().replaceAll('\n', ' ');
      final detail = raw.length > 140 ? raw.substring(0, 140) : raw;
      if (mounted) {
        setState(() {
          _signingIn = false;
          _error = 'تعذّر تسجيل الدخول. تأكد من الإنترنت وحاول مرة أخرى\n[$detail]';
        });
      }
      return;
    }
    // خطوة 2: متابعة الإقلاع. تسجيل الدخول نجح فعلاً هون، فأي خطأ بالخطوات
    // اللي بعده ما لازم يظهر للعميل كأنه فشل دخول — الجلسة محفوظة وبيكمل
    // التطبيق من main.dart.
    String? stepError;
    try {
      await LocalStoreService.instance
          .setBool(StorageKeys.signinScreenShown, true);
      await widget.onSignedIn();
    } catch (e) {
      final raw = e.toString().replaceAll('\n', ' ');
      stepError = raw.length > 140 ? raw.substring(0, 140) : raw;
    }
    // لو الشاشة لسا موجودة بعد ما رجعت onSignedIn يعني البوابة ما انتقلت
    // لأي مرحلة تانية — منعرض الحالة بدل ما نرجع للشاشة بصمت.
    if (mounted) {
      setState(() {
        _signingIn = false;
        final who = AuthService.instance.email ?? 'بدون حساب';
        _error = stepError != null
            ? 'تم تسجيل الدخول ($who) لكن فشلت المتابعة\n[$stepError]'
            : 'تم تسجيل الدخول ($who) لكن التطبيق رجع لنفس الشاشة';
      });
    }
  }

  static const _ink = Color(0xFF14142B);
  static const _muted = Color(0xFF6B6F85);
  static const _green = Color(0xFF2E9E5B);
  static const _greenDeep = Color(0xFF1C6E3C);

  Widget _blob(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [_green.withOpacity(.95), _greenDeep.withOpacity(.85)],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_checking) {
      return const Scaffold(
        backgroundColor: Color(0xFFF4F5FB),
        body: Center(child: CircularProgressIndicator(color: _green)),
      );
    }
    return Scaffold(
      backgroundColor: const Color(0xFFF4F5FB),
      body: Stack(
        children: [
          Positioned(top: -70, right: -70, child: _blob(220)),
          Positioned(bottom: -60, left: -60, child: _blob(170)),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CrestIcon(
                      size: 64, ringColor: '#2E9E5B', dropStroke: '#4FBE7E', dropFill: 'rgba(46,158,91,0.12)'),
                  const SizedBox(height: 22),
                  const Text('تسجيل دخول صاحب المتجر',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _ink, fontWeight: FontWeight.w800, fontSize: 24)),
                  const SizedBox(height: 10),
                  Text(
                    'سجّل دخولك بحساب جوجل حتى تقدر تتابع متجرك من أي جهاز، وحتى تبقى بياناتك محفوظة بأمان مرتبطة بحسابك.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _muted, fontSize: 13, height: 1.6),
                  ),
                  const SizedBox(height: 36),
                  if (_error != null) ...[
                    Text(_error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFFD64545), fontSize: 12.5)),
                    const SizedBox(height: 14),
                  ],
                  // ⚠️ الظل بطبقة خارجية (DecoratedBox) مش داخل Ink: لما كان الظل
                  // داخل Ink كان ينقص بحدود مستطيل الـ Material، فبيظهر مستطيل
                  // فاتح حوالين الزر الأخضر الدائري.
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: [
                          BoxShadow(color: _green.withOpacity(.35), blurRadius: 18, offset: const Offset(0, 8)),
                        ],
                      ),
                      child: Material(
                        color: Colors.transparent,
                        borderRadius: BorderRadius.circular(999),
                        clipBehavior: Clip.antiAlias,
                        child: Ink(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: LinearGradient(
                              colors: [_green, _greenDeep],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(999),
                            onTap: _signingIn ? null : _signIn,
                            splashColor: Colors.white.withOpacity(.18),
                            highlightColor: Colors.white.withOpacity(.08),
                            child: Center(
                              child: _signingIn
                                  ? const SizedBox(
                                      height: 18,
                                      width: 18,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                  : const Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        _GoogleGlyph(),
                                        SizedBox(width: 10),
                                        Text('تسجيل الدخول بحساب جوجل',
                                            style: TextStyle(
                                                color: Colors.white, fontWeight: FontWeight.w700, fontSize: 15)),
                                      ],
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'التسجيل إجباري ولا يمكن استخدام التطبيق بدونه.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: _muted.withOpacity(.7), fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// شعار جوجل الرسمي داخل دائرة بيضاء (الشعار الملوّن لازم يكون على خلفية
/// بيضاء/فاتحة، مو مباشرة على الأخضر). الصورة هي الملف الرسمي من جوجل:
/// assets/images/google_g.png — حمّله من صفحة Google Identity Branding
/// Guidelines وحطّه بنفس الاسم. لو الملف مش موجود لسا، بيظهر رسم تقريبي
/// مؤقت بدل ما يتعطّل التطبيق.
class _GoogleGlyph extends StatelessWidget {
  const _GoogleGlyph();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
      child: Image.asset(
        'assets/images/google_g.png',
        width: 18,
        height: 18,
        errorBuilder: (_, __, ___) => const SizedBox(
          width: 16,
          height: 16,
          child: CustomPaint(painter: _GoogleGlyphPainter()),
        ),
      ),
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
