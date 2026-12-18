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

// ألوان الشاشة (من اللون يلي اختاره المستخدم للمستطيلات).
const _kTealHi = Color(0xFF12807F);
const _kMint = Color(0xFF7FD0CD);
const _kCardTop = Color(0xFF1B5352);
const _kCardMid = Color(0xFF064B4A);
const _kCardLow = Color(0xFF043B38);
const _kSoft = Color(0xFFCFE6E3);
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

class _ExpiryScreenState extends State<ExpiryScreen> with SingleTickerProviderStateMixin {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  late final AnimationController _shake =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 250));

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
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    _focus.dispose();
    _shake.dispose();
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
                      const Text('تفعيل التطبيق',
                          style: TextStyle(
                              color: AppColors.ivory, fontSize: 26, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      const Text('اختر خطتك ثم أدخل مفتاح الاشتراك',
                          style: TextStyle(color: AppColors.sage, fontSize: 14)),
                      const SizedBox(height: 22),
                      _plansRow(reduce, dur),
                      const SizedBox(height: 22),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6),
                        child: Text('مفتاح الاشتراك',
                            style: TextStyle(
                                color: AppColors.sage, fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(height: 6),
                      _capsule(dur),
                      _message(reduce),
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
            const SizedBox(width: 6),
            Expanded(child: _planCard(_Plan.monthly, 'الشهرية', reduce, dur)),
            const SizedBox(width: 6),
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
                  borderRadius: BorderRadius.circular(20),
                  gradient: const LinearGradient(
                    begin: Alignment(-.7, -1),
                    end: Alignment(.7, 1),
                    colors: [_kCardTop, _kCardMid, _kCardLow],
                    stops: [0, .42, 1],
                  ),
                  border: Border.all(
                      color: sel ? _kMint : _kMint.withOpacity(.18), width: sel ? 2 : 1.5),
                  boxShadow: sel
                      ? [
                          BoxShadow(color: _kMint.withOpacity(.22), spreadRadius: 4),
                          BoxShadow(
                              color: _kCardLow.withOpacity(.9),
                              blurRadius: 24,
                              spreadRadius: -12,
                              offset: const Offset(0, 16)),
                        ]
                      : [
                          BoxShadow(
                              color: _kCardLow.withOpacity(.8),
                              blurRadius: 18,
                              spreadRadius: -12,
                              offset: const Offset(0, 10)),
                        ],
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
                                        const Icon(Icons.check_rounded, size: 15, color: _kMint),
                                        const SizedBox(width: 5),
                                        Expanded(
                                          child: Text(f,
                                              maxLines: 1,
                                              style: const TextStyle(
                                                  color: Colors.white, fontSize: 12.5)),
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
                            child: Text('Coming soon',
                                style: TextStyle(
                                    color: _kSoft, fontSize: 12, fontWeight: FontWeight.w700)),
                          ),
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
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(color: AppColors.ink, spreadRadius: 3),
                          BoxShadow(
                              color: Color(0x99063A3A), blurRadius: 10, offset: Offset(0, 4)),
                        ],
                      ),
                      child: const Icon(Icons.check_rounded, size: 17, color: AppColors.teal),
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
            style: TextStyle(color: _kSoft, fontSize: 12, fontWeight: FontWeight.w700, height: 1.2)),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(name,
              style: const TextStyle(
                  color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800, height: 1.25)),
        ),
      ],
    );
  }

  // ───────────────────────── كبسولة المفتاح ─────────────────────────
  Widget _capsule(Duration dur) {
    final enabled = _fieldEnabled;
    final wrong = _wrong && enabled;
    final active = enabled && (_focus.hasFocus || _complete);
    Color border = const Color(0xFFBFC3C0);
    double bw = 1.5;
    Color fill = Colors.white;
    List<BoxShadow> shadow = const [];
    if (!enabled) {
      fill = const Color(0xFFECEDE9);
      border = const Color(0xFFD5D8D4);
    } else if (wrong) {
      border = _kRed;
      bw = 2;
      fill = _kRedTint;
      shadow = [BoxShadow(color: _kRed.withOpacity(.14), spreadRadius: 4)];
    } else if (active) {
      border = AppColors.teal;
      if (_focus.hasFocus) {
        shadow = [BoxShadow(color: AppColors.teal.withOpacity(.12), spreadRadius: 4)];
      }
    }

    final Gradient circleGrad = wrong
        ? const RadialGradient(
            center: Alignment(-.4, -.5),
            colors: [Color(0xFFE5484D), _kRed, _kRedDeep],
            stops: [0, .62, 1])
        : const RadialGradient(
            center: Alignment(-.4, -.5),
            colors: [Color(0xFF1B8E8C), AppColors.teal, AppColors.tealDeep],
            stops: [0, .62, 1]);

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
              AnimatedContainer(
                duration: dur,
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: enabled ? circleGrad : null,
                  color: enabled ? null : const Color(0xFFC9CDCE),
                  boxShadow: [
                    BoxShadow(
                        color: (wrong ? _kRed : _kTealHi).withOpacity(enabled ? .22 : 0),
                        spreadRadius: 3),
                  ],
                ),
                child: Center(
                  child: enabled
                      ? CustomPaint(size: const Size(28, 28), painter: _KeyGlyphPainter())
                      : const Icon(Icons.lock_outline_rounded, size: 24, color: Color(0xFF3D4042)),
                ),
              ),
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
      height: 60,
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

  // ───────────────────────── زر Unlock ─────────────────────────
  Widget _unlockButton(bool reduce) {
    final enabled = _canSubmit;
    final on = enabled || _unlocked;
    final fg = on ? Colors.white : _kMute;
    return Semantics(
      button: true,
      enabled: enabled,
      label: 'Unlock',
      child: AnimatedContainer(
        duration: Duration(milliseconds: reduce ? 0 : 200),
        height: 56,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: on
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [_kTealHi, AppColors.teal])
              : null,
          color: on ? null : const Color(0xFFE4E6E3),
          border: on ? null : Border.all(color: const Color(0xFFD5D8D4)),
          boxShadow: on
              ? [
                  const BoxShadow(color: AppColors.tealDeep, offset: Offset(0, 4)),
                  if (_unlocked) BoxShadow(color: _kTealHi.withOpacity(.25), spreadRadius: 5),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: enabled ? _submit : null,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text('Unlock',
                      style: TextStyle(
                          color: fg, fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: .5)),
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
      ),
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

/// مفتاح كلاسيكي أفقي: حلقة بنقطة + ساق بسنّتين.
class _KeyGlyphPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 24;
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9 * k
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawCircle(Offset(6.8 * k, 12 * k), 3.9 * k, stroke);
    canvas.drawCircle(Offset(6.8 * k, 12 * k), 1.2 * k, Paint()..color = Colors.white);
    final shaft = Path()
      ..moveTo(10.7 * k, 12 * k)
      ..lineTo(21.2 * k, 12 * k)
      ..moveTo(16.6 * k, 12 * k)
      ..lineTo(16.6 * k, 15.6 * k)
      ..moveTo(20 * k, 12 * k)
      ..lineTo(20 * k, 14.6 * k);
    canvas.drawPath(shaft, stroke);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
    final dot = Paint()..color = Colors.white.withOpacity(.5);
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
          ..color = Colors.white
          ..strokeWidth = 3 * k);
    canvas.drawLine(
        c,
        c + Offset(math.sin(minA), -math.cos(minA)) * (16.5 * k),
        hand
          ..color = _kMint
          ..strokeWidth = 2.4 * k);
    canvas.drawCircle(c, 2.6 * k, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _ClockPainter old) => old.t != t;
}
