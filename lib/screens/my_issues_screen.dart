import 'package:flutter/material.dart';
import '../models/issue.dart';
import '../services/firestore_service.dart';
import '../services/subscription_service.dart';
import '../theme.dart';

/// يطابق myIssuesScreen بالأصل: بلاغات هذا الجهاز مع ردود المتجر.
class MyIssuesScreen extends StatefulWidget {
  const MyIssuesScreen({super.key});

  @override
  State<MyIssuesScreen> createState() => _MyIssuesScreenState();
}

class _MyIssuesScreenState extends State<MyIssuesScreen> {
  List<Issue>? _issues;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final deviceId = await SubscriptionService.instance.getAccountKey();
    try {
      final issues = await FirestoreService.instance.fetchIssuesForDevice(deviceId);
      issues.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (mounted) setState(() => _issues = issues);
    } catch (_) {
      if (mounted) setState(() => _issues = []);
    }
  }

  Future<void> _confirmDeleteAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.panel2,
        title: const Text('حذف كل المحادثات', style: TextStyle(color: AppColors.ivory)),
        content: const Text(
            'سيتم حذف كل بلاغاتك وردود المطوّر عليها نهائيًا، ولا يمكن التراجع.',
            style: TextStyle(color: AppColors.sage)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final deviceId = await SubscriptionService.instance.getAccountKey();
      await FirestoreService.instance.deleteAllIssuesForDevice(deviceId);
      if (mounted) setState(() => _issues = []);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر الحذف. تأكد من الإنترنت وحاول مرة أخرى')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return LuxuryBackground(
      child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: AppColors.ivory,
        title: const Text('بلاغاتي'),
        // الأزرار (actions) بتظهر على يسار الشريط بالاتجاه العربي (RTL).
        actions: [
          IconButton(
            tooltip: 'حذف كل المحادثات',
            onPressed: (_issues == null || _issues!.isEmpty) ? null : _confirmDeleteAll,
            icon: Icon(
              Icons.delete_outline_rounded,
              color: (_issues == null || _issues!.isEmpty)
                  ? AppColors.danger.withOpacity(.35)
                  : AppColors.danger,
            ),
          ),
        ],
      ),
      body: _issues == null
          ? const Center(child: CircularProgressIndicator())
          : _issues!.isEmpty
              ? const Center(
                  child: Text('لا توجد بلاغات مرسلة بعد', style: TextStyle(color: AppColors.sage)))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _issues!.length,
                  itemBuilder: (context, i) => TweenAnimationBuilder<double>(
                    key: ValueKey(_issues![i].id),
                    duration: const Duration(milliseconds: 380),
                    curve: Curves.easeOutBack,
                    tween: Tween(begin: 0, end: 1),
                    builder: (context, value, child) => Opacity(
                      opacity: value.clamp(0.0, 1.0),
                      child: Transform.translate(offset: Offset(0, (1 - value) * 12), child: child),
                    ),
                    child: _conversation(_issues![i]),
                  ),
                ),
    ),
    );
  }

  // ألوان فقاعات المحادثة: رسائل الزبون (يمين) زيتي، رسائل المتجر (يسار) ذهبي.
  static const _oliveTop = Color(0xFF7A8A35);
  static const _oliveBottom = Color(0xFF5A6727);

  String _hm(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  /// محادثة بلاغ واحد بشكل تطبيقات التواصل: رسالة الزبون على اليمين بلون
  /// زيتي، وردود المتجر على اليسار بلون ذهبي، مع وقت صغير تحت كل رسالة.
  Widget _conversation(Issue issue) {
    final date = DateTime.fromMillisecondsSinceEpoch(issue.createdAt);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        children: [
          // شارة التاريخ بالنص
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(.08),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text('${date.year}/${date.month}/${date.day}',
                style: const TextStyle(color: AppColors.sage, fontSize: 11)),
          ),
          const SizedBox(height: 10),
          _bubble(text: issue.text, at: issue.createdAt, mine: true),
          for (final r in issue.replies)
            _bubble(text: r.text, at: r.at, mine: r.from != 'admin'),
          if (issue.replies.isEmpty)
            const Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: EdgeInsets.only(top: 6, right: 6),
                child: Text('بانتظار الرد...',
                    style: TextStyle(color: AppColors.sage, fontSize: 11.5)),
              ),
            ),
        ],
      ),
    );
  }

  Widget _bubble({required String text, required int at, required bool mine}) {
    final maxWidth = MediaQuery.of(context).size.width * 0.78;
    // Alignment (مش AlignmentDirectional) = يمين/يسار فعلي بغض النظر عن RTL.
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(top: 6),
        constraints: BoxConstraints(maxWidth: maxWidth),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: mine
                ? const [_oliveTop, _oliveBottom]
                : const [AppColors.goldBright, AppColors.gold],
          ),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(mine ? 16 : 4),
            bottomRight: Radius.circular(mine ? 4 : 16),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(.25),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!mine)
              const Padding(
                padding: EdgeInsets.only(bottom: 2),
                child: Text('المتجر',
                    style: TextStyle(
                        color: Color(0xFF5B441E), fontSize: 11, fontWeight: FontWeight.w700)),
              ),
            Text(text,
                style: TextStyle(
                    color: mine ? AppColors.ivory : const Color(0xFF2B1F08),
                    fontSize: 14,
                    height: 1.45)),
            const SizedBox(height: 3),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Text(_hm(at),
                  style: TextStyle(
                      color: (mine ? AppColors.ivory : const Color(0xFF2B1F08)).withOpacity(.6),
                      fontSize: 10)),
            ),
          ],
        ),
      ),
    );
  }
}
