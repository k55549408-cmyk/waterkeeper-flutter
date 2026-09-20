import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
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
  String? _openError;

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

  Future<void> _openLink() async {
    if (_url == null) return;
    setState(() => _openError = null);
    final uri = Uri.tryParse(_url!);
    try {
      final launched = uri != null &&
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && mounted) {
        setState(() => _openError = 'تعذّر فتح الرابط تلقائيًا، انسخه وافتحه من المتصفح.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _openError = 'تعذّر فتح الرابط تلقائيًا، انسخه وافتحه من المتصفح.');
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
                InkWell(
                  onTap: _openLink,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.panel,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.gold.withOpacity(.35)),
                    ),
                    child: Text(
                      _url!,
                      textAlign: TextAlign.center,
                      style: AppFonts.tajawal(
                        color: AppColors.goldBright,
                        fontSize: 12,
                      ).copyWith(decoration: TextDecoration.underline),
                    ),
                  ),
                ),
                if (_openError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _openError!,
                    textAlign: TextAlign.center,
                    style: AppFonts.tajawal(color: AppColors.danger, fontSize: 11),
                  ),
                ],
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: AppButton(
                    onPressed: _openLink,
                    height: 46,
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.open_in_new, size: 16),
                        SizedBox(width: 6),
                        Text('فتح رابط التحديث'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: GlassButton(
                    onPressed: _copy,
                    height: 46,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(_copied ? Icons.check : Icons.copy, size: 16),
                        const SizedBox(width: 6),
                        Text(_copied ? 'تم النسخ' : 'نسخ رابط التحديث'),
                      ],
                    ),
                  ),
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
