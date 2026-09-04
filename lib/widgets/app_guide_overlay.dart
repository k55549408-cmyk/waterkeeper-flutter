import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import '../services/pin_service.dart';
import '../services/chat_mode_service.dart';
import '../theme.dart';
import '../app_version.dart';
import 'app_toast.dart';
import 'daily_summary_dialog.dart';

/// يطابق appGuideOverlay بالأصل: نافذة فيها 3 تبويبات (دليل / المساعد /
/// البصمة)، تُفتح من زر عائم بالشاشة الرئيسية.
class AppGuideOverlay extends StatefulWidget {
  const AppGuideOverlay({super.key});

  @override
  State<AppGuideOverlay> createState() => _AppGuideOverlayState();
}

class _AppGuideOverlayState extends State<AppGuideOverlay>
    with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.panel2,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * .78,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 4, 0),
              child: Row(
                children: [
                  Expanded(
                    child: TabBar(
                      controller: _tab,
                      labelColor: AppColors.goldBright,
                      unselectedLabelColor: AppColors.sage,
                      indicatorColor: AppColors.goldBright,
                      tabs: const [
                        Tab(text: 'الدليل'),
                        Tab(text: 'المساعد'),
                        Tab(text: 'البصمة'),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: AppColors.sage),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(color: Colors.white12, height: 1),
            Expanded(
              child: TabBarView(
                controller: _tab,
                children: const [
                  _GuideTab(),
                  _ChatTab(),
                  _BiometricTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- تبويب الدليل ----------------
class _GuideTab extends StatelessWidget {
  const _GuideTab();

  static const _sections = [
    ('المنتجات', 'أضف منتجاتك وأنواعها (يجب نوع واحد على الأقل لكل منتج)، وحدد الكمية المتوفرة والباركود إن وجد.'),
    ('الزبون', 'اختر المنتجات وسجّل عملية بيع مباشرة، أو حوّلها لدين إذا لم يدفع الزبون فورًا.'),
    ('الديون', 'سجّل ديون الزبائن، وسدّدها كاملة أو جزئيًا لاحقًا، أو عدّل الأغراض المرتبطة بها.'),
    ('سجل المبيعات', 'راجع كل عمليات البيع السابقة مع التاريخ والتفاصيل.'),
    ('نسخة احتياطية', 'صدّر بياناتك أو استوردها لحماية سجل المتجر.'),
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ..._sections.map((s) => Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                title: Text(s.$1,
                    style: const TextStyle(color: AppColors.ivory, fontWeight: FontWeight.w700)),
                iconColor: AppColors.goldBright,
                collapsedIconColor: AppColors.sage,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                    child: Text(s.$2, style: const TextStyle(color: AppColors.sage, fontSize: 13)),
                  ),
                ],
              ),
            )),
        const SizedBox(height: 16),
        Center(
          child: Text(
            'الإصدار $kAppVersionName ($kAppBuildNumber)',
            style: const TextStyle(color: AppColors.sage, fontSize: 11),
          ),
        ),
      ],
          .toList(),
    );
  }
}

import '../services/super_assistant_service.dart';

// ---------------- تبويب المساعد (عادي / فائق) ----------------
class _ChatMessage {
  final String text;
  final bool fromUser;
  _ChatMessage(this.text, this.fromUser);
}

class _ChatTab extends StatefulWidget {
  const _ChatTab();

  @override
  State<_ChatTab> createState() => _ChatTabState();
}

class _ChatTabState extends State<_ChatTab> {
  ChatMode? _mode;
  bool _loadingMode = true;
  bool _sending = false;
  bool _checkingConnectivity = false;
  int? _quotaRemaining;
  int? _quotaLimit;
  final _messages = <_ChatMessage>[
    _ChatMessage(
        'مرحبًا! أنا مساعد التطبيق. اسألني عن أي قسم أو زر بالتطبيق.', false),
  ];
  final _input = TextEditingController();

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final m = await ChatModeService.instance.getMode();
    setState(() {
      _mode = m;
      _loadingMode = false;
    });
    if (m == ChatMode.superMode) _refreshQuota();
  }

  Future<void> _refreshQuota() async {
    final q = await SuperAssistantService.instance.remainingQuota();
    if (mounted && q != null) {
      setState(() {
        _quotaRemaining = q.remaining;
        _quotaLimit = q.limit;
      });
    }
  }

  Future<void> _chooseMode(ChatMode mode) async {
    if (mode == ChatMode.superMode) {
      setState(() => _checkingConnectivity = true);
      final ok = await SuperAssistantService.instance.checkConnectivity();
      if (!mounted) return;
      setState(() => _checkingConnectivity = false);
      if (!ok) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذّر الوصول للمساعد الفائق الآن — تحقق من الاتصال')),
          );
        }
        return;
      }
    }
    await ChatModeService.instance.setMode(mode);
    setState(() => _mode = mode);
    if (mode == ChatMode.superMode) _refreshQuota();
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() {
      _messages.add(_ChatMessage(text, true));
      _input.clear();
      _sending = true;
    });

    String reply;
    if (_mode == ChatMode.superMode) {
      final history = _messages
          .take(_messages.length - 1)
          .where((m) => m != _messages.first)
          .map((m) => {'role': m.fromUser ? 'user' : 'assistant', 'content': m.text})
          .toList();
      final answer = await SuperAssistantService.instance.ask(text, history);
      reply = answer ?? 'ما قدرت أوصل جواب دقيق حاليًا — جرّب لاحقًا أو بالمساعد العادي.';
      _refreshQuota();
    } else {
      reply = 'لا توجد إجابة مطابقة بقاعدة المعرفة المحلية بعد.';
    }

    if (!mounted) return;
    setState(() {
      _messages.add(_ChatMessage(reply, false));
      _sending = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingMode) {
      return const Center(child: CircularProgressIndicator());
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Row(
            children: [
              const Expanded(
                child: Text('تُمسح هذه المحادثة تلقائيًا بعد 12 ساعة',
                    style: TextStyle(color: AppColors.sage, fontSize: 11)),
              ),
              if (_mode != null)
                TextButton.icon(
                  onPressed: () => setState(() => _mode = null),
                  icon: const Icon(Icons.sync_alt, size: 14, color: AppColors.goldBright),
                  label: Text(
                    _mode == ChatMode.superMode ? '⚡ الفائق' : '◦ العادي',
                    style: const TextStyle(color: AppColors.goldBright, fontSize: 12),
                  ),
                ),
            ],
          ),
        ),
        if (_mode == ChatMode.superMode) _quotaBadge(),
        if (_mode != null)
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextButton.icon(
                onPressed: () => showDialog(
                  context: context,
                  builder: (_) => const DailySummaryDialog(),
                ),
                icon: const Icon(Icons.summarize_outlined, size: 15, color: AppColors.goldBright),
                label: const Text('الملخص اليومي', style: TextStyle(color: AppColors.goldBright, fontSize: 12)),
              ),
            ),
          ),
        Expanded(
          child: _mode == null ? _modeSelectBubble() : _messagesList(),
        ),
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  enabled: _mode != null,
                  style: const TextStyle(color: AppColors.ivory, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'اكتب سؤالك...',
                    hintStyle: const TextStyle(color: Colors.white38),
                    filled: true,
                    fillColor: AppColors.panel,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999), borderSide: BorderSide.none),
                  ),
                ),
              ),
              IconButton(
                onPressed: _mode == null || _sending ? null : _send,
                icon: _sending
                    ? const SizedBox(
                        width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.send, color: AppColors.goldBright),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _quotaBadge() {
    // مطابقة لشارة الحصة اليومية بالأصل — تُخفى بدون اتصال أو بدون خادم فعلي
    // مربوط (fail-open، بدون تعطيل الاستخدام).
    if (_quotaRemaining == null || _quotaLimit == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.gold.withOpacity(.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.gold),
      ),
      child: Text('الأسئلة الذكية المتبقية اليوم: $_quotaRemaining من $_quotaLimit',
          style: const TextStyle(color: AppColors.goldBright, fontSize: 11)),
    );
  }

  Widget _modeSelectBubble() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('اختر نوع المساعد قبل ما تسأل:',
                style: TextStyle(color: AppColors.ivory)),
            const SizedBox(height: 14),
            if (_checkingConnectivity)
              const Padding(
                padding: EdgeInsets.only(bottom: 10),
                child: Text('جاري التحقق من الاتصال...',
                    style: TextStyle(color: AppColors.sage, fontSize: 12)),
              ),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: [
                OutlinedButton(
                  onPressed: _checkingConnectivity ? null : () => _chooseMode(ChatMode.basic),
                  style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.ivory,
                      side: const BorderSide(color: AppColors.gold)),
                  child: const Text('المساعد العادي'),
                ),
                ElevatedButton(
                  onPressed: _checkingConnectivity ? null : () => _chooseMode(ChatMode.superMode),
                  style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.goldBright,
                      foregroundColor: const Color(0xFF1B1206)),
                  child: const Text('المساعد الفائق'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _messagesList() {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      itemCount: _messages.length,
      itemBuilder: (context, i) {
        final m = _messages[i];
        return Align(
          alignment: m.fromUser ? Alignment.centerLeft : Alignment.centerRight,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            constraints: const BoxConstraints(maxWidth: 260),
            decoration: BoxDecoration(
              color: m.fromUser ? AppColors.goldBright.withOpacity(.15) : AppColors.panel,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(m.text, style: const TextStyle(color: AppColors.ivory, fontSize: 13)),
          ),
        );
      },
    );
  }
}

