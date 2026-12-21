import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'theme.dart';
import 'debug_log.dart';
import 'services/local_store_service.dart';
import 'services/subscription_service.dart';
import 'services/auth_service.dart';
import 'services/firestore_service.dart';
import 'services/nav_service.dart';
import 'screens/name_screen.dart';
import 'screens/home_screen.dart';
import 'screens/lock_screen.dart';
import 'screens/expiry_screen.dart';
import 'screens/internet_check_screen.dart';
import 'screens/blocked_screen.dart';
import 'screens/update_required_screen.dart';
import 'screens/google_signin_screen.dart';
import 'widgets/loading_intro.dart';
import 'services/sound_service.dart';
import 'services/system_ui_service.dart';
import 'services/realtime_status_service.dart';
// import 'firebase_options.dart'; // فعّلها بعد ما تشغّل: flutterfire configure

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // طولي فقط (ما بيدور للعرضي).
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  await Firebase.initializeApp(
    // options: DefaultFirebaseOptions.currentPlatform,
  );
  await initializeDateFormatting('ar');
  await SoundService.instance.init();
  await SystemUiService.instance.init();
  runApp(const WaterkeeperApp());
}

/// ⚠️ هاد هو الحل الصحيح لـ"إعادة تشغيل" التطبيق (تبديل حساب جوجل / حذف
/// الجهاز من لوحة الأدمن) — سابقًا كان الكود يستدعي runApp(const
/// WaterkeeperApp()) ويفترض إنه هاد بيعادل إعادة فتح التطبيق من الصفر.
/// هاد غلط: Flutter ما بيهدم ويبني الشجرة من جديد لأنه نفس النوع تمامًا —
/// بيعيد استخدام نفس حالة _StartupGateState القديمة (حتى لو عطيناها key
/// مختلف بالأعلى بمستوى الـ widget، لأنه الـ Navigator الداخلي بـ
/// MaterialApp بيكون بالأغلب خزّن الصفحة الأولى من قبل)، فـ initState()
/// (يلي فيه كل منطق switchToAccount) ما كان فعليًا ينفّذ تاني إطلاقًا —
/// هاد سبب استمرار مشكلة عدم فصل بيانات الحساب رغم كل التصليحات السابقة.
/// الحل المضمون 100%: الوصول المباشر لنفس حالة البوابة عبر GlobalKey،
/// وتصفيرها بأنفسنا بـ setState — بدون أي اعتماد على تفاصيل داخلية
/// بفلاتر حول إعادة بناء الشجرة.
final GlobalKey<_StartupGateState> _startupGateKey =
    GlobalKey<_StartupGateState>();

