import 'package:flutter/material.dart';
import '../models/issue.dart';
import '../services/firestore_service.dart';
import '../theme.dart';
import '../widgets/chat_thread.dart';

/// مراجعة كل الشكاوى والرد عليها. بلاغات المتجر الواحد (نفس الحساب) بتنضم
/// كلها بمحادثة وحدة، بدل ما كل بلاغ يطلع ببطاقة لحاله.
class AdminIssuesScreen extends StatefulWidget {
  const AdminIssuesScreen({super.key});

  @override
  State<AdminIssuesScreen> createState() => _AdminIssuesScreenState();
}

/// محادثة متجر واحد = كل بلاغاته.
class _Conv {
  final String key; // deviceId (أو معرّف البلاغ لو ما في deviceId)
  final List<Issue> issues;
  _Conv(this.key, this.issues);

  String get name {
    final byNewest = [...issues]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    for (final i in byNewest) {
      if (i.name.trim().isNotEmpty) return i.name.trim();
    }
    return 'بدون اسم';
  }

  bool get unread => issues.any((i) => !i.read);

  /// آخر بلاغ = اللي بنرد عليه (الرد بيتخزّن ضمن بلاغ).
  Issue get latest =>
      ([...issues]..sort((a, b) => a.createdAt.compareTo(b.createdAt))).last;

  List<ChatMsg> get messages => ChatThread.messagesFromIssues(issues);

  int get lastAt => messages.isEmpty ? 0 : messages.last.at;
}

class _AdminIssuesScreenState extends State<AdminIssuesScreen> {
  List<_Conv>? _convs;
  final Set<String> _expanded = {};
  bool _expandedInit = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _convs = null);
    try {
      final issues = await FirestoreService.instance.fetchAllIssues();
      final groups = <String, List<Issue>>{};
      for (final i in issues) {
        final key = i.deviceId.isNotEmpty ? i.deviceId : 'issue:${i.id}';
        groups.putIfAbsent(key, () => []).add(i);
      }
      final convs = groups.entries.map((e) => _Conv(e.key, e.value)).toList()
        ..sort((a, b) => b.lastAt.compareTo(a.lastAt));
      if (!_expandedInit) {
        // أول مرة: المحادثات يلي فيها رسائل غير مقروءة بتنفتح لحالها.
        for (final c in convs) {
          if (c.unread) _expanded.add(c.key);
        }
        _expandedInit = true;
      }
      if (mounted) setState(() => _convs = convs);
    } catch (_) {
      if (mounted) setState(() => _convs = []);
    }
  }

  // ⚠️ نفس خلل _act بلوحة الأدمن الرئيسية — بدون try/catch أي فشل بالكتابة
  // كان يضيع بصمت، فنعرض الخطأ.
  Future<void> _reply(_Conv conv, String text) async {
    if (text.trim().isEmpty) return;
    try {
      await FirestoreService.instance.adminReplyToIssue(conv.latest.id, text.trim());
      // نعلّم باقي بلاغات المتجر مقروءة كمان (الرد على آخر بلاغ بيعلّمه هو بس).
      for (final i in conv.issues) {
        if (!i.read && i.id != conv.latest.id) {
          await FirestoreService.instance.adminMarkIssueRead(i.id);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذّر تنفيذ العملية: $e')));
      }
    }
    await _load(silent: true);
  }

  Future<void> _delete(_Conv conv) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.panel2,
        title: const Text('حذف المحادثة', style: TextStyle(color: AppColors.ivory)),
        content: Text(
            'سيتم حذف كل بلاغات "${conv.name}" (${conv.issues.length}) وردودها نهائيًا.',
            style: const TextStyle(color: AppColors.sage)),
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
      for (final i in conv.issues) {
        await FirestoreService.instance.adminDeleteIssue(i.id);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذّر تنفيذ العملية: $e')));
      }
    }
    await _load(silent: true);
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
          actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
        ),
        body: _convs == null
            ? const Center(child: CircularProgressIndicator())
            : _convs!.isEmpty
                ? const Center(
                    child: Text('لا توجد شكاوى أو مشكلات حاليًا',
                        style: TextStyle(color: AppColors.sage)))
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _convs!.length,
                    itemBuilder: (context, i) {
                      final conv = _convs![i];
                      return _ConvCard(
                        key: ValueKey(conv.key),
                        conv: conv,
                        expanded: _expanded.contains(conv.key),
                        onToggle: () => setState(() {
                          if (!_expanded.add(conv.key)) _expanded.remove(conv.key);
                        }),
                        onReply: (t) => _reply(conv, t),
                        onDelete: () => _delete(conv),
                      );
                    },
                  ),
      ),
    );
  }
}

