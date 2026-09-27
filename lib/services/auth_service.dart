import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';

/// تسجيل الدخول الإجباري بحساب جوجل لصاحب المتجر. لا يغيّر هذا السيرفس أي
/// شيء من نظام "هوية الجهاز" (deviceId) الحالي — فقط بوابة دخول إضافية،
/// وبعد أول نجاح بيربط حساب جوجل بهوية الجهاز الحالية (نفس المنتجات/
/// المبيعات/الديون/الاشتراك يضلوا كما هم، بدون أي فقدان).
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  final GoogleSignIn _googleSignIn = GoogleSignIn(scopes: const ['email']);
  final FirebaseAuth _auth = FirebaseAuth.instance;

  User? get currentUser => _auth.currentUser;
  bool get isSignedIn => _auth.currentUser != null;
  String? get uid => _auth.currentUser?.uid;
  String? get email => _auth.currentUser?.email;
  String? get displayName => _auth.currentUser?.displayName;
  String? get photoUrl => _auth.currentUser?.photoURL;

  Stream<User?> get authStateChanges => _auth.authStateChanges();

  /// يفتح شاشة اختيار حساب جوجل ويسجّل الدخول بفايربيس. يرجع null لو
  /// المستخدم ألغى الاختيار (ضغط رجوع من نافذة جوجل) بدون أي خطأ.
  Future<User?> signInWithGoogle() async {
    final googleUser = await _googleSignIn.signIn();
    if (googleUser == null) return null;
    final googleAuth = await googleUser.authentication;
    final credential = GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );
    final result = await _auth.signInWithCredential(credential);
    return result.user;
  }

  Future<void> signOut() async {
    await _googleSignIn.signOut();
    await _auth.signOut();
  }

  /// يفتح قائمة اختيار حساب جوجل من جديد (بتظهر باقي الحسابات المسجّلة على
  /// الجهاز، أو خيار "إضافة حساب") لتبديل الحساب المرتبط بالتطبيق. يرجع
  /// null لو المستخدم ألغى الاختيار (ضغط رجوع من نافذة جوجل) بدون أي خطأ.
  ///
  /// عمدًا بنسجّل خروج من مكتبة جوجل فقط (مش من فايربيس) قبل فتح القائمة —
  /// هيك القائمة بتظهر أكيد (حتى لو نفس الحساب كان مسجّل قبل شوي) بدون ما
  /// نفقد جلسة فايربيس الحالية لو المستخدم لغى الاختيار. جلسة فايربيس ما
  /// بتتبدّل إلا بعد نجاح اختيار حساب فعليًا (بـ signInWithCredential داخل
  /// signInWithGoogle)، فلو لغى الاختيار يضل نفس حسابه شغال بدون انقطاع.
  Future<User?> switchAccount() async {
    await _googleSignIn.signOut();
    return signInWithGoogle();
  }
}
