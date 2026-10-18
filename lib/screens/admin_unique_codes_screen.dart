import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../services/firestore_service.dart';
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

  // ⚠️ تصليح مهم: نفس خلل _act بلوحة الأدمن الرئيسية — بدون try/catch هون
  // كان أي فشل بالكتابة يضيع بصمت تمامًا بلا أي رسالة ولا حتى تحديث القائمة.
  Future<void> _revoke(String deviceId) async {
    try {
      await FirestoreService.instance.adminRevokeUniqueCode(deviceId);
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
        innerColor: const Color(0xFF3A3A3D),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name,
                  style: const TextStyle(color: AppColors.ivory, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('الرقم الفريد: $code',
                  style: const TextStyle(
                      color: Color(0xFF6FCF97), fontWeight: FontWeight.w700, fontSize: 13)),
              if (sameCodeCount > 1) ...[
                const SizedBox(height: 6),
                Text('⚠ رقم مكرر: $sameCodeCount متاجر عندها نفس الرقم (بيتصلّح تلقائيًا بأول فتح لتطبيق أحدهم بالنسخة المحدّثة)',
                    style: const TextStyle(color: AppColors.danger, fontSize: 11, fontWeight: FontWeight.w700)),
              ],
              if (revoked) ...[
                const SizedBox(height: 6),
                const Text('مسحوب حاليًا — المتجر مخفي عن تطبيق الزبون',
                    style: TextStyle(color: AppColors.danger, fontSize: 11)),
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
      color: color.withOpacity(.12),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        splashColor: color.withOpacity(.28),
        highlightColor: color.withOpacity(.12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: color.withOpacity(.45)),
          ),
          child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 11)),
        ),
      ),
    );
  }
}
