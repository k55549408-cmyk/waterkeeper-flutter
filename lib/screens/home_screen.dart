import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme.dart';
import '../widgets/crest_icon.dart';
import '../widgets/app_icons.dart';
import '../widgets/app_guide_overlay.dart';
import '../services/issues_watcher_service.dart';
import 'my_issues_screen.dart';
import '../services/subscription_service.dart';
import '../services/realtime_status_service.dart';
import 'admin_password_screen.dart';
import 'products_screen.dart';
import 'customer_screen.dart';
import 'debts_screen.dart';
import 'sales_screen.dart';
import 'name_screen.dart';
import '../widgets/backup_dialog.dart';
import '../widgets/daily_summary_dialog.dart';
import '../services/local_store_service.dart';
import '../services/store_directory_service.dart';


class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int? _daysLeft;
  String? _userName;
  bool _showVerifiedBadge = false;
  int _nameChanges = 0;

  @override
  void initState() {
    super.initState();
    _loadExpiry();
    _loadUserName();
    _loadVerified();
    StoreDirectoryService.instance.pushToDirectory();
    // مراقب بلاغات الحساب (نقطة "رد جديد" على زر الإبلاغ) — مشترك مع شاشة
    // "بلاغاتي"، وآمن للنداء أكتر من مرة.
    IssuesWatcher.instance.start();
    // يعادل تحديث updateExpiryCountdown()/updateVerifiedBadge() بالـ PWA فور
    // وصول أي تحديث فوري من لوحة تحكم المطوّر أثناء وجود العميل على الرئيسية.
    RealtimeStatusService.instance.statusTick.addListener(_onStatusChanged);
  }

  @override
  void dispose() {
    RealtimeStatusService.instance.statusTick.removeListener(_onStatusChanged);
    super.dispose();
  }

  void _onStatusChanged() {
    _loadExpiry();
    _loadVerified();
    StoreDirectoryService.instance.pushToDirectory();
  }

  Future<void> _loadVerified() async {
    final show = await SubscriptionService.instance.shouldShowVerifiedBadge();
    if (mounted) setState(() => _showVerifiedBadge = show);
  }

  Future<void> _loadExpiry() async {
    final expiry = await SubscriptionService.instance.getExpiryDate();
    final msLeft = expiry.difference(DateTime.now()).inMilliseconds;
    final days = (msLeft / (1000 * 60 * 60 * 24)).ceil();
    if (mounted) setState(() => _daysLeft = days);
  }

  Future<void> _loadUserName() async {
    final name = await LocalStoreService.instance.getString(StorageKeys.username);
    final raw = await LocalStoreService.instance.getString(StorageKeys.nameChangeCount);
    final count = int.tryParse(raw ?? '0') ?? 0;
    if (mounted) {
      setState(() {
        _userName = name;
        _nameChanges = count;
      });
    }
  }

  /// يفتح تعديل الاسم (فقط إذا لسا في تغييرات متبقية)، وبعد الرجوع بيعيد
  /// قراءة الاسم والعدّاد فورًا: الاسم الجديد بيبين مباشرة، وإذا كان هاد
  /// آخر تغيير مسموح بيختفي القلم.
  Future<void> _openNameEditor() async {
    if (_nameChanges >= NameScreen.maxChanges) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const NameScreen(editMode: true)),
    );
    await _loadUserName();
  }

  String _countdownText(int daysLeft) {
    if (daysLeft <= 0) return 'انتهت الصلاحية';
    if (daysLeft == 1) return 'باقي يوم واحد';
    if (daysLeft == 2) return 'باقي يومان';
    if (daysLeft <= 10) return 'باقي $daysLeft أيام';
    return 'باقي $daysLeft يومًا';
  }

  @override
  Widget build(BuildContext context) {
    final gridTiles = <_HomeTile>[
      _HomeTile('المنتجات', (c) => AppIcon(AppIcon.products, color: c), () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const ProductsScreen()),
        );
      }),
      _HomeTile('الزبون', (c) => CustomerIcon(color: c), () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const CustomerScreen()),
        );
      }),
      _HomeTile('الديون', (c) => DebtsIcon(color: c), () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const DebtsScreen()),
        );
      }),
      _HomeTile('سجل المبيعات', (c) => SalesIcon(color: c), () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const SalesScreen()),
        );
      }),
    ];
    final backupTile = _HomeTile('نسخة احتياطية', (c) => BackupIcon(color: c), () {
      showDialog(context: context, builder: (_) => const BackupDialog());
    });
    final summaryTile = _HomeTile('الملخص', (c) => Icon(Icons.summarize_outlined, color: c, size: 24), () {
      showDialog(context: context, builder: (_) => const DailySummaryDialog());
    });

    return LuxuryBackground(
      child: Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 60, 20, 40),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      ValueListenableBuilder<bool>(
                        valueListenable: IssuesWatcher.instance.hasUnread,
                        builder: (context, unread, _) => _TopIconButton(
                          iconBuilder: (c) => ChatIcon(color: c),
                          tooltip: unread
                              ? 'لديك رد جديد من المطوّر'
                              : 'محادثة مع المطوّر',
                          badge: unread,
                          // يفتح المحادثة مع المطوّر مباشرة.
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                                builder: (_) => const MyIssuesScreen()),
                          ),
                        ),
                      ),
                      const GlassCircle(
                        size: 64,
                        child: CrestIcon.gold(size: 52, showRing: false),
                      ),
                      _TopIconButton(
                        iconBuilder: (c) => HelpIcon(color: c),
                        tooltip: 'دليل استخدام التطبيق',
                        onTap: () => showDialog(
                          context: context,
                          builder: (_) => const AppGuideOverlay(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'المتجر الافتراضي',
                      maxLines: 1,
                      style: GoogleFonts.amiri(
                        fontSize: 34,
                        fontWeight: FontWeight.w700,
                        color: AppColors.ivory,
                        letterSpacing: .5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const LuxuryDivider(),
                  const SizedBox(height: 28),
                  // صفّ ثالث تحت الشبكة مباشرة: بلاطة "الملخص" بعرض عمود
                  // واحد تحت بلاطة "الديون" (يمين، لأنو أول عنصر بصف RTL
                  // بيوقع يمين)، وبلاطة "نسخة احتياطية" تحت بلاطة "سجل
                  // المبيعات" (يسار، آخر عنصر بصف RTL بيوقع يسار).
                  LayoutBuilder(builder: (context, constraints) {
                    const gap = 16.0;
                    final tileWidth = (constraints.maxWidth - gap) / 2;
                    return Column(
                      children: [
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisSpacing: gap,
                            crossAxisSpacing: gap,
                            childAspectRatio: 1,
                          ),
                          itemCount: gridTiles.length,
                          itemBuilder: (context, i) => _TileWidget(tile: gridTiles[i]),
                        ),
                        const SizedBox(height: gap),
                        Row(
                          children: [
                            SizedBox(
                              width: tileWidth,
                              child: _RectTileWidget(tile: summaryTile),
                            ),
                            const SizedBox(width: gap),
                            SizedBox(
                              width: tileWidth,
                              child: _RectTileWidget(tile: backupTile),
                            ),
                          ],
                        ),
                      ],
                    );
                  }),
                  const SizedBox(height: 30),
                  const Text('صمم بواسطة',
                      style: TextStyle(color: AppColors.sage, fontSize: 11)),
                  const SizedBox(height: 20),
                  Image.asset('assets/images/name-signature.png', height: 46),
                ],
              ),
            ),
            // ملاحظة: هذا الـ Positioned لازم يكون آخر عنصر بالـ Stack (بعد
            // SingleChildScrollView) وليس قبله — لأن ترتيب أبناء الـ Stack
            // بفلاتر يحدد أولوية استقبال اللمس (آخر عنصر = فوق الكل عمليًا).
            // لو حطيناه قبل الـ ScrollView، منطقة اللمس الخاصة بالتمرير كانت
            // "تبلع" أي ضغط مطوّل على شارة عداد الاشتراك فما توصل الإيماءة
            // أصلًا لعداد الاشتراك، فما تفتح لوحة تحكم المطوّر أبدًا.
            Positioned(
              top: 12,
              right: 12,
              left: 12,
              child: LayoutBuilder(builder: (context, box) {
                final hasDays = _daysLeft != null;
                final hasName = _userName != null && _userName!.isNotEmpty;
                final canEdit = _nameChanges < NameScreen.maxChanges;
                final daysText = hasDays ? _countdownText(_daysLeft!) : '';
                // الكبسولتين دائمًا بنفس العرض والارتفاع بالضبط: عرض الأعرض
                // فيهن (حسب محتواها)، بحد أقصى نص الشاشة ناقص فراغ بينهن.
                final w = _Pill.matchedWidth(
                  maxWidth: (box.maxWidth - 10) / 2,
                  contents: [
                    if (hasDays) _Pill.countdownWidth(context, daysText),
                    if (hasName)
                      _Pill.nameWidth(context, _userName!,
                          verified: _showVerifiedBadge, canEdit: canEdit),
                  ],
                );
                return Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    if (hasDays)
                      _CountdownBadge(daysLeft: _daysLeft!, text: daysText, width: w)
                    else
                      const SizedBox(),
                    if (hasName)
                      _UserBadge(
                        name: _userName!,
                        verified: _showVerifiedBadge,
                        canEdit: canEdit,
                        onEdit: _openNameEditor,
                        width: w,
                      )
                    else
                      const SizedBox(),
                  ],
                );
              }),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

