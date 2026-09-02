import 'package:flutter/material.dart';
import '../services/subscription_service.dart';
import '../theme.dart';
import '../widgets/crest_icon.dart';
import '../widgets/celebration_overlay.dart';

class ExpiryScreen extends StatefulWidget {
  final VoidCallback onActivated;
  final bool allowClose;
  const ExpiryScreen({super.key, required this.onActivated, this.allowClose = false});

  @override
  State<ExpiryScreen> createState() => _ExpiryScreenState();
}

class _ExpiryScreenState extends State<ExpiryScreen> {
  final _controller = TextEditingController();
  String? _error;
  int? _lockoutSeconds;

  @override
  void initState() {
    super.initState();
    SubscriptionService.instance.syncRenewalCodeFromRemote();
    _checkLockout();
  }

  Future<void> _checkLockout() async {
    if (await SubscriptionService.instance.isRenewalLockedOut()) {
      final until = await SubscriptionService.instance.getRenewalLockoutUntil();
      setState(() => _lockoutSeconds =
          ((until - DateTime.now().millisecondsSinceEpoch) / 1000).ceil());
      _tick();
    }
  }

  void _tick() {
    Future.delayed(const Duration(seconds: 1), () async {
      if (!mounted || _lockoutSeconds == null) return;
      if (_lockoutSeconds! <= 1) {
        setState(() => _lockoutSeconds = null);
        return;
      }
      setState(() => _lockoutSeconds = _lockoutSeconds! - 1);
      _tick();
    });
  }

  String _formatLockout(int totalSeconds) {
    final m = totalSeconds ~/ 60;
    final s = totalSeconds % 60;
    if (m > 0) return '$m:${s.toString().padLeft(2, '0')} دقيقة';
    return '$s ثانية';
  }

  Future<void> _submit() async {
    final val = _controller.text.trim();
    if (val.isEmpty) {
      setState(() => _error = 'الرجاء إدخال الرمز');
      return;
    }
    final result = await SubscriptionService.instance.tryRenewal(val);
    if (result.success) {
      if (!mounted) return;
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (_) => CelebrationOverlay(onDone: () {
          Navigator.of(context).pop(); // يقفل نافذة الاحتفال
          widget.onActivated();
        }),
      );
      return;
    }
    setState(() {
      _controller.clear();
      if (result.lockoutSeconds != null) {
        _lockoutSeconds = result.lockoutSeconds;
        _error = null;
        _tick();
      } else {
        _error =
            'رمز غير صحيح، بقي لك ${result.remainingAttempts} ${result.remainingAttempts == 1 ? "محاولة" : "محاولات"}';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final locked = _lockoutSeconds != null;
    return Scaffold(
      backgroundColor: AppColors.ink,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CrestIcon.gold(size: 52),
                const SizedBox(height: 14),
                Text(
                  locked ? 'التطبيق مقفل مؤقتًا' : 'تفعيل التطبيق',
                  style: const TextStyle(
                      color: AppColors.ivory, fontSize: 22, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                Text(
                  locked
                      ? 'تم إدخال رمز خاطئ عدة مرات. بياناتك محفوظة بأمان'
                      : 'أدخل كود التفعيل للمتابعة',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.sage, fontSize: 13),
                ),
                const SizedBox(height: 22),
                TextField(
                  controller: _controller,
                  enabled: !locked,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.ivory, letterSpacing: 2),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.black.withOpacity(.3),
                    hintText: 'أدخل رمز التجديد',
                    hintStyle: const TextStyle(color: Colors.white38),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  ),
                  onSubmitted: (_) => locked ? null : _submit(),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 20,
                  child: Text(
                    locked
                        ? 'محاولات كثيرة خاطئة. حاول مرة أخرى بعد ${_formatLockout(_lockoutSeconds!)}'
                        : (_error ?? ''),
                    style: const TextStyle(color: AppColors.danger, fontSize: 13),
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: locked ? null : _submit,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.goldBright,
                      foregroundColor: const Color(0xFF1B1206),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    child: const Text('تجديد'),
                  ),
                ),
                if (widget.allowClose) ...[
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('إغلاق', style: TextStyle(color: AppColors.sage)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
