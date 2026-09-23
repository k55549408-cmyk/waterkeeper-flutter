import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../models/issue.dart';
import '../services/firestore_service.dart';
import '../services/subscription_service.dart';
import '../services/local_store_service.dart';
import '../theme.dart';
import '../screens/my_issues_screen.dart';

/// يطابق reportIssueOverlay بالأصل.
class ReportIssueDialog extends StatefulWidget {
  const ReportIssueDialog({super.key});

  @override
  State<ReportIssueDialog> createState() => _ReportIssueDialogState();
}

class _ReportIssueDialogState extends State<ReportIssueDialog> {
  final _text = TextEditingController();
  String? _error;
  bool _sending = false;
  bool _blocked = false;

  @override
  void initState() {
    super.initState();
    _checkBlocked();
  }

  Future<void> _checkBlocked() async {
    // فحص حيّ من السيرفر — لو الحساب موقوف عن إرسال الشكاوى (التوثيق ملغى)
    // نعطّل زر الإرسال فورًا، نفس checkIssuesBlockedFresh بالأصل.
    final blocked = await SubscriptionService.instance.checkIssuesBlockedFresh();
    if (blocked == true && mounted) {
      setState(() {
        _blocked = true;
        _error = 'تم إيقاف إمكانية إرسال الشكاوى لهذا الحساب من قبل المتجر';
      });
    }
  }

  Future<void> _send() async {
    if (_blocked) return;
    if (_text.text.trim().isEmpty) {
      setState(() => _error = 'يرجى كتابة تفاصيل المشكلة');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final deviceId = await SubscriptionService.instance.getAccountKey();
      final name = await LocalStoreService.instance.getString(StorageKeys.username) ?? '';
      await FirestoreService.instance.submitIssue(Issue(
        id: const Uuid().v4(),
        deviceId: deviceId,
        name: name,
        text: _text.text.trim(),
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ));
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      setState(() {
        _sending = false;
        _error = 'تعذّر الإرسال — تحقق من الاتصال';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.panel2,
      title: const Text('الإبلاغ عن مشكلة', style: TextStyle(color: AppColors.ivory)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('اكتب مشكلتك أو ملاحظتك وسنصلك مباشرة',
                style: TextStyle(color: AppColors.sage, fontSize: 12)),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              maxLines: 4,
              maxLength: 500,
              style: const TextStyle(color: AppColors.ivory),
              decoration: const InputDecoration(
                hintText: 'مثال: التطبيق بطيء عند إضافة منتج جديد...',
                hintStyle: TextStyle(color: Colors.white38),
              ),
            ),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
            TextButton.icon(
              onPressed: () {
                Navigator.of(context).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const MyIssuesScreen()),
                );
              },
              icon: const Icon(Icons.chat_bubble_outline, size: 14, color: AppColors.goldBright),
              label: const Text('عرض رسائلي وردود المتجر',
                  style: TextStyle(color: AppColors.goldBright, fontSize: 12)),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء', style: TextStyle(color: AppColors.sage)),
        ),
        ElevatedButton(
          onPressed: (_sending || _blocked) ? null : _send,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.goldBright,
            foregroundColor: const Color(0xFF1B1206),
          ),
          child: Text(_sending ? 'جاري الإرسال...' : 'إرسال'),
        ),
      ],
    );
  }
}
