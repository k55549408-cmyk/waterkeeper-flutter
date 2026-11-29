import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../models/product.dart';
import '../models/sale.dart';
import '../models/debt.dart';
import '../services/local_store_service.dart';
import '../services/store_directory_service.dart';
import '../theme.dart';
import '../widgets/qty_stepper.dart';

class DebtsScreen extends StatefulWidget {
  const DebtsScreen({super.key});

  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen> {
  List<Product> _products = [];
  List<Debt> _debts = [];
  final List<SaleItem> _newDebtItems = [];
  final _nameController = TextEditingController();
  final _amountController = TextEditingController();
  final _productSearchController = TextEditingController();
  final _debtsSearchController = TextEditingController();
  List<Product> _searchResults = [];
  String _debtsQuery = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final products = await LocalStoreService.instance.loadProducts();
    final debts = await LocalStoreService.instance.loadDebts();
    setState(() {
      _products = products;
      _debts = debts;
    });
  }

  Future<void> _persistDebts() async {
    await LocalStoreService.instance.saveDebts(_debts);
  }

  void _onProductSearch(String q) {
    final query = q.trim().toLowerCase();
    if (query.isEmpty) {
      setState(() => _searchResults = []);
      return;
    }
    setState(() {
      _searchResults = _products
          .where((p) => p.inStock && p.name.toLowerCase().contains(query))
          .take(8)
          .toList();
    });
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  String _noStockMsg(String name, int avail) =>
      'المخزون لا يكفي لـ "$name" — المتوفر: $avail';

  void _recalcAmount() {
    final total = _newDebtItems.fold<double>(0, (s, it) => s + it.lineTotal);
    _amountController.text =
        _newDebtItems.isEmpty ? '' : total.toStringAsFixed(2);
  }

  void _addDebtItem(Product p, {ProductVariant? v}) {
    final idx = _newDebtItems
        .indexWhere((c) => c.productId == p.id && c.variantId == v?.id);
    final avail = LocalStoreService.availableStock(_products, p.id, v?.id);
    String? warn;
    setState(() {
      if (idx >= 0) {
        // نفس الصنف موجود: منزيد كميته بدل سطر جديد.
        final next = _newDebtItems[idx].qty + 1;
        if (avail != null && next > avail) {
          warn = _noStockMsg(_newDebtItems[idx].name, avail);
        } else {
          _newDebtItems[idx].qty = next;
        }
      } else {
        _newDebtItems.add(SaleItem(
          name: v != null ? '${p.name} — ${v.name}' : p.name,
          price: v?.price ?? p.price,
          productId: p.id,
          variantId: v?.id,
        ));
      }
      _recalcAmount();
      _productSearchController.clear();
      _searchResults = [];
    });
    if (warn != null) _toast(warn!);
  }

  void _setDebtItemQty(int i, int qty) {
    final item = _newDebtItems[i];
    final avail =
        LocalStoreService.availableStock(_products, item.productId, item.variantId);
    String? warn;
    setState(() {
      if (avail != null && qty > avail) {
        item.qty = avail < 1 ? 1 : avail;
        warn = _noStockMsg(item.name, avail);
      } else {
        item.qty = qty < 1 ? 1 : qty;
      }
      _recalcAmount();
    });
    if (warn != null) _toast(warn!);
  }

  void _removeDebtItem(int i) {
    setState(() {
      _newDebtItems.removeAt(i);
      _recalcAmount();
    });
  }

  Future<void> _addDebt() async {
    final name = _nameController.text.trim();
    final amount = double.tryParse(_amountController.text.trim()) ?? 0;
    if (name.isEmpty || amount <= 0) return;
    final stockErr = await LocalStoreService.instance.validateStock(_newDebtItems);
    if (stockErr != null) {
      if (mounted) _toast(stockErr);
      return;
    }
    final debt = Debt(
      id: const Uuid().v4(),
      name: name,
      amount: amount,
      items: List.of(_newDebtItems),
      date: DateTime.now(),
    );
    setState(() {
      _debts.insert(0, debt);
      _nameController.clear();
      _amountController.clear();
      _newDebtItems.clear();
    });
    await _persistDebts();
    await LocalStoreService.instance.decrementStockForItems(debt.items);
    final refreshed = await LocalStoreService.instance.loadProducts();
    StoreDirectoryService.instance.pushProducts(refreshed);
    if (mounted) setState(() => _products = refreshed);
  }

  Future<void> _payDebt(Debt debt) async {
    final sales = await LocalStoreService.instance.loadSales();
    sales.insert(
      0,
      Sale(
        id: const Uuid().v4(),
        customerName: debt.name,
        items: debt.items.isNotEmpty
            ? debt.items
            : [SaleItem(name: 'سداد دين', price: debt.amount)],
        total: debt.amount,
        date: DateTime.now(),
      ),
    );
    await LocalStoreService.instance.saveSales(sales);
    setState(() => _debts.removeWhere((d) => d.id == debt.id));
    await _persistDebts();
  }

  Future<void> _applyDebtPayment(Debt debt, String newName, double? payment) async {
    debt.name = newName;
    if (payment != null) {
      final sales = await LocalStoreService.instance.loadSales();
      sales.insert(
        0,
        Sale(
          id: const Uuid().v4(),
          customerName: debt.name,
          items: [SaleItem(name: 'دفعة على الحساب', price: payment)],
          total: payment,
          date: DateTime.now(),
        ),
      );
      await LocalStoreService.instance.saveSales(sales);
      debt.amount = debt.amount - payment;
    }
    if (debt.amount <= 0) {
      setState(() => _debts.removeWhere((d) => d.id == debt.id));
    } else {
      setState(() {});
    }
    await _persistDebts();
  }

  Future<void> _removeDebtLinkedItem(Debt debt, int idx) async {
    setState(() {
      final it = debt.items.removeAt(idx);
      debt.amount = (debt.amount - it.lineTotal).clamp(0, double.infinity);
    });
    await _persistDebts();
  }

  void _openEditDebt(Debt debt) {
    showDialog(context: context, builder: (_) => _DebtEditDialog(
      debt: debt,
      onRemoveItem: (idx) => _removeDebtLinkedItem(debt, idx),
      onApply: (name, payment) => _applyDebtPayment(debt, name, payment),
    ));
  }

  Future<void> _deleteDebt(Debt debt) async {
    setState(() => _debts.removeWhere((d) => d.id == debt.id));
    await _persistDebts();
  }

  List<Debt> get _filteredDebts {
    final q = _debtsQuery.trim();
    if (q.isEmpty) return _debts;
    return _debts.where((d) => d.name.contains(q)).toList();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredDebts;
    return LuxuryBackground(
      child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        foregroundColor: AppColors.ivory,
        title: const Text('الديون'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _nameController,
            style: const TextStyle(color: AppColors.ivory),
            decoration: _decoration('اسم الزبون'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _productSearchController,
            style: const TextStyle(color: AppColors.ivory),
            onChanged: _onProductSearch,
            decoration: _decoration('ابحث عن منتج أخذه الزبون لإضافته للدين...'),
          ),
          if (_searchResults.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 6),
              decoration: BoxDecoration(
                color: AppColors.panel2,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.gold),
              ),
              constraints: const BoxConstraints(maxHeight: 200),
              child: ListView(
                shrinkWrap: true,
                children: _searchResults.expand<Widget>((p) {
                  if (p.variants.isNotEmpty) {
                    return p.variants.where((v) => v.stock > 0).map((v) => ListTile(
                          dense: true,
                          title: Text('${p.name} — ${v.name}',
                              style: const TextStyle(color: AppColors.ivory, fontSize: 13)),
                          trailing: Text(fmtPrice(v.price),
                              style: const TextStyle(color: AppColors.goldBright)),
                          onTap: () => _addDebtItem(p, v: v),
                        ));
                  }
                  return [
                    ListTile(
                      dense: true,
                      title: Text(p.name,
                          style: const TextStyle(color: AppColors.ivory, fontSize: 13)),
                      trailing: Text(fmtPrice(p.price),
                          style: const TextStyle(color: AppColors.goldBright)),
                      onTap: () => _addDebtItem(p),
                    ),
                  ];
                }).toList(),
              ),
            ),
          if (_newDebtItems.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Column(
                children: [
                  for (var i = 0; i < _newDebtItems.length; i++)
                    Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.panel,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                  child: Text(_newDebtItems[i].name,
                                      style: const TextStyle(color: AppColors.ivory))),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.close_rounded, color: AppColors.danger, size: 16),
                                onPressed: () => _removeDebtItem(i),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              QtyStepper(
                                key: ValueKey('dqty_${_newDebtItems[i].productId}_${_newDebtItems[i].variantId}'),
                                qty: _newDebtItems[i].qty,
                                onChanged: (q) => _setDebtItemQty(i, q),
                              ),
                              Text(fmtPrice(_newDebtItems[i].lineTotal),
                                  style: const TextStyle(color: AppColors.goldBright)),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          TextField(
            controller: _amountController,
            keyboardType: TextInputType.number,
            style: const TextStyle(color: AppColors.ivory),
            decoration: _decoration('السعر النهائي (ل.س)'),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: AppButton(
              onPressed: _addDebt,
              child: const Text('+ إضافة دين'),
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _debtsSearchController,
            style: const TextStyle(color: AppColors.ivory),
            onChanged: (v) => setState(() => _debtsQuery = v),
            decoration: _decoration('ابحث باسم الزبون...')
                .copyWith(prefixIcon: const Icon(Icons.search_rounded, color: AppColors.sage)),
          ),
          const SizedBox(height: 10),
          Text(
            _debtsQuery.isEmpty
                ? '${_debts.length} دينًا مسجّلًا'
                : '${filtered.length} من ${_debts.length} دينًا مسجّلًا',
            style: const TextStyle(color: AppColors.sage, fontSize: 12),
          ),
          const SizedBox(height: 10),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 30),
              child: Center(
                child: Column(
                  children: [
                    Icon(Icons.check_circle_outline,
                        size: 56, color: AppColors.gold.withOpacity(.4)),
                    const SizedBox(height: 16),
                    Text(
                        _debtsQuery.isEmpty ? 'لا توجد ديون مسجّلة' : 'لا نتائج مطابقة',
                        style: AppFonts.screenTitle(color: AppColors.ivory).copyWith(fontSize: 16)),
                    const SizedBox(height: 6),
                    Text(
                        _debtsQuery.isEmpty
                            ? 'أضف دينًا جديدًا من الأعلى وتابع أرصدة زبائنك من هون'
                            : 'جرّب اسم زبون تاني',
                        textAlign: TextAlign.center,
                        style: AppFonts.caption()),
                  ],
                ),
              ),
            )
          else
            for (final debt in filtered) _debtCard(debt),
        ],
      ),
    ),
    );
  }

  Widget _debtCard(Debt debt) {
    return TweenAnimationBuilder<double>(
      key: ValueKey(debt.id),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutBack,
      tween: Tween(begin: 0, end: 1),
      builder: (context, value, child) => Opacity(
        opacity: value.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(0, (1 - value) * 12), child: child),
      ),
      child: Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.charcoal,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.teal, width: 1.1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(debt.name,
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 15)),
              Text(DateFormat('d MMM y، h:mm a', 'ar').format(debt.date),
                  style: const TextStyle(color: AppColors.line, fontSize: 11)),
            ],
          ),
          if (debt.items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                debt.items.map((i) => '${i.name}${i.qty > 1 ? ' ×${i.qty}' : ''} (${fmtPrice(i.lineTotal)})').join('، '),
                style: const TextStyle(color: AppColors.line, fontSize: 12),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(fmtPrice(debt.amount),
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16)),
              Row(
                children: [
                  _smallBtn('تم السداد', AppColors.teal, () => _payDebt(debt)),
                  const SizedBox(width: 6),
                  _smallBtn('تعديل', AppColors.goldBright, () => _openEditDebt(debt)),
                  const SizedBox(width: 6),
                  _smallBtn('حذف', AppColors.danger, () => _deleteDebt(debt)),
                ],
              ),
            ],
          ),
        ],
      ),
      ),
    );
  }

  Widget _smallBtn(String label, Color color, VoidCallback onTap) {
    return Material(
      color: color == AppColors.teal ? AppColors.teal : Colors.white.withOpacity(.10),
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        splashColor: Colors.white.withOpacity(.25),
        highlightColor: Colors.white.withOpacity(.10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: color == AppColors.teal ? AppColors.teal : Colors.white.withOpacity(.5)),
          ),
          child: Text(label,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12)),
        ),
      ),
    );
  }

  InputDecoration _decoration(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.black38),
        filled: true,
        fillColor: AppColors.panel.withOpacity(.6),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: AppColors.goldSoft.withOpacity(.16)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: BorderSide(color: AppColors.goldSoft.withOpacity(.16)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: const BorderSide(color: AppColors.goldBright, width: 1.3),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      );
}

