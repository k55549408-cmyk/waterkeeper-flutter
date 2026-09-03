import 'package:flutter/material.dart';
import '../theme.dart';
import '../widgets/crest_icon.dart';
import '../widgets/app_icons.dart';
import '../widgets/app_guide_overlay.dart';
import '../widgets/report_issue_dialog.dart';
import '../services/subscription_service.dart';
import '../services/realtime_status_service.dart';
import 'admin_password_screen.dart';
import 'products_screen.dart';
import 'customer_screen.dart';
import 'debts_screen.dart';
import 'sales_screen.dart';
import 'name_screen.dart';
import '../widgets/backup_dialog.dart';
import '../services/local_store_service.dart';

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
    final tiles = <_HomeTile>[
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
      _HomeTile('الديون', (c) => AppIcon(AppIcon.debts, color: c), () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const DebtsScreen()),
        );
      }),
      _HomeTile('سجل المبيعات', (c) => SalesIcon(color: c), () {
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const SalesScreen()),
        );
      }),
      _HomeTile('نسخة احتياطية', (c) => BackupIcon(color: c), () {
        showDialog(context: context, builder: (_) => const BackupDialog());
      }),
    ];

    return Scaffold(
      backgroundColor: AppColors.ink,
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton(
            heroTag: 'reportIssueFab',
            backgroundColor: AppColors.panel2,
            foregroundColor: AppColors.goldBright,
            tooltip: 'الإبلاغ عن مشكلة',
            onPressed: () => showDialog(
              context: context,
              builder: (_) => const ReportIssueDialog(),
            ),
            child: const Icon(Icons.feedback_outlined),
          ),
          const SizedBox(height: 12),
          FloatingActionButton(
            heroTag: 'appGuideFab',
            backgroundColor: AppColors.goldBright,
            foregroundColor: const Color(0xFF1B1206),
            tooltip: 'دليل الاستخدام والمساعد',
            onPressed: () => showDialog(
              context: context,
              builder: (_) => const AppGuideOverlay(),
            ),
            child: const Icon(Icons.menu_book_outlined),
          ),
        ],
      ),
      body: SafeArea(
        child: Stack(
          children: [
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
            SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 32, 20, 40),
              child: Column(
                children: [
                  const CrestIcon.gold(size: 52),
                  const SizedBox(height: 12),
                  AppFonts.gradientTitle('المتجر الافتراضي'),
                  const SizedBox(height: 28),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 16,
                      childAspectRatio: 1,
                    ),
                    itemCount: tiles.length,
                    itemBuilder: (context, i) => _TileWidget(tile: tiles[i]),
                  ),
                  const SizedBox(height: 30),
                  const Text('صمم بواسطة',
                      style: TextStyle(color: AppColors.sage, fontSize: 11)),
                  const SizedBox(height: 6),
                  Image.asset('assets/images/name-signature.png', height: 28),
                ],
              ),
            ),
          ],
        ),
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
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.panel,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: (daysLeft <= 3 ? AppColors.danger : AppColors.gold).withOpacity(.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.access_time,
                size: 13, color: daysLeft <= 3 ? AppColors.danger : AppColors.sage),
            const SizedBox(width: 4),
            Text(text,
                style: TextStyle(
                    color: daysLeft <= 3 ? AppColors.danger : AppColors.sage, fontSize: 11)),
          ],
        ),
      ),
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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.gold.withOpacity(.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (verified) ...[
            Tooltip(
              message: 'الاشتراك مفعّل',
              child: Icon(Icons.verified, size: 14, color: AppColors.goldBright),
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
              child: Icon(Icons.edit_outlined, size: 13, color: AppColors.goldBright),
            ),
          ),
        ],
      ),
    );
  }
}

class _TileWidget extends StatelessWidget {
  final _HomeTile tile;
  const _TileWidget({required this.tile});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: tile.onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              begin: Alignment(-0.6, -1),
              end: Alignment(0.6, 1),
              colors: [AppColors.panel2, AppColors.panel],
            ),
            border: Border.all(color: AppColors.gold.withOpacity(.35)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(.25),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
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
    );
  }
}