/// زر دائري أعلى الشاشة (دردشة/مساعدة): فحمي ممتلئ وأيقونة بيضاء، بحجم
/// لمس 48 (الحد الأدنى المريح).
class _TopIconButton extends StatelessWidget {
  final Widget Function(Color) iconBuilder;
  final String tooltip;
  final VoidCallback onTap;
  /// نقطة تنبيه صغيرة على زاوية الزر (مثلًا: رد جديد من المطوّر).
  final bool badge;
  const _TopIconButton({
    required this.iconBuilder,
    required this.tooltip,
    required this.onTap,
    this.badge = false,
  });

  @override
  Widget build(BuildContext context) {
    final button = Tooltip(
      message: tooltip,
      child: GlassCircle(
        size: 48,
        color: AppColors.charcoal,
        borderWidth: 0,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            splashColor: Colors.white.withOpacity(.2),
            child: SizedBox(
              width: 48,
              height: 48,
              child: Center(child: iconBuilder(Colors.white)),
            ),
          ),
        ),
      ),
    );
    if (!badge) return button;
    return SizedBox(
      width: 48,
      height: 48,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          button,
          Positioned(
            top: 2,
            right: 2,
            child: IgnorePointer(
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  color: AppColors.teal,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HomeTile {
  final String title;
  final Widget Function(Color color) icon;
  final VoidCallback onTap;
  _HomeTile(this.title, this.icon, this.onTap);
}

/// شارة أيام الاشتراك المتبقية — ضغط مطوّل فقط (ثانيتين) يفتح لوحة تحكم
/// المطوّر المخفية. لا يوجد أي إجراء للضغطة العادية.
/// أبيض + نص فحمي دائمًا. قاربت على الانتهاء (≤3 أيام): نفس الشكل، لكن الساعة
/// الفحمية عقاربها تدور بسرعة (تنبيه خفيف بدون تغيير اللون أو المقاسات).
class _CountdownBadge extends StatelessWidget {
  final int daysLeft;
  final String text;
  final double? width;
  const _CountdownBadge({required this.daysLeft, required this.text, this.width});

  @override
  Widget build(BuildContext context) {
    final low = daysLeft <= 3;
    const fg = AppColors.charcoal;
    return GestureDetector(
      onLongPress: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const AdminPasswordScreen()),
      ),
      child: _Pill(
        width: width,
        children: [
          if (low)
            const _SpinningClock(size: _Pill.iconSize, color: fg)
          else
            const Icon(Icons.access_time_rounded, size: _Pill.iconSize, color: fg),
          const SizedBox(width: _Pill.gap),
          Text(text, maxLines: 1, style: _Pill.textStyle(fg)),
        ],
      ),
    );
  }
}

/// ساعة صغيرة بنفس حجم أيقونة الكبسولة، عقربها الطويل يدور بسرعة والقصير أبطأ.
/// معزولة بـ RepaintBoundary: الرسم يتحدّث لهالمربع الصغير فقط ولا يلمس باقي الشاشة.
class _SpinningClock extends StatefulWidget {
  final double size;
  final Color color;
  const _SpinningClock({required this.size, required this.color});

  @override
  State<_SpinningClock> createState() => _SpinningClockState();
}

class _SpinningClockState extends State<_SpinningClock> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) => CustomPaint(painter: _ClockPainter(_c.value, widget.color)),
        ),
      ),
    );
  }
}

