import 'package:flutter/material.dart';
import '../services/issue_service.dart';
import '../services/subscription_service.dart';
import '../theme.dart';
import '../screens/my_issues_screen.dart';

/// يطابق reportIssueOverlay بالأصل.
class ReportIssueDialog extends StatefulWidget {
  const ReportIssueDialog({super.key});

  @override
  State<ReportIssueDialog> createState() => _ReportIssueDialogState();
}

class _ReportIssueDialogState extends State<ReportIssueDialog> {
  // منطق الإرسال (فحص الإيقاف + الحد اليومي + الكتابة) صار كله بـ
  // IssueService.send — كان مكرّر هون وبشاشة "بلاغاتي"، وأي تعديل بمكان
  // وحد كان ينسى التاني.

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
    final r = await IssueService.instance.send(_text.text, checkBlocked: false);
    if (!mounted) return;
    if (r.ok) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _sending = false;
        _error = r.error;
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
        AppButton(
          onPressed: (_sending || _blocked) ? null : _send,
          height: 42,
          child: Text(_sending ? 'جاري الإرسال...' : 'إرسال'),
        ),
      ],
    );
  }
}
