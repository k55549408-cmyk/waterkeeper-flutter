import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/local_store_service.dart';
import '../theme.dart';

enum _SummaryPeriod { day, week, month }

/// ملخص مبيعات وديون قابل للتبديل بين اليوم / آخر 7 أيام / الشهر الحالي.
class DailySummaryDialog extends StatefulWidget {
  const DailySummaryDialog({super.key});

  @override
  State<DailySummaryDialog> createState() => _DailySummaryDialogState();
}

class _DailySummaryDialogState extends State<DailySummaryDialog> {
  bool _loading = true;
  _SummaryPeriod _period = _SummaryPeriod.day;
  double _salesTotal = 0;
  int _salesCount = 0;
  double _debtsTotal = 0;
  int _debtsCount = 0;
  List<double> _trend = List.filled(7, 0);

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _inPeriod(DateTime d, DateTime now) {
    switch (_period) {
      case _SummaryPeriod.day:
        return _sameDay(d, now);
      case _SummaryPeriod.week:
        final start = now.subtract(const Duration(days: 6));
        final startDay = DateTime(start.year, start.month, start.day);
        final endDay = DateTime(now.year, now.month, now.day, 23, 59, 59);
        return !d.isBefore(startDay) && !d.isAfter(endDay);
      case _SummaryPeriod.month:
        return d.year == now.year && d.month == now.month;
    }
  }

  Future<void> _load() async {
    final now = DateTime.now();
    final sales = await LocalStoreService.instance.loadSales();
    final debts = await LocalStoreService.instance.loadDebts();

    final periodSales = sales.where((s) => _inPeriod(s.date, now)).toList();
    final periodDebts = debts.where((d) => _inPeriod(d.date, now)).toList();

    // اتجاه ثابت لآخر 7 أيام: يُحسب مرة واحدة ويبقى كما هو بنفس المكان
    // بالتصميم بغض النظر عن التبويب المختار (يوم/أسبوع/شهر).
    final trend = List<double>.filled(7, 0);
    for (var i = 0; i < 7; i++) {
      final day = now.subtract(Duration(days: 6 - i));
      final dayTotal = sales
          .where((s) => _sameDay(s.date, day))
          .fold<double>(0, (sum, s) => sum + s.total);
      trend[i] = dayTotal;
    }

    setState(() {
      _salesTotal = periodSales.fold<double>(0, (sum, s) => sum + s.total);
      _salesCount = periodSales.length;
      _debtsTotal = periodDebts.fold<double>(0, (sum, d) => sum + d.amount);
      _debtsCount = periodDebts.length;
      _trend = trend;
      _loading = false;
    });
  }

  void _changePeriod(_SummaryPeriod p) {
    if (p == _period) return;
    setState(() {
      _period = p;
      _loading = true;
    });
    _load();
  }

  String get _subtitle {
    final now = DateTime.now();
    switch (_period) {
      case _SummaryPeriod.day:
        return DateFormat('d MMMM yyyy', 'ar').format(now);
      case _SummaryPeriod.week:
        final start = now.subtract(const Duration(days: 6));
        return '${DateFormat('d MMMM', 'ar').format(start)} — ${DateFormat('d MMMM yyyy', 'ar').format(now)}';
      case _SummaryPeriod.month:
        return DateFormat('MMMM yyyy', 'ar').format(now);
    }
  }

  String get _salesEmptyLabel {
    switch (_period) {
      case _SummaryPeriod.day:
        return 'لا توجد مبيعات اليوم بعد';
      case _SummaryPeriod.week:
        return 'لا توجد مبيعات هذا الأسبوع بعد';
      case _SummaryPeriod.month:
        return 'لا توجد مبيعات هذا الشهر بعد';
    }
  }

  String get _debtsEmptyLabel {
    switch (_period) {
      case _SummaryPeriod.day:
        return 'لا توجد ديون جديدة اليوم';
      case _SummaryPeriod.week:
        return 'لا توجد ديون جديدة هذا الأسبوع';
      case _SummaryPeriod.month:
        return 'لا توجد ديون جديدة هذا الشهر';
    }
  }

  String get _salesLabel {
    switch (_period) {
      case _SummaryPeriod.day:
        return 'المبيعات اليوم';
      case _SummaryPeriod.week:
        return 'المبيعات هذا الأسبوع';
      case _SummaryPeriod.month:
        return 'المبيعات هذا الشهر';
    }
  }

  String get _debtsLabel {
    switch (_period) {
      case _SummaryPeriod.day:
        return 'الديون الجديدة اليوم';
      case _SummaryPeriod.week:
        return 'الديون الجديدة هذا الأسبوع';
      case _SummaryPeriod.month:
        return 'الديون الجديدة هذا الشهر';
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.panel2,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('الملخص', style: TextStyle(color: AppColors.ivory)),
          Text(_subtitle, style: const TextStyle(color: AppColors.sage, fontSize: 12)),
        ],
      ),
      content: SizedBox(
        width: (MediaQuery.of(context).size.width - 100).clamp(200.0, 320.0).toDouble(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _periodSelector(),
            const SizedBox(height: 14),
            if (_loading)
              const SizedBox(height: 80, child: Center(child: CircularProgressIndicator()))
            else
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _row(_salesLabel, fmtPrice(_salesTotal),
                      _salesCount > 0 ? '$_salesCount فاتورة' : _salesEmptyLabel),
                  const SizedBox(height: 14),
                  _row(_debtsLabel, fmtPrice(_debtsTotal),
                      _debtsCount > 0 ? '$_debtsCount دين جديد' : _debtsEmptyLabel),
                  const SizedBox(height: 14),
                  _trendChart(),
                ],
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق', style: TextStyle(color: AppColors.sage)),
        ),
      ],
    );
  }

  Widget _trendChart() {
    final maxVal = _trend.fold<double>(0, (m, v) => v > m ? v : m);
    final labels = List.generate(7, (i) {
      final day = DateTime.now().subtract(Duration(days: 6 - i));
      return DateFormat('E', 'ar').format(day)[0];
    });
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.charcoal, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('اتجاه المبيعات (آخر 7 أيام)',
              style: TextStyle(color: AppColors.line, fontSize: 12)),
          const SizedBox(height: 12),
          SizedBox(
            height: 60,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: List.generate(7, (i) {
                final ratio = maxVal > 0 ? (_trend[i] / maxVal) : 0.0;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Container(
                      height: 6 + (ratio * 54),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: labels
                .map((l) => Expanded(
                      child: Center(
                        child: Text(l, style: const TextStyle(color: AppColors.line, fontSize: 10)),
                      ),
                    ))
                .toList(),
          ),
        ],
      ),
    );
  }

  Widget _periodSelector() {
    Widget seg(String label, _SummaryPeriod p) {
      final selected = _period == p;
      return Expanded(
        child: GestureDetector(
          onTap: () => _changePeriod(p),
          child: Container(
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: selected ? AppColors.goldBright : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(label,
                style: TextStyle(
                    color: selected ? Colors.white : AppColors.sage,
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500)),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        children: [
          seg('اليوم', _SummaryPeriod.day),
          seg('الأسبوع', _SummaryPeriod.week),
          seg('الشهر', _SummaryPeriod.month),
        ],
      ),
    );
  }

  Widget _row(String title, String value, String subtitle) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.charcoal, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(color: AppColors.line, fontSize: 12)),
          const SizedBox(height: 4),
          Text(value,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 20)),
          const SizedBox(height: 2),
          Text(subtitle, style: const TextStyle(color: AppColors.line, fontSize: 11)),
        ],
      ),
    );
  }
}
