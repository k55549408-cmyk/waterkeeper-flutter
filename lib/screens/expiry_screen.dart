import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/renewal_code.dart';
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
      AnimationController(vsync: this, duration: const Duration(milliseconds: 950));
  // نبض خفيف مستمر (توهّج المفتاح + نبض الزر الجاهز).
  late final AnimationController _idle =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2200));
  late final List<Animation<double>> _stag = [
    for (final r in const [
      [0.0, 0.55],
      [0.12, 0.68],
      [0.26, 0.82],
      [0.40, 1.0],
    ])
      CurvedAnimation(parent: _intro, curve: Interval(r[0], r[1], curve: Curves.easeOutCubic)),
  ];
  bool _motionReady = false;

  _Plan _plan = _Plan.monthly;
  bool _wrong = false;
  bool _submitting = false;
  bool _unlocked = false;
  bool _fading = false;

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
  int get _typed => RenewalCode.normalize(_controller.text).length;
  bool get _complete => _typed == RenewalCode.length;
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
        position: Tween<Offset>(begin: const Offset(0, .07), end: Offset.zero).animate(a),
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
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('تفعيل التطبيق',
                                style: TextStyle(
                                    color: AppColors.charcoal,
                                    fontSize: 26,
                                    fontWeight: FontWeight.w800)),
                            SizedBox(height: 2),
                            Text('اختر خطتك ثم أدخل مفتاح الاشتراك',
                                style: TextStyle(color: AppColors.sage, fontSize: 14)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 22),
                      _enter(1, _plansRow(reduce, dur)),
                      const SizedBox(height: 22),
                      _enter(
                        2,
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 6),
                              child: Text('مفتاح الاشتراك',
                                  style: TextStyle(
                                      color: AppColors.sage,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700)),
                            ),
                            const SizedBox(height: 6),
                            _capsule(dur, reduce),
                            _progress(),
                            _message(reduce),
                          ],
                        ),
                      ),
                      _enter(
                        3,
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _unlockButton(reduce),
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
                                            color: AppColors.teal,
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
        height: 186,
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
        margin: EdgeInsets.only(top: sel ? 0 : 5, bottom: sel ? 5 : 0),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: AnimatedContainer(
                duration: dur,
                decoration: BoxDecoration(
                  color: AppColors.panel,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                      color: sel ? AppColors.teal : AppColors.line, width: sel ? 2 : 1.5),
                  boxShadow: sel
                      ? [BoxShadow(color: AppColors.teal.withOpacity(.10), spreadRadius: 4)]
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
                  child: Opacity(
                    opacity: (monthly || sel) ? 1 : .78,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
                      child: Column(
                        children: [
                          _planTitle(name),
                          if (monthly) ...[
                            const SizedBox(height: 10),
                            Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  for (final f in const ['فواتير', 'منتجات', 'ديون', 'مبيعات'])
                                    SizedBox(
                                      height: 26,
                                      child: Row(
                                        children: [
                                          const Icon(Icons.check_rounded,
                                              size: 15, color: AppColors.teal),
                                          const SizedBox(width: 5),
                                          Expanded(
                                            child: Text(f,
                                                maxLines: 1,
                                                style: const TextStyle(
                                                    color: AppColors.charcoal,
                                                    fontSize: 12.5)),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ] else ...[
                            const SizedBox(height: 10),
                            _SpinningClock(size: 52, animate: !reduce),
                            const SizedBox(height: 8),
                            const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('قريبًا',
                                  style: TextStyle(
                                      color: AppColors.sage,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ],
                      ),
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

  Widget _planTitle(String name) {
    return Column(
      children: [
        const Text('الخطة',
            style: TextStyle(
                color: AppColors.sage, fontSize: 12, fontWeight: FontWeight.w700, height: 1.2)),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(name,
              style: const TextStyle(
                  color: AppColors.charcoal,
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  height: 1.25)),
        ),
      ],
    );
  }

  // ───────────────────────── كبسولة المفتاح ─────────────────────────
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
      shadow = [BoxShadow(color: AppColors.teal.withOpacity(_complete ? .16 : .12), spreadRadius: 4)];
    }

    final capsule = Semantics(
      textField: true,
      label: 'مفتاح الاشتراك، 12 خانة',
      child: AnimatedContainer(
        duration: dur,
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 9),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(999),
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
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: 'XXXX-XXXX-XXXX',
                    hintStyle: TextStyle(
                        color: enabled ? AppColors.sage : _kMute,
                        fontSize: 17,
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

  /// دائرة المفتاح: خط تركوازي رفيع + مفتاح مرسوم بخطوط تركوازية. بينبض بهدوء
  /// وهو فاضي، وبيلف 45° (كأنه انغرز بالقفل) لما المفتاح يكتمل.
  Widget _keyBadge(bool enabled, bool wrong, bool reduce) {
    final c = wrong ? _kRed : AppColors.teal;
    return AnimatedBuilder(
      animation: _idle,
      builder: (_, __) {
        final t = reduce ? 0.0 : _idle.value;
        final glowing = enabled && !wrong && !_complete;
        return Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: enabled ? c.withOpacity(.07) : const Color(0xFFE4E6E3),
            border: Border.all(color: enabled ? c : AppColors.line, width: 1.8),
            boxShadow: glowing
                ? [BoxShadow(color: c.withOpacity(.07 + .10 * t), spreadRadius: 1 + 3 * t)]
                : null,
          ),
          child: Center(
            child: enabled
                ? Transform.rotate(
                    angle: reduce ? 0 : (t - .5) * .14,
                    child: AnimatedRotation(
                      turns: _complete ? .125 : 0,
                      duration: Duration(milliseconds: reduce ? 0 : 320),
                      curve: Curves.easeOutBack,
                      child: CustomPaint(
                          size: const Size(28, 28), painter: _KeyGlyphPainter(c)),
                    ),
                  )
                : const Icon(Icons.lock_outline_rounded, size: 23, color: Color(0xFF3D4042)),
          ),
        );
      },
    );
  }

  /// 3 شرائح (4-4-4) بتتعبّى بالتركوازي مع كل خانة بتكتبها.
  Widget _progress() {
    final n = _fieldEnabled ? _typed : 0;
    final wrong = _wrong && _fieldEnabled;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(26, 12, 26, 0),
        child: Row(
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.line,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(end: ((n - 4 * i) / 4).clamp(0.0, 1.0).toDouble()),
                    duration: const Duration(milliseconds: 180),
                    builder: (_, v, __) => Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: v,
                        child: Container(
                          decoration: BoxDecoration(
                            color: wrong ? _kRed : AppColors.teal,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ───────────────────────── الرسالة تحت الكبسولة ─────────────────────────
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
      );
    } else if (_wrong && _fieldEnabled) {
      child = _pill(
        key: 'wrong',
        bg: _kRed,
        fg: Colors.white,
        icon: Icons.warning_amber_rounded,
        text: 'المفتاح غير صحيح',
      );
    } else if (_plan != _Plan.monthly) {
      child = const _Hint(
          key: ValueKey('soon'),
          icon: Icons.schedule_rounded,
          text: 'هذه الخطة قريبًا · اختر الشهرية للتفعيل');
    } else if (_complete) {
      child = const _Hint(
          key: ValueKey('ok'), icon: Icons.check_rounded, text: 'المفتاح مكتمل', ok: true);
    } else {
      child = const _Hint(key: ValueKey('hint'), text: '12 خانة · أحرف إنكليزية وأرقام');
    }
    return SizedBox(
      height: 56,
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
  }) {
    return Container(
      key: ValueKey(key),
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: border == null ? null : Border.all(color: border, width: 1.5),
      ),
      child: Row(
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

  // ───────────────────────── زر فتح القفل ─────────────────────────
  Widget _unlockButton(bool reduce) {
    final enabled = _canSubmit;
    final on = enabled || _unlocked;
    final fg = on ? Colors.white : _kMute;
    final button = Semantics(
      button: true,
      enabled: enabled,
      label: 'فتح القفل',
      child: AnimatedContainer(
        duration: Duration(milliseconds: reduce ? 0 : 200),
        height: 56,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: on ? AppColors.charcoal : AppColors.panel2,
          border: on ? null : Border.all(color: AppColors.line, width: 1.5),
          boxShadow: on
              ? [
                  // حافة سفلية تركوازية رفيعة
                  const BoxShadow(color: AppColors.teal, offset: Offset(0, 3)),
                  if (_unlocked) BoxShadow(color: AppColors.teal.withOpacity(.28), spreadRadius: 5),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: enabled ? _submit : null,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('فتح القفل',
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
    // نبضة خفيفة بس لما الزر جاهز للضغط.
    if (!enabled || reduce) return button;
    return AnimatedBuilder(
      animation: _idle,
      builder: (_, child) => Transform.scale(scale: 1 + .012 * _idle.value, child: child),
      child: button,
    );
  }
}

class _Hint extends StatelessWidget {
  final IconData? icon;
  final String text;
  final bool ok;
  const _Hint({super.key, this.icon, required this.text, this.ok = false});

  @override
  Widget build(BuildContext context) {
    final c = ok ? AppColors.teal : _kMute;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 16, color: c),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: c, fontSize: 12.5, fontWeight: ok ? FontWeight.w800 : FontWeight.w500)),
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

/// مفتاح كلاسيكي بخطوط رفيعة: حلقة بنقطة + ياقة + ساق بـ 3 أسنان.
class _KeyGlyphPainter extends CustomPainter {
  final Color color;
  _KeyGlyphPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8 * k
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawCircle(Offset(6.6 * k, 12 * k), 4.0 * k, stroke);
    canvas.drawCircle(Offset(6.6 * k, 12 * k), 1.2 * k, Paint()..color = color);
    final shaft = Path()
      ..moveTo(10.6 * k, 12 * k)
      ..lineTo(21.4 * k, 12 * k)
      ..moveTo(12.2 * k, 10.2 * k)
      ..lineTo(12.2 * k, 13.8 * k)
      ..moveTo(15.2 * k, 12 * k)
      ..lineTo(15.2 * k, 14.4 * k)
      ..moveTo(18.2 * k, 12 * k)
      ..lineTo(18.2 * k, 15.8 * k)
      ..moveTo(21.4 * k, 12 * k)
      ..lineTo(21.4 * k, 14.4 * k);
    canvas.drawPath(shaft, stroke);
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
    // حلقة مخطّطة (نقاط)
    final dot = Paint()..color = AppColors.sage.withOpacity(.55);
    const n = 24;
    for (var i = 0; i < n; i++) {
      final a = i * 2 * math.pi / n;
      canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * (r - 3), 1.35, dot);
    }
    final k = size.width / 52;
    final hourA = (20 / 360 + t / 12) * 2 * math.pi;
    final minA = (100 / 360 + t) * 2 * math.pi;
    final hand = Paint()
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    canvas.drawLine(
        c,
        c + Offset(math.sin(hourA), -math.cos(hourA)) * (11 * k),
        hand
          ..color = AppColors.charcoal
          ..strokeWidth = 3 * k);
    canvas.drawLine(
        c,
        c + Offset(math.sin(minA), -math.cos(minA)) * (16.5 * k),
        hand
          ..color = AppColors.teal
          ..strokeWidth = 2.4 * k);
    canvas.drawCircle(c, 2.6 * k, Paint()..color = AppColors.charcoal);
  }

  @override
  bool shouldRepaint(covariant _ClockPainter old) => old.t != t;
}
