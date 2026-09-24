import 'package:flutter/material.dart';
import '../theme.dart';
import 'crest_icon.dart';

/// شاشة انتظار موحّدة بهوية التطبيق (خلفية فاخرة + شعار + نص توضيحي)،
/// تُستخدم بدل مؤشر تحميل فارغ بكل نقاط الانتظار المرتبطة بتسجيل الدخول
/// بجوجل (فحص الجلسة، تبديل الحساب، التحقق من الحظر...) حتى يشوف
/// المستخدم دايمًا واجهة مرتبة ومفهومة بدل شاشة سودا بمنتصفها دائرة.
class BootLoadingView extends StatelessWidget {
  final String message;
  const BootLoadingView({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    return LuxuryBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CrestIcon.gold(size: 64),
                  const SizedBox(height: 28),
                  const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: AppColors.goldBright,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: AppFonts.tajawal(color: AppColors.sage, fontSize: 13),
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
