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
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _header(),
                      const SizedBox(height: 28),
                      _sectionLabel('اختر خطتك'),
                      const SizedBox(height: 10),
                      _planTile(_Plan.monthly, 'الخطة الشهرية', dur),
                      const SizedBox(height: 10),
                      _planTile(_Plan.weekly, 'الخطة الأسبوعية', dur),
                      const SizedBox(height: 10),
                      _planTile(_Plan.yearly, 'الخطة السنوية', dur),
                      const SizedBox(height: 26),
                      _sectionLabel('مفتاح الاشتراك'),
                      const SizedBox(height: 10),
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

  // ───────────────────────── الرأس ─────────────────────────
  Widget _header() {
    return Column(
      children: [
        Container(
          width: 64,
          height: 64,
          decoration: const BoxDecoration(
            color: AppColors.teal,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: AppColors.tealDeep, offset: Offset(0, 3))],
          ),
          child: const ExcludeSemantics(
            child: Icon(Icons.workspace_premium_rounded, size: 32, color: Colors.white),
          ),
        ),
        const SizedBox(height: 16),
        const Text('تفعيل التطبيق',
            textAlign: TextAlign.center,
            style: TextStyle(
                color: AppColors.charcoal, fontSize: 24, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        const Text('اختر خطتك ثم أدخل مفتاح الاشتراك',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.sage, fontSize: 14)),
      ],
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Text(text,
          style: const TextStyle(
              color: AppColors.charcoal, fontSize: 13, fontWeight: FontWeight.w800)),
    );
  }

  // ───────────────────────── الخطط ─────────────────────────
  Widget _planTile(_Plan p, String name, Duration dur) {
    final sel = _plan == p;
    final monthly = p == _Plan.monthly;
    return Semantics(
      button: true,
      selected: sel,
      label: monthly ? name : '$name، قريبًا',
      child: AnimatedContainer(
        duration: dur,
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: sel ? AppColors.teal.withOpacity(.07) : AppColors.panel,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: sel ? AppColors.teal : AppColors.line, width: sel ? 2 : 1.5),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => _selectPlan(p),
            child: Opacity(
              opacity: (monthly || sel) ? 1 : .72,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _radio(sel, dur),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(name,
                                    style: const TextStyle(
                                        color: AppColors.charcoal,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800)),
                              ),
                              if (!monthly) _soonBadge(),
                            ],
                          ),
                          if (monthly) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final f in const ['فواتير', 'منتجات', 'ديون', 'مبيعات'])
                                  _featureChip(f),
                              ],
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
    );
  }

  Widget _radio(bool sel, Duration dur) {
    return AnimatedContainer(
      duration: dur,
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: sel ? AppColors.teal : AppColors.panel,
        border: Border.all(color: sel ? AppColors.teal : AppColors.line, width: 1.8),
      ),
      child: sel
          ? const Icon(Icons.check_rounded, size: 16, color: Colors.white)
          : null,
    );
  }

  Widget _soonBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.panel2,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.line),
      ),
      child: const Text('قريبًا',
          style: TextStyle(
              color: AppColors.sage, fontSize: 11.5, fontWeight: FontWeight.w700)),
    );
  }

  Widget _featureChip(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.check_rounded, size: 14, color: AppColors.teal),
          const SizedBox(width: 4),
          Text(text,
              style: const TextStyle(
                  color: AppColors.charcoal, fontSize: 12.5, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  // ───────────────────────── خانة المفتاح ─────────────────────────
  Widget _capsule(Duration dur) {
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
      shadow = [BoxShadow(color: _kRed.withOpacity(.14), spreadRadius: 3)];
    } else if (active) {
      border = AppColors.teal;
      bw = 2;
      if (_focus.hasFocus) {
        shadow = [BoxShadow(color: AppColors.teal.withOpacity(.12), spreadRadius: 3)];
      }
    }

    final capsule = Semantics(
      textField: true,
      label: 'مفتاح الاشتراك، 12 خانة',
      child: AnimatedContainer(
        duration: dur,
        height: 60,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border, width: bw),
          boxShadow: shadow,
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Row(
            children: [
              AnimatedContainer(
                duration: dur,
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: !enabled
                      ? AppColors.line
                      : (wrong ? _kRed : AppColors.teal),
                ),
                child: Icon(
                  enabled ? Icons.vpn_key_rounded : Icons.lock_outline_rounded,
                  size: 21,
                  color: enabled ? Colors.white : const Color(0xFF3D4042),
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
                      letterSpacing: 1.5),
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: 'XXXX-XXXX-XXXX',
                    hintStyle: TextStyle(
                        color: enabled ? AppColors.sage.withOpacity(.7) : _kMute,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.5),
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

  // ───────────────────────── الرسالة تحت الخانة ─────────────────────────
  Widget _message(bool reduce) {
    Widget child;
    if (_locked) {
      child = _pill(
        key: 'lock',
        bg: AppColors.panel,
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

  // ───────────────────────── زر فتح القفل ─────────────────────────
  Widget _unlockButton(bool reduce) {
    final enabled = _canSubmit;
    final on = enabled || _unlocked;
    final fg = on ? Colors.white : _kMute;
    return Semantics(
      button: true,
      enabled: enabled,
      label: 'فتح القفل',
      child: AnimatedContainer(
        duration: Duration(milliseconds: reduce ? 0 : 200),
        height: 56,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          color: on ? AppColors.teal : AppColors.panel2,
          border: on ? null : Border.all(color: AppColors.line, width: 1.5),
          boxShadow: on
              ? [
                  const BoxShadow(color: AppColors.tealDeep, offset: Offset(0, 3)),
                  if (_unlocked) BoxShadow(color: AppColors.teal.withOpacity(.25), spreadRadius: 5),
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