void restartWaterkeeperApp() {
  _startupGateKey.currentState?._restart();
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
      // شاشات صغيرة + حجم خط النظام الكبير = كلام بيطلع برا الإطار وعناوين
      // مقصوصة. منحدّ تكبير الخط (الشاشات الضيقة ما بتتكبّر أبدًا).
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        final maxScale = mq.size.width < 360 ? 1.0 : 1.15;
        final scale = mq.textScaler.scale(1.0).clamp(0.85, maxScale).toDouble();
        return MediaQuery(
          data: mq.copyWith(textScaler: TextScaler.linear(scale)),
          child: child ?? const SizedBox.shrink(),
        );
      },
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: AppColors.ink,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.teal,
          brightness: Brightness.light,
          surface: AppColors.ink,
        ).copyWith(
          primary: AppColors.teal,
          onPrimary: Colors.white,
          secondary: AppColors.teal,
          error: AppColors.charcoal,
        ),
        textTheme: GoogleFonts.tajawalTextTheme(ThemeData(brightness: Brightness.light).textTheme)
            .apply(bodyColor: AppColors.ivory, displayColor: AppColors.ivory),
        // شريط علوي شفاف موحّد بكل الشاشات (بدل تكرار نفس الإعدادات بكل
        // AppBar): خلفية شفافة، عنوان وأيقونات بلون ذهبي فاتح.
        appBarTheme: AppBarTheme(
          elevation: 0,
          backgroundColor: Colors.transparent,
          foregroundColor: AppColors.ivory,
          iconTheme: const IconThemeData(color: AppColors.goldBright),
          actionsIconTheme: const IconThemeData(color: AppColors.goldBright),
          titleTextStyle: GoogleFonts.tajawal(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.ivory,
          ),
        ),
        iconTheme: const IconThemeData(color: AppColors.goldSoft),
        // مؤشر تحميل ذهبي بدل الأزرق الافتراضي بكل شاشات التحميل.
        progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: AppColors.goldBright,
        ),
        // حقول إدخال زجاجية موحّدة: خلفية شبه شفافة، حواف مدوّرة كبسولية،
        // وحدّ ذهبي عند التركيز — بدل كل شاشة توصّف TextField لحالها.
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: AppColors.panel,
          hintStyle: GoogleFonts.tajawal(color: AppColors.ivory.withOpacity(.38)),
          labelStyle: GoogleFonts.tajawal(color: AppColors.sage),
          prefixIconColor: AppColors.sage,
          suffixIconColor: AppColors.sage,
          contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: AppColors.goldSoft.withOpacity(.18)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: AppColors.goldSoft.withOpacity(.18)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: AppColors.goldBright, width: 1.4),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: AppColors.danger, width: 1.2),
          ),
        ),
        // أزرار ElevatedButton الافتراضية (اللي ما استبدلناها يدويًا بـ
        // AppButton) بتاخد شكل كبسولي موحّد وظل ذهبي خفيف تلقائيًا.
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            elevation: 0,
            backgroundColor: AppColors.teal,
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 18),
            textStyle: GoogleFonts.tajawal(fontWeight: FontWeight.w800, fontSize: 15),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.teal,
            side: const BorderSide(color: AppColors.teal, width: 1.4),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
            padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 18),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(foregroundColor: AppColors.goldBright),
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: AppColors.teal,
          foregroundColor: Colors.white,
          elevation: 0,
          focusElevation: 0,
          hoverElevation: 0,
          highlightElevation: 0,
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: AppColors.panel,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: AppColors.goldSoft.withOpacity(.3)),
          ),
          titleTextStyle: GoogleFonts.tajawal(
            fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.goldBright,
          ),
          contentTextStyle: GoogleFonts.tajawal(fontSize: 14, color: AppColors.ivory),
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: AppColors.panel2,
          contentTextStyle: GoogleFonts.tajawal(color: AppColors.ivory),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: AppColors.goldSoft.withOpacity(.25)),
          ),
          behavior: SnackBarBehavior.floating,
        ),
        switchTheme: SwitchThemeData(
          // مفتاح فحمي فخم: مفعّل = مسار فحمي + مقبض أبيض،
          // معطّل = مسار رمادي فاتح + مقبض أبيض بحدّ فحمي رفيع.
          thumbColor: const MaterialStatePropertyAll(Colors.white),
          trackColor: MaterialStateProperty.resolveWith(
            (states) => states.contains(MaterialState.selected)
                ? AppColors.charcoal
                : AppColors.line,
          ),
          trackOutlineColor: MaterialStateProperty.resolveWith(
            (states) => states.contains(MaterialState.selected)
                ? AppColors.charcoal
                : AppColors.charcoal.withOpacity(.45),
          ),
          trackOutlineWidth: const MaterialStatePropertyAll(1.5),
          overlayColor: MaterialStatePropertyAll(AppColors.charcoal.withOpacity(.10)),
        ),
        checkboxTheme: CheckboxThemeData(
          fillColor: MaterialStateProperty.resolveWith(
            (states) => states.contains(MaterialState.selected) ? AppColors.goldBright : Colors.transparent,
          ),
          checkColor: const MaterialStatePropertyAll(Colors.white),
          side: BorderSide(color: AppColors.goldSoft.withOpacity(.6)),
        ),
        radioTheme: RadioThemeData(
          fillColor: MaterialStateProperty.resolveWith(
            (states) => states.contains(MaterialState.selected) ? AppColors.goldBright : AppColors.goldSoft,
          ),
        ),
        dividerTheme: DividerThemeData(color: AppColors.goldSoft.withOpacity(.16)),
        tooltipTheme: TooltipThemeData(
          decoration: BoxDecoration(
            color: AppColors.panel2,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppColors.goldSoft.withOpacity(.3)),
          ),
          textStyle: GoogleFonts.tajawal(color: AppColors.ivory, fontSize: 12),
        ),
      ),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: _StartupGate(key: _startupGateKey),
      ),
    );
  }
}

