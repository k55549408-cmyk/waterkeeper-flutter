import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../models/product.dart';
import '../models/sale.dart';
import '../models/debt.dart';
import '../services/local_store_service.dart';
import '../services/store_directory_service.dart';
import '../theme.dart';
import '../widgets/qty_stepper.dart';

class CustomerScreen extends StatefulWidget {
  const CustomerScreen({super.key});

  @override
  State<CustomerScreen> createState() => _CustomerScreenState();
}

class _CustomerScreenState extends State<CustomerScreen> {
  List<Product> _products = [];
  final List<SaleItem> _cart = [];
  final _searchController = TextEditingController();
  final _nameController = TextEditingController();
  List<Product> _results = [];
  String? _totalMessage;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final products = await LocalStoreService.instance.loadProducts();
    setState(() => _products = products);
  }

  void _onSearchChanged(String q) {
    final query = q.trim().toLowerCase();
    if (query.isEmpty) {
      setState(() => _results = []);
      return;
    }
    setState(() {
      _results = _products
          .where((p) => p.inStock && p.name.toLowerCase().contains(query))
          .take(8)
          .toList();
    });
  }

  String _noStockMsg(String name, int avail) =>
      'المخزون لا يكفي لـ "$name" — المتوفر: $avail';

  void _addToCart(Product p, {ProductVariant? variant}) {
    final idx = _cart.indexWhere(
        (c) => c.productId == p.id && c.variantId == variant?.id);
    final avail = LocalStoreService.availableStock(_products, p.id, variant?.id);
    setState(() {
      if (idx >= 0) {
        // نفس الصنف موجود بالسلة: منزيد كميته بدل سطر جديد.
        final next = _cart[idx].qty + 1;
        if (avail != null && next > avail) {
          _error = _noStockMsg(_cart[idx].name, avail);
        } else {
          _cart[idx].qty = next;
          _error = null;
        }
      } else {
        _cart.add(SaleItem(
          name: variant != null ? '${p.name} — ${variant.name}' : p.name,
          price: variant?.price ?? p.price,
          productId: p.id,
          variantId: variant?.id,
        ));
        _error = null;
      }
      _searchController.clear();
      _results = [];
    });
  }

  /// يضبط كمية سطر بالسلة. لو الكمية المطلوبة أكبر من المخزون بنمنعها
  /// وبنرجّعها لأكبر كمية متوفرة مع رسالة تنبيه.
  void _setQty(int index, int qty) {
    final item = _cart[index];
    final avail =
        LocalStoreService.availableStock(_products, item.productId, item.variantId);
    setState(() {
      if (avail != null && qty > avail) {
        item.qty = avail < 1 ? 1 : avail;
        _error = _noStockMsg(item.name, avail);
      } else {
        item.qty = qty < 1 ? 1 : qty;
        _error = null;
      }
    });
  }

  void _removeFromCart(int index) {
    setState(() => _cart.removeAt(index));
  }

  double get _total => _cart.fold(0, (sum, it) => sum + it.lineTotal);

  void _calcTotal() {
    setState(() {
      _error = null;
      _totalMessage = _cart.isEmpty
          ? 'يرجى إضافة منتجات أولاً إلى القائمة.'
          : 'المبلغ الإجمالي: ${fmtPrice(_total)}';
    });
  }

  Future<void> _markPaid() async {
    setState(() => _error = null);
    if (_cart.isEmpty) {
      setState(() => _error = 'يرجى إضافة منتجات أولاً إلى القائمة.');
      return;
    }
    final stockErr = await LocalStoreService.instance.validateStock(_cart);
    if (stockErr != null) {
      setState(() => _error = stockErr);
      return;
    }
    final sales = await LocalStoreService.instance.loadSales();
    final sale = Sale(
      id: const Uuid().v4(),
      customerName: _nameController.text.trim().isEmpty
          ? 'بدون اسم'
          : _nameController.text.trim(),
      items: List.of(_cart),
      total: _total,
      date: DateTime.now(),
    );
    sales.insert(0, sale);
    await LocalStoreService.instance.saveSales(sales);
    await LocalStoreService.instance.decrementStockForItems(_cart);
    final refreshed = await LocalStoreService.instance.loadProducts();
    StoreDirectoryService.instance.pushProducts(refreshed);
    setState(() {
      _products = refreshed;
      _totalMessage = 'تم تسجيل الفاتورة: ${fmtPrice(_total)}';
      _nameController.clear();
      _cart.clear();
    });
  }

  Future<void> _markDebt() async {
    setState(() => _error = null);
    if (_cart.isEmpty) {
      setState(() => _error = 'يرجى إضافة منتجات أولاً إلى القائمة.');
      return;
    }
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'يرجى كتابة اسم الزبون لتسجيل الدين.');
      return;
    }
    final stockErr = await LocalStoreService.instance.validateStock(_cart);
    if (stockErr != null) {
      setState(() => _error = stockErr);
      return;
    }
    final debts = await LocalStoreService.instance.loadDebts();
    final debt = Debt(
      id: const Uuid().v4(),
      name: name,
      amount: _total,
      items: List.of(_cart),
      date: DateTime.now(),
    );
    debts.insert(0, debt);
    await LocalStoreService.instance.saveDebts(debts);
    await LocalStoreService.instance.decrementStockForItems(_cart);
    final refreshed = await LocalStoreService.instance.loadProducts();
    StoreDirectoryService.instance.pushProducts(refreshed);
    setState(() {
      _products = refreshed;
      _totalMessage = 'تم تسجيل الدين: ${fmtPrice(_total)}';
      _nameController.clear();
      _cart.clear();
    });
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
        title: const Text('قائمة الزبون'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _searchField(),
            if (_results.isNotEmpty) _resultsDropdown(),
            const SizedBox(height: 14),
            _cartList(),
            const SizedBox(height: 14),
            TextField(
              controller: _nameController,
              style: const TextStyle(color: AppColors.ivory),
              decoration: _decoration('اسم الزبون'),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: AppButton(
                onPressed: _calcTotal,
                child: const Text('سعر المشتريات'),
              ),
            ),
            if (_totalMessage != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: GoldGradientBorder(
                  radius: 12,
                  width: 1.1,
                  // رمادي داكن بدل الزجاج (كان يطلع ذهبي لامع فاتح لأنه البلور بيعكس الإطار الذهبي خلفه).
        innerColor: const Color(0xFF1A2428),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(_totalMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: AppColors.goldBright, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: AppButton.tinted(
                    onPressed: _markPaid,
                    colors: const [Color(0xFF335C3A), Color(0xFF7AA874), Color(0xFFA8CB9E), Color(0xFF7AA874)],
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_rounded, size: 18),
                        SizedBox(width: 6),
                        Text('تم الدفع'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton.tinted(
                    onPressed: _markDebt,
                    colors: const [Color(0xFF6E2A22), Color(0xFFC6685B), Color(0xFFE0A398), Color(0xFFC6685B)],
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.account_balance_wallet_outlined, size: 18),
                        SizedBox(width: 6),
                        Text('دين'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_error!,
                    style: const TextStyle(color: AppColors.danger, fontSize: 13)),
              ),
          ],
        ),
      ),
    ),
    );
  }

  Widget _searchField() {
    return TextField(
      controller: _searchController,
      style: const TextStyle(color: AppColors.ivory),
      onChanged: _onSearchChanged,
      decoration: _decoration('ابحث عن منتج لإضافته لسلة الزبون...')
          .copyWith(prefixIcon: const Icon(Icons.search_rounded, color: AppColors.sage)),
    );
  }

  Widget _resultsDropdown() {
    return Container(
      margin: const EdgeInsets.only(top: 6),
      decoration: BoxDecoration(
        color: AppColors.panel2,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.gold),
      ),
      constraints: const BoxConstraints(maxHeight: 220),
      child: ListView(
        shrinkWrap: true,
        children: _results.expand<Widget>((p) {
          if (p.variants.isNotEmpty) {
            return p.variants
                .where((v) => v.stock > 0)
                .map((v) => ListTile(
                      dense: true,
                      title: Text('${p.name} — ${v.name}',
                          style: const TextStyle(color: AppColors.ivory, fontSize: 13)),
                      trailing: Text(fmtPrice(v.price),
                          style: const TextStyle(color: AppColors.goldBright)),
                      onTap: () => _addToCart(p, variant: v),
                    ));
          }
          return [
            ListTile(
              dense: true,
              title: Text(p.name,
                  style: const TextStyle(color: AppColors.ivory, fontSize: 13)),
              trailing: Text(fmtPrice(p.price),
                  style: const TextStyle(color: AppColors.goldBright)),
              onTap: () => _addToCart(p),
            ),
          ];
        }).toList(),
      ),
    );
  }

  Widget _cartList() {
    if (_cart.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.black.withOpacity(.2),
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Text('لم يتم إضافة أي منتجات لقائمة الزبون بعد.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.sage)),
      );
    }
    return Column(
      children: [
        for (var i = 0; i < _cart.length; i++)
          TweenAnimationBuilder<double>(
            key: ValueKey('${_cart[i].productId}_${_cart[i].variantId}_$i'),
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutBack,
            tween: Tween(begin: 0, end: 1),
            builder: (context, value, child) => Opacity(
              opacity: value.clamp(0.0, 1.0),
              child: Transform.translate(offset: Offset(0, (1 - value) * 10), child: child),
            ),
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                          child: Text(_cart[i].name,
                              style: const TextStyle(color: AppColors.ivory))),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close_rounded, color: AppColors.danger, size: 18),
                        onPressed: () => _removeFromCart(i),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      QtyStepper(
                        key: ValueKey('qty_${_cart[i].productId}_${_cart[i].variantId}'),
                        qty: _cart[i].qty,
                        onChanged: (q) => _setQty(i, q),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(fmtPrice(_cart[i].lineTotal),
                              style: const TextStyle(
                                  color: AppColors.goldBright, fontWeight: FontWeight.w700)),
                          if (_cart[i].qty > 1)
                            Text('${fmtPrice(_cart[i].price)} × ${_cart[i].qty}',
                                style: const TextStyle(color: AppColors.sage, fontSize: 11)),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  InputDecoration _decoration(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(color: Colors.white38),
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
