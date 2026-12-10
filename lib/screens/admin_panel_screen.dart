import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/firestore_service.dart';
import '../services/renewal_code.dart';
import '../services/store_directory_service.dart';
import '../theme.dart';

import 'admin_issues_screen.dart';
import 'admin_unique_code_requests_screen.dart';
import 'admin_unique_codes_screen.dart';
class AdminPanelScreen extends StatefulWidget {
  const AdminPanelScreen({super.key});

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen> {
  final _search = TextEditingController();
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> _docs = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _reachedEnd = false;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _loadFirstPage();
  }

  Future<void> _loadFirstPage() async {
    setState(() => _loading = true);
    try {
      final page = await FirestoreService.instance.fetchDevicesPage();
      setState(() {
        _docs
          ..clear()
          ..addAll(page);
        _reachedEnd = page.length < FirestoreService.adminPageSize;
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  Future<void> _loadMore() async {
    if (_docs.isEmpty || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final page = await FirestoreService.instance
          .fetchDevicesPage(startAfter: _docs.last);
      setState(() {
        _docs.addAll(page);
        _reachedEnd = page.length < FirestoreService.adminPageSize;
        _loadingMore = false;
      });
    } catch (_) {
      setState(() => _loadingMore = false);
    }
  }

  Future<void> _refresh() => _loadFirstPage();

  List<QueryDocumentSnapshot<Map<String, dynamic>>> get _visible {
    var list = _docs.where((d) {
      final data = d.data();
      return true;
    }).toList();
    if (_query.trim().isNotEmpty) {
      final q = _query.trim();
      final ql = q.toLowerCase();
      list = list.where((d) {
        final data = d.data();
        final name = (data['name'] ?? '').toString();
        final email = (data['email'] ?? '').toString().toLowerCase();
        return name.contains(q) || email.contains(ql);
      }).toList();
    }
    return list;
  }

  /// ⚠️ تصليح مهم: سابقًا ما كان في أي try/catch هون — لو فشلت الكتابة
  /// على فايرستور (مثلًا رفضتها القواعد لأي سبب، أو انقطع الإنترنت لحظتها)
  /// كان الخطأ يضيع بصمت تمامًا: ولا رسالة، ولا حتى تحديث القائمة، فكان
  /// يبدو للأدمن إنه "ضغط الزر وما صار شي" بدون أي تفسير. هلق أي فشل
  /// بيظهر برسالة واضحة، والقائمة بتنعاد تحديثها بكل الحالات.
  Future<void> _act(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر تنفيذ العملية: $e')),
        );
      }
    }
    await _refresh();
  }

  /// الحذف النهائي صار بضغطة وحدة على أي كرت، فبنطلب تأكيد صريح قبل التنفيذ.
  Future<void> _confirmPermanentDelete(String deviceId, Map<String, dynamic> data) async {
    final name = (data['name'] ?? 'جهاز بدون اسم').toString();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد الحذف النهائي'),
        content: Text(
            'سيُحذف حساب "$name" نهائيًا من السيرفر، وتُمسح كل بيانات تطبيقه '
            '(منتجات/مبيعات/ديون) عند أول فتح، ويُزال من دليل الزبائن. '
            'لا يمكن التراجع. إذا بدك تمنعه من الدخول استخدم "حظر" بدل الحذف.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف نهائي', style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (ok == true) await _permanentlyDelete(deviceId, data);
  }

  /// حذف نهائي: لو المتجر كان عنده رقم فريد، أولًا بنخفيه من دليل تطبيق
  /// الزبون (الـWorker/D1) بكوده القديم، وبعدين بنحذف مستند فايرستور. لو
  /// فشل الإخفاء (بلا نت مثلًا) بيكمل الحذف بس بتظهر رسالة فيها الكود
  /// لتخفيه يدويًا لاحقًا.
  Future<void> _permanentlyDelete(String deviceId, Map<String, dynamic> data) async {
    final code = (data['unique_code'] ?? '').toString();
    String? warning;
    if (code.isNotEmpty) {
      // لو حساب تاني (حي) عنده نفس الرقم (خلل تكرار قديم) ما منمسح صف الدليل
      // حتى ما نخرّب متجره — بيتصلّح تلقائيًا بأول فتح لتطبيق أحدهم.
      var shared = false;
      try {
        final owners = await FirestoreService.instance.deviceIdsWithUniqueCode(code);
        shared = owners.any((id) => id != deviceId);
      } catch (_) {}
      if (shared) {
        warning = 'تم الحذف، لكن الرقم $code مشترك مع متجر تاني — ما مسحت صف الدليل. استخدم "تنظيف الدليل" لاحقًا.';
      } else {
        final name = (data['name'] ?? '').toString();
        final hidden = await StoreDirectoryService.instance.adminHideStoreByCode(code, name);
        if (!hidden) {
          warning = 'تم الحذف، لكن تعذّر مسح المتجر من دليل الزبائن — الكود القديم: $code (استخدم "تنظيف الدليل" لاحقًا)';
        }
      }
    }
    try {
      await FirestoreService.instance.adminPermanentlyDeleteDevice(deviceId);
    } catch (e) {
      warning = 'تعذّر الحذف النهائي: $e';
    }
    if (warning != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(warning)));
    }
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return LuxuryBackground(
      child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: AppColors.ivory,
        title: const Text('لوحة تحكم الزباين'),
        actions: [
          IconButton(
            tooltip: 'طلبات الرقم الفريد',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AdminUniqueCodeRequestsScreen()),
            ),
            icon: const Icon(Icons.confirmation_number_outlined),
          ),
          IconButton(
            tooltip: 'المتاجر ذوات الرقم الفريد',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AdminUniqueCodesScreen()),
            ),
            icon: const Icon(Icons.badge_outlined),
          ),
          IconButton(
            tooltip: 'الشكاوى والمشكلات',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const AdminIssuesScreen()),
            ),
            icon: const Icon(Icons.report_gmailerrorred_outlined),
          ),
          IconButton(onPressed: _refresh, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                TextField(
                  controller: _search,
                  style: const TextStyle(color: AppColors.ivory),
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'ابحث بالاسم أو البريد...',
                    hintStyle: const TextStyle(color: Colors.black38),
                    prefixIcon: const Icon(Icons.search_rounded, color: AppColors.sage),
                    filled: true,
                    fillColor: AppColors.panel.withOpacity(.6),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: BorderSide(color: AppColors.goldSoft.withOpacity(.16))),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: BorderSide(color: AppColors.goldSoft.withOpacity(.16))),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: const BorderSide(color: AppColors.goldBright, width: 1.3)),
                  ),
                ),
                const SizedBox(height: 10),
                if (visible.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 30),
                    child: Center(
                        child: Text('لا يوجد أجهزة مسجّلة بعد',
                            style: TextStyle(color: AppColors.sage))),
                  )
                else
                  for (final d in visible) _deviceCard(d.id, d.data()),
                if (!_reachedEnd)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: GlassButton(
                      onPressed: _loadingMore ? null : _loadMore,
                      height: 44,
                      child: Text(_loadingMore ? 'جاري التحميل...' : 'تحميل المزيد'),
                    ),
                  ),
              ],
            ),
    ),
    );
  }

  Widget _deviceCard(String deviceId, Map<String, dynamic> data) {
    final activeUntilStr = data['active_until'] as String?;
    final activeUntil = activeUntilStr != null ? DateTime.tryParse(activeUntilStr) : null;
    final isActive = activeUntil != null && activeUntil.isAfter(DateTime.now());
    // الحظر بيطبّق حتى لو الاشتراك لسا ساري، فلازم يظهر زر فك الحظر بكل الحالات.
    final isBlocked = data['blocked'] == true;
    // ⚠️ الحقل غير موجود = غير موثّق (العميل الجديد ما بينكتب له verified أصلًا
    // لأن قواعد فايرستور بترفض كتابته بالإنشاء). قبل كان "!= false" فيعتبره
    // موثّق وبيضطر المطوّر يلغي التوثيق ثم يرجّعه. نفس منطق التطبيق
    // وشاشة طلبات الرقم الفريد (== true).
    final isVerified = data['verified'] == true;
    final everSetVerified = data.containsKey('verified');
    final isDeleted = data['deleted'] == true;

    return TweenAnimationBuilder<double>(
      key: ValueKey(deviceId),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutBack,
      tween: Tween(begin: 0, end: 1),
      builder: (context, value, child) => Opacity(
        opacity: value.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, (1 - value) * 12), child: child),
      ),
      child: Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GoldGradientBorder(
        radius: 14,
        width: isDeleted ? 1.4 : 1.1,
        glass: false,
        innerColor: AppColors.charcoal,
        borderColor: AppColors.teal,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (isDeleted)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text('⚠ كارت محذوف (قديم) — احذفه نهائيًا لتنظيفه',
                  style: TextStyle(color: AppColors.charcoal, fontWeight: FontWeight.bold, fontSize: 11)),
            ),
          Text((data['name'] ?? 'جهاز بدون اسم').toString(),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          Text('المعرّف: $deviceId',
              style: const TextStyle(color: AppColors.line, fontSize: 11)),
          if ((data['email'] as String?)?.isNotEmpty == true)
            Text('البريد: ${data['email']}',
                style: const TextStyle(color: Colors.white, fontSize: 11))
          else
            Text('البريد: لم يُسجَّل بعد (يظهر بأول فتح للتطبيق المحدّث)',
                style: TextStyle(color: AppColors.line, fontSize: 11)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            _statusChip(isBlocked ? 'محظور' : (isActive ? 'مفعّل حتى $activeUntilStr' : 'غير مفعّل'), isActive && !isBlocked),
            _statusChip(isVerified ? 'موثّق ✓' : (everSetVerified ? 'التوثيق ملغى' : 'غير موثّق'), isVerified),
          ]),
          const SizedBox(height: 10),
          if (isDeleted)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                _actionBtn('حذف نهائي', AppColors.danger,
                    () => _confirmPermanentDelete(deviceId, data)),
              ],
            )
          else
            // ⚠️ شبكة ثابتة (صفّين × 3 كبسات) بدل Wrap حر — قبل هيك كان زر
            // "حذف" (سادس كبسة) ما بيلاقي مكان بالسطر الأول فينزل لحاله
            // بسطر ثاني فاضي حواليه، فبيبين شكله مقطوع عن باقي الكبسات.
            // هلق كل الكبسات دايمًا بنفس القياس وبنفس النسق مهما كان عرض
            // الشاشة أو طول النص.
            Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _actionBtn('تفعيل لشهر', AppColors.goldBright, () => _act(() =>
                          FirestoreService.instance.adminSetActiveUntil(
                              deviceId, DateTime.now().add(const Duration(days: 30))))),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _actionBtn('تفعيل دائم', AppColors.goldBright, () => _act(() {
                            final now = DateTime.now();
                            final in100Years =
                                DateTime(now.year + 100, now.month, now.day);
                            return FirestoreService.instance
                                .adminSetActiveUntil(deviceId, in100Years);
                          })),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _actionBtn('إيقاف', AppColors.sage, () => _act(() =>
                          FirestoreService.instance.adminSetActiveUntil(deviceId, null))),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: isBlocked
                          ? _actionBtn('فك الحظر', AppColors.sage,
                              () => _act(() => FirestoreService.instance.adminSetBlocked(deviceId, false)))
                          : _actionBtn('حظر', AppColors.danger,
                              () => _act(() => FirestoreService.instance.adminSetBlocked(deviceId, true))),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _actionBtn(isVerified ? 'إلغاء التوثيق' : (everSetVerified ? 'استعادة التوثيق' : 'توثيق'), AppColors.sage,
                          () => _act(() =>
                              FirestoreService.instance.adminSetVerified(deviceId, !isVerified))),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: _actionBtn('حذف نهائي', AppColors.danger,
                          () => _confirmPermanentDelete(deviceId, data)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: _actionBtn('رمز التجديد', AppColors.teal,
                          () => _showRenewalCode(deviceId, data)),
                    ),
                  ],
                ),
              ],
            ),
        ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _statusChip(String label, bool active) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: active ? AppColors.teal : Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        border: active ? null : Border.all(color: Colors.white.withOpacity(.6)),
      ),
      child: Text(label,
          style: TextStyle(
              color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
    );
  }

  /// رمز التجديد الخاص بهالعميل (يتولّد محليًا من معرّفه وتاريخ انتهائه الحالي).
  /// بيشتغل مرة وحدة وللعميل هذا فقط؛ بعد ما يجدّد بيتغيّر الرمز تلقائيًا.
  void _showRenewalCode(String deviceId, Map<String, dynamic> data) {
    final until = data['active_until'] as String?;
    final code = RenewalCode.generate(deviceId, until);
    final day = RenewalCode.dayOf(until);
    final name = (data['name'] ?? 'بدون اسم').toString();
    showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('رمز تجديد: $name'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: SelectableText(code,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 2)),
              ),
              const SizedBox(height: 12),
              Text(
                'خاص بهالعميل وبيشتغل مرة وحدة، ويتغيّر تلقائيًا بعد التجديد.\n'
                'مبني على تاريخ الانتهاء الحالي ($day). إذا غيّرت تاريخ الانتهاء '
                'من اللوحة بيتغيّر الرمز كمان.',
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code));
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('تم نسخ الرمز')));
              },
              child: const Text('نسخ'),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('إغلاق')),
          ],
        ),
      ),
    );
  }

  Widget _actionBtn(String label, Color color, VoidCallback onTap) {
    return Material(
      color: color == AppColors.teal ? AppColors.teal : Colors.white.withOpacity(.10),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        splashColor: Colors.white.withOpacity(.25),
        highlightColor: Colors.white.withOpacity(.10),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: color == AppColors.teal ? AppColors.teal : Colors.white.withOpacity(.5)),
          ),
          child: Text(label,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 11)),
        ),
      ),
    );
  }
}
