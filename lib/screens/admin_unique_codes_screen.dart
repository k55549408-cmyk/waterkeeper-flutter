import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../services/firestore_service.dart';
import '../services/store_directory_service.dart';
import '../theme.dart';

/// كل المتاجر يلي عندها رقم فريد فعّال أو مسحوب — بطاقة لكل متجر فيها
/// اسمه ورقمه، وزر واحد بس حسب حالته: "سحب الرقم الفريد" (لو granted) أو
/// "إعادة صلاحية الرقم الفريد" (لو revoked)، بدون ما يتغيّر الرقم نفسه أبدًا.
class AdminUniqueCodesScreen extends StatefulWidget {
  const AdminUniqueCodesScreen({super.key});

  @override
  State<AdminUniqueCodesScreen> createState() => _AdminUniqueCodesScreenState();
}

class _AdminUniqueCodesScreenState extends State<AdminUniqueCodesScreen> {
  bool _loading = true;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _docs = [];

  /// كم متجر عنده نفس الرقم الفريد — لتنبيه المطوّر لأي تكرار.
  Map<String, int> get _codeCounts {
    final m = <String, int>{};
    for (final d in _docs) {
      final c = (d.data()['unique_code'] ?? '').toString();
      if (c.isEmpty) continue;
      m[c] = (m[c] ?? 0) + 1;
    }
    return m;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final docs = await FirestoreService.instance.fetchUniqueCodeStores();
      setState(() {
        _docs = docs;
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  /// تنظيف الدليل: بيجيب كل متاجر الـWorker/D1، وأي متجر (أو منتجات) ما إله
  /// حساب حي بفايرستور بنفس الرقم الفريد = "يتيم" — بيعرضها وبيمسحها بعد
  /// تأكيد المطوّر. لو ما قدر يتحقق من فايرستور (خطأ) بيوقف كليًا بدل ما
  /// يمسح بالغلط.
  Future<void> _sweepOrphans() async {
    void say(String m) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }

    say('جاري فحص الدليل...');
    final listing = await StoreDirectoryService.instance.adminListStores();
    if (listing == null) {
      say('تعذّر جلب الدليل (تأكد إنك نشرت worker.js الجديد وإنه في إنترنت)');
      return;
    }
    final stores = (listing['stores'] as List? ?? [])
        .whereType<Map>()
        .map((m) => (code: (m['code'] ?? '').toString(), name: (m['name'] ?? '').toString()))
        .where((s) => s.code.isNotEmpty)
        .toList();
    final storeCodes = stores.map((s) => s.code).toSet();
    final productOnly = (listing['productCodes'] as List? ?? [])
        .map((c) => c.toString())
        .where((c) => c.isNotEmpty && !storeCodes.contains(c))
        .toList();

    final orphans = <({String code, String name})>[];
    try {
      for (final s in stores) {
        final owners = await FirestoreService.instance.deviceIdsWithUniqueCode(s.code);
        if (owners.isEmpty) orphans.add(s);
      }
      for (final c in productOnly) {
        final owners = await FirestoreService.instance.deviceIdsWithUniqueCode(c);
        if (owners.isEmpty) orphans.add((code: c, name: '(منتجات بلا متجر)'));
      }
    } catch (e) {
      say('تعذّر التحقق من فايرستور — ما مسحت شي: $e');
      return;
    }
    if (orphans.isEmpty) {
      say('الدليل نظيف — كل متجر إله حساب');
      return;
    }
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('متاجر يتيمة بالدليل'),
          content: SingleChildScrollView(
            child: Text(
              'هاي المتاجر موجودة بدليل الزبائن بس ما إلها حساب بفايرستور:\n\n'
              '${orphans.map((o) => '• ${o.name.isEmpty ? "بدون اسم" : o.name} — ${o.code}').join('\n')}\n\n'
              'مسحها نهائي (المتجر + منتجاته + هويته الرقمية). متأكد؟',
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
            TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('مسح الكل')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    var failed = 0;
    for (final o in orphans) {
      final done = await StoreDirectoryService.instance.adminHideStoreByCode(o.code, o.name);
      if (!done) failed++;
    }
    say(failed == 0 ? 'تم مسح ${orphans.length} من الدليل' : 'تم، بس فشل مسح $failed — جرّب تاني');
  }

  // ⚠️ تصليح مهم: نفس خلل _act بلوحة الأدمن الرئيسية — بدون try/catch هون
  // كان أي فشل بالكتابة يضيع بصمت تمامًا بلا أي رسالة ولا حتى تحديث القائمة.
  Future<void> _revoke(String deviceId) async {
    try {
      await FirestoreService.instance.adminRevokeUniqueCode(deviceId);
      final ok = await StoreDirectoryService.instance.adminSyncStoreState(deviceId);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم القرار، لكن تعذّر تحديث دليل الزبائن. جرّب مرة ثانية')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذّر تنفيذ العملية: $e')));
      }
    }
    await _load();
  }

  Future<void> _restore(String deviceId) async {
    try {
      await FirestoreService.instance.adminRestoreUniqueCode(deviceId);
      final ok = await StoreDirectoryService.instance.adminSyncStoreState(deviceId);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('تم القرار، لكن تعذّر تحديث دليل الزبائن. جرّب مرة ثانية')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذّر تنفيذ العملية: $e')));
      }
    }
    await _load();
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
          title: const Text('المتاجر ذوات الرقم الفريد'),
          actions: [
            IconButton(
              tooltip: 'تنظيف الدليل',
              onPressed: _sweepOrphans,
              icon: const Icon(Icons.cleaning_services_outlined),
            ),
            IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
          ],
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _docs.isEmpty
                ? const Center(
                    child: Text('لا يوجد متاجر عندها رقم فريد بعد',
                        style: TextStyle(color: AppColors.sage)))
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      for (final d in _docs)
                        _storeCard(d.id, d.data(), _codeCounts[(d.data()['unique_code'] ?? '').toString()] ?? 1),
                    ],
                  ),
      ),
    );
  }

  Widget _storeCard(String deviceId, Map<String, dynamic> data, int sameCodeCount) {
    final name = (data['name'] ?? 'متجر بدون اسم').toString();
    final code = (data['unique_code'] ?? '—').toString();
    final revoked = data['unique_code_request'] == 'revoked';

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
        width: 1.1,
        glass: false,
        innerColor: AppColors.charcoal,
        borderColor: AppColors.teal,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('الرقم الفريد: $code',
                  style: const TextStyle(
                      color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
              if (sameCodeCount > 1) ...[
                const SizedBox(height: 6),
                Text('⚠ رقم مكرر: $sameCodeCount متاجر عندها نفس الرقم (بيتصلّح تلقائيًا بأول فتح لتطبيق أحدهم بالنسخة المحدّثة)',
                    style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
              ],
              if (revoked) ...[
                const SizedBox(height: 6),
                const Text('مسحوب حاليًا — المتجر مخفي عن تطبيق الزبون',
                    style: TextStyle(color: Colors.white, fontSize: 11)),
              ],
              const SizedBox(height: 10),
              if (revoked)
                _actionBtn('إعادة صلاحية الرقم الفريد', AppColors.sage,
                    () => _restore(deviceId))
              else
                _actionBtn('سحب الرقم الفريد', AppColors.goldBright,
                    () => _revoke(deviceId)),
            ],
          ),
        ),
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
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: color == AppColors.teal ? AppColors.teal : Colors.white.withOpacity(.5)),
          ),
          child: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 11)),
        ),
      ),
    );
  }
}
