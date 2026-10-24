import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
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

/// شعار جوجل الرسمي (حرف G متعدد الألوان) — نفس ملف الـSVG المعتمد من جوجل
/// (Google Identity Branding Guidelines) بدون أي تعديل بالأشكال أو الألوان
/// أو النِّسب: #EA4335 / #4285F4 / #FBBC05 / #34A853. محفوظ كنص SVG داخل
/// الكود ويُرسم عبر flutter_svg، فما بنحتاج أي ملف خارجي (assets) ولا في
/// رسم تقريبي بديل. موضوع على دائرة بيضاء لأن الشعار الملوّن لازم يكون
/// على خلفية بيضاء/فاتحة، مو مباشرة على الأخضر.
const _googleGSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 48 48">
  <path fill="#EA4335" d="M24 9.5c3.54 0 6.71 1.22 9.21 3.6l6.85-6.85C35.9 2.38 30.47 0 24 0 14.62 0 6.51 5.38 2.56 13.22l7.98 6.19C12.43 13.72 17.74 9.5 24 9.5z"/>
  <path fill="#4285F4" d="M46.98 24.55c0-1.57-.15-3.09-.38-4.55H24v9.02h12.94c-.58 2.96-2.26 5.48-4.78 7.18l7.73 6c4.51-4.18 7.09-10.36 7.09-17.65z"/>
  <path fill="#FBBC05" d="M10.53 28.59c-.48-1.45-.76-2.99-.76-4.59s.27-3.14.76-4.59l-7.98-6.19C.92 16.46 0 20.12 0 24c0 3.88.92 7.54 2.56 10.78l7.97-6.19z"/>
  <path fill="#34A853" d="M24 48c6.48 0 11.93-2.13 15.89-5.81l-7.73-6c-2.15 1.45-4.92 2.3-8.16 2.3-6.26 0-11.57-4.22-13.47-9.91l-7.98 6.19C6.51 42.62 14.62 48 24 48z"/>
  <path fill="none" d="M0 0h48v48H0z"/>
</svg>
''';

class _GoogleGlyph extends StatelessWidget {
  const _GoogleGlyph();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      alignment: Alignment.center,
      decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
      child: SvgPicture.string(_googleGSvg, width: 18, height: 18),
    );
  }
}