/// يطابق تسلسل الـ PWA الأصلي:
/// قفل PIN → اسم (أول مرة فقط) → تحقق إجباري من الإنترنت (فقط لو جهاز جديد
/// أو الاشتراك منتهي) → كود التفعيل الشهري (فقط لو منتهي فعليًا) → الرئيسية.
enum _Stage {
  loading,
  googleSignIn,
  locked,
  updateRequired,
  needsName,
  internetCheck,
  activation,
  blocked,
  home,
}

class _StartupGate extends StatefulWidget {
  const _StartupGate({super.key});

  @override
  State<_StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<_StartupGate> {
  _Stage _stage = _Stage.loading;
  bool _internetCheckThenExpiry = false;

  // نبلّش هالطلبين بالخلفية أول ما نوصل شاشة قفل PIN، بدل ما ننتظرهم بعد
  // إدخال الرمز. المستخدم بأي حال رح يقعد يكتب الـ PIN، فهاي الفترة كافية
  // غالبًا لتخلص فيها الطلبات، وبيوصل الشاشة الرئيسية فورًا بدون "جاري
  // التحقق..." إضافية. كل Future ملفوف بـ timeout + catchError مسبقًا حتى
  // ما ينفجر لو ما في نت — تمامًا كتصرف الكود الأصلي وقت الفشل.
  Future<void>? _renewalPrefetch;
  Future<bool>? _deviceStatusPrefetch;

  void _startPrefetch() {
    _renewalPrefetch ??= SubscriptionService.instance
        .syncRenewalCodeFromRemote()
        .timeout(const Duration(seconds: 5))
        .catchError((_) {});
    _deviceStatusPrefetch ??= SubscriptionService.instance
        .syncDeviceStatusFromFirebase()
        .timeout(const Duration(seconds: 8))
        .catchError((_) => false);
  }

  // أنيميشن القطرة عند أول فتح للتطبيق: حتى لو خلص فحص الحساب بسرعة،
  // منبقي شاشة LoadingIntro ظاهرة لحد ما توصل مرحلة اللمعان وتخلص (حوالي
  // 2.25 ثانية)، وبعدها بتتبدّل الشاشة عادي. بس لأول إقلاع — إعادة التشغيل
  // الداخلية (_restart) ما بتنتظر.
  bool _introDone = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 2250), () {
      if (mounted) setState(() => _introDone = true);
    });
    _bootDecideSignIn();
  }

  /// ⚠️ قبل حتى عرض شاشة تسجيل الدخول: إذا سبق ظهرت على هذا الجهاز وصار
  /// منها تسجيل دخول فعلي من قبل، والجلسة الحالية لسا محفوظة بفايربيس —
  /// نتجاوزها بالكامل من هون مباشرة، بدون ما نبني GoogleSignInScreen حتى
  /// لوهلة واحدة. سابقًا كان هاد الفحص بالذات (نفس الشرط تمامًا) منفّذ
  /// بداخل _bootCheck بتلك الشاشة نفسها — فكانت الشاشة تُبنى وتُعرض فعليًا
  /// (بخلفيتها الفاتحة المميزة) لحد ما يخلص الفحص غير المتزامن، وهاد اللي
  /// كان الزبون شايفه كـ"ومضة شاشة بيضا لثانية أو ثانيتين" عند كل فتح
  /// للتطبيق رغم إنه مسجل دخوله من قبل. هلق البقاء بمرحلة _Stage.loading
  /// (خلفية التطبيق الغامقة الموحّدة) أثناء هذا الفحص السريع يحل المشكلة
  /// تمامًا — الشاشة المضيئة ما عم تُبنى إطلاقًا إلا لو فعليًا رح تُعرض.
  int _bootGen = 0;

  Future<void> _bootDecideSignIn() async {
    final gen = ++_bootGen;
    // ⚠️ حارس أمان أخير: مهما كان سبب التعليق (شبكة، فايرستور، أي خطوة
    // غير متوقعة)، التطبيق ما بيضل عالق على شاشة التحميل أكتر من 15 ثانية —
    // بيكمل لقفل الـPIN (لو الجلسة موجودة) أو لشاشة تسجيل الدخول، بنفس
    // فلسفة "بلا إنترنت: منعتمد على آخر حالة محلية".
    Future.delayed(const Duration(seconds: 15), () {
      if (!mounted || gen != _bootGen || _stage != _Stage.loading) return;
      logDiag('boot: حارس 15 ثانية — فكّينا شاشة التحميل');
      setState(() => _stage =
          AuthService.instance.isSignedIn ? _Stage.locked : _Stage.googleSignIn);
    });
    try {
      final shownBefore = await LocalStoreService.instance
          .getBool(StorageKeys.signinScreenShown);
      if (shownBefore && AuthService.instance.isSignedIn) {
        await _onGoogleSignedIn();
        return;
      }
    } catch (e) {
      logDiag('boot: خطأ بقرار الإقلاع — $e');
    }
    if (!mounted) return;
    setState(() => _stage = _Stage.googleSignIn);
  }

  Future<void> _onGoogleSignedIn() async {
    // ترحيل الحالة الإدارية القديمة (لو موجودة) لمفتاح الحساب، وفحص حظر
    // الحساب — قبل أي شيء تاني. هدفه إغلاق ثغرة إعادة التثبيت: حتى لو
    // الجهاز جديد كليًا، إذا حسابه بجوجل محظور بأي جهاز سابق رح يوصل
    // لشاشة الحظر مباشرة، بلا قفل PIN ولا اسم.
    //
    // مهم: switchToAccount() لازم يخلص قبل ما نبلّش _startPrefetch()، مش
    // بالتوازي معه. _startPrefetch() بيشغّل syncDeviceStatusFromFirebase()
    // يلي بيقرا (وبحالة الجهاز الجديد كليًا) يكتب على Firestore بناءً على
    // الاسم المحلي الحالي — لو ضل شغال بالتوازي مع مسح switchToAccount
    // للحساب القديم، ممكن ياخد اسم الحساب القديم قبل ما ينمسح ويسجّله على
    // حساب جوجل الجديد بالغلط، أو يتسابق معه بأي ترتيب غير متوقع.
    try {
      // ⚠️ بحد زمني: هالخطوة بتتصل بفايرستور (قراءة + كتابة) بدون أي timeout
      // داخلها — لو الاتصال علّق (شبكة ضعيفة/محجوبة، أو كتابة ما إجاها رد
      // من السيرفر) كانت شاشة "جاري التأكد من حسابك..." تضل للأبد. هلق بعد
      // 6 ثواني منكمل (الترحيل بيعاد تلقائيًا بأول تسجيل دخول لاحق).
      await SubscriptionService.instance
          .migrateLegacyDeviceToAccountIfNeeded()
          .timeout(const Duration(seconds: 6), onTimeout: () {
        logDiag('boot: انتهت مهلة ترحيل الحساب القديم — منكمل');
      });
      final uid = AuthService.instance.uid;
      if (uid != null) {
        // لو اختلف الحساب عن آخر حساب كان مسجّل دخول على هذا الجهاز: نحفظ
        // نسخة من بيانات الحساب القديم، ونرجّع نسخة الحساب الجديد إن كانت
        // محفوظة من قبل (بدون شاشات أول مرة)، وإلا نمسح المفاتيح المحلية
        // فقط لهذا الحساب (بدون التأثير على deviceId) حتى يبدأ تسلسل
        // "أول مرة" (اسم/PIN/تحقق اتصال) من جديد له تحديدًا.
        await LocalStoreService.instance
            .switchToAccount(uid)
            .timeout(const Duration(seconds: 5));
        // هلق بس، بعد ما خلص المسح/الاستعادة: نبلّش تجديد الكود وحالة
        // الجهاز (نفس شاشة "جاري التحقق من حسابك...") حتى يشتغلوا بالتوازي
        // مع فحص الحظر تحت، مش بعده بالتتابع.
        _startPrefetch();
        final accountBlocked = await FirestoreService.instance
            .isAccountBlocked(uid)
            .timeout(const Duration(seconds: 8));
        if (accountBlocked) {
          await LocalStoreService.instance.setBool(StorageKeys.blocked, true);
          setState(() => _stage = _Stage.blocked);
          return;
        }
        // ⚠️ لو مزامنة الحالة اكتشفت إنه حساب هالجهاز انحذف نهائيًا من
        // السيرفر (المحلي انمسح فعليًا هلق) لازم نستهلك هالنتيجة هون ونرميها.
        // سابقًا كانت تضل محفوظة بـ _deviceStatusPrefetch، فبعد ما العميل
        // يكمّل (PIN ثم الاسم ثم شاشة التحقق) كان _onInternetVerified يقراها
        // "true" قديمة ويرجّعه لشاشة تسجيل الدخول من الأول — وهي الدائرة يلي
        // شفتها بحساب التجربة. هلق الحالة نضيفة من هون: منكمل كحساب جديد.
        final wiped = await (_deviceStatusPrefetch ?? Future<bool>.value(false))
            .timeout(const Duration(seconds: 5), onTimeout: () => false);
        if (wiped) {
          logDiag('boot: الحساب انحذف نهائيًا — منكمل كحساب جديد');
          _deviceStatusPrefetch = null;
          RealtimeStatusService.instance.stop();
          // المسح شال هالعلامتين: منرجّعهم حتى ما تظهر شاشة تسجيل الدخول
          // مرة تانية بالفتحة الجاية وحتى يتربط الحساب الحالي بالجهاز.
          await LocalStoreService.instance
              .setBool(StorageKeys.signinScreenShown, true);
          await LocalStoreService.instance.switchToAccount(uid);
        }
      }
    } catch (_) {
      // بلا إنترنت الآن: منعتمد على آخر حالة محلية معروفة (نفس فلسفة باقي
      // فحوصات التطبيق) بدل ما نمنع صاحب حساب سليم من فتح تطبيقه.
    }
    if (!mounted) return;
    setState(() => _stage = _Stage.locked);
  }

  Future<void> _onUnlocked() async {
    // فحص التحديث الإجباري: نحاول نجيب أحدث "أقل رقم بناء مسموح" من
    // الإعدادات البعيدة (بدون أي كلفة Firestore)، وبعدين نقارن بالكاش
    // المحلي بغض النظر عن نجاح الاتصال — جهاز بلا إنترنت يعتمد على آخر
    // قيمة مؤكدة وصلت سابقًا (fail-open لجهاز لسا ما تأكد إطلاقًا).
    // الطلب نفسه بلّش من وقت شاشة القفل (_startPrefetch)، فهون منستنى
    // نفس الـ Future الجاهز بدل ما نبلّش طلب جديد من الصفر.
    _startPrefetch();
    await _renewalPrefetch;
    // لازم مزامنة حالة الحساب تخلص قبل ما نقرا الاسم المحلي تحت: هي يلي
    // بترجّع اسم الحساب من السيرفر لو المحلي فاضي (مدّتها محدودة بـ 6 ثواني).
    await (_deviceStatusPrefetch ?? Future<bool>.value(false))
        .timeout(const Duration(seconds: 6), onTimeout: () => false);
    if (await SubscriptionService.instance.isUpdateRequired()) {
      setState(() => _stage = _Stage.updateRequired);
      return;
    }
    final rawName = await LocalStoreService.instance.getString(StorageKeys.username);
    final hasName = ((rawName) ?? '').trim().isNotEmpty;
    logDiag('onUnlocked: username محلي = "${rawName ?? "null"}"');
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
    // نفس فكرة الطلب السابق: كان بلّش بالخلفية من شاشة القفل، هون منستنى
    // نتيجته الجاهزة بدل طلب جديد. لو لأي سبب ما كان بلّش (نظريًا ما بيصير)
    // منبلّشه هلق كخطة احتياطية بنفس سلوك الفشل الأصلي.
    _startPrefetch();
    final wasDeleted = await _deviceStatusPrefetch ?? false;
    if (wasDeleted) {
      // تأكيد صريح من لوحة الأدمن: التخزين المحلي صُفِّر بالكامل (فيما عدا
      // هوية الجهاز) — نعيد تصفير تسلسل الإقلاع بالكامل تمامًا كـ
      // location.reload(). لازم نوقف أي استماع realtime قديم (لو كان
      // شغال من حساب سابق) قبل إعادة التشغيل، حتى ما يضل عالق على مستند
      // الحساب القديم بعد التحديث.
      RealtimeStatusService.instance.stop();
      _restart();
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
    // قبل القرار: لازم نتأكد إنه حالة الجهاز (تاريخ الانتهاء الحقيقي من
    // فايرستور) اتزامنت فعليًا محليًا أولاً. لو وصلنا هون من مسار "ما في
    // تاريخ انتهاء محفوظ محليًا" (جهاز جديد كليًا، أو تخزين محلي انمسح
    // بإعادة تثبيت أو تبديل حساب)، ما منقدر نفترض "منتهي" بمجرد غياب
    // القيمة المحلية — لازم نسأل فايرستور فعليًا أولاً، وإلا صاحب حساب
    // عنده اشتراك فعّال وصحيح بالسيرفر رح يُعامَل كجهاز جديد بالغلط
    // ويُطلب منه كود تفعيل رغم إنه ما انتهى اشتراكه إطلاقًا.
    _startPrefetch();
    final wasDeleted = await _deviceStatusPrefetch ?? false;
    if (wasDeleted) {
      RealtimeStatusService.instance.stop();
      _restart();
      return;
    }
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

  /// "إعادة التشغيل" الحقيقية — تبديل حساب جوجل أو حذف الجهاز من لوحة
  /// الأدمن. تصفّر كل متغيرات الحالة وترجع لنقطة تسجيل الدخول بجوجل، على
  /// نفس كائن الحالة الحيّ مباشرة عبر setState، فمضمونة التنفيذ 100%
  /// (بعكس runApp() يلي كان يُستخدم هون سابقًا بدون أي تأثير فعلي).
  void _restart() {
    _renewalPrefetch = null;
    _deviceStatusPrefetch = null;
    _internetCheckThenExpiry = false;
    // نرجع لمرحلة التحميل ونعيد قرار الإقلاع من الصفر (بدل القفز مباشرة
    // لشاشة تسجيل الدخول) — هيك القرار دايمًا بيعتمد على الحالة المحلية
    // الفعلية بعد المسح، وما في أي شاشة وسيطة ممكن تعلق.
    _introDone = true;
    setState(() => _stage = _Stage.loading);
    _bootDecideSignIn();
  }

  Widget _buildStage() {
    switch (_stage) {
      case _Stage.loading:
        // ⚠️ هاي نفس الشاشة يلي بتضل ظاهرة بلا انقطاع طول فحص "مسجل دخول
        // من قبل؟" (_bootDecideSignIn) ولحد خلوص فحص حظر الحساب بـ
        // _onGoogleSignedIn سوا — دمجناهم مقصود بنفس الـ _stage بدون أي
        // setState بينهم، حتى يحسّهم الزبون خطوة واحدة متصلة ("جاري التأكد
        // من حسابك") مش ومضتين متتاليتين.
        return const LoadingIntro();
      case _Stage.googleSignIn:
        return GoogleSignInScreen(onSignedIn: _onGoogleSignedIn);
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

  @override
  Widget build(BuildContext context) {
    // ⚠️ شريط التشخيص المؤقت (النص الأخضر) تم إخفاؤه من واجهة المستخدم —
    // منطق logDiag بباقي الملفات باقٍ كما هو بدون أي تغيير (لو احتجناه
    // نرجّع نفعّله بسهولة)، بس ما عاد يُعرض أي شيء منه على الشاشة.
    if (!_introDone && _stage != _Stage.loading) {
      return const LoadingIntro();
    }
    return _buildStage();
  }
}
