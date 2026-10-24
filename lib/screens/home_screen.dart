import 'dart:ui';
import 'package:flutter/material.dart';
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
                      GlassCircle(
                        size: 64,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.goldBright.withOpacity(.28),
                                blurRadius: 30,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: const CrestIcon.gold(size: 52),
                        ),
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
                      color: AppColors.goldBright,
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

/// زر دائري صغير أعلى الشاشة (مثل زر "؟" وزر الدردشة بجانب شعار التطبيق).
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
        size: 44,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            splashColor: AppColors.goldBright.withOpacity(.15),
            child: Center(child: iconBuilder(AppColors.goldBright)),
          ),
        ),
      ),
    );
    if (!badge) return button;
    return SizedBox(
      width: 44,
      height: 44,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          button,
          Positioned(
            top: 1,
            right: 1,
            child: IgnorePointer(
              child: Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                  color: AppColors.danger,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.ink, width: 1.6),
                  boxShadow: [
                    BoxShadow(
                        color: AppColors.danger.withOpacity(.5), blurRadius: 6),
                  ],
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
class _CountdownBadge extends StatelessWidget {
  final int daysLeft;
  final String text;
  const _CountdownBadge({required this.daysLeft, required this.text});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPress: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const AdminPasswordScreen()),
      ),
      child: daysLeft <= 3
          ? Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.danger.withOpacity(.55), width: 1.1),
                boxShadow: [
                  BoxShadow(color: AppColors.danger.withOpacity(.25), blurRadius: 14, offset: const Offset(0, 4)),
                  BoxShadow(color: Colors.black.withOpacity(.35), blurRadius: 20, offset: const Offset(0, 8)),
                ],
              ),
              padding: const EdgeInsets.all(1.1),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(998),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Colors.white.withOpacity(.14),
                          AppColors.danger.withOpacity(.10),
                          Colors.black.withOpacity(.28),
                        ],
                      ),
                    ),
                    child: _countdownContent(),
                  ),
                ),
              ),
            )
          : GoldGradientBorder(
              radius: 999,
              width: 1.1,
              glass: true,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: _countdownContent(),
              ),
            ),
    );
  }

  Widget _countdownContent() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.access_time_rounded,
            size: 13, color: daysLeft <= 3 ? AppColors.danger : AppColors.sage),
        const SizedBox(width: 4),
        Text(text,
            style: TextStyle(
                color: daysLeft <= 3 ? AppColors.danger : AppColors.sage, fontSize: 11)),
      ],
    );
  }
}

/// يطابق userBadge بالأصل: شارة توثيق ذهبية (تظهر فقط لو الاشتراك ساري وغير
/// ملغى التوثيق يدويًا من الأدمن) + اسم المستخدم + قلم تعديل.
class _UserBadge extends StatelessWidget {
  final String name;
  final bool verified;
  const _UserBadge({required this.name, required this.verified});

  @override
  Widget build(BuildContext context) {
    return GoldGradientBorder(
      radius: 999,
      width: 1.1,
      glass: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (verified) ...[
            Tooltip(
              message: 'الاشتراك مفعّل',
              child: Transform.translate(
                offset: const Offset(0, -2),
                child: const Icon(Icons.verified_rounded, size: 14, color: AppColors.goldBright),
              ),
            ),
            const SizedBox(width: 4),
          ],
          Text(name, style: const TextStyle(color: AppColors.ivory, fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(width: 4),
          InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const NameScreen(editMode: true)),
            ),
            child: const Padding(
              padding: EdgeInsets.all(2),
              child: EditIcon(size: 13, color: AppColors.goldBright),
            ),
          ),
        ],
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
    return GoldGradientBorder(
      radius: 18,
      width: 1.3,
      innerGradient: const LinearGradient(
        begin: Alignment(-0.6, -1),
        end: Alignment(0.6, 1),
        colors: [AppColors.panelHighlight, AppColors.panel2, AppColors.panel],
        stops: [0, 0.35, 1],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16.7),
        child: InkWell(
          borderRadius: BorderRadius.circular(16.7),
          onTap: tile.onTap,
          splashColor: AppColors.goldBright.withOpacity(.15),
          highlightColor: AppColors.goldBright.withOpacity(.06),
          child: Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                tile.icon(AppColors.goldBright),
                const SizedBox(width: 12),
                Text(
                  tile.title,
                  style: AppFonts.tajawal(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ivory,
                  ),
                ),
              ],
            ),
          ),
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
    return GoldGradientBorder(
      radius: 20,
      width: 1.3,
      innerGradient: const LinearGradient(
        begin: Alignment(-0.6, -1),
        end: Alignment(0.6, 1),
        colors: [AppColors.panelHighlight, AppColors.panel2, AppColors.panel],
        stops: [0, 0.35, 1],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18.7),
        child: InkWell(
          borderRadius: BorderRadius.circular(18.7),
          onTap: tile.onTap,
          splashColor: AppColors.goldBright.withOpacity(.15),
          highlightColor: AppColors.goldBright.withOpacity(.06),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                tile.icon(AppColors.goldBright),
                const SizedBox(height: 14),
                Text(
                  tile.title,
                  style: AppFonts.tajawal(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ivory,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
