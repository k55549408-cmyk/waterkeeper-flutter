import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'services/local_store_service.dart';
import 'services/subscription_service.dart';
import 'services/nav_service.dart';
import 'screens/name_screen.dart';
import 'screens/home_screen.dart';
import 'screens/lock_screen.dart';
import 'screens/expiry_screen.dart';
import 'screens/internet_check_screen.dart';
import 'screens/blocked_screen.dart';
import 'screens/update_required_screen.dart';
import 'services/realtime_status_service.dart';
// import 'firebase_options.dart'; // فعّلها بعد ما تشغّل: flutterfire configure

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    // options: DefaultFirebaseOptions.currentPlatform,
  );
  await initializeDateFormatting('ar');
  runApp(const WaterkeeperApp());
}

class WaterkeeperApp extends StatelessWidget {
  const WaterkeeperApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: NavService.key,
      title: 'المتجر الافتراضي',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('ar'), Locale('en')],
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFB4915A),
          brightness: Brightness.dark,
          surface: const Color(0xFF04262B),
        ),
        textTheme: GoogleFonts.tajawalTextTheme(ThemeData(brightness: Brightness.dark).textTheme),
      ),
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: _StartupGate(),
      ),
    );
  }
}

/// يطابق تسلسل الـ PWA الأصلي:
/// قفل PIN → اسم (أول مرة فقط) → تحقق إجباري من الإنترنت (فقط لو جهاز جديد
/// أو الاشتراك منتهي) → كود التفعيل الشهري (فقط لو منتهي فعليًا) → الرئيسية.
enum _Stage {
  loading,
  locked,
  updateRequired,
  needsName,
  internetCheck,
  activation,
  blocked,
  home,
}

class _StartupGate extends StatefulWidget {
  const _StartupGate();

  @override
  State<_StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<_StartupGate> {
  _Stage _stage = _Stage.loading;
  bool _internetCheckThenExpiry = false;

  @override
  void initState() {
    super.initState();
    setState(() => _stage = _Stage.locked);
  }

  Future<void> _onUnlocked() async {
    // فحص التحديث الإجباري: نحاول نجيب أحدث "أقل رقم بناء مسموح" من
    // الإعدادات البعيدة (بدون أي كلفة Firestore)، وبعدين نقارن بالكاش
    // المحلي بغض النظر عن نجاح الاتصال — جهاز بلا إنترنت يعتمد على آخر
    // قيمة مؤكدة وصلت سابقًا (fail-open لجهاز لسا ما تأكد إطلاقًا).
    try {
      await SubscriptionService.instance
          .syncRenewalCodeFromRemote()
          .timeout(const Duration(seconds: 5));
    } catch (_) {}
    if (await SubscriptionService.instance.isUpdateRequired()) {
      setState(() => _stage = _Stage.updateRequired);
      return;
    }
    final hasName = ((await LocalStoreService.instance
                .getString(StorageKeys.username)) ??
            '')
        .trim()
        .isNotEmpty;
    if (!hasName) {
      setState(() => _stage = _Stage.needsName);
    } else {
      await _runActivationFlow();
    }
  }

  Future<void> _onNameSaved() async {
    await _runActivationFlow();
  }

  /// يعادل showActivationFlow() بالأصل.
  Future<void> _runActivationFlow() async {
    final hasStoredExpiry = await SubscriptionService.instance.hasStoredExpiry();
    if (!hasStoredExpiry) {
      // جهاز جديد بالكامل: النتيجة معروفة سلفًا (منتهي)، فنعرض شاشة الإنترنت فورًا
      setState(() {
        _internetCheckThenExpiry = true;
        _stage = _Stage.internetCheck;
      });
      return;
    }
    bool wasDeleted = false;
    try {
      wasDeleted = await SubscriptionService.instance
          .syncDeviceStatusFromFirebase()
          .timeout(const Duration(seconds: 8));
    } catch (_) {
      // فشل الاتصال — نعتمد على آخر قيمة محلية موثوقة
    }
    if (wasDeleted) {
      // تأكيد صريح من لوحة الأدمن: التخزين المحلي صُفِّر بالكامل (فيما عدا
      // هوية الجهاز) — نعيد تشغيل التطبيق من الصفر تمامًا كـ location.reload().
      runApp(const WaterkeeperApp());
      return;
    }
    final blocked = await SubscriptionService.instance.isBlocked();
    final expired = await SubscriptionService.instance.isExpired();
    if (blocked) {
      setState(() => _stage = _Stage.blocked);
    } else if (expired) {
      setState(() {
        _internetCheckThenExpiry = true;
        _stage = _Stage.internetCheck;
      });
    } else {
      _goHome();
    }
  }

  Future<void> _onInternetVerified() async {
    final blocked = await SubscriptionService.instance.isBlocked();
    final expired = await SubscriptionService.instance.isExpired();
    if (blocked) {
      setState(() => _stage = _Stage.blocked);
    } else if (_internetCheckThenExpiry && expired) {
      setState(() => _stage = _Stage.activation);
    } else {
      _goHome();
    }
  }

  /// يعادل showClosureWarning() بالأصل: الوصول الفعلي للشاشة الرئيسية هو نفس
  /// اللحظة التي يبدأ فيها الاستماع الفوري (realtime) لأي تغيير لاحق من لوحة
  /// تحكم المطوّر (حظر/فك حظر/انتهاء/تفعيل/حذف نهائي) بدون حاجة لإعادة فتح
  /// التطبيق يدويًا.
  void _goHome() {
    RealtimeStatusService.instance.start();
    setState(() => _stage = _Stage.home);
  }

  @override
  Widget build(BuildContext context) {
    switch (_stage) {
      case _Stage.loading:
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      case _Stage.locked:
        return LockScreen(onUnlocked: _onUnlocked);
      case _Stage.updateRequired:
        return const UpdateRequiredScreen();
      case _Stage.needsName:
        return NameScreen(onSaved: _onNameSaved);
      case _Stage.internetCheck:
        return InternetCheckScreen(
          thenShowExpiry: _internetCheckThenExpiry,
          onVerified: _onInternetVerified,
        );
      case _Stage.activation:
        return ExpiryScreen(onActivated: _goHome);
      case _Stage.blocked:
        return const BlockedScreen();
      case _Stage.home:
        return const HomeScreen();
    }
  }
}
