import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import '../services/subscription_service.dart';
import '../theme.dart';

class InternetCheckScreen extends StatefulWidget {
  final bool thenShowExpiry;
  final VoidCallback onVerified;
  const InternetCheckScreen(
      {super.key, required this.thenShowExpiry, required this.onVerified});

  @override
  State<InternetCheckScreen> createState() => _InternetCheckScreenState();
}

class _InternetCheckScreenState extends State<InternetCheckScreen> {
  bool _verified = false;
  String _status = 'جاري التحقق من الاتصال...';
  Timer? _retryTimer;

  @override
  void initState() {
    super.initState();
    _attemptCheck();
    _retryTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!_verified) _attemptCheck();
    });
  }

  @override
  void dispose() {
    _retryTimer?.cancel();
    super.dispose();
  }

  Future<void> _attemptCheck() async {
    if (_verified) return;
    setState(() => _status = 'جاري التحقق من الاتصال...');
    try {
      // فحص حقيقي للاتصال: SubscriptionService.sync* مصممة أصلًا "تبلع" أي
      // خطأ وترجع بهدوء (fail-open) عشان الاستخدام العادي داخل التطبيق يعتمد
      // على آخر بيانات محفوظة محليًا لو انقطع النت — هيك كان Future.wait
      // ينجح دايمًا حتى لو النت مقطوع فعليًا، وهاي كانت المشكلة بالضبط.
      // هون لازم تأكيد حقيقي مستقل قبل ما نسمح للعميل يكمل.
      final lookup = await InternetAddress.lookup('google.com')
          .timeout(const Duration(seconds: 5));
      if (lookup.isEmpty || lookup[0].rawAddress.isEmpty) {
        throw const SocketException('لا يوجد اتصال بالإنترنت');
      }
      await Future.wait([
        SubscriptionService.instance.syncRenewalCodeFromRemote(),
        SubscriptionService.instance.syncDeviceStatusFromFirebase(),
      ]).timeout(const Duration(seconds: 8));
      if (!mounted) return;
      setState(() {
        _verified = true;
        _status = 'تم التحقق من الاتصال بنجاح';
      });
    } catch (_) {
      if (!mounted) return;
      if (!_verified) {
        setState(() => _status = 'لا يوجد اتصال بالإنترنت. الرجاء تفعيل الإنترنت للمتابعة');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return LuxuryBackground(
      child: Scaffold(
      backgroundColor: Colors.transparent,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.wifi_tethering, size: 40, color: AppColors.goldBright),
                const SizedBox(height: 16),
                Text(
                  widget.thenShowExpiry
                      ? 'انتهت صلاحية الاشتراك — الرجاء تشغيل الإنترنت للتحقق من كود التفعيل'
                      : 'التطبيق يحتاج اتصالًا بالإنترنت لمرة واحدة عند الفتح للتحقق من التحديثات',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.sage, fontSize: 13),
                ),
                const SizedBox(height: 18),
                Text(
                  _status,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: AppColors.goldBright, fontWeight: FontWeight.w600),
                ),
                if (_verified) ...[
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: widget.onVerified,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.goldBright,
                        foregroundColor: const Color(0xFF1B1206),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      child: const Text('متابعة'),
                    ),
                  ),
                ] else
                  const Padding(
                    padding: EdgeInsets.only(top: 20),
                    child: CircularProgressIndicator(),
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
