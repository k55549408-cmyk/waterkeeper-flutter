import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../models/issue.dart';
import '../services/firestore_service.dart';
import '../theme.dart';

/// يطابق adminKbScreen بالأصل: إدارة قاعدة معرفة المساعد (تبويبين).
class AdminKbScreen extends StatefulWidget {
  const AdminKbScreen({super.key});

  @override
  State<AdminKbScreen> createState() => _AdminKbScreenState();
}

class _AdminKbScreenState extends State<AdminKbScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 2, vsync: this);
  List<KbEntry>? _entries;
  List<UnansweredQuestion>? _unanswered;

  @override
  void initState() {
    super.initState();
    _loadEntries();
    _loadUnanswered();
  }

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  Future<void> _loadEntries() async {
    setState(() => _entries = null);
    try {
      final e = await FirestoreService.instance.fetchKbEntries();
      e.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (mounted) setState(() => _entries = e);
    } catch (_) {
      if (mounted) setState(() => _entries = []);
    }
  }

  Future<void> _loadUnanswered() async {
    setState(() => _unanswered = null);
    try {
      final q = await FirestoreService.instance.fetchUnansweredQuestions();
      q.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      if (mounted) setState(() => _unanswered = q);
    } catch (_) {
      if (mounted) setState(() => _unanswered = []);
    }
  }

  Future<void> _addManualEntry(String question, String answer) async {
    await FirestoreService.instance.publishKbEntry(KbEntry(
      id: const Uuid().v4(),
      question: question,
      answer: answer,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    ));
    await _loadEntries();
  }

  Future<void> _answerFromUnanswered(UnansweredQuestion q, String answer) async {
    await FirestoreService.instance.publishKbEntry(KbEntry(
      id: const Uuid().v4(),
      question: q.question,
      answer: answer,
      createdAt: DateTime.now().millisecondsSinceEpoch,
    ));
    await FirestoreService.instance.dismissUnansweredQuestion(q.id);
    await Future.wait([_loadEntries(), _loadUnanswered()]);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.ink,
      appBar: AppBar(
        backgroundColor: AppColors.ink,
        foregroundColor: AppColors.ivory,
        title: const Text('قاعدة معرفة المساعد'),
        bottom: TabBar(
          controller: _tab,
          labelColor: AppColors.goldBright,
          unselectedLabelColor: AppColors.sage,
          indicatorColor: AppColors.goldBright,
          tabs: [
            const Tab(text: 'الأجوبة المحفوظة'),
            Tab(text: 'أسئلة بدون جواب${_unanswered != null && _unanswered!.isNotEmpty ? ' (${_unanswered!.length})' : ''}'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: AppColors.goldBright,
        foregroundColor: const Color(0xFF1B1206),
        onPressed: () => _showAddDialog(),
        child: const Icon(Icons.add),
      ),
      body: TabBarView(
        controller: _tab,
        children: [_entriesTab(), _unansweredTab()],
      ),
    );
  }

  void _showAddDialog() {
    final q = TextEditingController();
    final a = TextEditingController();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppColors.panel2,
        title: const Text('إضافة سؤال وجواب', style: TextStyle(color: AppColors.ivory)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: q,
              style: const TextStyle(color: AppColors.ivory),
              decoration: const InputDecoration(labelText: 'السؤال', labelStyle: TextStyle(color: AppColors.sage)),
            ),
            TextField(
              controller: a,
              maxLines: 3,
              style: const TextStyle(color: AppColors.ivory),
              decoration: const InputDecoration(labelText: 'الجواب', labelStyle: TextStyle(color: AppColors.sage)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء', style: TextStyle(color: AppColors.sage))),
          ElevatedButton(
            onPressed: () {
              if (q.text.trim().isEmpty || a.text.trim().isEmpty) return;
              _addManualEntry(q.text.trim(), a.text.trim());
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.goldBright, foregroundColor: const Color(0xFF1B1206)),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
  }

  Widget _entriesTab() {
    if (_entries == null) return const Center(child: CircularProgressIndicator());
    if (_entries!.isEmpty) {
      return const Center(child: Text('لا توجد إجابات محفوظة بعد', style: TextStyle(color: AppColors.sage)));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _entries!.length,
      itemBuilder: (context, i) {
        final e = _entries![i];
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.panel, borderRadius: BorderRadius.circular(12)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(e.question, style: const TextStyle(color: AppColors.ivory, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(e.answer, style: const TextStyle(color: AppColors.sage, fontSize: 13)),
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  iconSize: 18,
                  color: AppColors.danger,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () async {
                    await FirestoreService.instance.deleteKbEntry(e.id);
                    _loadEntries();
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _unansweredTab() {
    if (_unanswered == null) return const Center(child: CircularProgressIndicator());
    if (_unanswered!.isEmpty) {
      return const Center(child: Text('لا توجد أسئلة بدون جواب', style: TextStyle(color: AppColors.sage)));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _unanswered!.length,
      itemBuilder: (context, i) {
        final q = _unanswered![i];
        final controller = TextEditingController();
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.panel, borderRadius: BorderRadius.circular(12)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(q.question, style: const TextStyle(color: AppColors.ivory, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              TextField(
                controller: controller,
                style: const TextStyle(color: AppColors.ivory, fontSize: 13),
                decoration: const InputDecoration(hintText: 'اكتب الجواب لإضافته لقاعدة المعرفة...', hintStyle: TextStyle(fontSize: 12)),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () async {
                      await FirestoreService.instance.dismissUnansweredQuestion(q.id);
                      _loadUnanswered();
                    },
                    child: const Text('تجاهل', style: TextStyle(color: AppColors.sage)),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      if (controller.text.trim().isEmpty) return;
                      _answerFromUnanswered(q, controller.text.trim());
                    },
                    style: ElevatedButton.styleFrom(backgroundColor: AppColors.goldBright, foregroundColor: const Color(0xFF1B1206)),
                    child: const Text('حفظ كجواب'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
