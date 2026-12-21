import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/issue.dart';
import '../services/firestore_service.dart';
import '../services/subscription_service.dart';
import '../theme.dart';
import '../widgets/chat_thread.dart';
import '../services/issue_service.dart';
import '../services/sound_service.dart';
import '../services/issues_watcher_service.dart';
import 'assistant_screen.dart';

/// يطابق myIssuesScreen بالأصل: بلاغات هذا الجهاز مع ردود المتجر.
/// فيها تبويبين فوق: "المطوّر" (المحادثة) و"المساعد" (مساعد المتجر الذكي).
class MyIssuesScreen extends StatefulWidget {
  const MyIssuesScreen({super.key});

  @override
  State<MyIssuesScreen> createState() => _MyIssuesScreenState();
}

class _MyIssuesScreenState extends State<MyIssuesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _assistantKey = GlobalKey<AssistantPanelState>();
  List<Issue>? _issues;
  final _ctrl = TextEditingController();
  bool _sending = false;
  bool _blocked = false;
  String? _sendError;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this)
      ..addListener(() {
        // لتحديث العنوان الفرعي وزر الحذف عند تبديل التبويب.
        if (mounted) setState(() {});
      });
    // القائمة من المراقب الفوري المشترك: بتفتح فورًا من آخر قيمة (بدون قراءة
    // جديدة) وبتتحدّث لحالها لما يرد المطوّر أو تنرسل رسالة جديدة.
    final watcher = IssuesWatcher.instance;
    _issues = watcher.issues.value;
    watcher.issues.addListener(_onIssues);
    watcher.setViewing(true);
    watcher.start();
    IssueService.instance.isBlocked().then((b) {
      if (mounted && b) setState(() => _blocked = true);
    });
  }

  void _onIssues() {
    if (mounted) setState(() => _issues = IssuesWatcher.instance.issues.value);
  }

  @override
  void dispose() {
    IssuesWatcher.instance.issues.removeListener(_onIssues);
    IssuesWatcher.instance.setViewing(false);
    _tabs.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    if (text.isEmpty || _sending || _blocked) return;
    SoundService.instance.click();
    setState(() {
      _sending = true;
      _sendError = null;
    });
    final r = await IssueService.instance.send(text);
    if (!mounted) return;
    if (r.ok) {
      // المحادثة بتتحدّث لحالها من المراقب (الرسالة الجديدة بتظهر فورًا).
      _ctrl.clear();
      setState(() => _sending = false);
    } else {
      setState(() {
        _sending = false;
        _sendError = r.error;
      });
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
    return ColoredBox(
      color: AppColors.chatBg,
      child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: AppColors.charcoal,
        foregroundColor: Colors.white,
        systemOverlayStyle: SystemUiOverlayStyle.light,
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.teal,
                border: Border.all(color: Colors.white.withOpacity(.25), width: 1.2),
              ),
              // تبويب المساعد الذكي: أيقونة روبوت بدل سماعة الدعم.
              child: Icon(
                  _tabs.index == 1
                      ? Icons.smart_toy_rounded
                      : Icons.support_agent_rounded,
                  color: Colors.white,
                  size: 21),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_tabs.index == 0 ? 'بلاغاتي' : 'مساعد المتجر',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  Text(_tabs.index == 0 ? 'محادثتك مع المطوّر' : 'مساعدك الذكي',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 11, color: AppColors.line)),
                ],
              ),
            ),
          ],
        ),
        // الأزرار (actions) بتظهر على يسار الشريط بالاتجاه العربي (RTL).
        // زر حذف المحادثات خاص بتبويب المطوّر فقط.
        actions: [
          if (_tabs.index == 1)
            IconButton(
              tooltip: 'مسح المحادثة',
              onPressed: () => _assistantKey.currentState?.clearChat(),
              icon: const Icon(Icons.delete_outline_rounded, color: Colors.white),
            ),
          if (_tabs.index == 0)
            IconButton(
              tooltip: 'حذف كل المحادثات',
              onPressed: (_issues == null || _issues!.isEmpty) ? null : _confirmDeleteAll,
              icon: Icon(
                Icons.delete_outline_rounded,
                color: (_issues == null || _issues!.isEmpty)
                    ? Colors.white.withOpacity(.35)
                    : Colors.white,
              ),
            ),
        ],
        // نافذتين فوق: المطوّر | المساعد.
        bottom: TabBar(
          controller: _tabs,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white.withOpacity(.55),
          labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          unselectedLabelStyle:
              const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          dividerColor: Colors.transparent,
          tabs: const [
            Tab(
              height: 44,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.support_agent_rounded, size: 19),
                  SizedBox(width: 6),
                  Text('المطوّر'),
                ],
              ),
            ),
            Tab(
              height: 44,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.auto_awesome_outlined, size: 19),
                  SizedBox(width: 6),
                  Text('المساعد'),
                ],
              ),
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          // التبويب 1: المحادثة مع المطوّر (متل ما كانت).
          Column(
            children: [
              Expanded(
                child: Stack(
                  children: [
                    const Positioned.fill(child: _ChatWallpaper()),
                    Positioned.fill(
                      child: _issues == null
                          ? const Center(child: CircularProgressIndicator(color: Colors.white))
                          : _issues!.isEmpty
                              ? const Center(
                                  child: Text('لا توجد بلاغات مرسلة بعد',
                                      style: TextStyle(color: AppColors.line)))
                              : _thread(),
                    ),
                  ],
                ),
              ),
              _composer(),
            ],
          ),
          // التبويب 2: مساعد المتجر (على نفس خلفية المحادثة).
          Stack(
            children: [
              const Positioned.fill(child: _ChatWallpaper()),
              Positioned.fill(child: AssistantPanel(key: _assistantKey)),
            ],
          ),
        ],
      ),
    ),
    );
  }

  /// كل بلاغات هالحساب كمحادثة وحدة متصلة: الأقدم فوق والأحدث تحت، وشارة
  /// التاريخ مرة وحدة بس لكل يوم. القائمة معكوسة (reverse) حتى تفتح دايمًا
  /// على آخر رسالة وتنزل الرسائل الجديدة تحت.
  Widget _thread() {
    final msgs = ChatThread.messagesFromIssues(_issues!);
    final widgets =
        ChatThread.build(context, msgs, otherLabel: 'المطوّر', showTicks: true);
    final waiting = msgs.isNotEmpty && msgs.last.fromUser;
    if (waiting) {
      widgets.add(const Align(
        alignment: Alignment.centerRight,
        child: Padding(
          padding: EdgeInsets.only(top: 8, right: 6),
          child: Text('بانتظار الرد...',
              style: TextStyle(color: AppColors.line, fontSize: 11.5)),
        ),
      ));
    }
    return ListView(
      reverse: true,
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
      children: widgets.reversed.toList(),
    );
  }

  /// شريط كتابة حقيقي بشكل واتساب: بتكتب البلاغ مباشرة وبتضغط إرسال، بدون
  /// نافذة منبثقة. نفس الحد اليومي وفحص الإيقاف يلي بنافذة الإبلاغ.
  Widget _composer() {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
        color: AppColors.charcoal,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_sendError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 6, right: 6, left: 6),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(_sendError!,
                      style: const TextStyle(color: Colors.white, fontSize: 12)),
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 46),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: AppColors.chatBg,
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: TextField(
                      controller: _ctrl,
                      cursorColor: Colors.white,
                      enabled: !_blocked,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: 500,
                      textInputAction: TextInputAction.newline,
                      style: const TextStyle(
                          color: Colors.white, fontSize: 14.5, height: 1.4),
                      onChanged: (_) {
                        if (_sendError != null) setState(() => _sendError = null);
                      },
                      decoration: InputDecoration(
                        filled: false,
                        fillColor: Colors.transparent,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        isDense: true,
                        counterText: '',
                        contentPadding: const EdgeInsets.symmetric(vertical: 14),
                        hintText: _blocked
                            ? 'إرسال البلاغات متوقف لهذا الحساب'
                            : 'اكتب بلاغًا جديدًا...',
                        hintStyle: TextStyle(
                            color: Colors.white.withOpacity(.5), fontSize: 14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: _send,
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _blocked ? AppColors.goldDeep : AppColors.teal,
                    ),
                    child: _sending
                        ? const Padding(
                            padding: EdgeInsets.all(13),
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.send_rounded,
                            color: Colors.white, size: 21),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// خلفية المحادثة: نقوش خفيفة (قطرات وحلقات وعلامات +) بالأبيض الشفاف على الأسود الفحمي مثل واتساب.
class _ChatWallpaper extends StatelessWidget {
  const _ChatWallpaper();

  @override
  Widget build(BuildContext context) =>
      const IgnorePointer(child: CustomPaint(painter: _WallpaperPainter()));
}

class _WallpaperPainter extends CustomPainter {
  const _WallpaperPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = Colors.white.withOpacity(.08);
    const step = 56.0;
    var row = 0;
    for (double y = 20; y < size.height + step; y += step, row++) {
      final shift = row.isEven ? 0.0 : step / 2;
      var col = 0;
      for (double x = 20 + shift; x < size.width + step; x += step, col++) {
        final c = Offset(x, y);
        switch ((row + col) % 3) {
          case 0: // قطرة
            final p = Path()
              ..moveTo(c.dx, c.dy - 9)
              ..quadraticBezierTo(c.dx + 8, c.dy + 2, c.dx, c.dy + 8)
              ..quadraticBezierTo(c.dx - 8, c.dy + 2, c.dx, c.dy - 9);
            canvas.drawPath(p, paint);
            break;
          case 1: // حلقة
            canvas.drawCircle(c, 5, paint);
            break;
          default: // نجمة صغيرة
            canvas.drawLine(c.translate(-5, 0), c.translate(5, 0), paint);
            canvas.drawLine(c.translate(0, -5), c.translate(0, 5), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WallpaperPainter old) => false;
}
