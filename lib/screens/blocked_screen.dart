import 'package:flutter/material.dart';
import '../theme.dart';
import '../widgets/crest_icon.dart';

class BlockedScreen extends StatelessWidget {
  const BlockedScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return LuxuryBackground(
      child: Scaffold(
      backgroundColor: Colors.transparent,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CrestIcon.blocked(size: 52),
              const SizedBox(height: 16),
              Text('انتهت صلاحية دخولك', style: AppFonts.amiri(fontSize: 22)),
              const SizedBox(height: 6),
              Text(
                'الرجاء التواصل مع الجهة المسؤولة',
                textAlign: TextAlign.center,
                style: AppFonts.tajawal(color: AppColors.sage, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    ),
    );
  }
}
