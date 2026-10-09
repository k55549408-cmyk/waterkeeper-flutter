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
                    child: _issueCard(_issues![i]),
                  ),
                ),
    ),
    );
  }

  Widget _issueCard(Issue issue) {
    final date = DateTime.fromMillisecondsSinceEpoch(issue.createdAt);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GoldGradientBorder(
        radius: 14,
        width: 1.1,
        glass: true,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(issue.text, style: const TextStyle(color: AppColors.ivory)),
          const SizedBox(height: 4),
          Text('${date.year}/${date.month}/${date.day}',
              style: const TextStyle(color: AppColors.sage, fontSize: 11)),
          for (final r in issue.replies) ...[
            const Divider(color: Colors.white12, height: 20),
            Row(
              children: [
                const Icon(Icons.store_outlined, size: 14, color: AppColors.goldBright),
                const SizedBox(width: 6),
                const Text('رد المتجر', style: TextStyle(color: AppColors.goldBright, fontSize: 12)),
              ],
            ),
            const SizedBox(height: 4),
            Text(r.text, style: const TextStyle(color: AppColors.ivory, fontSize: 13)),
          ],
          if (issue.replies.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text('بانتظار الرد...', style: TextStyle(color: AppColors.sage, fontSize: 12)),
            ),
        ],
          ),
        ),
      ),
    );
  }
}
