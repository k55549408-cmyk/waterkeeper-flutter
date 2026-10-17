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
  /// الحد الأقصى للبلاغات باليوم الواحد لكل حساب (بتوقيت الجهاز، بيتجدد
  /// عند منتصف الليل). بنعدّ الأكبر بين: عدّاد محلي بينحفظ باليوم (حتى حذف
  /// المحادثات ما يرجّع المحاولات) وعدد بلاغات اليوم على السيرفر (حتى
  /// إعادة التثبيت ما تصفّر العدّاد). تطبيق الحد من طرف التطبيق فقط — قواعد
  /// فايرستور ما بتقدر تعدّ المستندات.
  static const _maxPerDay = 3;

  String _todayKey() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  Future<int> _localSentToday(String deviceId) async {
    final raw = await LocalStoreService.instance
        .getString('waterkeeper_issues_day_v1_$deviceId');
    if (raw == null) return 0;
    final parts = raw.split(':');
    if (parts.length != 2 || parts[0] != _todayKey()) return 0;
    return int.tryParse(parts[1]) ?? 0;
  }

  Future<void> _bumpLocalSentToday(String deviceId, int newCount) =>
      LocalStoreService.instance.setString(
          'waterkeeper_issues_day_v1_$deviceId', '${_todayKey()}:$newCount');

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
      final now = DateTime.now();
      final startOfDay = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
      final serverToday =
          await FirestoreService.instance.countIssuesSince(deviceId, startOfDay);
      final localToday = await _localSentToday(deviceId);
      final sentToday = serverToday > localToday ? serverToday : localToday;
      if (sentToday >= _maxPerDay) {
        if (mounted) {
          setState(() {
            _sending = false;
            _error = 'وصلت للحد اليومي ($_maxPerDay بلاغات). يتجدد الحد غدًا، '
                'وبتقدر ترسل بلاغ جديد وقتها.';
          });
        }
        return;
      }
      final name = await LocalStoreService.instance.getString(StorageKeys.username) ?? '';
      await FirestoreService.instance.submitIssue(Issue(
        id: const Uuid().v4(),
        deviceId: deviceId,
        name: name,
        text: _text.text.trim(),
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ));
      await _bumpLocalSentToday(deviceId, sentToday + 1);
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
        AppButton(
          onPressed: (_sending || _blocked) ? null : _send,
          height: 42,
          child: Text(_sending ? 'جاري الإرسال...' : 'إرسال'),
        ),
      ],
    );
  }
}
