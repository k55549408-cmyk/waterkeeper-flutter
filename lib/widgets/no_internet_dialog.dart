import 'package:flutter/material.dart';
import '../theme.dart';
import 'crest_icon.dart';

/// يطابق noInternetOverlay بالأصل: نافذة "لا يوجد اتصال" منفصلة عن شاشة
/// فحص الإنترنت الأولية، تُستخدم أي وقت لاحق لو انقطع الاتصال أثناء عملية
/// تحتاج إنترنت (مثل المساعد الفائق أو مزامنة الاشتراك).
class NoInternetDialog {
  static Future<void> show(BuildContext context, {VoidCallback? onRetry}) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: AppColors.panel2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CrestIcon.gold(size: 44),
              const SizedBox(height: 14),
              const Text('لا يوجد اتصال بالإنترنت',
                  style: TextStyle(color: AppColors.ivory, fontWeight: FontWeight.w700, fontSize: 17)),
              const SizedBox(height: 6),
              const Text('يرجى التحقق من اتصالك والمحاولة مجددًا',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.sage, fontSize: 12)),
              const SizedBox(height: 18),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('إغلاق', style: TextStyle(color: AppColors.sage)),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      onRetry?.call();
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.goldBright,
                      foregroundColor: const Color(0xFF1B1206),
                    ),
                    child: const Text('إعادة المحاولة'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
