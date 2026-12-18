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

  /// نفس _act، وبعد نجاح القرار بنرفع حالة المتجر لدليل الزبائن مباشرة
  /// (توثيق/تفعيل/إيقاف) حتى يوصل القرار لتطبيق الزبون فورًا بدون ما ننتظر
  /// التاجر يفتح تطبيقه.
  Future<void> _actSync(String deviceId, Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذّر تنفيذ العملية: $e')),
        );
      }
      await _refresh();
      return;
    }
    final ok = await StoreDirectoryService.instance.adminSyncStoreState(deviceId);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('تم القرار، لكن تعذّر تحديث دليل الزبائن. جرّب مرة ثانية')),
      );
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

    final rawName = (data['name'] ?? '').toString().trim();
    final shownName = rawName.isEmpty ? 'جهاز بدون اسم' : rawName;
    final initial = rawName.isEmpty ? '؟' : String.fromCharCode(rawName.runes.first).toUpperCase();
    final email = ((data['email'] as String?) ?? '').trim();
    final day = activeUntil == null ? null : RenewalCode.dayOf(activeUntilStr);
    final stateOn = isActive && !isBlocked;
    final stateTitle = isBlocked ? 'محظور' : (isActive ? 'مفعّل' : 'غير مفعّل');
    final stateSub = isBlocked
        ? 'الدخول موقوف'
        : (isActive ? 'حتى $day' : (day != null ? 'انتهى في $day' : 'بانتظار التجديد'));
    final verTitle = isVerified ? 'موثّق' : (everSetVerified ? 'التوثيق ملغى' : 'غير موثّق');
    final verSub = isVerified
        ? 'التوثيق ساري'
        : (everSetVerified ? 'أُلغي من الإدارة' : 'لم يُوثَّق بعد');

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
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              begin: Alignment(-.3, -1),
              end: Alignment(.3, 1),
              colors: [_kCharHi, AppColors.charcoal, _kCharDeep],
              stops: [0, .45, 1],
            ),
            border: Border.all(
                color: Colors.white.withOpacity(isDeleted ? .22 : .08), width: isDeleted ? 1.4 : 1),
            boxShadow: [
              BoxShadow(
                  color: AppColors.teal.withOpacity(.35),
                  blurRadius: 30,
                  spreadRadius: -14,
                  offset: const Offset(0, 14)),
              BoxShadow(
                  color: Colors.black.withOpacity(.18), blurRadius: 14, offset: const Offset(0, 4)),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(23),
            child: Stack(
              children: [
                // لمعة فيروزية خفيفة بالزاوية العلوية
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: const Alignment(1, -1),
                        radius: 1.15,
                        colors: [_kTealHi.withOpacity(.22), _kTealHi.withOpacity(0)],
                      ),
                    ),
                  ),
                ),
                // خط علوي رفيع: فيروزي للمفعّل، رمادي فاتح لغيره
                Positioned(
                  top: 0,
                  left: 22,
                  right: 22,
                  height: 2,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(4)),
                      gradient: LinearGradient(
                        colors: stateOn
                            ? [
                                Colors.transparent,
                                _kTealHi,
                                const Color(0xFF7FD0CD),
                                _kTealHi,
                                Colors.transparent
                              ]
                            : [
                                Colors.transparent,
                                Colors.white.withOpacity(.25),
                                Colors.transparent
                              ],
                      ),
                    ),
                  ),
                ),
                Padding(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isDeleted)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text('⚠ كارت محذوف (قديم) — احذفه نهائيًا لتنظيفه',
                        style: TextStyle(
                            color: AppColors.charcoal, fontWeight: FontWeight.bold, fontSize: 12)),
                  ),
                // ── الرأس: دائرة + الاسم (وشارة التوثيق لاصقة فيه) + البريد + المعرّف
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: email.isNotEmpty ? AppColors.ink : Colors.transparent,
                        border: email.isNotEmpty
                            ? null
                            : Border.all(color: Colors.white.withOpacity(.4), width: 1.5),
                        // حلقة مزدوجة: فحمية ثم فيروزية + توهّج خفيف
                        boxShadow: email.isNotEmpty
                            ? [
                                const BoxShadow(color: AppColors.charcoal, spreadRadius: 3),
                                const BoxShadow(color: _kTealHi, spreadRadius: 5),
                                BoxShadow(
                                    color: _kTealHi.withOpacity(.45),
                                    blurRadius: 16,
                                    spreadRadius: 4,
                                    offset: const Offset(0, 6)),
                              ]
                            : null,
                      ),
                      child: Text(initial,
                          style: TextStyle(
                              color: email.isNotEmpty ? AppColors.charcoal : AppColors.line,
                              fontWeight: FontWeight.w800,
                              fontSize: 23)),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ⚠️ الشارة لازم تكون ملاصقة للاسم تمامًا: صف بحجم المحتوى
                          // (مو Expanded) + نفس رفع الشارة المعتمد بباقي الشاشات (kBadgeLift)
                          // حتى تتساوى عموديًا مع سطر الاسم.
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Flexible(
                                child: Text(shownName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 16)),
                              ),
                              if (isVerified) ...[
                                const SizedBox(width: 6),
                                Transform.translate(
                                  offset: const Offset(0, kBadgeLift),
                                  child: const Icon(Icons.verified_rounded,
                                      size: 18, color: Colors.white),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          _metaRow(
                            Icons.mail_outline_rounded,
                            email.isNotEmpty
                                ? email
                                : 'لم يُسجَّل بعد (يظهر بأول فتح للتطبيق المحدّث)',
                            ltr: email.isNotEmpty,
                            bright: email.isNotEmpty,
                          ),
                          const SizedBox(height: 3),
                          _metaRow(Icons.badge_outlined, deviceId, ltr: true),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // ── صندوق الحالة: الاشتراك | التوثيق
                Container(
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(.22),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withOpacity(.09)),
                  ),
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                            child: _stateCell(
                                stateOn,
                                isBlocked
                                    ? Icons.block_rounded
                                    : (isActive ? Icons.check_rounded : Icons.access_time_rounded),
                                stateTitle,
                                stateSub)),
                        Container(width: 1, color: Colors.white.withOpacity(.09)),
                        Expanded(
                            child: _stateCell(
                                isVerified,
                                isVerified ? Icons.verified_rounded : Icons.verified_user_outlined,
                                verTitle,
                                verSub)),
                      ],
                    ),
                  ),
                ),
                if (!isDeleted) ...[
                  _group('الاشتراك', [
                    _btn('تفعيل لشهر', Icons.calendar_today_outlined, _BtnStyle.primary,
                        () => _actSync(deviceId, () => FirestoreService.instance.adminSetActiveUntil(
                            deviceId, DateTime.now().add(const Duration(days: 30))))),
                    _btn('تفعيل دائم', Icons.all_inclusive_rounded, _BtnStyle.primary, () => _actSync(deviceId, () {
                      final now = DateTime.now();
                      final in100Years = DateTime(now.year + 100, now.month, now.day);
                      return FirestoreService.instance.adminSetActiveUntil(deviceId, in100Years);
                    })),
                    _btn('إيقاف', Icons.pause_rounded, _BtnStyle.plain,
                        () => _actSync(deviceId, () => FirestoreService.instance.adminSetActiveUntil(deviceId, null))),
                  ]),
                  _group('الحساب', [
                    _btn('رمز التجديد', Icons.vpn_key_outlined, _BtnStyle.primary,
                        () => _showRenewalCode(deviceId, data)),
                    _btn(
                        isVerified ? 'إلغاء التوثيق' : (everSetVerified ? 'استعادة التوثيق' : 'توثيق'),
                        Icons.verified_user_outlined,
                        _BtnStyle.soft,
                        () => _actSync(deviceId, () => FirestoreService.instance.adminSetVerified(deviceId, !isVerified))),
                    isBlocked
                        ? _btn('فك الحظر', Icons.check_circle_outline_rounded, _BtnStyle.plain,
                            () => _act(() => FirestoreService.instance.adminSetBlocked(deviceId, false)))
                        : _btn('حظر', Icons.block_rounded, _BtnStyle.dashed,
                            () => _act(() => FirestoreService.instance.adminSetBlocked(deviceId, true))),
                  ]),
                ],
                // ── منطقة الخطر: حذف نهائي لحاله ومفصول
                Container(
                  margin: const EdgeInsets.only(top: 18),
                  padding: const EdgeInsets.only(top: 12),
                  decoration: BoxDecoration(
                    border: Border(top: BorderSide(color: Colors.white.withOpacity(.12))),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(isDeleted ? 'كارت قديم، التنظيف نهائي' : 'إجراء نهائي ما بيرجع',
                            style: const TextStyle(color: AppColors.line, fontSize: 12)),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 150,
                        child: _btn('حذف نهائي', Icons.delete_outline_rounded, _BtnStyle.dashed,
                            () => _confirmPermanentDelete(deviceId, data),
                            height: 42),
                      ),
                    ],
                  ),
                ),
              ],
            ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _metaRow(IconData icon, String text, {bool ltr = false, bool bright = false}) {
    return Row(
      children: [
        Icon(icon, size: 15, color: AppColors.line),
        const SizedBox(width: 6),
        Flexible(
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: ltr ? TextDirection.ltr : null,
              style: TextStyle(color: bright ? Colors.white : AppColors.line, fontSize: 12)),
        ),
      ],
    );
  }

  Widget _stateCell(bool on, IconData icon, String title, String sub) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              color: on ? _kTealHi.withOpacity(.22) : Colors.white.withOpacity(.06),
              border: Border.all(
                  color: on ? _kMint.withOpacity(.35) : Colors.white.withOpacity(.09)),
            ),
            child: Icon(icon, size: 18, color: on ? _kMint : const Color(0xFFCFD3D1)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(title,
                      maxLines: 1,
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14)),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(sub,
                      maxLines: 1,
                      style: const TextStyle(color: Color(0xFFA9AEB0), fontSize: 11.5)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _group(String label, List<Widget> buttons) {
    final row = <Widget>[];
    for (var i = 0; i < buttons.length; i++) {
      if (i > 0) row.add(const SizedBox(width: 9));
      row.add(Expanded(child: buttons[i]));
    }
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                  width: 18,
                  height: 3,
                  decoration: BoxDecoration(
                      color: _kTealHi, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 10),
              Text(label,
                  style: const TextStyle(
                      color: Color(0xFFC9CDCF), fontSize: 12.5, fontWeight: FontWeight.w700)),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  height: 1,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.white.withOpacity(.09), Colors.white.withOpacity(0)],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(children: row),
        ],
      ),
    );
  }

  Widget _btn(String label, IconData icon, _BtnStyle style, VoidCallback onTap,
      {double height = 46}) {
    final primary = style == _BtnStyle.primary;
    final dashed = style == _BtnStyle.dashed;
    final radius = BorderRadius.circular(999);
    final content = FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: Colors.white),
          const SizedBox(width: 6),
          Text(label,
              maxLines: 1,
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
        ],
      ),
    );
    final BoxDecoration? deco;
    if (primary) {
      deco = BoxDecoration(
        borderRadius: radius,
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF0E6666), AppColors.teal, AppColors.tealDeep],
          stops: [0, .55, 1],
        ),
        boxShadow: [
          BoxShadow(
              color: AppColors.teal.withOpacity(.9),
              blurRadius: 14,
              spreadRadius: -6,
              offset: const Offset(0, 6)),
        ],
      );
    } else if (style == _BtnStyle.soft) {
      deco = BoxDecoration(
        borderRadius: radius,
        color: Colors.white.withOpacity(.07),
        border: Border.all(color: Colors.white.withOpacity(.2)),
      );
    } else if (style == _BtnStyle.plain) {
      deco = BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: Colors.white.withOpacity(.28)),
      );
    } else {
      deco = null; // المتقطّع بيترسم بالـ painter
    }
    return DecoratedBox(
      decoration: deco ?? const BoxDecoration(),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: radius,
          splashColor: Colors.white.withOpacity(.25),
          highlightColor: Colors.white.withOpacity(.10),
          child: CustomPaint(
            foregroundPainter:
                dashed ? _DashedPillPainter(Colors.white.withOpacity(.4)) : null,
            child: Container(
              height: height,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: content,
            ),
          ),
        ),
      ),
    );
  }

  /// رمز التجديد الخاص بهالعميل (يتولّد محليًا من معرّفه وتاريخ انتهائه الحالي).
  /// بيشتغل مرة وحدة وللعميل هذا فقط؛ بعد ما يجدّد بيتغيّر الرمز تلقائيًا.
  Future<void> _showRenewalCode(String deviceId, Map<String, dynamic> data) async {
    var until = (data['active_until'] as String?)?.trim();
    if (until == null || until.isEmpty) {
      // حساب انوقف بالنسخ القديمة (active_until: null): نعطيه حالة فريدة
      // جديدة أول، وإلا الرمز بيطلع نفس رمز أول تفعيل القديم.
      final fresh = DateTime.now().subtract(const Duration(days: 1));
      try {
        await FirestoreService.instance.adminSetActiveUntil(deviceId, fresh);
      } catch (_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذّر تجهيز الحساب لرمز جديد، جرّب مرة ثانية')));
        return;
      }
      until = fresh.toIso8601String();
    }
    if (!mounted) return;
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
                'مبني على حالة الاشتراك الحالية ($day). أي إيقاف أو تغيير تاريخ '
                'من اللوحة بيعطي رمز جديد، والرمز القديم بيبطل نهائيًا.',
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

}

// ألوان بطاقة العميل (درجات من الهوية: فيروزي/فحمي)
const Color _kTealHi = Color(0xFF12807F);
const Color _kMint = Color(0xFF9FE3DF);
const Color _kCharHi = Color(0xFF34373A);
const Color _kCharDeep = Color(0xFF1E2022);

enum _BtnStyle { primary, soft, plain, dashed }

/// إطار كبسولة متقطّع (للإجراءات الخطرة: حظر / حذف نهائي) — بدل الأحمر.
class _DashedPillPainter extends CustomPainter {
  final Color color;
  _DashedPillPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.height / 2;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          Rect.fromLTWH(.7, .7, size.width - 1.4, size.height - 1.4), Radius.circular(r)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 5), paint);
        d += 9;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedPillPainter old) => old.color != color;
}
