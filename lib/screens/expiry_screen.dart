import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/auth_service.dart';
import '../services/local_store_service.dart';
import '../services/renewal_code.dart';
import '../services/store_directory_service.dart';
import '../services/sound_service.dart';
import '../services/subscription_service.dart';
import '../theme.dart';
import '../widgets/celebration_overlay.dart';

enum _Plan { weekly, monthly, yearly }

// حركة شارة المفتاح بعد الضغط على "تفعيل": الغلط بينكسر المفتاح، والصح بيدخل القفل وبيفتحه.
// الإطارات جاهزة بـ assets/key_anim (w_XXX للغلط، r_XXX للصح) + صورتا المفتاح الثابتتان (تركوازي/أحمر).
enum _BadgeSeq { wrong, right }
const _kWrongFrames = 95;
const _kRightFrames = 82;

// الأحمر لحالة "المفتاح غير صحيح" فقط (استثناء بطلب صريح).
const _kRed = Color(0xFFC62828);
const _kRedDeep = Color(0xFF8E1B1B);
const _kRedTint = Color(0xFFFDF1F0);
const _kMute = Color(0xFF595C5E);

// ألوان تصميم "ب": تركوازي عميق مع لمسات ذهبية خفيفة.
const _kBg = Color(0xFFF3F7F6);
const _kHeroTop = Color(0xFF0C6666);
const _kHeroBottom = Color(0xFF063A3A);
const _kGold = Color(0xFFC8A24B);
const _kGoldSoft = Color(0xFFF6EAC8);
const _kGoldInk = Color(0xFF6F5210);
const _kEdge = Color(0xFFBBD5D1);
const _kPlanLine = Color(0xFFDCE6E4);

// حساب تلغرام للتواصل لطلب مفتاح اشتراك (بدون @). إذا فاضي بيختفي الزر.
const _kSupportTelegram = 'virtual_market_offical_bot';

class ExpiryScreen extends StatefulWidget {
  final VoidCallback onActivated;
  final bool allowClose;
  const ExpiryScreen({super.key, required this.onActivated, this.allowClose = false});

  @override
  State<ExpiryScreen> createState() => _ExpiryScreenState();
}

