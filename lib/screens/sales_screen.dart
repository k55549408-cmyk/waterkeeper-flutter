import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/sale.dart';
import '../services/local_store_service.dart';
import '../theme.dart';

class SalesScreen extends StatefulWidget {
  const SalesScreen({super.key});

  @override
  State<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends State<SalesScreen> {
  List<Sale> _sales = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sales = await LocalStoreService.instance.loadSales();
    setState(() {
      _sales = sales;
      _loading = false;
    });
  }

  Future<void> _delete(Sale sale) async {
    setState(() => _sales.removeWhere((s) => s.id == sale.id));
    await LocalStoreService.instance.saveSales(_sales);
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
        title: const Text('سجل المبيعات'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _sales.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.receipt_long_outlined,
                            size: 56, color: AppColors.gold.withOpacity(.4)),
                        const SizedBox(height: 16),
                        Text('لا توجد فواتير بعد', style: AppFonts.screenTitle(color: AppColors.ivory).copyWith(fontSize: 16)),
                        const SizedBox(height: 6),
                        Text('كل عملية بيع تسجّلها من شاشة الزبون رح تظهر هون',
                            textAlign: TextAlign.center,
                            style: AppFonts.caption()),
                      ],
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Text('${_sales.length} فاتورة مسجّلة',
                        style: const TextStyle(color: AppColors.sage, fontSize: 12)),
                    const SizedBox(height: 10),
                    for (final sale in _sales) _saleCard(sale),
                  ],
                ),
    ),
    );
  }

  Widget _saleCard(Sale sale) {
    return TweenAnimationBuilder<double>(
      key: ValueKey(sale.id),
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(sale.customerName ?? 'بدون اسم',
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 15)),
              Text(DateFormat('d MMM y، h:mm a', 'ar').format(sale.date),
                  style: const TextStyle(color: AppColors.line, fontSize: 11)),
            ],
          ),
          const SizedBox(height: 8),
          for (final item in sale.items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                      child: Text('${item.name}${item.qty > 1 ? ' ×${item.qty}' : ''}',
                          style: const TextStyle(color: Colors.white, fontSize: 13))),
                  Text(fmtPrice(item.lineTotal),
                      style: const TextStyle(color: AppColors.line, fontSize: 13)),
                ],
              ),
            ),
          const Divider(color: Colors.white24, height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('السعر النهائي', style: TextStyle(color: AppColors.line)),
              Text(fmtPrice(sale.total),
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16)),
            ],
          ),
          const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Transform.translate(
              offset: const Offset(6, 0),
              child: Material(
              color: Colors.white.withOpacity(.14),
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                onTap: () => _delete(sale),
                borderRadius: BorderRadius.circular(999),
                splashColor: Colors.white.withOpacity(.25),
                highlightColor: Colors.white.withOpacity(.1),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.delete_outline, size: 14, color: Colors.white),
                      SizedBox(width: 4),
                      Text('حذف الفاتورة', style: TextStyle(color: Colors.white, fontSize: 12)),
                    ],
                  ),
                ),
              ),
            ),
            ),
          ),
        ],
          ),
        ),
      ),
      ),
    );
  }
}
