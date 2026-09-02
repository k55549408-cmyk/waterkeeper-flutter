import 'package:flutter/material.dart';
import '../services/backup_service.dart';
import '../theme.dart';
import 'app_toast.dart';

/// يطابق backupOverlay بالأصل.
class BackupDialog extends StatefulWidget {
  const BackupDialog({super.key});

  @override
  State<BackupDialog> createState() => _BackupDialogState();
}

class _BackupDialogState extends State<BackupDialog> {
  String? _error;
  bool _busy = false;

  Future<void> _export() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await BackupService.instance.exportBackup();
      if (mounted) AppToast.show(context, 'تم تنزيل النسخة الاحتياطية');
    } catch (_) {
      setState(() => _error = 'تعذّر إنشاء النسخة الاحتياطية');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final data = await BackupService.instance.pickAndValidateBackupFile();
      if (data == null) {
        setState(() => _error = 'هذا الملف غير صالح، تأكد أنه نسخة احتياطية صحيحة');
        return;
      }
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: AppColors.panel2,
          title: const Text('تأكيد الاستعادة', style: TextStyle(color: AppColors.ivory)),
          content: const Text(
            'استعادة هذه النسخة ستستبدل كل بيانات المتجر الحالية (المنتجات، سجل المبيعات، الديون) نهائيًا. هل تريد المتابعة؟',
            style: TextStyle(color: AppColors.sage, fontSize: 13),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء', style: TextStyle(color: AppColors.sage))),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger),
              child: const Text('استبدال البيانات'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
      await BackupService.instance.restoreFromBackup(data);
      if (mounted) {
        AppToast.show(context, 'تم استيراد النسخة الاحتياطية بنجاح');
        Navigator.of(context).pop();
      }
    } catch (_) {
      setState(() => _error = 'تعذّر استيراد الملف');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.panel2,
      title: const Text('نسخة احتياطية', style: TextStyle(color: AppColors.ivory)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'بيانات المتجر (المنتجات، سجل المبيعات، الديون) محفوظة على هذا الجهاز فقط. خذ نسخة احتياطية بين فترة وأخرى، أو قبل ما تغيّر جهازك، حتى لا تضيع بياناتك.',
            style: TextStyle(color: AppColors.sage, fontSize: 12),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _busy ? null : _export,
              icon: const Icon(Icons.download_outlined),
              label: const Text('تنزيل نسخة احتياطية'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.goldBright,
                foregroundColor: const Color(0xFF1B1206),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _import,
              icon: const Icon(Icons.upload_outlined),
              label: const Text('استيراد من ملف'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.ivory,
                side: const BorderSide(color: AppColors.gold),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق', style: TextStyle(color: AppColors.sage)),
        ),
      ],
    );
  }
}