class _ExpiryScreenState extends State<ExpiryScreen> with TickerProviderStateMixin {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  late final AnimationController _shake =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 250));
  // دخول متتابع للعناصر عند فتح الشاشة.
  late final AnimationController _intro =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  // تمايل خفيف للمفتاح وهو بانتظار الإدخال.
  late final AnimationController _idle =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  late final List<Animation<double>> _stag = [
    for (final r in const [
      [0.0, 0.55],
      [0.14, 0.7],
      [0.3, 1.0],
    ])
      CurvedAnimation(parent: _intro, curve: Interval(r[0], r[1], curve: Curves.easeOutCubic)),
  ];
  bool _motionReady = false;
  // مشغّل إطارات حركة الشارة (المدة بتنحدد قبل كل تشغيل).
  late final AnimationController _badge = AnimationController(vsync: this);
  _BadgeSeq? _badgeSeq;

  _Plan _plan = _Plan.monthly;
  bool _wrong = false;
  bool _submitting = false;
  bool _unlocked = false;
  bool _fading = false;

  // معلومات الحساب المعروضة أعلى الشاشة.
  String _accName = '';
  String _accEmail = '';
  String _accStatus = '';

  // القفل المؤقت: منخزّن بالجهاز كوقت انتهاء (مو عدّاد)، فلو سكّر التطبيق
  // وفتحه بيكمّل من مكانه وما بيتصفّر.
  int _lockoutUntilMs = 0;
  int _lockoutSeconds = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (mounted) setState(() {});
    });
    _badge.addStatusListener((st) {
      if (st == AnimationStatus.completed && _badgeSeq == _BadgeSeq.wrong && mounted) {
        // الغلط: بعد ما يلتحم المفتاح بيرجع للشارة العادية (الحمرا لحد ما يعدّل المفتاح).
        setState(() => _badgeSeq = null);
      }
    });
    _checkLockout();
    _loadInfo();
  }

  String _frameAsset(_BadgeSeq s, int i) =>
      'assets/key_anim/${s == _BadgeSeq.right ? 'r' : 'w'}_${i.toString().padLeft(3, '0')}.webp';

  void _precacheBadge() {
    for (final k in const ['key_teal', 'key_red']) {
      precacheImage(AssetImage('assets/key_anim/$k.webp'), context, onError: (_, __) {});
    }
    for (var i = 0; i < _kWrongFrames; i++) {
      precacheImage(AssetImage(_frameAsset(_BadgeSeq.wrong, i)), context, onError: (_, __) {});
    }
    for (var i = 0; i < _kRightFrames; i++) {
      precacheImage(AssetImage(_frameAsset(_BadgeSeq.right, i)), context, onError: (_, __) {});
    }
  }

  Future<void> _loadInfo() async {
    try {
      final local = LocalStoreService.instance;
      final name = ((await local.getString(StorageKeys.username)) ?? '').trim();
      final raw = await local.getString(StorageKeys.expiryDate);
      final d = DateTime.tryParse(raw ?? '');
      String status;
      if (d == null || d.year <= 2001) {
        status = raw == 'stopped' ? 'اشتراكك موقوف' : 'لم يُفعَّل اشتراكك بعد';
      } else {
        final day = '${d.day.toString().padLeft(2, '0')}-'
            '${d.month.toString().padLeft(2, '0')}-'
            '${d.year.toString().padLeft(4, '0')}';
        status = DateTime.now().isAfter(d)
            ? 'انتهى اشتراكك بتاريخ $day'
            : 'اشتراكك ساري حتى $day';
      }
      if (!mounted) return;
      setState(() {
        _accName = name;
        _accEmail = AuthService.instance.email ?? '';
        _accStatus = status;
      });
    } catch (_) {}
  }

  Future<void> _openSupport() async {
    try {
      // معرّف الحساب بيروح مع /start عشان صاحب التطبيق يعرف مين الطالب.
      final key = await SubscriptionService.instance.getAccountKey();
      final ok = RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(key);
      if (ok) {
        // الاسم والإيميل بيوصلوا لصاحب التطبيق عن طريق الـ Worker (الرابط ما بيتسع).
        await StoreDirectoryService.instance
            .registerSupportInfo(uid: key, name: _accName, email: _accEmail)
            .timeout(const Duration(seconds: 4), onTimeout: () => false);
      }
      final uri = Uri.parse(
          'https://t.me/$_kSupportTelegram${ok ? '?start=$key' : ''}');
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  Widget _accountCard() {
    final title = _accName.isNotEmpty ? _accName : 'حسابك';
    final active = _accStatus.startsWith('اشتراكك ساري');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFF052F31).withOpacity(.18),
              blurRadius: 26,
              offset: const Offset(0, 12)),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              gradient: const LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF0E7373), Color(0xFF052F31)],
              ),
            ),
            child: const Icon(Icons.storefront_rounded, color: Colors.white, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.charcoal, fontSize: 15.5, fontWeight: FontWeight.w800)),
                if (_accEmail.isNotEmpty)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(_accEmail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(color: _kMute, fontSize: 12)),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.mail_outline_rounded,
                          size: 15, color: AppColors.teal.withOpacity(.55)),
                    ],
                  ),
                if (_accStatus.isNotEmpty) ...[
                  const SizedBox(height: 7),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                    decoration: BoxDecoration(
                      color: active ? const Color(0xFFD3E9E5) : _kGoldSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.schedule_rounded,
                            size: 14, color: active ? AppColors.teal : _kGoldInk),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(_accStatus,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: active ? AppColors.teal : _kGoldInk,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// رأس الشاشة: تدرّج تركوازي عميق + حلقات ماء خفيفة + لوغو وعنوان،
  /// وبطاقة الحساب نازلة نصفها فوق الرأس ونصفها تحته (ارتفاعها ثابت 108).
  static const double _kCardH = 108;
  static const double _kCardOverhang = 42;

  Widget _hero(double topInset) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ClipRRect(
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(34)),
          child: Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [_kHeroTop, _kHeroBottom],
              ),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(.9, -1),
                        radius: .9,
                        colors: [_kGold.withOpacity(.18), _kGold.withOpacity(0)],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: -10,
                  top: -10,
                  child: IgnorePointer(child: CustomPaint(painter: _RipplePainter())),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                      20, topInset + 18, 20, _kCardH - _kCardOverhang + 18),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          boxShadow: [
                            BoxShadow(
                                color: Colors.black.withOpacity(.25),
                                blurRadius: 16,
                                offset: const Offset(0, 6)),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: Image.asset('assets/images/app_icon.png',
                              width: 50,
                              height: 50,
                              errorBuilder: (_, __, ___) => const SizedBox(width: 50, height: 50)),
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('تفعيل التطبيق',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 24,
                                    fontWeight: FontWeight.w800)),
                            SizedBox(height: 4),
                            Text('اختر خطتك ثم أدخل مفتاح الاشتراك لتفعيل حسابك',
                                style: TextStyle(
                                    color: Color(0xFFBCDCD8), fontSize: 12.5, height: 1.5)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: -_kCardOverhang,
          height: _kCardH,
          child: _accountCard(),
        ),
      ],
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_motionReady) return;
    _motionReady = true;
    if (MediaQuery.of(context).disableAnimations) {
      _intro.value = 1;
    } else {
      _intro.forward();
      _idle.repeat(reverse: true);
      _precacheBadge();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    _focus.dispose();
    _shake.dispose();
    _intro.dispose();
    _idle.dispose();
    _badge.dispose();
    super.dispose();
  }

  Future<void> _checkLockout() async {
    if (await SubscriptionService.instance.isRenewalLockedOut()) {
      final until = await SubscriptionService.instance.getRenewalLockoutUntil();
      if (!mounted) return;
      _startLockout(until);
    }
  }

  void _startLockout(int untilMs) {
    _lockoutUntilMs = untilMs;
    _timer?.cancel();
    _updateLockout();
    if (_lockoutSeconds > 0) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _updateLockout());
    }
  }

  void _updateLockout() {
    if (!mounted) return;
    final rem = ((_lockoutUntilMs - DateTime.now().millisecondsSinceEpoch) / 1000).ceil();
    setState(() {
      _lockoutSeconds = rem > 0 ? rem : 0;
      if (rem <= 0) {
        _timer?.cancel();
        _wrong = false;
        _controller.clear();
      }
    });
  }

  String _fmt(int totalSeconds) {
    final m = totalSeconds ~/ 60;
    final s = totalSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  bool get _locked => _lockoutSeconds > 0;
  bool get _complete =>
      RenewalCode.normalize(_controller.text).length == RenewalCode.length;
  bool get _fieldEnabled =>
      _plan == _Plan.monthly && !_locked && !_submitting && !_unlocked;
  bool get _canSubmit => _fieldEnabled && _complete && _badgeSeq == null;

  void _selectPlan(_Plan p) {
    if (_plan == p || _submitting || _unlocked) return;
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    setState(() {
      _plan = p;
      _wrong = false;
      if (_badgeSeq == _BadgeSeq.wrong) {
        _badge.stop();
        _badgeSeq = null;
      }
    });
  }

  Future<void> _submit() async {
    // منع الضغط المتكرر: لو في طلب تجديد شغّال أصلاً، أي ضغطة زيادة لازم
    // تتجاهل وإلا الكود الصحيح ممكن ينطبق أكثر من مرة ويضيف المدة فوق بعض.
    if (!_canSubmit) return;
    final reduce = MediaQuery.of(context).disableAnimations;
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _wrong = false;
    });
    final result = await SubscriptionService.instance.tryRenewal(_controller.text.trim());
    if (!mounted) return;
    if (result.success) {
      await _playSuccess(reduce);
      return;
    }
    final lockedNow = result.lockoutSeconds != null;
    final until = lockedNow ? await SubscriptionService.instance.getRenewalLockoutUntil() : 0;
    if (!mounted) return;
    setState(() {
      _submitting = false;
      if (reduce) {
        _wrong = true;
      } else {
        _badgeSeq = _BadgeSeq.wrong;
      }
    });
    if (reduce) {
      HapticFeedback.heavyImpact();
      if (lockedNow) _startLockout(until);
      return;
    }
    _badge.duration = const Duration(milliseconds: 4750);
    _badge.forward(from: 0);
    // لحظة كسر المفتاح داخل القفل.
    Future.delayed(const Duration(milliseconds: 2450), () {
      if (mounted && _badgeSeq == _BadgeSeq.wrong) HapticFeedback.heavyImpact();
    });
    // بعد انتهاء الحركة: رسالة الخطأ + هزّة الخانة (إلا إذا بلّش المستخدم يعدّل المفتاح).
    Future.delayed(const Duration(milliseconds: 4400), () {
      if (!mounted || _badgeSeq != _BadgeSeq.wrong) return;
      setState(() => _wrong = true);
      _shake.forward(from: 0);
    });
    if (lockedNow) _startLockout(until);
  }

  // القفل الصغير بيفتح + صوته → الشاشة بتتلاشى → شاشة الاحتفال بصوتها.
  Future<void> _playSuccess(bool reduce) async {
    setState(() {
      _submitting = false;
      _unlocked = true;
      if (!reduce) _badgeSeq = _BadgeSeq.right;
    });
    if (!reduce) {
      _badge.duration = const Duration(milliseconds: 4100);
      _badge.forward(from: 0);
    }
    // المفتاح بيدخل وبيلف، وعند فتح العروة بيطلع صوت الفتح.
    await Future.delayed(Duration(milliseconds: reduce ? 0 : 2300));
    if (!mounted) return;
    SoundService.instance.unlock();
    HapticFeedback.mediumImpact();
    await Future.delayed(Duration(milliseconds: reduce ? 300 : 1400));
    if (!mounted) return;
    setState(() => _fading = true);
    await Future.delayed(Duration(milliseconds: reduce ? 0 : 260));
    if (!mounted) return;
    SoundService.instance.joy();
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => CelebrationOverlay(onDone: () {
        Navigator.of(context).pop(); // يقفل نافذة الاحتفال
        widget.onActivated();
      }),
    );
  }

  Widget _enter(int i, Widget child) {
    final a = _stag[i];
    return FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, .06), end: Offset.zero).animate(a),
        child: child,
      ),
    );
  }

  Widget _helpButton() {
    return SizedBox(
      height: 50,
      child: OutlinedButton.icon(
        onPressed: _unlocked ? null : _openSupport,
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white.withOpacity(.8),
          foregroundColor: AppColors.teal,
          side: const BorderSide(color: _kEdge, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        icon: const _PlaneIcon(size: 20, color: AppColors.teal),
        label: const Text('كيف أحصل على مفتاح؟',
            style: TextStyle(
                color: AppColors.teal, fontSize: 14.5, fontWeight: FontWeight.w800)),
      ),
    );
  }

  /// أسفل الشاشة: زر طلب المفتاح فوق زر التفعيل (الإجراء الأساسي بآخر الشاشة).
  Widget _bottomBar(bool reduce) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_kSupportTelegram.isNotEmpty) ...[
          _helpButton(),
          const SizedBox(height: 12),
        ],
        _unlockButton(reduce),
        if (widget.allowClose) ...[
          const SizedBox(height: 10),
          Center(
            child: SizedBox(
              height: 44,
              child: TextButton(
                onPressed: _unlocked ? null : () => Navigator.of(context).pop(),
                child: const Text('إغلاق',
                    style: TextStyle(
                        color: AppColors.sage, fontSize: 14, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    final dur = Duration(milliseconds: reduce ? 0 : 200);
    final mq = MediaQuery.of(context);
    // مع الكيبورد المفتوح بينزل الشريط السفلي داخل المحتوى القابل للتمرير
    // حتى ما ياكل مساحة الشاشة.
    final keyboardOpen = mq.viewInsets.bottom > 0;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: ColoredBox(
        color: _kBg,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: AnimatedOpacity(
            opacity: _fading ? 0 : 1,
            duration: Duration(milliseconds: reduce ? 0 : 250),
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _enter(0, _hero(mq.padding.top)),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  const SizedBox(height: _kCardOverhang + 24),
                                  _enter(
                                    1,
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        const Padding(
                                          padding: EdgeInsets.symmetric(horizontal: 4),
                                          child: Text('اختر خطتك',
                                              style: TextStyle(
                                                  color: AppColors.charcoal,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w800)),
                                        ),
                                        _plansRow(reduce, dur),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 24),
                                  _enter(
                                    2,
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        const Padding(
                                          padding: EdgeInsets.symmetric(horizontal: 4),
                                          child: Text('مفتاح الاشتراك',
                                              style: TextStyle(
                                                  color: AppColors.charcoal,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w800)),
                                        ),
                                        const SizedBox(height: 10),
                                        _capsule(dur, reduce),
                                        _message(reduce),
                                      ],
                                    ),
                                  ),
                                  if (keyboardOpen) ...[
                                    const SizedBox(height: 20),
                                    _bottomBar(reduce),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (!keyboardOpen)
                      SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                          child: _bottomBar(reduce),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ───────────────────────── الخطط الثلاث ─────────────────────────
  Widget _plansRow(bool reduce, Duration dur) {
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: SizedBox(
        height: 196,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _planCard(_Plan.weekly, 'الأسبوعية', reduce, dur)),
            const SizedBox(width: 10),
            Expanded(child: _planCard(_Plan.monthly, 'الشهرية', reduce, dur)),
            const SizedBox(width: 10),
            Expanded(child: _planCard(_Plan.yearly, 'السنوية', reduce, dur)),
          ],
        ),
      ),
    );
  }

  Widget _planCard(_Plan p, String name, bool reduce, Duration dur) {
    final sel = _plan == p;
    final monthly = p == _Plan.monthly;
    final label = monthly ? 'الخطة $name' : 'الخطة $name، قريبًا';
    return Semantics(
      button: true,
      selected: sel,
      label: label,
      child: AnimatedContainer(
        duration: dur,
        curve: Curves.easeOut,
        margin: EdgeInsets.only(top: sel ? 0 : 9),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: AnimatedContainer(
                duration: dur,
                decoration: BoxDecoration(
                  gradient: sel
                      ? const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.white, Color(0xFFE6F3F1)],
                        )
                      : null,
                  color: sel ? null : Colors.white.withOpacity(.55),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                      color: sel ? AppColors.teal : _kPlanLine, width: sel ? 2 : 1.5),
                  boxShadow: sel
                      ? [
                          BoxShadow(
                              color: AppColors.teal.withOpacity(.18),
                              blurRadius: 26,
                              offset: const Offset(0, 14)),
                        ]
                      : null,
                ),
              ),
            ),
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () => _selectPlan(p),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 18, 6, 12),
                    child: Column(
                      children: [
                        _planTitle(name, sel),
                        if (monthly) ...[
                          const SizedBox(height: 8),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Column(
                              children: [
                                for (final f in const ['فواتير', 'منتجات', 'ديون', 'مبيعات'])
                                  SizedBox(
                                    height: 28,
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 19,
                                          height: 19,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: sel
                                                ? const Color(0xFFD3E9E5)
                                                : AppColors.panel2,
                                          ),
                                          child: Icon(Icons.check_rounded,
                                              size: 13,
                                              color: sel ? AppColors.teal : AppColors.sage),
                                        ),
                                        const SizedBox(width: 7),
                                        Expanded(
                                          child: Text(f,
                                              maxLines: 1,
                                              style: TextStyle(
                                                  color: sel
                                                      ? AppColors.charcoal
                                                      : AppColors.sage,
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700)),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ] else ...[
                          const Spacer(),
                          _SpinningClock(size: 46, animate: !reduce),
                          const Spacer(),
                          _soonPill(),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // علامة الصح الذهبية على الخطة المختارة
            Positioned(
              top: -14,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: AnimatedScale(
                    scale: sel ? 1 : 0,
                    duration: dur,
                    curve: Curves.easeOutBack,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFFE6C873), Color(0xFFC29A3C)],
                        ),
                        boxShadow: [
                          BoxShadow(
                              color: Color(0x80C29A3C), blurRadius: 10, offset: Offset(0, 4)),
                          BoxShadow(color: _kBg, spreadRadius: 2.5),
                        ],
                      ),
                      child: const Icon(Icons.check_rounded, size: 18, color: Colors.white),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _planTitle(String name, bool sel) {
    final c = sel ? AppColors.charcoal : const Color(0xFF46595A);
    return Column(
      children: [
        Text('الخطة',
            style: TextStyle(color: AppColors.sage, fontSize: 11, height: 1.3)),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(name,
              style: TextStyle(color: c, fontSize: 16, fontWeight: FontWeight.w800, height: 1.3)),
        ),
      ],
    );
  }

  Widget _soonPill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.teal.withOpacity(.08),
        borderRadius: BorderRadius.circular(999),
      ),
      child: const FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('قريبًا',
                style: TextStyle(
                    color: AppColors.sage, fontSize: 12.5, fontWeight: FontWeight.w800)),
            SizedBox(width: 4),
            Icon(Icons.schedule_rounded, size: 14, color: AppColors.sage),
          ],
        ),
      ),
    );
  }

  // ───────────────────────── خانة المفتاح ─────────────────────────
  Widget _capsule(Duration dur, bool reduce) {
    final enabled = _fieldEnabled;
    final wrong = _wrong && enabled;
    final active = enabled && (_focus.hasFocus || _complete);
    Color border = _kEdge;
    double bw = 1.5;
    Color fill = AppColors.panel;
    List<BoxShadow> shadow = const [];
    if (!enabled) {
      fill = AppColors.panel2;
    } else if (wrong) {
      border = _kRed;
      bw = 2;
      fill = _kRedTint;
      shadow = [BoxShadow(color: _kRed.withOpacity(.14), spreadRadius: 4)];
    } else if (active) {
      border = AppColors.teal;
      bw = 2;
      shadow = [
        BoxShadow(color: AppColors.teal.withOpacity(_complete ? .16 : .12), spreadRadius: 4)
      ];
    }

    final capsule = Semantics(
      textField: true,
      label: 'مفتاح الاشتراك، 12 خانة',
      child: AnimatedContainer(
        duration: dur,
        height: 78,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: border, width: bw),
          boxShadow: shadow,
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  enabled: enabled,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  enableSuggestions: false,
                  // بدون اقتراحات الإيميل/الملء التلقائي فوق الكيبورد.
                  keyboardType: TextInputType.visiblePassword,
                  autofillHints: const <String>[],
                  cursorColor: AppColors.teal,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [_KeyFormatter()],
                  onChanged: (_) => setState(() {
                    _wrong = false;
                    if (_badgeSeq == _BadgeSeq.wrong) {
                      _badge.stop();
                      _badgeSeq = null;
                    }
                  }),
                  onSubmitted: (_) => _submit(),
                  style: TextStyle(
                      color: wrong ? _kRedDeep : (enabled ? AppColors.charcoal : _kMute),
                      fontSize: MediaQuery.of(context).size.width < 340 ? 16.0 : 18.0,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    disabledBorder: InputBorder.none,
                    errorBorder: InputBorder.none,
                    focusedErrorBorder: InputBorder.none,
                    hintText: 'XXXX-XXXX-XXXX',
                    hintStyle: TextStyle(
                        color: enabled ? AppColors.sage : _kMute,
                        fontSize: MediaQuery.of(context).size.width < 340 ? 16.0 : 18.0,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              _keyBadge(enabled || _submitting, wrong, reduce),
            ],
          ),
        ),
      ),
    );

    return AnimatedBuilder(
      animation: _shake,
      builder: (_, child) => Transform.translate(
        offset: Offset(math.sin(_shake.value * math.pi * 6) * 8 * (1 - _shake.value), 0),
        child: child,
      ),
      child: capsule,
    );
  }

  /// شارة المفتاح: دائرة تركوازية فاتحة + مفتاح قفل ثلاثي الأبعاد مائل. بيتمايل بهدوء
  /// وبيلفّ شوي مع كل خانة بتنكتب لحد ما يصير أفقيًا (متوازنًا) عند اكتمال المفتاح.
  Widget _keyBadge(bool enabled, bool wrong, bool reduce) {
    const size = 66.0; // الدائرة
    const keySize = 54.0; // المفتاح داخلها
    final seq = _badgeSeq;
    if (seq != null && !reduce) {
      final n = seq == _BadgeSeq.right ? _kRightFrames : _kWrongFrames;
      return SizedBox(
        width: size,
        height: size,
        child: AnimatedBuilder(
          animation: _badge,
          builder: (_, __) {
            final i = math.min(n - 1, (_badge.value * n).floor());
            return Image.asset(
              _frameAsset(seq, i),
              width: size,
              height: size,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
            );
          },
        ),
      );
    }
    final c = wrong ? _kRed : AppColors.teal;
    final typed = RenewalCode.normalize(_controller.text).length.clamp(0, RenewalCode.length);
    final p = typed / RenewalCode.length;
    return AnimatedBuilder(
      animation: _idle,
      builder: (_, __) {
        final t = reduce ? .5 : _idle.value;
        final sway = _complete ? 0.0 : (t - .5) * .16;
        return Container(
          width: size,
          height: size,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: enabled ? c.withOpacity(.09) : const Color(0xFFE4E6E3),
          ),
          child: Center(
            child: enabled
                ? TweenAnimationBuilder<double>(
                    tween: Tween<double>(end: p),
                    duration: Duration(milliseconds: reduce ? 0 : 160),
                    curve: _complete ? Curves.easeOutBack : Curves.easeOut,
                    builder: (_, pv, child) => Transform.rotate(
                      angle: (225 + 45 * pv) * math.pi / 180 + sway,
                      child: child,
                    ),
                    child: Image.asset(
                      wrong ? 'assets/key_anim/key_red.webp' : 'assets/key_anim/key_teal.webp',
                      width: keySize,
                      height: keySize,
                      filterQuality: FilterQuality.medium,
                      excludeFromSemantics: true,
                    ),
                  )
                : const Icon(Icons.lock_outline_rounded, size: 23, color: Color(0xFF3D4042)),
          ),
        );
      },
    );
  }

  // ───────────────────────── الرسالة تحت الخانة ─────────────────────────
  Widget _message(bool reduce) {
    Widget child;
    if (_locked) {
      child = _pill(
        key: 'lock',
        bg: Colors.white,
        fg: AppColors.charcoal,
        border: AppColors.charcoal,
        icon: Icons.lock_outline_rounded,
        text: 'محاولات كثيرة خاطئة · حاول بعد ${_fmt(_lockoutSeconds)}',
        size: 13,
        wide: true,
      );
    } else if (_wrong && _fieldEnabled) {
      child = _pill(
        key: 'wrong',
        bg: _kRed,
        fg: Colors.white,
        icon: Icons.warning_amber_rounded,
        text: 'المفتاح غير صحيح',
        wide: true,
      );
    } else if (_plan != _Plan.monthly) {
      child = const _Hint(
          key: ValueKey('soon'),
          icon: Icons.schedule_rounded,
          text: 'هذه الخطة قريبًا · اختر الشهرية للتفعيل');
    } else if (_complete) {
      child = const SizedBox.shrink(key: ValueKey('complete'));
    } else {
      child = const _Hint(key: ValueKey('hint'), text: '12 خانة · أحرف إنكليزية وأرقام');
    }
    return SizedBox(
      height: 58,
      child: Center(
        child: AnimatedSwitcher(
          duration: Duration(milliseconds: reduce ? 0 : 150),
          child: child,
        ),
      ),
    );
  }

  Widget _pill({
    required String key,
    required Color bg,
    required Color fg,
    required IconData icon,
    required String text,
    Color? border,
    double size = 14,
    bool wide = false,
  }) {
    return Container(
      key: ValueKey(key),
      width: wide ? double.infinity : null,
      constraints: const BoxConstraints(minHeight: 38),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(wide ? 14 : 999),
        border: border == null ? null : Border.all(color: border, width: 1.5),
      ),
      child: Row(
        mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 8),
          Flexible(
            child: Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(color: fg, fontSize: size, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── زر التفعيل ─────────────────────────
  Widget _unlockButton(bool reduce) {
    final enabled = _canSubmit;
    final on = enabled || _unlocked;
    final fg = on ? Colors.white : _kMute;
    return Semantics(
      button: true,
      enabled: enabled,
      label: 'تفعيل التطبيق',
      child: AnimatedContainer(
        duration: Duration(milliseconds: reduce ? 0 : 200),
        height: 60,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: on
                ? const [_kHeroTop, _kHeroBottom]
                : const [AppColors.panel2, AppColors.panel2],
          ),
          border: Border.all(color: on ? Colors.transparent : AppColors.line, width: 1.5),
          // نفس عدد الظلال دايمًا (بس بشفافية مختلفة) حتى ما يصير وميض لما يتبدّل الزر.
          boxShadow: [
            BoxShadow(
                color: _kHeroBottom.withOpacity(on ? .3 : 0),
                blurRadius: 24,
                offset: const Offset(0, 12)),
            BoxShadow(color: AppColors.teal.withOpacity(_unlocked ? .22 : 0), spreadRadius: 5),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: enabled ? _submit : null,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('تفعيل التطبيق',
                    style: TextStyle(color: fg, fontSize: 18, fontWeight: FontWeight.w800)),
                const SizedBox(width: 10),
                SizedBox(
                  width: 26,
                  height: 26,
                  child: _submitting
                      ? Padding(
                          padding: const EdgeInsets.all(3),
                          child: CircularProgressIndicator(strokeWidth: 2.4, color: fg),
                        )
                      : AnimatedSwitcher(
                          duration: Duration(milliseconds: reduce ? 0 : 260),
                          transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                          child: Icon(
                            _unlocked ? Icons.lock_open_rounded : Icons.lock_outline_rounded,
                            key: ValueKey(_unlocked),
                            size: 24,
                            color: fg,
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

/// طيارة ورقية بنفس اتجاه التصميم (بتوجّه لفوق يمين) وما بتنعكس بالعربي.
class _PlaneIcon extends StatelessWidget {
  final double size;
  final Color color;
  const _PlaneIcon({required this.size, required this.color});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _PlanePainter(color));
}

class _PlanePainter extends CustomPainter {
  final Color color;
  _PlanePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(10, 14)
      ..lineTo(21, 3)
      ..moveTo(21, 3)
      ..lineTo(14.5, 21)
      ..lineTo(13.5, 21)
      ..lineTo(10, 14)
      ..lineTo(3, 10.5)
      ..lineTo(3, 9.5)
      ..lineTo(21, 3);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _PlanePainter old) => old.color != color;
}

class _Hint extends StatelessWidget {
  final IconData? icon;
  final String text;
  const _Hint({super.key, this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 16, color: _kMute),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: _kMute, fontSize: 12.5, fontWeight: FontWeight.w500)),
        ),
      ],
    );
  }
}

/// يكتب المفتاح بصيغة XXXX-XXXX-XXXX تلقائيًا (أحرف إنكليزية وأرقام فقط، 12 خانة).
class _KeyFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var raw = RenewalCode.normalize(newValue.text);
    if (raw.length > RenewalCode.length) raw = raw.substring(0, RenewalCode.length);
    final b = StringBuffer();
    for (var i = 0; i < raw.length; i++) {
      if (i > 0 && i % 4 == 0) b.write('-');
      b.write(raw[i]);
    }
    final out = b.toString();
    return TextEditingValue(text: out, selection: TextSelection.collapsed(offset: out.length));
  }
}