class _ClockPainter extends CustomPainter {
  final double t; // 0..1 دورة كاملة للعقرب الطويل
  final Color color;
  _ClockPainter(this.t, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2 - 0.9;
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, p);
    Offset tip(double turns, double len) {
      final a = turns * 2 * 3.141592653589793 - 3.141592653589793 / 2;
      return c + Offset(len * _cos(a), len * _sin(a));
    }

    canvas.drawLine(c, tip(t, r * 0.78), p); // الطويل: دورة كل 1.5 ثانية
    canvas.drawLine(c, tip(t / 12, r * 0.5), p); // القصير: أبطأ 12 مرة
  }

  static double _cos(double a) => math.cos(a);
  static double _sin(double a) => math.sin(a);

  @override
  bool shouldRepaint(_ClockPainter old) => old.t != t || old.color != color;
}

/// كبسولة موحّدة لشارتَي الرئيسية (عداد الاشتراك + الاسم): نفس الارتفاع،
/// نفس العرض، نفس الإطار، نفس حجم الخط والأيقونات — سواء في توثيق أو لا،
/// وسواء في قلم أو لا. أي تعديل بالمقاسات بيصير هون مرة وحدة.
class _Pill extends StatelessWidget {
  static const double height = 34;
  static const double border = 1.2;
  static const double innerHeight = height - border * 2;
  static const double hPad = 12;
  static const double iconSize = 14;
  static const double gap = 5;
  static const double editWidth = 30;
  static const double editEndPad = 4;
  static TextStyle textStyle(Color c) =>
      TextStyle(color: c, fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.1);

