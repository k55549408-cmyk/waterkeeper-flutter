import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../services/firestore_service.dart';
import '../theme.dart';

/// بطاقات المتاجر يلي طلبت رقمها المميز وبانتظار قرار المطوّر (منح/عدم منح).
class AdminUniqueCodeRequestsScreen extends StatefulWidget {
  const AdminUniqueCodeRequestsScreen({super.key});

  @override
  State<AdminUniqueCodeRequestsScreen> createState() =>
      _AdminUniqueCodeRequestsScreenState();
}

class _AdminUniqueCodeRequestsScreenState
    extends State<AdminUniqueCodeRequestsScreen> {
  bool _loading = true;
  String? _error;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _docs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final docs = await FirestoreService.instance.fetchPendingUniqueCodeRequests();
      if (!mounted) return;
      setState(() {
        _docs = docs;
        _loading = false;
      });
    } catch (e) {
      // ⚠️ سابقًا الخطأ كان ينبلع ويظهر "لا توجد طلبات" — فما كان في طريقة
      // تفرّق بين "ما في طلبات" و"فشل الجلب" (رفض قواعد/نت).
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  // ⚠️ تصليح مهم: نفس خلل _act بلوحة الأدمن الرئيسية — بدون try/catch هون
  // كان أي فشل بالكتابة (رفض من القواعد، نت ضعيف لحظتها) يضيع بصمت تمامًا
  // بلا أي رسالة ولا حتى تحديث القائمة.
  Future<void> _grant(String deviceId) async {
    try {
      await FirestoreService.instance.adminGrantUniqueCode(deviceId);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذّر تنفيذ العملية: $e')));
      }
    }
    await _load();
  }

  Future<void> _deny(String deviceId) async {
    try {
      await FirestoreService.instance.adminDenyUniqueCode(deviceId);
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
        title: const Text('طلبات الرقم الفريد'),
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text('تعذّر جلب الطلبات:\n$_error',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.danger)),
                  ),
                )
              : _docs.isEmpty
              ? const Center(
                  child: Text('لا توجد طلبات بانتظار قرار حاليًا',
                      style: TextStyle(color: AppColors.sage)))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [for (final d in _docs) _requestCard(d.id, d.data())],
                ),
    ),
    );
  }

  Widget _requestCard(String deviceId, Map<String, dynamic> data) {
    final name = (data['name'] ?? 'متجر بدون اسم').toString();
    final isVerified = data['verified'] == true;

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
        // رمادي داكن بدل الزجاج (كان يطلع ذهبي لامع فاتح لأنه البلور بيعكس الإطار الذهبي خلفه).
        innerColor: AppColors.charcoal,
        borderColor: AppColors.teal,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(name,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
              if (isVerified) ...[
                const SizedBox(width: 6),
                Transform.translate(
 offset: const Offset(0, kBadgeLift),
                  child: const Icon(Icons.verified_rounded, size: 16, color: Colors.white),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppButton(
                  onPressed: () => _grant(deviceId),
                  height: 42,
                  child: const Text('منح رقم فريد'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: AppButton.tinted(
                  onPressed: () => _deny(deviceId),
                  colors: const [Color(0xFF1B1C1D), Color(0xFF2A2C2E), Color(0xFF3A3C3E), Color(0xFF2A2C2E)],
                  height: 42,
                  child: const Text('عدم منح رقم فريد'),
                ),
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
}
