import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../models/product.dart';
import '../services/local_store_service.dart';
import '../services/store_directory_service.dart';
import '../theme.dart';
import '../widgets/product_card.dart';

enum SortMode { name, priceAsc, priceDesc, mostOrdered }

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  static const categories = ['', 'غذائي', 'تنظيف', 'أدوات تعليمية', 'سناكات'];

  List<Product> _all = [];
  String _query = '';
  String _category = '';
  SortMode _sort = SortMode.name;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await LocalStoreService.instance.loadProducts();
    setState(() {
      _all = items;
      _loading = false;
    });
    // يضمن وصول المنتجات لدليل D1 حتى لو صار منح الرقم الفريد بعد إضافتها.
    StoreDirectoryService.instance.pushProducts(items);
  }

  Future<void> _persist() async {
    await LocalStoreService.instance.saveProducts(_all);
    StoreDirectoryService.instance.pushProducts(_all);
  }

  List<Product> get _filtered {
    var list = _all.where((p) {
      final q = _query.trim().toLowerCase();
      final matchesQuery = q.isEmpty || p.name.toLowerCase().contains(q);
      final matchesCat = _category.isEmpty || (p.category) == _category;
      return matchesQuery && matchesCat;
    }).toList();

    switch (_sort) {
      case SortMode.name:
        list.sort((a, b) => a.name.compareTo(b.name));
        break;
      case SortMode.priceAsc:
        list.sort((a, b) => a.price.compareTo(b.price));
        break;
      case SortMode.priceDesc:
        list.sort((a, b) => b.price.compareTo(a.price));
        break;
      case SortMode.mostOrdered:
        list.sort((a, b) => b.orderCount.compareTo(a.orderCount));
        break;
    }
    return list;
  }

  void _openEditor({Product? existing}) {
    showDialog(
      context: context,
      builder: (_) => _ProductEditorDialog(
        existing: existing,
        onSave: (p) async {
          setState(() {
            final idx = _all.indexWhere((e) => e.id == p.id);
            if (idx >= 0) {
              _all[idx] = p;
            } else {
              _all.add(p);
            }
          });
          await _persist();
        },
      ),
    );
  }

  void _delete(Product p) async {
    setState(() => _all.removeWhere((e) => e.id == p.id));
    await _persist();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    return LuxuryBackground(
      child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        title: const Text('قائمة المنتجات'),
        foregroundColor: AppColors.ivory,
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: Colors.transparent,
        elevation: 0,
        onPressed: () => _openEditor(),
        child: const GlassCircle(
          size: 56,
          child: Icon(Icons.add_rounded, color: AppColors.goldBright, size: 26),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: TextField(
                    style: const TextStyle(color: AppColors.ivory),
                    decoration: InputDecoration(
                      hintText: 'ابحث عن اسم المنتج…',
                      hintStyle: const TextStyle(color: Colors.white38),
                      prefixIcon: const Icon(Icons.search_rounded, color: AppColors.sage),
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
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: categories.map((c) {
                      final active = c == _category;
                      return Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ChoiceChip(
                          label: Text(c.isEmpty ? 'الكل' : c),
                          selected: active,
                          onSelected: (_) => setState(() => _category = c),
                          selectedColor: AppColors.goldBright,
                          backgroundColor: AppColors.panel,
                          labelStyle: TextStyle(
                            color: active ? const Color(0xFF1B1206) : AppColors.sage,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('عرض ${filtered.length} من أصل ${_all.length} منتجًا',
                          style: const TextStyle(color: AppColors.sage, fontSize: 12)),
                      DropdownButton<SortMode>(
                        value: _sort,
                        dropdownColor: AppColors.panel,
                        underline: const SizedBox(),
                        style: const TextStyle(color: AppColors.ivory, fontSize: 12),
                        items: const [
                          DropdownMenuItem(value: SortMode.name, child: Text('ترتيب: الاسم')),
                          DropdownMenuItem(value: SortMode.priceAsc, child: Text('السعر: الأقل')),
                          DropdownMenuItem(value: SortMode.priceDesc, child: Text('السعر: الأعلى')),
                          DropdownMenuItem(value: SortMode.mostOrdered, child: Text('الأكثر طلبًا')),
                        ],
                        onChanged: (v) => setState(() => _sort = v ?? SortMode.name),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(
                          child: Text('لا توجد نتائج',
                              style: TextStyle(color: AppColors.sage)),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 14),
                          itemBuilder: (context, i) {
                            final p = filtered[i];
                            return TweenAnimationBuilder<double>(
                              key: ValueKey(p.id),
                              duration: const Duration(milliseconds: 380),
                              curve: Curves.easeOutBack,
                              tween: Tween(begin: 0, end: 1),
                              builder: (context, value, child) => Opacity(
                                opacity: value.clamp(0.0, 1.0),
                                child: Transform.translate(
                                    offset: Offset(0, (1 - value) * 12), child: child),
                              ),
                              child: ProductCard(
                                product: p,
                                onEdit: () => _openEditor(existing: p),
                                onDelete: () => _delete(p),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    ),
    );
  }
}

class _ProductEditorDialog extends StatefulWidget {
  final Product? existing;
  final void Function(Product) onSave;
  const _ProductEditorDialog({this.existing, required this.onSave});

  @override
  State<_ProductEditorDialog> createState() => _ProductEditorDialogState();
}

/// يحوّل الأرقام العربية/الهندية (٠-٩) والفارسية (۰-۹) لأرقام لاتينية عادية
/// عشان double.tryParse يقدر يفهمها. بدون هالتحويل، لو الكيبورد رجع رقم
/// عربي، السعر كان يترجم 0 بصمت ويوهم المستخدم إنه ما ضاف نوع صالح.
String _normalizeDigits(String input) {
  const easternArabic = '٠١٢٣٤٥٦٧٨٩';
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  final buffer = StringBuffer();
  for (final ch in input.split('')) {
    final eastIdx = easternArabic.indexOf(ch);
    final persIdx = persian.indexOf(ch);
    if (eastIdx != -1) {
      buffer.write(eastIdx.toString());
    } else if (persIdx != -1) {
      buffer.write(persIdx.toString());
    } else {
      buffer.write(ch);
    }
  }
  return buffer.toString();
}

class _ProductEditorDialogState extends State<_ProductEditorDialog> {
  late final TextEditingController _name;
  late String _category;
  late List<ProductVariant> _variants;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _name = TextEditingController(text: e?.name ?? '');
    _category = e?.category.isNotEmpty == true ? e!.category : _ProductsScreenState.categories[1];
    _variants = e != null && e.variants.isNotEmpty
        ? e.variants.map((v) => ProductVariant(id: v.id, name: v.name, price: v.price, stock: v.stock)).toList()
        : [ProductVariant(id: const Uuid().v4(), name: '', price: 0, stock: 1)];
  }

  void _addVariant() {
    setState(() => _variants.add(ProductVariant(id: const Uuid().v4(), name: '', price: 0, stock: 1)));
  }

  void _removeVariant(int idx) {
    if (_variants.length <= 1) return;
    setState(() => _variants.removeAt(idx));
  }

  void _save() {
    final name = _name.text.trim();
    final validVariants = _variants
        .where((v) => v.name.trim().isNotEmpty && v.price > 0)
        .toList();
    if (name.isEmpty || validVariants.isEmpty) {
      setState(() => _error = 'يرجى إدخال اسم المنتج ونوع واحد على الأقل بسعر صحيح.');
      return;
    }
    final product = Product(
      id: widget.existing?.id ?? const Uuid().v4(),
      name: name,
      price: validVariants.first.price,
      desc: widget.existing?.desc ?? '',
      category: _category,
      stock: validVariants.fold<int>(0, (s, v) => s + v.stock),
      barcode: widget.existing?.barcode,
      orderCount: widget.existing?.orderCount ?? 0,
      variants: validVariants,
    );
    widget.onSave(product);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      backgroundColor: AppColors.panel2,
      title: Text(widget.existing == null ? 'إضافة منتج' : 'تعديل منتج',
          style: const TextStyle(color: AppColors.ivory)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _field('اسم المنتج', _name),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: DropdownButtonFormField<String>(
                value: _category,
                dropdownColor: AppColors.panel2,
                style: const TextStyle(color: AppColors.ivory),
                decoration: const InputDecoration(
                  labelText: 'الفئة',
                  labelStyle: TextStyle(color: AppColors.sage),
                  enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                ),
                items: _ProductsScreenState.categories
                    .where((c) => c.isNotEmpty)
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
                onChanged: (v) => setState(() => _category = v ?? _category),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 12)),
              ),
            Align(
              alignment: Alignment.centerRight,
              child: Text('أنواع المنتج (يجب إضافة نوع واحد على الأقل بسعره الخاص)',
                  style: const TextStyle(color: AppColors.sage, fontSize: 12)),
            ),
            const SizedBox(height: 8),
            ..._variants.asMap().entries.map((entry) => _variantRow(entry.key, entry.value)),
            Material(
              color: AppColors.goldBright.withOpacity(.12),
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                onTap: _addVariant,
                borderRadius: BorderRadius.circular(999),
                splashColor: AppColors.goldBright.withOpacity(.28),
                highlightColor: AppColors.goldBright.withOpacity(.12),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add_rounded, size: 16, color: AppColors.goldBright),
                      SizedBox(width: 4),
                      Text('إضافة نوع',
                          style: TextStyle(color: AppColors.goldBright, fontWeight: FontWeight.w600, fontSize: 13)),
                    ],
                  ),
                ),
              ),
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
          onPressed: _save,
          height: 42,
          child: const Text('حفظ المنتج'),
        ),
      ],
    );
  }

  /// ⚠️ سطرين بدل سطر واحد: سابقًا كان بنفس السطر خانتين (اسم النوع +
  /// السعر) + 3 أزرار + عدّاد، فبحوار ضيق ما كان يضل للخانتين عرض كافي —
  /// حشوة الخانة (18 من كل جهة بالثيم) كانت تاكل مساحة النص كلها، فالنص
  /// المكتوب ما كان بيبين. هلق: سطر للخانتين بعرض كامل، وسطر تحته للكمية
  /// والحذف. وكل خانة إلها key ثابت (id النوع) حتى ما تتلخبط القيم عند
  /// حذف نوع من النص.
  Widget _variantRow(int idx, ProductVariant v) {
    const fieldPad = EdgeInsets.symmetric(horizontal: 12, vertical: 12);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextFormField(
                  key: ValueKey('vname_${v.id}'),
                  initialValue: v.name,
                  style: const TextStyle(color: AppColors.ivory, fontSize: 14),
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: fieldPad,
                    hintText: 'اسم النوع (مثال: كبير)',
                    hintStyle: TextStyle(fontSize: 12),
                  ),
                  onChanged: (val) => _variants[idx] = ProductVariant(
                      id: _variants[idx].id, name: val, price: _variants[idx].price, stock: _variants[idx].stock),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextFormField(
                  key: ValueKey('vprice_${v.id}'),
                  initialValue: v.price == 0 ? '' : v.price.toString(),
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: AppColors.ivory, fontSize: 14),
                  decoration: const InputDecoration(
                    isDense: true,
                    contentPadding: fieldPad,
                    hintText: 'السعر',
                    hintStyle: TextStyle(fontSize: 12),
                  ),
                  onChanged: (val) => _variants[idx] = ProductVariant(
                      id: _variants[idx].id,
                      name: _variants[idx].name,
                      price: double.tryParse(_normalizeDigits(val)) ?? 0,
                      stock: _variants[idx].stock),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              const Text('الكمية', style: TextStyle(color: AppColors.sage, fontSize: 11)),
              IconButton(
                iconSize: 20,
                visualDensity: VisualDensity.compact,
                color: AppColors.sage,
                onPressed: () => setState(() {
                  final cur = _variants[idx];
                  final nv = cur.stock > 0 ? cur.stock - 1 : 0;
                  _variants[idx] = ProductVariant(id: cur.id, name: cur.name, price: cur.price, stock: nv);
                }),
                icon: const Icon(Icons.remove_circle_outline),
              ),
              SizedBox(
                width: 28,
                child: Text('${v.stock}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: v.stock <= 0 ? AppColors.danger : AppColors.ivory, fontSize: 14)),
              ),
              IconButton(
                iconSize: 20,
                visualDensity: VisualDensity.compact,
                color: AppColors.sage,
                onPressed: () => setState(() {
                  final cur = _variants[idx];
                  _variants[idx] = ProductVariant(id: cur.id, name: cur.name, price: cur.price, stock: cur.stock + 1);
                }),
                icon: const Icon(Icons.add_circle_outline),
              ),
              const SizedBox(width: 8),
              IconButton(
                iconSize: 20,
                visualDensity: VisualDensity.compact,
                color: AppColors.danger,
                onPressed: () => _removeVariant(idx),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _field(String label, TextEditingController c,
      {TextInputType? keyboardType}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: c,
        keyboardType: keyboardType,
        style: const TextStyle(color: AppColors.ivory),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: AppColors.sage),
          enabledBorder: const UnderlineInputBorder(
              borderSide: BorderSide(color: Colors.white24)),
        ),
      ),
    );
  }
}
