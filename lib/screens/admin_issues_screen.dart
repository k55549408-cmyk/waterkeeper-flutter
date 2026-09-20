import 'package:flutter/material.dart';
import '../models/issue.dart';
import '../services/firestore_service.dart';
import '../theme.dart';

/// يطابق adminIssuesScreen بالأصل: مراجعة كل الشكاوى من كل الأجهزة والرد عليها.
class AdminIssuesScreen extends StatefulWidget {
  const AdminIssuesScreen({super.key});

  @override
  State<AdminIssuesScreen> createState() => _AdminIssuesScreenState();
}

class _AdminIssuesScreenState extends State<AdminIssuesScreen> {
  List<Issue>? _issues;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _issues = null);
    try {
      final issues = await FirestoreService.instance.fetchAllIssues();
      issues.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (mounted) setState(() => _issues = issues);
    } catch (_) {
      if (mounted) setState(() => _issues = []);
    }
  }

  Future<void> _reply(Issue issue, String text) async {
    if (text.trim().isEmpty) return;
    await FirestoreService.instance.adminReplyToIssue(issue.id, text.trim());
    await _load();
  }

  Future<void> _delete(Issue issue) async {
    await FirestoreService.instance.adminDeleteIssue(issue.id);
    await _load();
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
        title: const Text('الشكاوى والمشكلات'),
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh))],
      ),
      body: _issues == null
          ? const Center(child: CircularProgressIndicator())
          : _issues!.isEmpty
              ? const Center(
                  child: Text('لا توجد شكاوى أو مشكلات حاليًا',
                      style: TextStyle(color: AppColors.sage)))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _issues!.length,
                  itemBuilder: (context, i) => _IssueCard(
                    issue: _issues![i],
                    onReply: (t) => _reply(_issues![i], t),
                    onDelete: () => _delete(_issues![i]),
                  ),
                ),
    ),
    );
  }
}

class _IssueCard extends StatefulWidget {
  final Issue issue;
  final void Function(String) onReply;
  final VoidCallback onDelete;
  const _IssueCard({required this.issue, required this.onReply, required this.onDelete});

  @override
  State<_IssueCard> createState() => _IssueCardState();
}

class _IssueCardState extends State<_IssueCard> {
  final _replyController = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final issue = widget.issue;
    final date = DateTime.fromMillisecondsSinceEpoch(issue.createdAt);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(12),
        border: issue.read ? null : Border.all(color: AppColors.goldBright.withOpacity(.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(issue.name.isEmpty ? 'بدون اسم' : issue.name,
                    style: const TextStyle(color: AppColors.ivory, fontWeight: FontWeight.w700)),
              ),
              IconButton(
                iconSize: 18,
                color: AppColors.danger,
                onPressed: widget.onDelete,
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          Text('${date.year}/${date.month}/${date.day}',
              style: const TextStyle(color: AppColors.sage, fontSize: 11)),
          const SizedBox(height: 8),
          Text(issue.text, style: const TextStyle(color: AppColors.ivory, fontSize: 13)),
          for (final r in issue.replies) ...[
            const Divider(color: Colors.white12, height: 18),
            Text(r.from == 'admin' ? 'ردّك:' : 'رد الزبون:',
                style: const TextStyle(color: AppColors.goldBright, fontSize: 11)),
            Text(r.text, style: const TextStyle(color: AppColors.ivory, fontSize: 12)),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _replyController,
                  style: const TextStyle(color: AppColors.ivory, fontSize: 13),
                  decoration: const InputDecoration(hintText: 'اكتب ردًا...', hintStyle: TextStyle(fontSize: 12)),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.send, color: AppColors.goldBright, size: 18),
                onPressed: () {
                  widget.onReply(_replyController.text);
                  _replyController.clear();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