  /// عرض نص بنفس ستايل الكبسولة (مع تكبير الخط من إعدادات الموبايل).
  static double _textW(BuildContext context, String t) {
    final tp = TextPainter(
      text: TextSpan(
          text: t,
          style: DefaultTextStyle.of(context).style.merge(textStyle(AppColors.charcoal))),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    return tp.width;
  }

  static double countdownWidth(BuildContext context, String text) =>
      border * 2 + hPad * 2 + iconSize + gap + _textW(context, text);

  static double nameWidth(BuildContext context, String name,
          {required bool verified, required bool canEdit}) =>
      border * 2 +
      hPad +
      (verified ? iconSize + gap : 0) +
      _textW(context, name) +
      (canEdit ? editWidth + editEndPad : hPad);

  /// العرض الموحّد: الأعرض بين الاتنين، بحد أقصى maxWidth.
  static double matchedWidth(
      {required double maxWidth, required List<double> contents}) {
    if (contents.isEmpty) return maxWidth;
    final widest = contents.reduce((a, b) => a > b ? a : b).ceilToDouble() + 1;
    return widest < maxWidth ? widest : maxWidth;
  }

  final List<Widget> children;
  final bool filled;
  final double? width;
  final double endPad;
  const _Pill({
    required this.children,
    this.filled = false,
    this.endPad = hPad,
    this.width,
  });

  @override
  Widget build(BuildContext context) {
    return GoldGradientBorder(
      radius: 999,
      width: border,
      borderColor: AppColors.charcoal,
      innerColor: filled ? AppColors.charcoal : AppColors.panel,
      child: SizedBox(
        height: innerHeight,
        width: width == null ? null : width! - border * 2,
        child: Padding(
          padding: EdgeInsetsDirectional.only(start: hPad, end: endPad),
          child: Row(
            mainAxisSize: width == null ? MainAxisSize.min : MainAxisSize.max,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: children,
          ),
        ),
      ),
    );
  }
}

/// شارة المستخدم: شارة توثيق (تظهر فقط لو الاشتراك ساري وغير ملغى التوثيق
/// يدويًا) + اسم المستخدم + قلم تعديل. القلم بيختفي نهائيًا (ولا بتفتح
/// شاشة التعديل) بعد استهلاك التغييرات المسموحة.
class _UserBadge extends StatelessWidget {
  final String name;
  final bool verified;
  final bool canEdit;
  final VoidCallback onEdit;
  final double? width;
  const _UserBadge({
    required this.name,
    required this.verified,
    required this.canEdit,
    required this.onEdit,
    this.width,
  });