/// يطابق debtEditOverlay بالأصل: تعديل الاسم، حذف أغراض مرتبطة، وتسديد
/// جزئي أو كامل (يُسجَّل كبيع، ويُحذف الدين تلقائيًا إذا وصل الصفر).
class _DebtEditDialog extends StatefulWidget {
  final Debt debt;
  final void Function(int idx) onRemoveItem;
  final void Function(String name, double? payment) onApply;
  const _DebtEditDialog({required this.debt, required this.onRemoveItem, required this.onApply});

  @override
  State<_DebtEditDialog> createState() => _DebtEditDialogState();
}

class _DebtEditDialogState extends State<_DebtEditDialog> {
  late final TextEditingController _name;
  final _paymentController = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.debt.name);
  }

  void _apply() {
    final trimmedName = _name.text.trim();
    if (trimmedName.isEmpty) {
      setState(() => _error = 'يرجى إدخال اسم الزبون.');
      return;
    }
    final raw = _paymentController.text.trim();
    double? payment;
    if (raw.isNotEmpty) {
      payment = double.tryParse(raw);
      if (payment == null || payment <= 0) {
        setState(() => _error = 'يرجى إدخال مبلغ مقبوض صحيح.');
        return;
      }
      if (payment > widget.debt.amount) {
        setState(() => _error = 'المبلغ المقبوض أكبر من المتبقي على الدين.');
        return;
      }
    }
    widget.onApply(trimmedName, payment);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final debt = widget.debt;
    return StatefulBuilder(builder: (context, setLocal) {
      return AlertDialog(
        backgroundColor: AppColors.panel2,
        title: const Text('تعديل / تسديد الدين', style: TextStyle(color: AppColors.ivory)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _name,
                style: const TextStyle(color: AppColors.ivory),
                decoration: const InputDecoration(
                  labelText: 'اسم الزبون',
                  labelStyle: TextStyle(color: AppColors.sage),
                  enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.black26)),
                ),
              ),
              const SizedBox(height: 14),
              const Text('الأغراض المسجّلة على هذا الدين',
                  style: TextStyle(color: AppColors.sage, fontSize: 12)),
              const SizedBox(height: 6),
              if (debt.items.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text('لا توجد أغراض مرتبطة — الدين مبلغ فقط.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.sage, fontSize: 12)),
                )
              else
                for (var i = 0; i < debt.items.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                            child: Text(
                                '${debt.items[i].name}${debt.items[i].qty > 1 ? ' ×${debt.items[i].qty}' : ''}',
                                style: const TextStyle(color: AppColors.ivory, fontSize: 13))),
                        Text(fmtPrice(debt.items[i].lineTotal),
                            style: const TextStyle(
                                color: AppColors.goldBright, fontWeight: FontWeight.bold)),
                        IconButton(
                          iconSize: 16,
                          color: AppColors.danger,
                          icon: const Icon(Icons.close_rounded),
                          tooltip: 'أعاد الزبون هذا الغرض / إزالته من الدين',
                          onPressed: () {
                            widget.onRemoveItem(i);
                            setLocal(() {});
                          },
                        ),
                      ],
                    ),
                  ),
              const SizedBox(height: 14),
              const Text('المبلغ المتبقي حاليًا', style: TextStyle(color: AppColors.sage, fontSize: 12)),
              const SizedBox(height: 4),
              Center(
                child: Text(fmtPrice(debt.amount),
                    style: const TextStyle(
                        color: AppColors.goldBright, fontWeight: FontWeight.w800, fontSize: 18)),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _paymentController,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: AppColors.ivory),
                decoration: const InputDecoration(
                  labelText: 'مبلغ مقبوض من الزبون الآن (سداد جزئي أو كامل)',
                  labelStyle: TextStyle(color: AppColors.sage, fontSize: 12),
                  hintText: 'مثال: 5000',
                  hintStyle: TextStyle(color: Colors.black38),
                  enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.black26)),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إلغاء', style: TextStyle(color: AppColors.sage)),
          ),
          AppButton(
            onPressed: _apply,
            height: 42,
            child: const Text('تطبيق'),
          ),
        ],
      );
    });
  }
}
