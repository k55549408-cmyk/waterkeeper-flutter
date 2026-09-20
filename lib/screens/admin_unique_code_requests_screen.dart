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
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _docs = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final docs = await FirestoreService.instance.fetchPendingUniqueCodeRequests();
      setState(() {
        _docs = docs;
        _loading = false;
      });
    } catch (_) {
      setState(() => _loading = false);
    }
  }

  Future<void> _grant(String deviceId) async {
    await FirestoreService.instance.adminGrantUniqueCode(deviceId);
    await _load();
  }

  Future<void> _deny(String deviceId) async {
    await FirestoreService.instance.adminDenyUniqueCode(deviceId);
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
        actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh))],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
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

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(name,
                  style: const TextStyle(color: AppColors.ivory, fontWeight: FontWeight.w700)),
              if (isVerified) ...[
                const SizedBox(width: 6),
                Transform.translate(
                  offset: const Offset(0, -2),
                  child: const Icon(Icons.verified, size: 16, color: AppColors.goldBright),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _grant(deviceId),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.goldBright,
                    side: BorderSide(color: AppColors.goldBright.withOpacity(.5)),
                  ),
                  child: const Text('منح رقم فريد'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _deny(deviceId),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.danger,
                    side: BorderSide(color: AppColors.danger.withOpacity(.5)),
                  ),
                  child: const Text('عدم منح رقم فريد'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
