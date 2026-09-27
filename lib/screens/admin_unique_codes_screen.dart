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

  Future<void> _revoke(String deviceId) async {
    await FirestoreService.instance.adminRevokeUniqueCode(deviceId);
    await _load();
  }

  Future<void> _restore(String deviceId) async {
    await FirestoreService.instance.adminRestoreUniqueCode(deviceId);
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
            IconButton(onPressed: _load, icon: const Icon(Icons.refresh)),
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
                    children: [for (final d in _docs) _storeCard(d.id, d.data())],
                  ),
      ),
    );
  }

  Widget _storeCard(String deviceId, Map<String, dynamic> data) {
    final name = (data['name'] ?? 'متجر بدون اسم').toString();
    final code = (data['unique_code'] ?? '—').toString();
    final revoked = data['unique_code_request'] == 'revoked';

    return Padding(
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
    );
  }

  Widget _actionBtn(String label, Color color, VoidCallback onTap) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withOpacity(.4)),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      child: Text(label, style: const TextStyle(fontSize: 11)),
    );
  }
}