// ---------------- تبويب البصمة ----------------
class _BiometricTab extends StatefulWidget {
  const _BiometricTab();

  @override
  State<_BiometricTab> createState() => _BiometricTabState();
}

class _BiometricTabState extends State<_BiometricTab> {
  bool _available = false;
  bool _enabled = false;
  bool _loading = true;
  final _localAuth = LocalAuthentication();

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    bool available = false;
    try {
      available = await _localAuth.canCheckBiometrics;
    } catch (_) {}
    final enabled = await PinService.instance.isBiometricEnabled();
    setState(() {
      _available = available;
      _enabled = enabled;
      _loading = false;
    });
  }

  Future<void> _enable() async {
    try {
      final ok = await _localAuth.authenticate(
        localizedReason: 'تفعيل الدخول بالبصمة إلى المتجر الافتراضي',
      );
      if (ok) {
        await PinService.instance.setBiometricEnabled(true);
        setState(() => _enabled = true);
      }
    } catch (e) {
      // كانت الأخطاء تُبلع بصمت هون، فكان الزر يبين وكأنه "ما بيتفاعل".
      // منعرض السبب الحقيقي للعميل (عادة: الجهاز نفسه رافض المصادقة أو ماعندوش
      // بصمة مسجّلة بإعدادات النظام) بدل ما نسكت.
      if (mounted) {
        AppToast.show(context, 'تعذّر تفعيل البصمة: ${e.toString()}');
      }
    }
  }

  Future<void> _disable() async {
    await PinService.instance.setBiometricEnabled(false);
    setState(() => _enabled = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.fingerprint, size: 48, color: AppColors.goldBright),
          const SizedBox(height: 14),
          Text(
            _enabled ? 'الدخول بالبصمة مفعّل' : 'الدخول بالبصمة غير مفعّل',
            style: const TextStyle(color: AppColors.ivory, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          if (!_available)
            const Text('جهازك لا يدعم البصمة أو لم تُفعَّل من إعدادات النظام.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.sage, fontSize: 12)),
          const SizedBox(height: 20),
          if (_available)
            ElevatedButton(
              onPressed: _enabled ? _disable : _enable,
              style: ElevatedButton.styleFrom(
                backgroundColor: _enabled ? AppColors.danger : AppColors.goldBright,
                foregroundColor: _enabled ? AppColors.ivory : const Color(0xFF1B1206),
              ),
              child: Text(_enabled ? 'تعطيل البصمة' : 'تفعيل البصمة'),
            ),
        ],
      ),
    );
  }
}
