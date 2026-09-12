import 'package:flutter/material.dart';
import '../services/store_lookup_service.dart';
import '../services/local_cache_service.dart';
import '../theme.dart';

class StoreProductsScreen extends StatefulWidget {
  final String storeCode;
  final StoreResult store;
  const StoreProductsScreen({super.key, required this.storeCode, required this.store});

  @override
  State<StoreProductsScreen> createState() => _StoreProductsScreenState();
}

class _StoreProductsScreenState extends State<StoreProductsScreen> {
  bool _loading = true;
  String? _error;
  List<ProductResult> _all = [];
  String _query = '';
  String _category = 'الكل';
  bool _offline = false;
  DateTime? _lastUpdated;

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
      final products = await StoreLookupService.instance.fetchProducts(widget.storeCode);
      await LocalCacheService.instance.saveProducts(widget.storeCode, products);
      setState(() {
        _all = products;
        _loading = false;
        _offline = false;
      });
    } catch (_) {
      final cached = await LocalCacheService.instance.getCachedProducts(widget.storeCode);
      if (cached != null) {
        final updated = await LocalCacheService.instance.getLastUpdated(widget.storeCode);
        setState(() {
          _all = cached;
          _loading = false;
          _offline = true;
          _lastUpdated = updated;
        });
      } else {
        setState(() {
          _error = 'تعذّر تحميل المنتجات. تأكد من الإنترنت وحاول مرة أخرى';
          _loading = false;
        });
      }
    }
  }

  List<String> get _categories =>
      ['الكل', ...{for (final p in _all) p.category}];

  List<ProductResult> get _filtered => _all.where((p) {
        final matchesCategory = _category == 'الكل' || p.category == _category;
        final matchesQuery = _query.isEmpty || p.name.contains(_query);
        return matchesCategory && matchesQuery;
      }).toList();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgGradientBottom,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.bgGradientTop, AppColors.bgGradientBottom],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_forward, color: AppColors.goldBright),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(widget.store.name,
                                    style: AppFonts.tajawal(fontSize: 17, fontWeight: FontWeight.w700).copyWith(height: 1),
                                    overflow: TextOverflow.ellipsis),
                              ),
                              if (widget.store.verified) ...[
                                const SizedBox(width: 4),
                                const Icon(Icons.verified, size: 15, color: AppColors.goldBright),
                              ],
                            ],
                          ),
                          Text('عرض المنتجات فقط، بدون إمكانية الشراء من هنا',
                              style: AppFonts.tajawal(fontSize: 11, color: AppColors.sage)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v.trim()),
                  style: AppFonts.tajawal(color: AppColors.ivory),
                  decoration: InputDecoration(
                    hintText: 'ابحث عن منتج...',
                    hintStyle: const TextStyle(color: Colors.white38),
                    prefixIcon: const Icon(Icons.search, color: AppColors.sage),
                    filled: true,
                    fillColor: AppColors.panel,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              if (_all.isNotEmpty)
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: _categories.map((c) {
                      final selected = c == _category;
                      return Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ChoiceChip(
                          label: Text(c),
                          selected: selected,
                          onSelected: (_) => setState(() => _category = c),
                          labelStyle: TextStyle(
                              color: selected ? const Color(0xFF1B1206) : AppColors.sage, fontSize: 12),
                          selectedColor: AppColors.goldBright,
                          backgroundColor: AppColors.panel,
                          side: BorderSide.none,
                        ),
                      );
                    }).toList(),
                  ),
                ),
              const SizedBox(height: 8),
              if (_offline)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withOpacity(.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      _lastUpdated == null
                          ? 'غير متصل بالإنترنت — تُعرض بيانات آخر تحديث محفوظة'
                          : 'غير متصل بالإنترنت — البيانات من آخر تحديث بتاريخ ${_lastUpdated!.day}/${_lastUpdated!.month}/${_lastUpdated!.year}',
                      textAlign: TextAlign.center,
                      style: AppFonts.tajawal(fontSize: 11, color: AppColors.danger),
                    ),
                  ),
                ),
              Expanded(child: _body()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_error!, textAlign: TextAlign.center, style: AppFonts.tajawal(color: AppColors.danger)),
        ),
      );
    }
    if (_all.isEmpty) {
      return Center(
        child: Text('هذا المتجر لم يضف منتجات بعد',
            style: AppFonts.tajawal(color: AppColors.sage)),
      );
    }
    final list = _filtered;
    if (list.isEmpty) {
      return Center(
        child: Text('لا نتائج مطابقة', style: AppFonts.tajawal(color: AppColors.sage)),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      itemCount: list.length,
      itemBuilder: (context, i) {
        final p = list[i];
        final anyAvailable = p.variants.any((v) => v.available);
        return Opacity(
          opacity: anyAvailable ? 1 : .72,
          child: Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.panel,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.goldDeep.withOpacity(.5)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.goldBright.withOpacity(.12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.goldBright.withOpacity(.35)),
                  ),
                  child: Text(
                    p.category.isEmpty ? 'غذائي' : p.category,
                    style: const TextStyle(
                        color: AppColors.goldBright, fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(height: 8),
                Text(p.name,
                    style: const TextStyle(
                        color: AppColors.ivory, fontSize: 17, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                ...p.variants.map((v) => _variantRow(v.name, v.price, v.available)),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _variantRow(String name, double price, bool available) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(name, style: AppFonts.tajawal(color: AppColors.ivory, fontSize: 13)),
          ),
          Row(
            children: [
              Text('${price.toStringAsFixed(0)} ل.س',
                  style: AppFonts.tajawal(
                      color: AppColors.goldBright, fontWeight: FontWeight.w700, fontSize: 13)),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: (available ? const Color(0xFF7AA874) : AppColors.danger).withOpacity(.16),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  available ? 'متوفر' : 'غير متوفر',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: available ? const Color(0xFF9FCB93) : const Color(0xFFE1998E),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
