import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/local_store_service.dart';
import '../theme.dart';

/// يطابق dailySummaryOverlay بالأصل: ملخص مبيعات وديون اليوم فقط.
class DailySummaryDialog extends StatefulWidget {
  const DailySummaryDialog({super.key});

  @override
  State<DailySummaryDialog> createState() => _DailySummaryDialogState();
}

class _DailySummaryDialogState extends State<DailySummaryDialog> {
  bool _loading = true;
  double _salesTotal = 0;
  int _salesCount = 0;
  double _debtsTotal = 0;
  int _debtsCount = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  Future<void> _load() async {
    final today = DateTime.now();
    final sales = await LocalStoreService.instance.loadSales();
    final debts = await LocalStoreService.instance.loadDebts();

    final todaySales = sales.where((s) => _sameDay(s.date, today)).toList();
    final todayDebts = debts.where((d) => _sameDay(d.date, today)).toList();

    setState(() {
      _salesTotal = todaySales.fold<double>(0, (sum, s) => sum + s.total);
      _salesCount = todaySales.length;
      _debtsTotal = todayDebts.fold<double>(0, (sum, d) => sum + d.amount);
      _debtsCount = todayDebts.length;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final dateStr = DateFormat('d MMMM yyyy', 'ar').format(DateTime.now());
    return AlertDialog(
      backgroundColor: AppColors.panel2,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('الملخص اليومي', style: TextStyle(color: AppColors.ivory)),
          Text(dateStr, style: const TextStyle(color: AppColors.sage, fontSize: 12)),
        ],
      ),
      content: _loading
          ? const SizedBox(height: 80, child: Center(child: CircularProgressIndicator()))
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _row('المبيعات اليوم', fmtPrice(_salesTotal),
                    _salesCount > 0 ? '$_salesCount فاتورة' : 'لا توجد مبيعات اليوم بعد'),
                const SizedBox(height: 14),
                _row('الديون الجديدة اليوم', fmtPrice(_debtsTotal),
                    _debtsCount > 0 ? '$_debtsCount دين جديد' : 'لا توجد ديون جديدة اليوم'),
              ],
            ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق', style: TextStyle(color: AppColors.sage)),
        ),
      ],
    );
  }

  Widget _row(String title, String value, String subtitle) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.panel, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: AppColors.sage, fontSize: 12)),
          const SizedBox(height: 4),
          Text(value,
              style: const TextStyle(color: AppColors.goldBright, fontWeight: FontWeight.w800, fontSize: 20)),
          const SizedBox(height: 2),
          Text(subtitle, style: const TextStyle(color: AppColors.sage, fontSize: 11)),
        ],
      ),
    );
  }
}
