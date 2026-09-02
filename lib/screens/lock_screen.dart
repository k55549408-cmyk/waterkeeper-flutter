import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import '../services/pin_service.dart';
import '../theme.dart';
import '../widgets/crest_icon.dart';

enum _Mode { setup, confirm, verify }

class LockScreen extends StatefulWidget {
  final VoidCallback onUnlocked;
  const LockScreen({super.key, required this.onUnlocked});

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  _Mode _mode = _Mode.verify;
  String _buffer = '';
  String _firstEntry = '';
  String? _error;
  bool _shake = false;
  int? _lockoutSeconds;
  bool _biometricAvailable = false;
  bool _biometricEnabled = false;
  final _localAuth = LocalAuthentication();

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final hasPin = await PinService.instance.hasPin();
    setState(() => _mode = hasPin ? _Mode.verify : _Mode.setup);
    _biometricEnabled = await PinService.instance.isBiometricEnabled();
    try {
      _biometricAvailable = await _localAuth.canCheckBiometrics;
    } catch (_) {
      _biometricAvailable = false;
    }
    if (mounted) setState(() {});
    if (_biometricEnabled && _biometricAvailable && _mode == _Mode.verify) {
      _tryBiometric();
    }
  }

  Future<void> _tryBiometric() async {
    try {
      final ok = await _localAuth.authenticate(
        localizedReason: 'الدخول بالبصمة إلى المتجر الافتراضي',
      );
      if (ok) widget.onUnlocked();
    } catch (_) {
      // تجاهل — يبقى الدخول بالـ PIN متاحًا
    }
  }

  Future<void> _onDigit(String d) async {
    if (_lockoutSeconds != null) return;
    if (_buffer.length >= PinService.pinLength) return;
    setState(() {
      _buffer += d;
      _error = null;
    });
    if (_buffer.length == PinService.pinLength) {
      await Future.delayed(const Duration(milliseconds: 120));
      _handleComplete();
    }
  }

  void _onBackspace() {
    if (_buffer.isEmpty) return;
    setState(() => _buffer = _buffer.substring(0, _buffer.length - 1));
  }

  void _onClear() {
    setState(() => _buffer = '');
  }

  Future<void> _handleComplete() async {
    switch (_mode) {
      case _Mode.setup:
        setState(() {
          _firstEntry = _buffer;
          _buffer = '';
          _mode = _Mode.confirm;
        });
        break;
      case _Mode.confirm:
        if (_buffer == _firstEntry) {
          await PinService.instance.setPin(_buffer);
          widget.onUnlocked();
        } else {
          _doShake('الرمزان غير متطابقين، حاول مجددًا');
          setState(() {
            _mode = _Mode.setup;
            _buffer = '';
            _firstEntry = '';
          });
        }
        break;
      case _Mode.verify:
        final result = await PinService.instance.attempt(_buffer);
        if (result.success) {
          widget.onUnlocked();
        } else if (result.lockoutSeconds != null) {
          setState(() => _lockoutSeconds = result.lockoutSeconds);
          _startLockoutCountdown();
          _doShake(null);
        } else {
          _doShake(
              'رمز غير صحيح، بقي لك ${result.remainingAttempts} ${result.remainingAttempts == 1 ? "محاولة" : "محاولات"}');
        }
        setState(() => _buffer = '');
        break;
    }
  }

  void _startLockoutCountdown() {
    Future<void> tick() async {
      if (!mounted || _lockoutSeconds == null) return;
      if (_lockoutSeconds! <= 1) {
        setState(() => _lockoutSeconds = null);
        return;
      }
      setState(() => _lockoutSeconds = _lockoutSeconds! - 1);
      await Future.delayed(const Duration(seconds: 1));
      tick();
    }

    tick();
  }

  void _doShake(String? message) {
    setState(() {
      _error = message;
      _shake = true;
    });
    Future.delayed(const Duration(milliseconds: 400), () {
      if (mounted) setState(() => _shake = false);
    });
  }

  String get _title {
    switch (_mode) {
      case _Mode.setup:
        return 'إنشاء رمز الدخول';
      case _Mode.confirm:
        return 'تأكيد الرمز';
      case _Mode.verify:
        return 'أدخل رمز الدخول';
    }
  }

  String get _subtitle {
    switch (_mode) {
      case _Mode.setup:
        return 'اختر رمزًا مكوّنًا من 4 أرقام لحماية التطبيق';
      case _Mode.confirm:
        return 'أدخل نفس الرمز مرة أخرى';
      case _Mode.verify:
        return 'لحماية سجل المتجر';
    }
  }

  String _formatLockout(int totalSeconds) {
    final m = totalSeconds ~/ 60;
    final s = totalSeconds % 60;
    if (m > 0) return '$m:${s.toString().padLeft(2, '0')} دقيقة';
    return '$s ثانية';
  }

  @override
  Widget build(BuildContext context) {
    final locked = _lockoutSeconds != null;
    return Scaffold(
      backgroundColor: AppColors.ink,
      body: Center(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          transform: Matrix4.translationValues(
              _shake ? (DateTime.now().millisecond % 2 == 0 ? -6 : 6) : 0, 0, 0),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CrestIcon.gold(size: 52),
                  const SizedBox(height: 16),
                  Text(_title, style: AppFonts.amiri(fontSize: 22)),
                  const SizedBox(height: 6),
                  Text(_subtitle,
                      textAlign: TextAlign.center,
                      style: AppFonts.tajawal(color: AppColors.sage, fontSize: 13)),
                  const SizedBox(height: 26),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(PinService.pinLength, (i) {
                      final filled = i < _buffer.length;
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 7),
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: filled ? AppColors.goldBright : Colors.transparent,
                          border: Border.all(color: AppColors.gold, width: 1.5),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 26),
                  Opacity(
                    opacity: locked ? .35 : 1,
                    child: IgnorePointer(
                      ignoring: locked,
                      child: _pinPad(),
                    ),
                  ),
                  SizedBox(
                    height: 22,
                    child: Text(
                      locked
                          ? 'محاولات كثيرة خاطئة. حاول مرة أخرى بعد ${_formatLockout(_lockoutSeconds!)}'
                          : (_error ?? ''),
                      style: const TextStyle(color: AppColors.danger, fontSize: 13),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  if (_mode == _Mode.verify &&
                      _biometricAvailable &&
                      _biometricEnabled &&
                      !locked)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: IconButton(
                        iconSize: 34,
                        color: AppColors.goldBright,
                        onPressed: _tryBiometric,
                        icon: const Icon(Icons.fingerprint),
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

  Widget _pinPad() {
    final keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', 'clear', '0', 'back'];
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      mainAxisSpacing: 14,
      crossAxisSpacing: 14,
      physics: const NeverScrollableScrollPhysics(),
      children: keys.map((k) {
        if (k == 'clear') {
          return _padKey(child: const Text('مسح', style: TextStyle(fontSize: 13)), onTap: _onClear);
        }
        if (k == 'back') {
          return _padKey(
              child: const Icon(Icons.backspace_outlined, color: AppColors.goldBright, size: 20),
              onTap: _onBackspace);
        }
        return _padKey(
            child: Text(k, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            onTap: () => _onDigit(k));
      }).toList(),
    );
  }

  Widget _padKey({required Widget child, required VoidCallback onTap}) {
    return Material(
      color: AppColors.panel,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Center(
          child: DefaultTextStyle(
            style: const TextStyle(color: AppColors.ivory),
            child: child,
          ),
        ),
      ),
    );
  }
}
