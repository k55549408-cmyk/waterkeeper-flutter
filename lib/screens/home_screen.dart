import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme.dart';
import '../widgets/crest_icon.dart';
import '../widgets/app_icons.dart';
import '../widgets/app_guide_overlay.dart';
import '../widgets/report_issue_dialog.dart';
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
    if (mounted) setState(() => _userName = name);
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
                              : 'الإبلاغ عن مشكلة',
                          badge: unread,
                          // لو في رد جديد نروح مباشرة للمحادثة بدل ما نمر بالنافذة.
                          onTap: () => unread
                              ? Navigator.of(context).push(
                                  MaterialPageRoute(
                                      builder: (_) => const MyIssuesScreen()),
                                )
                              : showDialog(
                                  context: context,
                                  builder: (_) => const ReportIssueDialog(),
                                ),
                        ),
                      ),
                      const SizedBox(
                        width: 64,
                        height: 64,
                        child: Center(child: CrestIcon.drop(size: 44)),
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
                  Text(
                    'المتجر الافتراضي',
                    style: GoogleFonts.amiri(
                      fontSize: 34,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ivory,
                      letterSpacing: .5,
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
                      style: TextStyle(color: AppColors.charcoal, fontSize: 11)),
                  const SizedBox(height: 20),
                  Image.asset('assets/images/name-signature.png',
                      height: 46,
                      color: AppColors.charcoal,
                      colorBlendMode: BlendMode.srcIn),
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
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (_daysLeft != null) _CountdownBadge(daysLeft: _daysLeft!, text: _countdownText(_daysLeft!)),
                  if (_userName != null && _userName!.isNotEmpty)
                    _UserBadge(name: _userName!, verified: _showVerifiedBadge)
                  else
                    const SizedBox(),
                ],
              ),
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
/// عادية: أبيض + نص فحمي. قاربت على الانتهاء (≤3 أيام): فحمي ممتلئ + نص أبيض.
class _CountdownBadge extends StatelessWidget {
  final int daysLeft;
  final String text;
  const _CountdownBadge({required this.daysLeft, required this.text});

  @override
  Widget build(BuildContext context) {
    final low = daysLeft <= 3;
    final fg = low ? Colors.white : AppColors.charcoal;
    return GestureDetector(
      onLongPress: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const AdminPasswordScreen()),
      ),
      child: GoldGradientBorder(
        radius: 999,
        width: 1.2,
        borderColor: AppColors.charcoal,
        innerColor: low ? AppColors.charcoal : AppColors.panel,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.access_time_rounded, size: 13, color: fg),
              const SizedBox(width: 4),
              Text(text, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

/// شارة المستخدم: شارة توثيق (تظهر فقط لو الاشتراك ساري وغير ملغى التوثيق
/// يدويًا من الأدمن) + اسم المستخدم + قلم تعديل بمساحة لمس مريحة. كله فحمي.
class _UserBadge extends StatelessWidget {
  final String name;
  final bool verified;
  const _UserBadge({required this.name, required this.verified});

  @override
  Widget build(BuildContext context) {
    return GoldGradientBorder(
      radius: 999,
      width: 1.2,
      borderColor: AppColors.charcoal,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 12, end: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (verified) ...[
              Tooltip(
                message: 'الاشتراك مفعّل',
                child: Transform.translate(
 offset: const Offset(0, -1),
                  child: const Icon(Icons.verified_rounded, size: 15, color: AppColors.charcoal),
                ),
              ),
              const SizedBox(width: 4),
            ],
            Text(name,
                style: const TextStyle(color: AppColors.charcoal, fontSize: 12.5, fontWeight: FontWeight.w700)),
            InkWell(
              customBorder: const CircleBorder(),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const NameScreen(editMode: true)),
              ),
              child: const SizedBox(
                width: 36,
                height: 36,
                child: Center(child: EditIcon(size: 14, color: AppColors.charcoal)),
              ),
            ),
          ],
        ),
      ),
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
