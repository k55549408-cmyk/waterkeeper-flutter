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

// الأحمر لحالة "المفتاح غير صحيح" فقط (استثناء بطلب صريح).
const _kRed = Color(0xFFC62828);
const _kRedDeep = Color(0xFF8E1B1B);
const _kRedTint = Color(0xFFFDF1F0);
const _kMute = Color(0xFF595C5E);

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
    _checkLockout();
    _loadInfo();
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
        final day = '${d.year.toString().padLeft(4, '0')}-'
            '${d.month.toString().padLeft(2, '0')}-'
            '${d.day.toString().padLeft(2, '0')}';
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
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.line, width: 1.2),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: AppColors.teal.withOpacity(.10),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.storefront_rounded, color: AppColors.teal, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.charcoal, fontSize: 15, fontWeight: FontWeight.w800)),
                if (_accEmail.isNotEmpty)
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(_accEmail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: _kMute, fontSize: 12.5)),
                    ),
                  ),
                if (_accStatus.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(_accStatus,
                      style: const TextStyle(
                          color: AppColors.teal, fontSize: 13, fontWeight: FontWeight.w700)),
                ],
              ],
            ),
          ),
        ],
      ),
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
  bool get _canSubmit => _fieldEnabled && _complete;

  void _selectPlan(_Plan p) {
    if (_plan == p || _submitting || _unlocked) return;
    HapticFeedback.selectionClick();
    FocusScope.of(context).unfocus();
    setState(() {
      _plan = p;
      _wrong = false;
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
      _wrong = true;
    });
    HapticFeedback.heavyImpact();
    if (!reduce) _shake.forward(from: 0);
    if (lockedNow) _startLockout(until);
  }

  // القفل الصغير بيفتح + صوته → الشاشة بتتلاشى → شاشة الاحتفال بصوتها.
  Future<void> _playSuccess(bool reduce) async {
    setState(() {
      _submitting = false;
      _unlocked = true;
    });
    SoundService.instance.unlock();
    HapticFeedback.mediumImpact();
    await Future.delayed(Duration(milliseconds: reduce ? 300 : 1100));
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

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    final dur = Duration(milliseconds: reduce ? 0 : 200);
    return LuxuryBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: AnimatedOpacity(
            opacity: _fading ? 0 : 1,
            duration: Duration(milliseconds: reduce ? 0 : 250),
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _enter(
                        0,
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: Image.asset('assets/images/app_icon.png',
                                  width: 48,
                                  height: 48,
                                  errorBuilder: (_, __, ___) => const SizedBox(width: 48, height: 48)),
                            ),
                            const SizedBox(height: 12),
                            const Text('تفعيل التطبيق',
                                style: TextStyle(
                                    color: AppColors.charcoal,
                                    fontSize: 28,
                                    fontWeight: FontWeight.w800)),
                            const SizedBox(height: 2),
                            const Text('اختر خطتك ثم أدخل مفتاح الاشتراك لتفعيل حسابك',
                                style: TextStyle(color: AppColors.sage, fontSize: 14)),
                            const SizedBox(height: 16),
                            _accountCard(),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      _enter(1, _plansRow(reduce, dur)),
                      const SizedBox(height: 22),
                      _enter(
                        2,
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 6),
                              child: Text('مفتاح الاشتراك',
                                  style: TextStyle(
                                      color: AppColors.charcoal,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800)),
                            ),
                            const SizedBox(height: 8),
                            _capsule(dur, reduce),
                            _message(reduce),
                            _unlockButton(reduce),
                            if (_kSupportTelegram.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Center(
                                child: SizedBox(
                                  height: 48,
                                  child: TextButton.icon(
                                    onPressed: _unlocked ? null : _openSupport,
                                    icon: const Icon(Icons.send_rounded,
                                        size: 18, color: AppColors.teal),
                                    label: const Text('كيف أحصل على مفتاح؟',
                                        style: TextStyle(
                                            color: AppColors.teal,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800)),
                                  ),
                                ),
                              ),
                            ],
                            if (widget.allowClose) ...[
                              const SizedBox(height: 10),
                              Center(
                                child: SizedBox(
                                  height: 44,
                                  child: TextButton(
                                    onPressed:
                                        _unlocked ? null : () => Navigator.of(context).pop(),
                                    child: const Text('إغلاق',
                                        style: TextStyle(
                                            color: AppColors.sage,
                                            fontSize: 14,
                                            fontWeight: FontWeight.w700)),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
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
      padding: const EdgeInsets.only(top: 14),
      child: SizedBox(
        height: 190,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _planCard(_Plan.weekly, 'الأسبوعية', reduce, dur)),
            const SizedBox(width: 8),
            Expanded(child: _planCard(_Plan.monthly, 'الشهرية', reduce, dur)),
            const SizedBox(width: 8),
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
                  color: sel ? AppColors.teal.withOpacity(.06) : AppColors.panel2,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color: sel ? AppColors.teal : AppColors.line, width: sel ? 2 : 1.5),
                  boxShadow: sel
                      ? [
                          BoxShadow(
                              color: AppColors.teal.withOpacity(.16),
                              blurRadius: 16,
                              offset: const Offset(0, 6)),
                        ]
                      : null,
                ),
              ),
            ),
            Positioned.fill(
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => _selectPlan(p),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(6, 16, 6, 12),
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
                                    height: 26,
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(f,
                                              maxLines: 1,
                                              style: TextStyle(
                                                  color: sel
                                                      ? AppColors.charcoal
                                                      : AppColors.sage,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w600)),
                                        ),
                                        const SizedBox(width: 4),
                                        const Icon(Icons.check_rounded,
                                            size: 16, color: AppColors.teal),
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
            // علامة الصح على الخطة المختارة
            Positioned(
              top: -13,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: AnimatedScale(
                    scale: sel ? 1 : 0,
                    duration: dur,
                    curve: Curves.easeOutBack,
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: const BoxDecoration(
                        color: AppColors.teal,
                        shape: BoxShape.circle,
                        boxShadow: [BoxShadow(color: AppColors.ink, spreadRadius: 3)],
                      ),
                      child: const Icon(Icons.check_rounded, size: 17, color: Colors.white),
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
    final c = sel ? AppColors.charcoal : AppColors.sage;
    return Column(
      children: [
        Text('الخطة',
            style: TextStyle(color: c, fontSize: 15, fontWeight: FontWeight.w800, height: 1.25)),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(name,
              style:
                  TextStyle(color: c, fontSize: 15, fontWeight: FontWeight.w800, height: 1.25)),
        ),
      ],
    );
  }

  Widget _soonPill() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFFE6E8E5),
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
    Color border = AppColors.line;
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
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: border, width: bw),
          boxShadow: shadow,
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            children: [
              _keyBadge(enabled, wrong, reduce),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  enabled: enabled,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.left,
                  textCapitalization: TextCapitalization.characters,
                  autocorrect: false,
                  enableSuggestions: false,
                  cursorColor: AppColors.teal,
                  textInputAction: TextInputAction.done,
                  inputFormatters: [_KeyFormatter()],
                  onChanged: (_) => setState(() => _wrong = false),
                  onSubmitted: (_) => _submit(),
                  style: TextStyle(
                      color: wrong ? _kRedDeep : (enabled ? AppColors.charcoal : _kMute),
                      fontSize: 18,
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
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1),
                  ),
                ),
              ),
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

  /// شارة المفتاح: دائرة تركوازية فاتحة + مفتاح مزخرف مائل. بيتمايل بهدوء وهو
  /// بانتظار الإدخال، وبيعدّل نفسه أفقيًا (كأنه انغرز بالقفل) لما المفتاح يكتمل.
  Widget _keyBadge(bool enabled, bool wrong, bool reduce) {
    final c = wrong ? _kRed : AppColors.teal;
    return AnimatedBuilder(
      animation: _idle,
      builder: (_, __) {
        final t = reduce ? .5 : _idle.value;
        return Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: enabled ? c.withOpacity(.09) : const Color(0xFFE4E6E3),
          ),
          child: Center(
            child: enabled
                ? Transform.rotate(
                    angle: (t - .5) * .16,
                    child: AnimatedRotation(
                      turns: _complete ? .125 : 0,
                      duration: Duration(milliseconds: reduce ? 0 : 340),
                      curve: Curves.easeOutBack,
                      child: CustomPaint(
                          size: const Size(34, 34), painter: _KeyGlyphPainter(c)),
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
        height: 58,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: on ? AppColors.teal : AppColors.panel2,
          border: on ? null : Border.all(color: AppColors.line, width: 1.5),
          boxShadow: on
              ? [
                  BoxShadow(
                      color: AppColors.teal.withOpacity(.32),
                      blurRadius: 18,
                      offset: const Offset(0, 8)),
                  if (_unlocked) BoxShadow(color: AppColors.teal.withOpacity(.22), spreadRadius: 5),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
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

/// مفتاح مزخرف مائل 45°: حلقة مزدوجة (إطار + ثقب)، ياقة، ساق، وسنّ بـ 3 أسنان.
class _KeyGlyphPainter extends CustomPainter {
  final Color color;
  _KeyGlyphPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    // مفتاح بحلقة دائرية وفتحة مجوّفة بالمنتصف وساق بسنّين، مرسوم على شبكة 64×64.
    final k = size.width / 64;
    canvas.save();
    canvas.scale(k);
    canvas.translate(-1.5, 1.5); // توسيط بصري للمفتاح داخل الشارة
    canvas.translate(42, 22);
    canvas.rotate(3 * math.pi / 4);

    final shapes = <Path>[
      Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 12)),
      Path()
        ..addRRect(RRect.fromLTRBR(8, -3.6, 42, 3.6, const Radius.circular(3.6))),
      Path()
        ..addRRect(RRect.fromLTRBR(26, -9, 31.5, 0, const Radius.circular(1.6))),
      Path()
        ..addRRect(RRect.fromLTRBR(35, -7.5, 40, 0, const Radius.circular(1.6))),
    ];

    final edge = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = Color.alphaBlend(color.withOpacity(.2), Colors.white)
      ..style = PaintingStyle.fill;
    for (final sh in shapes) {
      canvas.drawPath(sh, edge);
    }
    for (final sh in shapes) {
      canvas.drawPath(sh, fill);
    }
    // حلقة مجوّفة بدل النقطة: إطار بنفس اللون ومنتصفها أبيض
    canvas.drawCircle(Offset.zero, 5, Paint()..color = color);
    canvas.drawCircle(Offset.zero, 2.6, Paint()..color = Colors.white);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _KeyGlyphPainter old) => old.color != color;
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
