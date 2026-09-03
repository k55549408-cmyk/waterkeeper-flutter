import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme.dart';
import '../widgets/crest_icon.dart';
import '../services/subscription_service.dart';

/// تُعرض إجباريًا (بدون أي مخرج آخر) لما يوصل رقم البناء الحالي أقدم من
/// "أقل رقم بناء مسموح" القادم من الإعدادات البعيدة — نفس آلية شاشة الحظر.
class UpdateRequiredScreen extends StatefulWidget {
  const UpdateRequiredScreen({super.key});

  @override
  State<UpdateRequiredScreen> createState() => _UpdateRequiredScreenState();
}

class _UpdateRequiredScreenState extends State<UpdateRequiredScreen> {
  String? _url;
  bool _copied = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final url = await SubscriptionService.instance.getUpdateDownloadUrl();
    if (mounted) setState(() => _url = url);
  }

  Future<void> _copy() async {
    if (_url == null) return;
    await Clipboard.setData(ClipboardData(text: _url!));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ink,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CrestIcon.blocked(size: 52),
              const SizedBox(height: 16),
              Text('في تحديث جديد للتطبيق', style: AppFonts.amiri(fontSize: 22)),
              const SizedBox(height: 6),
              Text(
                'لازم تحدّث التطبيق للنسخة الجديدة قبل ما تكمّل استخدامه.',
                textAlign: TextAlign.center,
                style: AppFonts.tajawal(color: AppColors.sage, fontSize: 13),
              ),
              if (_url != null) ...[
                const SizedBox(height: 20),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.panel,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.gold.withOpacity(.35)),
                  ),
                  child: SelectableText(
                    _url!,
                    textAlign: TextAlign.center,
                    style: AppFonts.tajawal(color: AppColors.ivory, fontSize: 12),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _copy,
                  icon: Icon(_copied ? Icons.check : Icons.copy, size: 16),
                  label: Text(_copied ? 'تم النسخ' : 'نسخ رابط التحديث'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.goldBright,
                    side: BorderSide(color: AppColors.gold.withOpacity(.5)),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
