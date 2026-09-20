import 'package:flutter/material.dart';
import '../services/admin_auth_service.dart';
import '../theme.dart';
import '../widgets/crest_icon.dart';
import 'admin_panel_screen.dart';

/// يطابق adminPasswordScreen بالأصل — لوحة تحكم المطوّر.
/// ملاحظة: نموذج autofill الخداعي (adminPasswordDecoyForm) كان حلاً خاصًا
/// بمتصفحات الويب لمنع حفظ كلمة السر كـ"password" — لا داعي له بتطبيق موبايل.
class AdminPasswordScreen extends StatefulWidget {
  const AdminPasswordScreen({super.key});

  @override
  State<AdminPasswordScreen> createState() => _AdminPasswordScreenState();
}

class _AdminPasswordScreenState extends State<AdminPasswordScreen> {
  final _controller = TextEditingController();
  String? _error;
  bool _loading = false;
  int? _lockoutSeconds;

  Future<void> _submit() async {
    if (_loading) return;
    if (await AdminAuthService.instance.isLockedOut()) {
      final s = await AdminAuthService.instance.lockoutSecondsRemaining();
      setState(() => _lockoutSeconds = s);
      _tickLockout();
      return;
    }
    final val = _controller.text.trim();
    if (val.isEmpty) {
      setState(() => _error = 'أدخل كلمة السر');
      return;
    }
    setState(() {
      _loading = true;
      _error = 'جاري التحقق...';
    });
    bool ok;
    try {
      ok = await AdminAuthService.instance.submitPassword(val);
    } catch (_) {
      setState(() {
        _loading = false;
        _error = 'التحقق من كلمة السر يحتاج اتصال بالإنترنت';
      });
      return;
    }
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const AdminPanelScreen()),
      );
      return;
    }
    final lockedOut = await AdminAuthService.instance.isLockedOut();
    setState(() {
      _loading = false;
      if (lockedOut) {
        _error = null;
      } else {
        _error = 'كلمة سر غير صحيحة';
      }
    });
    if (lockedOut) {
      final s = await AdminAuthService.instance.lockoutSecondsRemaining();
      setState(() => _lockoutSeconds = s);
      _tickLockout();
    }
  }

  void _tickLockout() {
    Future.delayed(const Duration(seconds: 1), () async {
      if (!mounted || _lockoutSeconds == null) return;
      if (_lockoutSeconds! <= 1) {
        setState(() => _lockoutSeconds = null);
        return;
      }
      setState(() => _lockoutSeconds = _lockoutSeconds! - 1);
      _tickLockout();
    });
  }

  @override
  Widget build(BuildContext context) {
    final locked = _lockoutSeconds != null;
    return LuxuryBackground(
      child: Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CrestIcon.gold(size: 52),
                  const SizedBox(height: 16),
                  Text('لوحة تحكم المطوّر', style: AppFonts.amiri(fontSize: 20)),
                  const SizedBox(height: 6),
                  Text('أدخل كلمة السر للمتابعة',
                      style: AppFonts.tajawal(color: AppColors.sage, fontSize: 13)),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _controller,
                    enabled: !locked,
                    obscureText: true,
                    autocorrect: false,
                    style: const TextStyle(color: AppColors.ivory),
                    decoration: InputDecoration(
                      hintText: 'كلمة السر',
                      hintStyle: const TextStyle(color: Colors.white38),
                      filled: true,
                      fillColor: AppColors.panel,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
                    ),
                    onSubmitted: (_) => _submit(),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 20,
                    child: Text(
                      locked
                          ? 'محاولات كثيرة خاطئة. حاول بعد ${_lockoutSeconds}ث'
                          : (_error ?? ''),
                      style: const TextStyle(color: AppColors.danger, fontSize: 12),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: locked || _loading ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.goldBright,
                        foregroundColor: const Color(0xFF1B1206),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: const Text('دخول'),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('إغلاق', style: TextStyle(color: AppColors.sage)),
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
}