class _ConvCard extends StatefulWidget {
  final _Conv conv;
  final bool expanded;
  final VoidCallback onToggle;
  final void Function(String) onReply;
  final VoidCallback onDelete;
  const _ConvCard({
    super.key,
    required this.conv,
    required this.expanded,
    required this.onToggle,
    required this.onReply,
    required this.onDelete,
  });

  @override
  State<_ConvCard> createState() => _ConvCardState();
}

class _ConvCardState extends State<_ConvCard> {
  final _replyController = TextEditingController();

  @override
  void dispose() {
    _replyController.dispose();
    super.dispose();
  }

  String _preview(List<ChatMsg> msgs) {
    if (msgs.isEmpty) return '';
    final last = msgs.last;
    final t = last.text.replaceAll('\n', ' ');
    return last.fromUser ? t : 'ردّك: $t';
  }

  @override
  Widget build(BuildContext context) {
    final conv = widget.conv;
    final msgs = conv.messages;
    final unread = conv.unread;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      // بطاقة رمادية غامقة (بدل الزجاج الذهبي الفاتح يلي كان بيزعج العين).
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF1A2428),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: unread
                ? AppColors.goldSoft.withOpacity(.55)
                : Colors.white.withOpacity(.10),
            width: 1.1,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: widget.onToggle,
                child: Row(
                  children: [
                    if (unread)
                      Container(
                        width: 9,
                        height: 9,
                        margin: const EdgeInsetsDirectional.only(end: 8),
                        decoration: const BoxDecoration(
                            color: AppColors.goldBright, shape: BoxShape.circle),
                      ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(conv.name,
                              style: const TextStyle(
                                  color: AppColors.ivory, fontWeight: FontWeight.w700)),
                          if (!widget.expanded)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(_preview(msgs),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: AppColors.sage, fontSize: 12)),
                            ),
                        ],
                      ),
                    ),
                    Text('${conv.issues.length} بلاغ',
                        style: const TextStyle(color: AppColors.sage, fontSize: 11)),
                    IconButton(
                      iconSize: 18,
                      color: AppColors.danger,
                      onPressed: widget.onDelete,
                      icon: const Icon(Icons.delete_outline),
                    ),
                    Icon(
                      widget.expanded
                          ? Icons.keyboard_arrow_up_rounded
                          : Icons.keyboard_arrow_down_rounded,
                      color: AppColors.goldBright,
                    ),
                  ],
                ),
              ),
              if (widget.expanded) ...[
                const Divider(color: Colors.white12, height: 14),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 380),
                  child: SingleChildScrollView(
                    reverse: true, // يفتح على آخر رسالة
                    child: Column(
                      children: ChatThread.build(context, msgs, otherLabel: 'ردّك'),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _replyController,
                        style: const TextStyle(color: AppColors.ivory, fontSize: 13),
                        decoration: const InputDecoration(
                            hintText: 'اكتب ردًا...', hintStyle: TextStyle(fontSize: 12)),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.send_rounded, color: AppColors.goldBright, size: 18),
                      onPressed: () {
                        widget.onReply(_replyController.text);
                        _replyController.clear();
                      },
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