  @override
  Widget build(BuildContext context) {
    return _Pill(
      width: width,
      endPad: canEdit ? _Pill.editEndPad : _Pill.hPad,
      children: [
        if (verified) ...[
          Tooltip(
            message: 'الاشتراك مفعّل',
            // نزلنا الشارة ذرة (1.5 بكسل) عن وضعها السابق.
            child: Transform.translate(
              offset: const Offset(0, kBadgeLift + 1.5),
              child: const Icon(Icons.verified_rounded,
                  size: _Pill.iconSize, color: AppColors.charcoal),
            ),
          ),
          const SizedBox(width: _Pill.gap),
        ],
        // الاسم الأطول من المساحة (أسماء قديمة) بيتقطّع بـ "…".
        Flexible(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: _Pill.textStyle(AppColors.charcoal),
          ),
        ),
        if (canEdit)
          InkWell(
            customBorder: const CircleBorder(),
            onTap: onEdit,
            child: const SizedBox(
              width: _Pill.editWidth,
              height: _Pill.innerHeight,
              child: Center(child: EditIcon(size: 14, color: AppColors.charcoal)),
            ),
          ),
      ],
    );
  }
}

/// بلاطة رئيسية: تركوازي غامق مسطّح بظل سفلي صلب، نص وأيقونة بيضاء.
class _TealTile extends StatelessWidget {
  final _HomeTile tile;
  final double radius;
  final Widget Function(Widget icon, Widget label) layout;
  const _TealTile({required this.tile, required this.radius, required this.layout});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.teal,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: const [BoxShadow(color: AppColors.tealDeep, offset: Offset(0, 5))],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(radius),
        child: InkWell(
          borderRadius: BorderRadius.circular(radius),
          onTap: () {
            HapticFeedback.selectionClick();
            tile.onTap();
          },
          splashColor: Colors.white.withOpacity(.2),
          highlightColor: Colors.white.withOpacity(.08),
          child: layout(
            tile.icon(Colors.white),
            Text(
              tile.title,
              style: AppFonts.tajawal(fontSize: 14, fontWeight: FontWeight.w700, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

class _RectTileWidget extends StatelessWidget {
  final _HomeTile tile;
  const _RectTileWidget({required this.tile});

  @override
  Widget build(BuildContext context) {
    return _TealTile(
      tile: tile,
      radius: 18,
      layout: (icon, label) => Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [icon, const SizedBox(width: 12), label],
        ),
      ),
    );
  }
}

class _TileWidget extends StatelessWidget {
  final _HomeTile tile;
  const _TileWidget({required this.tile});

  @override
  Widget build(BuildContext context) {
    return _TealTile(
      tile: tile,
      radius: 20,
      layout: (icon, label) => Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [icon, const SizedBox(height: 14), label],
        ),
      ),
    );
  }
}
