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
            AppButton.tinted(
              onPressed: () => Navigator.pop(ctx, true),
              colors: const [Color(0xFF6E2A22), Color(0xFFC6685B), Color(0xFFE0A398), Color(0xFFC6685B)],
              height: 42,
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
            child: AppButton(
              onPressed: _busy ? null : _export,
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.download_outlined, size: 18),
                  SizedBox(width: 8),
                  Text('تنزيل نسخة احتياطية'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: GlassButton(
              onPressed: _busy ? null : _import,
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.upload_outlined, size: 18),
                  SizedBox(width: 8),
                  Text('استيراد من ملف'),
                ],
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