/// حلقات ماء خفيفة بزاوية الرأس (من فكرة قطرة اللوغو).
class _RipplePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    const radii = [60.0, 105.0, 150.0, 195.0, 240.0];
    const alphas = [.09, .07, .055, .04, .03];
    for (var i = 0; i < radii.length; i++) {
      canvas.drawCircle(
          Offset.zero,
          radii[i],
          Paint()
            ..color = Colors.white.withOpacity(alphas[i])
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1);
    }
  }

  @override
  bool shouldRepaint(covariant _RipplePainter old) => false;
}

/// ساعة بحلقة منقّطة وعقارب تدور (ثابتة إذا "تقليل الحركة" شغّال).
class _SpinningClock extends StatefulWidget {
  final double size;
  final bool animate;
  const _SpinningClock({required this.size, required this.animate});

  @override
  State<_SpinningClock> createState() => _SpinningClockState();
}

class _SpinningClockState extends State<_SpinningClock> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(seconds: 6));

  @override
  void initState() {
    super.initState();
    if (widget.animate) _c.repeat();
  }

  @override
  void didUpdateWidget(covariant _SpinningClock old) {
    super.didUpdateWidget(old);
    if (widget.animate && !_c.isAnimating) {
      _c.repeat();
    } else if (!widget.animate && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => CustomPaint(
            size: Size.square(widget.size),
            painter: _ClockPainter(_c.value),
          ),
        ),
      ),
    );
  }
}

class _ClockPainter extends CustomPainter {
  final double t; // 0..1 = دورة عقرب الدقائق
  _ClockPainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    // حلقة خارجية رفيعة
    canvas.drawCircle(
        c,
        r - 2,
        Paint()
          ..color = const Color(0xFFB9BDBB)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.2);
    final k = size.width / 52;
    final hourA = (20 / 360 + t / 12) * 2 * math.pi;
    final minA = (100 / 360 + t) * 2 * math.pi;
    final hand = Paint()
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
        c,
        c + Offset(math.sin(hourA), -math.cos(hourA)) * (10 * k),
        hand
          ..color = const Color(0xFF8E9290)
          ..strokeWidth = 3 * k);
    canvas.drawLine(
        c,
        c + Offset(math.sin(minA), -math.cos(minA)) * (15 * k),
        hand
          ..color = AppColors.teal
          ..strokeWidth = 2.4 * k);
    canvas.drawCircle(c, 2.4 * k, Paint()..color = const Color(0xFF8E9290));
  }

  @override
  bool shouldRepaint(covariant _ClockPainter old) => old.t != t;
}
