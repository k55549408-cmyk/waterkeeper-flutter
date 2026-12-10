import 'package:uuid/uuid.dart';
import '../models/debt.dart';
import '../models/product.dart';
import '../main.dart' show restartWaterkeeperApp;
import '../models/sale.dart';
import '../theme.dart';
import 'auth_service.dart';
import 'backup_service.dart';
import 'firestore_service.dart';
import 'issue_service.dart';
import 'local_store_service.dart';
import 'realtime_status_service.dart';
import 'store_directory_service.dart';
import 'subscription_service.dart';

/// خطة تنفيذ أداة: القراءة بتنفّذ مباشرة، والكتابة (إضافة/تعديل بيانات)
/// بتنعرض للتاجر بـ [summary] وما بتتنفّذ إلا بعد تأكيده.
class ToolPlan {
  final String? error;
  final bool isWrite;
  final String summary;
  final Future<String> Function() run;
  ToolPlan.error(this.error)
      : isWrite = false,
        summary = '',
        run = _none;
  ToolPlan.read(this.run)
      : error = null,
        isWrite = false,
        summary = '';
  ToolPlan.write(this.summary, this.run)
      : error = null,
        isWrite = true;
  static Future<String> _none() async => '';
}

/// معلومة ناقصة بطلب تغيير بيانات: بدل ما نخمّن قيمة (سعر/كمية/مبلغ)، بنسأل
/// التاجر عنها. [field] اسم الحقل بمعطيات الأداة.
class NeedInfo {
  final String question;
  final String field;
  final bool allowAll; // الجواب "الكل" مقبول (تسديد كامل الدين)
  final bool bail; // الطلب مألَّف من الموديل: ما منسأل، بنقول "ما فهمت" ونوقف
  const NeedInfo(this.question, this.field, {this.allowAll = false, this.bail = false});
}

/// أدوات المساعد: كل شي بيتنفّذ بالكود (دقيق) على بيانات المتجر المحلية.
/// الموديل بس بيختار الأداة والمعطيات من كلام التاجر.
class AssistantTools {
  AssistantTools._();
  static final instance = AssistantTools._();

  final _store = LocalStoreService.instance;

  // ---------- أدوات مساعدة ----------
  static String _norm(String s) => s
      .replaceAll(RegExp(r'[\u064B-\u065F\u0640]'), '')
      .replaceAll(RegExp('[إأآ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim()
      .toLowerCase();

  static String _digits(String s) {
    const ar = '٠١٢٣٤٥٦٧٨٩';
    var out = s;
    for (var i = 0; i < 10; i++) {
      out = out.replaceAll(ar[i], '$i');
    }
    return out.replaceAll('٫', '.').replaceAll('،', '').replaceAll(',', '');
  }

  static double? _num(dynamic v) =>
      v == null ? null : double.tryParse(_digits(v.toString()).trim());

  static int? _int(dynamic v) => _num(v)?.round();

  static String _str(dynamic v) => (v ?? '').toString().trim();

  DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  // ---------- نقطة الدخول ----------
  Future<ToolPlan> plan(String tool, Map<String, dynamic> a) async {
    try {
      switch (tool) {
        case 'sales_summary':
          return ToolPlan.read(() => _salesSummary(_str(a['period'])));
        case 'top_products':
          return ToolPlan.read(() => _topProducts(_str(a['period'])));
        case 'list_debts':
          return ToolPlan.read(_listDebts);
        case 'low_stock':
          return ToolPlan.read(_lowStock);
        case 'find_product':
          return ToolPlan.read(() => _findProduct(_str(a['query'])));
        case 'account_status':
          return ToolPlan.read(_accountStatus);
        case 'store_name':
          return ToolPlan.read(_storeName);
        case 'top_customers':
          return ToolPlan.read(() => _topCustomers(_str(a['period'])));
        case 'customer_history':
          return ToolPlan.read(() => _customerHistory(_str(a['customer'])));
        case 'last_sales':
          return ToolPlan.read(() => _lastSales(_int(a['limit']) ?? 5));
        case 'product_sales':
          return ToolPlan.read(() => _productSales(_str(a['name']), _str(a['period'])));
        case 'customer_debts':
          return ToolPlan.read(() => _customerDebts(_str(a['customer'])));
        case 'inventory_overview':
          return ToolPlan.read(_inventory);
        case 'developer_replies':
          return ToolPlan.read(_developerReplies);
        case 'backup':
          return _backup();
        case 'restore_backup':
          return _restore();
        case 'send_to_developer':
          return _sendToDeveloper(a);
        case 'switch_google_account':
          return _switchGoogleAccount();
        case 'delete_sale':
          return _deleteSale(a);
        case 'delete_debt':
          return _deleteDebt(a);
        case 'edit_debt_amount':
          return _editDebt(a);
        case 'set_price':
          return _setPrice(a);
        case 'add_stock':
          return _addStock(a);
        case 'rename_product':
          return _rename(a);
        case 'delete_product':
          return _deleteProduct(a);
        case 'add_product':
          return _addProduct(a);
        case 'set_stock':
          return _setStock(a);
        case 'record_sale':
          return _record(a, debt: false);
        case 'add_debt':
          return _record(a, debt: true);
        case 'pay_debt':
          return _payDebt(a);
        case 'unsupported':
          return ToolPlan.read(() async =>
              'ما فيني أعمل فواتير أو أبعتها على واتساب من هون. فيني أسجّل بيع أو دين، وأجاوب عن المبيعات والمخزون والزبائن.');
      }
    } catch (_) {
      return ToolPlan.error('صار خطأ بتنفيذ الطلب.');
    }
    return ToolPlan.error(noToolReply);
  }

  // ---------- قراءة ----------
  /// نطاق الفترة: (من، إلى (حصري)، وصف).
  ({DateTime from, DateTime to, String label}) _range(String period) {
    final now = DateTime.now();
    final today = _day(now);
    final tomorrow = today.add(const Duration(days: 1));
    switch (period) {
      case 'yesterday':
        return (from: today.subtract(const Duration(days: 1)), to: today, label: 'أمس');
      case 'week':
        return (from: today.subtract(const Duration(days: 6)), to: tomorrow, label: 'آخر 7 أيام');
      case 'month':
        return (from: DateTime(now.year, now.month, 1), to: tomorrow, label: 'هالشهر');
      case 'last_month':
        return (from: DateTime(now.year, now.month - 1, 1), to: DateTime(now.year, now.month, 1), label: 'الشهر الماضي');
      case 'all':
        return (from: DateTime(2000), to: tomorrow, label: 'من البداية');
      default:
        return (from: today, to: tomorrow, label: 'اليوم');
    }
  }

  Future<List<Sale>> _salesIn(String period) async {
    final r = _range(period);
    return (await _store.loadSales())
        .where((s) => !s.date.isBefore(r.from) && s.date.isBefore(r.to))
        .toList();
  }

  bool _same(String a, String b) {
    final x = _norm(a), y = _norm(b);
    return x.isNotEmpty && y.isNotEmpty && (x.contains(y) || y.contains(x));
  }

  String _d(DateTime d) => '${d.day}/${d.month}';

  Future<String> _salesSummary(String period) async {
    final r = _range(period);
    final sales = await _salesIn(period);
    if (sales.isEmpty) return 'ما في مبيعات ${r.label}.';
    final total = sales.fold<double>(0, (a, b) => a + b.total);
    final avg = total / sales.length;
    return 'مبيعات ${r.label}: ${fmtPrice(total)}\n'
        'عدد الفواتير: ${sales.length}، متوسط الفاتورة: ${fmtPrice(avg)}';
  }

  Future<String> _topProducts(String period) async {
    final qty = <String, int>{};
    for (final s in await _salesIn(period.isEmpty ? 'month' : period)) {
      for (final it in s.items) {
        final n = it.name.trim();
        if (n.isEmpty || n == 'سداد دين' || n == 'دفعة على الحساب') continue;
        qty[n] = (qty[n] ?? 0) + it.qty;
      }
    }
    if (qty.isEmpty) return 'ما في مبيعات بهالفترة.';
    final top = qty.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return 'الأكثر مبيعًا:\n${[
      for (var i = 0; i < top.length && i < 5; i++) '${i + 1}. ${top[i].key} — ${top[i].value}'
    ].join('\n')}';
  }

  Future<String> _topCustomers(String period) async {
    final per = <String, double>{};
    for (final s in await _salesIn(period.isEmpty ? 'month' : period)) {
      final n = (s.customerName ?? '').trim();
      if (n.isEmpty || n == 'بدون اسم') continue;
      per[n] = (per[n] ?? 0) + s.total;
    }
    if (per.isEmpty) return 'ما في مبيعات بأسماء زبائن بهالفترة.';
    final top = per.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return 'أكثر الزبائن شراءً:\n${[
      for (var i = 0; i < top.length && i < 5; i++) '${i + 1}. ${top[i].key} — ${fmtPrice(top[i].value)}'
    ].join('\n')}';
  }

  Future<String> _customerHistory(String customer) async {
    if (customer.isEmpty) return 'حدد اسم الزبون.';
    final mine = (await _store.loadSales()).where((s) => _same(s.customerName ?? '', customer)).toList();
    if (mine.isEmpty) return 'ما في مشتريات مسجّلة لـ "$customer".';
    final total = mine.fold<double>(0, (a, b) => a + b.total);
    final lines = [
      for (final s in mine.take(6))
        '${_d(s.date)} — ${fmtPrice(s.total)} — ${s.items.take(3).map((i) => i.qty > 1 ? '${i.qty}×${i.name}' : i.name).join('، ')}'
    ];
    return '${mine.first.customerName}: ${mine.length} فاتورة بمجموع ${fmtPrice(total)}\nآخر المشتريات:\n${lines.join('\n')}';
  }

  Future<String> _lastSales(int limit) async {
    final all = await _store.loadSales();
    if (all.isEmpty) return 'ما في فواتير بعد.';
    final n = limit.clamp(1, 10);
    return 'آخر الفواتير:\n${[
      for (final s in all.take(n)) '${_d(s.date)} — ${s.customerName ?? 'بدون اسم'} — ${fmtPrice(s.total)}'
    ].join('\n')}';
  }

  Future<String> _productSales(String name, String period) async {
    if (name.isEmpty) return 'حدد اسم المنتج.';
    var qty = 0;
    var money = 0.0;
    for (final s in await _salesIn(period.isEmpty ? 'month' : period)) {
      for (final it in s.items) {
        if (_same(it.name, name)) {
          qty += it.qty;
          money += it.lineTotal;
        }
      }
    }
    final r = _range(period.isEmpty ? 'month' : period);
    if (qty == 0) return 'ما انباع "$name" ${r.label}.';
    return '"$name" ${r.label}: انباع $qty قطعة بمجموع ${fmtPrice(money)}.';
  }

  Future<String> _inventory() async {
    final ps = await _store.loadProducts();
    if (ps.isEmpty) return 'ما في منتجات بعد.';
    var pieces = 0;
    var value = 0.0;
    var out = 0;
    for (final p in ps) {
      if (p.variants.isEmpty) {
        pieces += p.stock;
        value += p.stock * p.price;
        if (p.stock <= 0) out++;
      } else {
        for (final v in p.variants) {
          pieces += v.stock;
          value += v.stock * v.price;
          if (v.stock <= 0) out++;
        }
      }
    }
    return 'عدد المنتجات: ${ps.length}\nإجمالي القطع بالمخزون: $pieces\n'
        'قيمة المخزون بسعر البيع: ${fmtPrice(value)}\nأصناف خلصت: $out';
  }

  Future<String> _storeName() async {
    final n = await _store.getString(StorageKeys.username);
    return (n == null || n.isEmpty) ? 'ما في اسم محفوظ.' : 'اسم متجرك: $n';
  }

  Future<String> _customerDebts(String customer) async {
    if (customer.isEmpty) return 'حدد اسم الزبون.';
    final mine = (await _store.loadDebts()).where((d) => d.amount > 0 && _same(d.name, customer)).toList();
    if (mine.isEmpty) return 'ما في دين مفتوح على "$customer".';
    final total = mine.fold<double>(0, (a, b) => a + b.amount);
    return 'دين ${mine.first.name}: ${fmtPrice(total)}\n${[
      for (final d in mine.take(6))
        '${_d(d.date)} — ${fmtPrice(d.amount)}${d.items.isEmpty ? '' : ' — ${d.items.take(3).map((i) => i.name).join('، ')}'}'
    ].join('\n')}';
  }

  Future<String> _listDebts() async {
    final open = (await _store.loadDebts()).where((d) => d.amount > 0).toList();
    if (open.isEmpty) return 'ما في ديون مفتوحة.';
    final per = <String, double>{};
    for (final d in open) {
      final n = d.name.trim().isEmpty ? 'بدون اسم' : d.name.trim();
      per[n] = (per[n] ?? 0) + d.amount;
    }
    final total = per.values.fold<double>(0, (a, b) => a + b);
    final top = per.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return 'إجمالي الديون: ${fmtPrice(total)} على ${per.length} زبون:\n${[
      for (final e in top.take(8)) '${e.key} — ${fmtPrice(e.value)}'
    ].join('\n')}';
  }

  static const _lowLimit = 5;

  Future<String> _lowStock() async {
    final out = <String>[];
    final low = <String>[];
    for (final p in await _store.loadProducts()) {
      if (p.variants.isEmpty) {
        if (p.stock <= 0) {
          out.add(p.name);
        } else if (p.stock <= _lowLimit) {
          low.add('${p.name} (${p.stock})');
        }
      } else {
        for (final v in p.variants) {
          final l = '${p.name} - ${v.name}';
          if (v.stock <= 0) {
            out.add(l);
          } else if (v.stock <= _lowLimit) {
            low.add('$l (${v.stock})');
          }
        }
      }
    }
    if (out.isEmpty && low.isEmpty) return 'المخزون تمام، ما في منتج قارب يخلص.';
    final b = <String>[];
    if (out.isNotEmpty) b.add('خلصت:\n${out.take(8).join('\n')}');
    if (low.isNotEmpty) b.add('قاربت تخلص:\n${low.take(8).join('\n')}');
    return b.join('\n\n');
  }

  Future<String> _findProduct(String q) async {
    if (q.isEmpty) return 'اكتب اسم المنتج.';
    final n = _norm(q);
    final hits = (await _store.loadProducts())
        .where((p) => _norm(p.name).contains(n) || n.contains(_norm(p.name)))
        .toList();
    if (hits.isEmpty) return 'ما لقيت منتج بهالاسم.';
    return [
      for (final p in hits.take(6))
        p.variants.isEmpty
            ? '${p.name}: ${fmtPrice(p.price)} — المتوفر ${p.stock}'
            : '${p.name}:\n${p.variants.map((v) => '  ${v.name}: ${fmtPrice(v.price)} — المتوفر ${v.stock}').join('\n')}'
    ].join('\n');
  }

  /// حالة حساب التاجر: من السيرفر مباشرة إذا في إنترنت، وإلا من آخر حالة
  /// محفوظة على الجهاز.
  Future<String> _accountStatus() async {
    final sub = SubscriptionService.instance;
    DateTime expiry = await sub.getExpiryDate();
    bool blocked = await sub.isBlocked();
    bool verified = await sub.isVerified();
    String? uc = await sub.getUniqueCodeRequestStatus();
    var live = false;
    try {
      final id = await sub.getAccountKey();
      final st = await FirestoreService.instance
          .fetchDeviceStatus(id)
          .timeout(const Duration(seconds: 8));
      if (st != null) {
        live = true;
        blocked = st.blocked;
        verified = st.verified;
        uc = st.uniqueCodeRequest;
        final parsed = DateTime.tryParse(st.activeUntil ?? '');
        if (parsed != null) expiry = parsed;
      }
    } catch (_) {}
    final days = expiry.difference(DateTime.now()).inDays;
    final sb = StringBuffer();
    sb.writeln(live ? 'حالة حسابك (محدّثة من السيرفر):' : 'حالة حسابك (آخر حالة محفوظة، بدون إنترنت):');
    sb.writeln(DateTime.now().isAfter(expiry)
        ? '• الاشتراك: منتهي'
        : '• الاشتراك: ساري، باقي ${days + 1} يوم');
    sb.writeln('• الحساب: ${blocked ? 'موقوف' : 'فعّال'}');
    sb.writeln('• التوثيق: ${verified ? 'موثّق' : 'غير موثّق'}');
    final ucText = switch (uc) {
      'granted' => 'ممنوح',
      'pending' => 'بانتظار القرار',
      'denied' => 'مرفوض',
      'revoked' => 'مسحوب',
      _ => 'ما طلبت',
    };
    sb.write('• الرقم الفريد: $ucText');
    return sb.toString();
  }

  // ---------- كتابة ----------
  void _push(List<Product> p) => StoreDirectoryService.instance.pushProducts(p);

  Future<ToolPlan> _addProduct(Map<String, dynamic> a) async {
    final name = _str(a['name']);
    final price = _num(a['price']) ?? 0;
    final stock = _int(a['stock']) ?? 0;
    if (name.isEmpty || price <= 0) {
      return ToolPlan.error('لازم اسم المنتج وسعره (أكبر من صفر).');
    }
    final all = await _store.loadProducts();
    if (all.any((p) => _norm(p.name) == _norm(name))) {
      return ToolPlan.error('المنتج "$name" موجود من قبل.');
    }
    return ToolPlan.write(
      'إضافة منتج:\n$name — ${fmtPrice(price)} — الكمية $stock',
      () async {
        final list = await _store.loadProducts();
        list.add(Product(
          id: const Uuid().v4(),
          name: name,
          price: price,
          desc: '',
          category: '',
          stock: stock < 0 ? 0 : stock,
          orderCount: 0,
          variants: [
            ProductVariant(
                id: const Uuid().v4(), name: 'عادي', price: price, stock: stock < 0 ? 0 : stock),
          ],
        ));
        await _store.saveProducts(list);
        _push(list);
        return 'تمت إضافة "$name".';
      },
    );
  }

  /// يلاقي منتج (ونوعه إذا لزم) من كلام التاجر. يرجّع (نتيجة | رسالة خطأ).
  ({Product? product, ProductVariant? variant, String? error}) _resolve(
      List<Product> all, String name, String variantHint) {
    final n = _norm(name);
    if (n.isEmpty) return (product: null, variant: null, error: 'ما حددت اسم المنتج.');
    var hits = all.where((p) => _norm(p.name) == n).toList();
    if (hits.isEmpty) {
      hits = all
          .where((p) => _norm(p.name).contains(n) || n.contains(_norm(p.name)))
          .toList();
    }
    if (hits.isEmpty) return (product: null, variant: null, error: 'ما لقيت منتج "$name".');
    if (hits.length > 1) {
      return (
        product: null,
        variant: null,
        error: 'في أكتر من منتج بهالاسم: ${hits.take(4).map((p) => p.name).join('، ')}. حدد أدق.'
      );
    }
    final p = hits.first;
    if (p.variants.isEmpty) return (product: p, variant: null, error: null);
    if (p.variants.length == 1) return (product: p, variant: p.variants.first, error: null);
    final hint = _norm(variantHint.isEmpty ? name : variantHint);
    final vs = p.variants.where((v) => hint.contains(_norm(v.name))).toList();
    if (vs.length == 1) return (product: p, variant: vs.first, error: null);
    return (
      product: p,
      variant: null,
      error: '"${p.name}" له أنواع: ${p.variants.map((v) => v.name).join('، ')}. حدد النوع.'
    );
  }

  Future<ToolPlan> _setStock(Map<String, dynamic> a) async {
    final stock = _int(a['stock']);
    if (stock == null || stock < 0) return ToolPlan.error('حدد الكمية الجديدة.');
    final all = await _store.loadProducts();
    final r = _resolve(all, _str(a['name']), _str(a['variant']));
    if (r.error != null) return ToolPlan.error(r.error);
    final p = r.product!;
    final v = r.variant;
    final label = v == null ? p.name : '${p.name} - ${v.name}';
    return ToolPlan.write('تعديل المخزون:\n$label ← $stock', () async {
      final list = await _store.loadProducts();
      final i = list.indexWhere((x) => x.id == p.id);
      if (i == -1) return 'المنتج ما عاد موجود.';
      final cur = list[i];
      if (v != null) {
        final vi = cur.variants.indexWhere((x) => x.id == v.id);
        if (vi == -1) return 'النوع ما عاد موجود.';
        final o = cur.variants[vi];
        cur.variants[vi] = ProductVariant(id: o.id, name: o.name, price: o.price, stock: stock);
        cur.stock = cur.variants.fold<int>(0, (s, x) => s + x.stock);
      } else {
        cur.stock = stock;
      }
      await _store.saveProducts(list);
      _push(list);
      return 'تم تعديل مخزون "$label" إلى $stock.';
    });
  }

  Future<ToolPlan> _record(Map<String, dynamic> a, {required bool debt}) async {
    final customer = _str(a['customer']);
    if (debt && customer.isEmpty) return ToolPlan.error('لازم اسم الزبون لتسجيل الدين.');
    final raw = a['items'];
    final items = <SaleItem>[];
    if (raw is List) {
      final all = await _store.loadProducts();
      for (final e in raw) {
        if (e is! Map) continue;
        final qty = _int(e['qty']) ?? 1;
        if (qty <= 0) continue;
        final r = _resolve(all, _str(e['name']), _str(e['variant']));
        if (r.error != null) return ToolPlan.error(r.error);
        final p = r.product!;
        final v = r.variant;
        items.add(SaleItem(
          name: v == null || p.variants.length == 1 ? p.name : '${p.name} - ${v.name}',
          price: v?.price ?? p.price,
          qty: qty,
          productId: p.id,
          variantId: v?.id,
        ));
      }
    }
    double total = items.fold<double>(0, (s, it) => s + it.lineTotal);
    final directAmount = _num(a['amount']);
    if (items.isEmpty) {
      if (debt && directAmount != null && directAmount > 0) {
        total = directAmount;
      } else {
        return ToolPlan.error('حدد المنتجات والكميات.');
      }
    }
    final stockErr = await _store.validateStock(items);
    if (stockErr != null) return ToolPlan.error(stockErr);
    final lines = items.map((i) => '${i.qty} × ${i.name} = ${fmtPrice(i.lineTotal)}').join('\n');
    final head = debt ? 'تسجيل دين على ${customer}' : 'تسجيل فاتورة${customer.isEmpty ? '' : ' لـ $customer'}';
    return ToolPlan.write('$head:\n${lines.isEmpty ? '' : '$lines\n'}المجموع: ${fmtPrice(total)}', () async {
      if (debt) {
        final debts = await _store.loadDebts();
        debts.insert(0, Debt(id: const Uuid().v4(), name: customer, amount: total, items: List.of(items), date: DateTime.now()));
        await _store.saveDebts(debts);
      } else {
        final sales = await _store.loadSales();
        sales.insert(
          0,
          Sale(
            id: const Uuid().v4(),
            customerName: customer.isEmpty ? 'بدون اسم' : customer,
            items: List.of(items),
            total: total,
            date: DateTime.now(),
          ),
        );
        await _store.saveSales(sales);
      }
      await _store.decrementStockForItems(items);
      _push(await _store.loadProducts());
      return debt ? 'تم تسجيل الدين: ${fmtPrice(total)}' : 'تم تسجيل الفاتورة: ${fmtPrice(total)}';
    });
  }

  Future<ToolPlan> _payDebt(Map<String, dynamic> a) async {
    final customer = _str(a['customer']);
    if (customer.isEmpty) return ToolPlan.error('حدد اسم الزبون.');
    final n = _norm(customer);
    final debts = await _store.loadDebts();
    final mine = debts
        .where((d) => d.amount > 0 && (_norm(d.name).contains(n) || n.contains(_norm(d.name))))
        .toList()
      ..sort((x, y) => x.date.compareTo(y.date));
    if (mine.isEmpty) return ToolPlan.error('ما في دين مفتوح على "$customer".');
    final owed = mine.fold<double>(0, (s, d) => s + d.amount);
    final amt = _num(a['amount']);
    final pay = (amt == null || amt <= 0 || amt > owed) ? owed : amt;
    final full = pay >= owed;
    return ToolPlan.write(
      '${full ? 'تسديد كامل' : 'تسديد جزئي'} من ${mine.first.name}:\n${fmtPrice(pay)} من ${fmtPrice(owed)}',
      () async {
        final all = await _store.loadDebts();
        final sales = await _store.loadSales();
        var remaining = pay;
        for (final m in mine) {
          if (remaining <= 0) break;
          final d = all.firstWhere((x) => x.id == m.id, orElse: () => m);
          final p = remaining >= d.amount ? d.amount : remaining;
          final settles = p >= d.amount;
          sales.insert(
            0,
            Sale(
              id: const Uuid().v4(),
              customerName: d.name,
              items: settles
                  ? (d.items.isNotEmpty ? d.items : [SaleItem(name: 'سداد دين', price: p)])
                  : [SaleItem(name: 'دفعة على الحساب', price: p)],
              total: p,
              date: DateTime.now(),
            ),
          );
          if (settles) {
            all.removeWhere((x) => x.id == d.id);
          } else {
            d.amount = d.amount - p;
          }
          remaining -= p;
        }
        await _store.saveSales(sales);
        await _store.saveDebts(all);
        return 'تم تسجيل ${full ? 'التسديد الكامل' : 'الدفعة'}: ${fmtPrice(pay)}';
      },
    );
  }

  // ---------- عمليات إضافية ----------
  Future<ToolPlan> _deleteSale(Map<String, dynamic> a) async {
    final customer = _str(a['customer']);
    final all = await _store.loadSales();
    final hit = all.where((s) => customer.isEmpty || _same(s.customerName ?? '', customer)).toList();
    if (hit.isEmpty) return ToolPlan.error('ما لقيت فاتورة مطابقة.');
    final s = hit.first;
    return ToolPlan.write(
      'حذف آخر فاتورة${customer.isEmpty ? '' : ' لـ ${s.customerName}'}:\n${_d(s.date)} — ${fmtPrice(s.total)}\n(الكميات ما بترجع للمخزون)',
      () async {
        final list = await _store.loadSales();
        list.removeWhere((x) => x.id == s.id);
        await _store.saveSales(list);
        return 'تم حذف الفاتورة.';
      },
    );
  }

  Future<ToolPlan> _deleteDebt(Map<String, dynamic> a) async {
    final customer = _str(a['customer']);
    if (customer.isEmpty) return ToolPlan.error('حدد اسم الزبون.');
    final mine = (await _store.loadDebts()).where((d) => d.amount > 0 && _same(d.name, customer)).toList();
    if (mine.isEmpty) return ToolPlan.error('ما في دين مفتوح على "$customer".');
    final total = mine.fold<double>(0, (x, d) => x + d.amount);
    return ToolPlan.write('حذف كل ديون ${mine.first.name} (${fmtPrice(total)}) بدون تسجيل دفع', () async {
      final all = await _store.loadDebts();
      final ids = mine.map((d) => d.id).toSet();
      all.removeWhere((d) => ids.contains(d.id));
      await _store.saveDebts(all);
      return 'تم حذف الدين.';
    });
  }

  Future<ToolPlan> _editDebt(Map<String, dynamic> a) async {
    final customer = _str(a['customer']);
    final amount = _num(a['amount']);
    if (customer.isEmpty || amount == null || amount <= 0) return ToolPlan.error('حدد اسم الزبون والمبلغ الجديد.');
    final mine = (await _store.loadDebts()).where((d) => d.amount > 0 && _same(d.name, customer)).toList();
    if (mine.isEmpty) return ToolPlan.error('ما في دين مفتوح على "$customer".');
    if (mine.length > 1) return ToolPlan.error('على "${mine.first.name}" أكتر من دين. استخدم التسديد أو الحذف.');
    final d0 = mine.first;
    return ToolPlan.write('تعديل دين ${d0.name}:\n${fmtPrice(d0.amount)} ← ${fmtPrice(amount)}', () async {
      final all = await _store.loadDebts();
      final i = all.indexWhere((d) => d.id == d0.id);
      if (i == -1) return 'الدين ما عاد موجود.';
      all[i].amount = amount;
      await _store.saveDebts(all);
      return 'تم تعديل الدين إلى ${fmtPrice(amount)}.';
    });
  }

  Future<ToolPlan> _setPrice(Map<String, dynamic> a) async {
    final price = _num(a['price']);
    if (price == null || price <= 0) return ToolPlan.error('حدد السعر الجديد.');
    final all = await _store.loadProducts();
    final r = _resolve(all, _str(a['name']), _str(a['variant']));
    if (r.error != null) return ToolPlan.error(r.error);
    final p = r.product!;
    final v = r.variant;
    final label = v == null || p.variants.length == 1 ? p.name : '${p.name} - ${v.name}';
    final old = v?.price ?? p.price;
    return ToolPlan.write('تعديل السعر:\n$label: ${fmtPrice(old)} ← ${fmtPrice(price)}', () async {
      final list = await _store.loadProducts();
      final i = list.indexWhere((x) => x.id == p.id);
      if (i == -1) return 'المنتج ما عاد موجود.';
      final cur = list[i];
      if (v != null) {
        final vi = cur.variants.indexWhere((x) => x.id == v.id);
        if (vi == -1) return 'النوع ما عاد موجود.';
        final o = cur.variants[vi];
        cur.variants[vi] = ProductVariant(id: o.id, name: o.name, price: price, stock: o.stock);
        cur.price = cur.variants.first.price;
      } else {
        cur.price = price;
      }
      await _store.saveProducts(list);
      _push(list);
      return 'تم تعديل سعر "$label" إلى ${fmtPrice(price)}.';
    });
  }

  Future<ToolPlan> _addStock(Map<String, dynamic> a) async {
    final qty = _int(a['qty']);
    if (qty == null || qty <= 0) return ToolPlan.error('حدد الكمية المضافة.');
    final all = await _store.loadProducts();
    final r = _resolve(all, _str(a['name']), _str(a['variant']));
    if (r.error != null) return ToolPlan.error(r.error);
    final p = r.product!;
    final v = r.variant;
    final label = v == null || p.variants.length == 1 ? p.name : '${p.name} - ${v.name}';
    final cur = v?.stock ?? p.stock;
    return ToolPlan.write('زيادة المخزون:\n$label: $cur ← ${cur + qty}', () async {
      final list = await _store.loadProducts();
      final i = list.indexWhere((x) => x.id == p.id);
      if (i == -1) return 'المنتج ما عاد موجود.';
      final c = list[i];
      if (v != null) {
        final vi = c.variants.indexWhere((x) => x.id == v.id);
        if (vi == -1) return 'النوع ما عاد موجود.';
        final o = c.variants[vi];
        c.variants[vi] = ProductVariant(id: o.id, name: o.name, price: o.price, stock: o.stock + qty);
        c.stock = c.variants.fold<int>(0, (s, x) => s + x.stock);
      } else {
        c.stock += qty;
      }
      await _store.saveProducts(list);
      _push(list);
      return 'تمت زيادة مخزون "$label" بمقدار $qty.';
    });
  }

  Future<ToolPlan> _rename(Map<String, dynamic> a) async {
    final newName = _str(a['new_name']);
    if (newName.isEmpty) return ToolPlan.error('حدد الاسم الجديد.');
    final all = await _store.loadProducts();
    final r = _resolve(all, _str(a['name']), '');
    if (r.product == null && r.error != null && !r.error!.contains('أنواع')) return ToolPlan.error(r.error);
    final p = r.product;
    if (p == null) return ToolPlan.error(r.error);
    if (all.any((x) => x.id != p.id && _norm(x.name) == _norm(newName))) {
      return ToolPlan.error('في منتج ثاني بنفس الاسم "$newName".');
    }
    return ToolPlan.write('تغيير اسم المنتج:\n${p.name} ← $newName', () async {
      final list = await _store.loadProducts();
      final i = list.indexWhere((x) => x.id == p.id);
      if (i == -1) return 'المنتج ما عاد موجود.';
      list[i].name = newName;
      await _store.saveProducts(list);
      _push(list);
      return 'تم تغيير الاسم إلى "$newName".';
    });
  }

  Future<ToolPlan> _deleteProduct(Map<String, dynamic> a) async {
    final all = await _store.loadProducts();
    final r = _resolve(all, _str(a['name']), '');
    final p = r.product;
    if (p == null) return ToolPlan.error(r.error);
    return ToolPlan.write('حذف المنتج "${p.name}" نهائيًا', () async {
      final list = await _store.loadProducts();
      list.removeWhere((x) => x.id == p.id);
      await _store.saveProducts(list);
      _push(list);
      return 'تم حذف "${p.name}".';
    });
  }

  // ---------- النسخ الاحتياطي والتواصل مع المطوّر ----------
  Future<ToolPlan> _backup() async => ToolPlan.write(
        'إنشاء نسخة احتياطية (منتجات، مبيعات، ديون) وفتح قائمة المشاركة لحفظها.',
        () async {
          await BackupService.instance.exportBackup();
          return 'تم إنشاء النسخة الاحتياطية.';
        },
      );

  Future<ToolPlan> _restore() async => ToolPlan.write(
        'استعادة نسخة احتياطية من ملف:\nبتستبدل كل بيانات المتجر الحالية (المنتجات، المبيعات، الديون) نهائيًا ولا يمكن التراجع.\nبعد التأكيد بتختار الملف.',
        () async {
          final data = await BackupService.instance.pickAndValidateBackupFile();
          if (data == null) return 'ما انختار ملف صالح، ما تغيّر شي.';
          await BackupService.instance.restoreFromBackup(data);
          return 'تمت استعادة النسخة الاحتياطية.';
        },
      );

  Future<ToolPlan> _sendToDeveloper(Map<String, dynamic> a) async {
    final text = _str(a['text']);
    if (text.isEmpty) return ToolPlan.error('اكتب نص الرسالة للمطوّر.');
    if (text.length > 500) return ToolPlan.error('الرسالة طويلة (الحد 500 حرف).');
    return ToolPlan.write(
      'إرسال هالرسالة للمطوّر:\n"$text"\n(الحد ${IssueService.maxPerDay} رسائل باليوم)',
      () async {
        final r = await IssueService.instance.send(text);
        return r.ok ? 'تم إرسال رسالتك للمطوّر.' : (r.error ?? 'تعذّر الإرسال.');
      },
    );
  }

  /// تبديل حساب جوجل المرتبط بالتطبيق (نفس منطق زر "التبديل لحساب جوجل آخر"
  /// بالإعدادات). عملية حساسة فبتنعرض للتأكيد. بعد نجاح التبديل التطبيق
  /// بيعيد التشغيل على الحساب الجديد.
  ToolPlan _switchGoogleAccount() {
    return ToolPlan.write(
      'تبديل حساب جوجل المرتبط بالتطبيق؟\n'
      'رح تظهر قائمة الحسابات لتختار منها، وبعد الاختيار التطبيق بيعيد التشغيل '
      'على الحساب الجديد (بيانات كل حساب بتنحفظ لحالها).',
      () async {
        final oldUid = AuthService.instance.uid;
        if (oldUid != null) {
          await _store.ensureActiveAccountRecorded(oldUid);
          await _store.saveSnapshotBeforeSwitch(oldUid);
        }
        final user = await AuthService.instance.switchAccount();
        if (user == null) {
          await _store.cancelSnapshotBeforeSwitch();
          return 'ما تغيّر شي، لغيت اختيار الحساب.';
        }
        if (user.uid == oldUid) {
          await _store.cancelSnapshotBeforeSwitch();
          return 'هذا نفس الحساب المسجّل حاليًا. أضف الحساب التاني على الجهاز '
              'من إعدادات الأندرويد (الحسابات) وجرّب مرة تانية.';
        }
        RealtimeStatusService.instance.stop();
        restartWaterkeeperApp();
        return 'تم تبديل الحساب، عم يعيد التشغيل...';
      },
    );
  }

  Future<String> _developerReplies() async {
    final id = await SubscriptionService.instance.getAccountKey();
    final issues = await FirestoreService.instance
        .fetchIssuesForDevice(id)
        .timeout(const Duration(seconds: 8));
    if (issues.isEmpty) return 'ما في رسائل بينك وبين المطوّر.';
    issues.sort((x, y) => y.createdAt.compareTo(x.createdAt));
    final lines = <String>[];
    for (final i in issues.take(3)) {
      final last = i.replies.isEmpty ? null : i.replies.last;
      final t = i.text.length > 60 ? '${i.text.substring(0, 60)}…' : i.text;
      lines.add(last == null
          ? '• "$t" — بانتظار الرد'
          : '• "$t"\n  آخر رد (${last.from == 'admin' ? 'المطوّر' : 'أنت'}): ${last.text.length > 80 ? '${last.text.substring(0, 80)}…' : last.text}');
    }
    return 'آخر رسائلك:\n${lines.join('\n')}';
  }

  // ---------- تعليمات الموديل (بتتركّب حسب موضوع الطلب) ----------
  static const _base =
      'You are the assistant inside a small-store accounting app. The user writes Arabic.\n'
      'To look up or do something, reply with ONLY one JSON object, no other text:\n'
      '{"think":"...","tool":"NAME","args":{...}}\n'
      'THINK FIRST: in "think" write ONE short English sentence: what the user wants, which values they actually wrote, and which are missing. Then choose the tool from that.\n'
      'If the request is about the store, the app or the account, ALWAYS use a tool; never answer it from your own knowledge.\n'
      'Use ONLY values the user actually wrote (names, prices, quantities, amounts). If a value is missing, leave it out of args. Never guess or copy numbers from the examples.\n'
      'If no tool fits, reply {"think":"...","tool":"none","args":{}}. Never write any other text. Never invent numbers.\n'
      'Tools:\n';

  // أمثلة سلبية: قيمة ناقصة (منتركها)، وطلب ما في أداة إله.
  static const _generalExamples =
      'User: ضيف منتج كولا\n{"think":"wants to add a product; only the name is written, price and stock are missing so leave them out","tool":"add_product","args":{"name":"كولا"}}\n'
      'User: اعمل فاتورة وابعتها لحسام على واتساب\n{"think":"wants to create and send an invoice on WhatsApp; no tool can do this","tool":"none","args":{}}\n';

  static const _groups = <String, ({List<String> keys, String tools, String examples})>{
    'sales': (
      keys: ['بع', 'بيع', 'مبيع', 'فاتور', 'فواتير', 'زبون', 'زبائن', 'ايراد', 'اليوم', 'امس', 'اسبوع', 'شهر', 'اكتر', 'اكثر', 'سجل', 'مشتريات', 'ربح', 'حذف'],
      tools: 'sales_summary {period: today|yesterday|week|month|last_month|all}\n'
          'top_products {period}\ntop_customers {period}\n'
          'customer_history {customer}\nlast_sales {limit?}\n'
          'product_sales {name, period}\n'
          'record_sale {customer?, items:[{name, qty, variant?}]}\n'
          'delete_sale {customer?}   (deletes the latest invoice)\n',
      examples: 'User: كم بعت اليوم\n{"think":"asks for total sales of a period; the period is written","tool":"sales_summary","args":{"period":"today"}}\n'
          'User: سجل لأحمد 3 كولا\n{"think":"wants to record a sale; customer, item and quantity are all written","tool":"record_sale","args":{"customer":"أحمد","items":[{"name":"كولا","qty":3}]}}\n'
          'User: شو اشترى أحمد\n{"think":"asks what a customer bought; the customer name is written","tool":"customer_history","args":{"customer":"أحمد"}}\n',
    ),
    'debts': (
      keys: ['دين', 'ديون', 'سدد', 'تسديد', 'مدين', 'دفع', 'دفعه', 'عليه', 'علي'],
      tools: 'list_debts {}\ncustomer_debts {customer}\n'
          'add_debt {customer, items:[{name, qty, variant?}]} or {customer, amount}\n'
          'pay_debt {customer, amount?}   (no amount = pay all)\n'
          'edit_debt_amount {customer, amount}\ndelete_debt {customer}\n',
      examples: 'User: سجل دين على سعيد 2 شيبس\n{"think":"wants to record a debt; customer, item and quantity are all written","tool":"add_debt","args":{"customer":"سعيد","items":[{"name":"شيبس","qty":2}]}}\n'
          'User: سعيد سدد 1000\n{"think":"a customer paid part of a debt; the amount is written","tool":"pay_debt","args":{"customer":"سعيد","amount":1000}}\n',
    ),
    'products': (
      keys: ['منتج', 'منتجات', 'مخزون', 'كميه', 'كمية', 'سعر', 'بضاعه', 'بضاعة', 'ضيف', 'اضافه', 'اضف', 'صنف', 'خلص', 'نفد', 'وصل', 'غير', 'اسم'],
      tools: 'find_product {query}\nlow_stock {}\ninventory_overview {}\n'
          'add_product {name, price, stock}\nset_stock {name, stock, variant?}\n'
          'add_stock {name, qty, variant?}   (increase stock)\n'
          'set_price {name, price, variant?}\nrename_product {name, new_name}\ndelete_product {name}\n',
      examples: 'User: ضيف منتج كولا بسعر 500 وعدد 20\n{"think":"wants to add a product; name, price and stock are all written","tool":"add_product","args":{"name":"كولا","price":500,"stock":20}}\n'
          'User: وصلني 30 كولا\n{"think":"new stock arrived; product and quantity are written","tool":"add_stock","args":{"name":"كولا","qty":30}}\n'
          'User: غير سعر الكولا لـ 600\n{"think":"wants to change a price; product and new price are written","tool":"set_price","args":{"name":"كولا","price":600}}\n',
    ),
    'backup': (
      keys: ['نسخ', 'احتياط', 'استعاد', 'استرجاع', 'باك'],
      tools: 'backup {}   (create and share a backup file)\nrestore_backup {}   (restore from a file, replaces all data)\n',
      examples: 'User: اعمل نسخة احتياطية\n{"think":"wants a backup file; nothing else is needed","tool":"backup","args":{}}\n',
    ),
    'developer': (
      keys: ['مطور', 'شكو', 'ابلاغ', 'مشكل', 'رسال', 'رد', 'تواصل', 'بلغ'],
      tools: 'send_to_developer {text}\ndeveloper_replies {}   (latest messages and replies)\n',
      examples: 'User: ابعت للمطور اني مو قادر ازيد منتج\n{"think":"wants to send a message to the developer; the message is written","tool":"send_to_developer","args":{"text":"ما قدرت أضيف منتج"}}\n'
          'User: في رد من المطور\n{"think":"asks if the developer replied; nothing else is needed","tool":"developer_replies","args":{}}\n',
    ),
    'account': (
      keys: ['اشتراك', 'حسابي', 'توثيق', 'موثق', 'موقوف', 'فريد', 'ينتهي', 'تجديد', 'متجري', 'اسمي', 'وضع', 'حساب', 'جوجل', 'غوغل', 'قوقل', 'google', 'بدل', 'حول', 'انتقل'],
      tools: 'account_status {}   (subscription, verification, account state)\nstore_name {}\n'
          'switch_google_account {}   (change the linked Google account)\n',
      examples: 'User: شو وضع اشتراكي\n{"think":"asks about the subscription or account state","tool":"account_status","args":{}}\n'
          'User: بدل حساب غوغل\n{"think":"wants to change the linked Google account","tool":"switch_google_account","args":{}}\n',
    ),
  };

  // ---------- توجيه سريع بقواعد ثابتة (بدون الموديل) ----------
  // ملاحظة: كلمة 'فات' كانت مكررة بنهاية القائمة وكانت تسبب فشل البناء
  // (Constant evaluation error)، تم حذف التكرار.
  static const _salesWords = {
    'كم', 'قديش', 'شو', 'ايش', 'اجمالي', 'مجموع', 'ملخص', 'بعت', 'بعنا', 'مبيعات',
    'مبيعاتي', 'المبيعات', 'مبيع', 'بيع', 'ايراد', 'ايرادات', 'دخل', 'ربح', 'اليوم',
    'امس', 'مبارح', 'البارح', 'هلق', 'الاسبوع', 'اسبوع', 'هالاسبوع', 'الشهر', 'هالشهر',
    'الماضي', 'الفايت', 'اللي', 'فات', 'هاد', 'هذا', 'هاي', 'هيدا', 'لي', 'الي', 'عندي',
    'في', 'يعني', 'خلال', 'ال', 'اخر',
  };

  static const _notNames = {'كل', 'الكل', 'زبون', 'زبائن', 'الزبائن', 'المتجر', 'المنتج', 'منتج'};

  static String _periodOf(String q, {String fallback = ''}) {
    bool has(List<String> w) => w.any(q.contains);
    if (has(['الشهر الماضي', 'الشهر الفايت', 'الشهر اللي فات', 'شهر فات'])) return 'last_month';
    if (has(['امس', 'مبارح', 'البارح'])) return 'yesterday';
    if (has(['اسبوع'])) return 'week';
    if (has(['شهر'])) return 'month';
    if (has(['اليوم', 'هلق'])) return 'today';
    return fallback;
  }

  // ---------- التأكد من القيم قبل التنفيذ (بدون تأليف) ----------
  // الموديل الصغير ممكن يألّف سعر أو كمية ما قالها التاجر (أو ينسخها من
  // الأمثلة). فبالعمليات اللي بتغيّر بيانات، أي رقم لازم يكون التاجر كاتبه
  // فعلًا بكلامه؛ وإلا منسأله عنه بدل ما ننفّذ بقيمة مخمَّنة.
  static List<double> _numbersIn(String text) => RegExp(r'\d+(?:\.\d+)?')
      .allMatches(_digits(text))
      .map((m) => double.parse(m.group(0)!))
      .toList();

  NeedInfo? needInfo(String tool, Map<String, dynamic> a, String userText) {
    final nums = _numbersIn(userText);
    bool said(dynamic v) {
      final n = _num(v);
      return n != null && nums.any((x) => (x - n).abs() < 1e-9);
    }

    final q = _norm(userText);
    final name = _str(a['name']);
    final label = name.isEmpty ? 'المنتج' : '"$name"';
    // اسم (زبون/منتج) لازم يكون التاجر كاتبه فعلًا (أو كلمة منه).
    bool inText(String v) {
      for (final t in _norm(v).replaceFirst(RegExp(r'^ال'), '').split(' ')) {
        final w = t.replaceFirst(RegExp(r'^ال'), '');
        if (w.length >= 2 && q.contains(w)) return true;
      }
      return false;
    }

    switch (tool) {
      case 'record_sale':
      case 'add_debt':
        // الموديل الصغير ممكن ينسخ اسم زبون أو منتج من الأمثلة (مثل "كولا")
        // وهو مو مذكور بكلام التاجر: بنوقف بدل ما ننفّذ أو نسأل عن شي وهمي.
        final c = _str(a['customer']);
        if (c.isNotEmpty && !inText(c)) return const NeedInfo(noToolReply, '', bail: true);
        final raw = a['items'];
        if (raw is List) {
          for (final it in raw) {
            if (it is Map && !inText(_str(it['name']))) {
              return const NeedInfo(noToolReply, '', bail: true);
            }
          }
        }
        return null;
      case 'add_product':
        if (name.isEmpty || !q.contains(_norm(name))) {
          return const NeedInfo('شو اسم المنتج اللي بدك تضيفه؟', 'name');
        }
        if (!said(a['price'])) return NeedInfo('شو سعر $label؟', 'price');
        if (!said(a['stock'])) return NeedInfo('كم الكمية المتوفرة من $label؟', 'stock');
        return null;
      case 'set_price':
        if (!said(a['price'])) return NeedInfo('شو السعر الجديد لـ $label؟', 'price');
        return null;
      case 'add_stock':
        if (!said(a['qty'])) return NeedInfo('كم قطعة بدك تضيف على مخزون $label؟', 'qty');
        return null;
      case 'set_stock':
        if (!said(a['stock'])) return NeedInfo('كم الكمية الجديدة لـ $label؟', 'stock');
        return null;
      case 'edit_debt_amount':
        if (!said(a['amount'])) {
          return NeedInfo('شو المبلغ الجديد لدين ${_str(a['customer'])}؟', 'amount');
        }
        return null;
      case 'pay_debt':
        // بدون مبلغ = تسديد كامل الدين (مقصود). لكن مبلغ مش مكتوب = مخمَّن.
        if (a['amount'] != null && !said(a['amount'])) {
          return NeedInfo('كم المبلغ اللي سدّده ${_str(a['customer'])}؟ (أو اكتب: الكل)', 'amount',
              allowAll: true);
        }
        return null;
    }
    return null;
  }

  /// يطبّق جواب التاجر على المعلومة الناقصة. بيرجّع null إذا الجواب مو
  /// صالح (فبنعتبره طلب جديد).
  Map<String, dynamic>? applyAnswer(
      NeedInfo need, Map<String, dynamic> args, String answer) {
    final out = Map<String, dynamic>.from(args);
    if (need.field == 'name') {
      final t = answer.trim();
      if (t.isEmpty || t.length > 40 || _numbersIn(t).isNotEmpty) return null;
      out['name'] = t;
      return out;
    }
    if (need.allowAll && _norm(answer).replaceAll(RegExp(r'[؟?!.،,]'), '') == 'الكل') {
      out.remove('amount');
      return out;
    }
    final n = _numbersIn(answer);
    if (n.isEmpty) return null;
    out[need.field] = n.first;
    return out;
  }

  /// "الغي/لا/بلاش": التاجر ألغى العملية اللي كنا عم نسأله عن تفاصيلها.
  static bool isCancel(String answer) {
    final t = _norm(answer)
        .replaceAll(RegExp(r'[؟?!.،,]'), ' ')
        .split(' ')
        .where((e) => e.isNotEmpty)
        .toList();
    const words = {'الغاء', 'الغي', 'الغيها', 'لا', 'بلاش', 'cancel'};
    return t.isNotEmpty && t.length <= 3 && t.any(words.contains);
  }

  /// أسماء حقيقية من بيانات المتجر بتطابق كلمات الطلب (منتجات وزبائن): بتنحط
  /// بتعليمات الموديل حتى يختار الاسم الصح من الموجود بدل ما يخمّن.
  Future<String> contextHints(String question) async {
    try {
      final words = _norm(question)
          .replaceAll(RegExp(r'[؟?!.،,]'), ' ')
          .split(' ')
          .map((w) => w.replaceFirst(RegExp(r'^ال'), ''))
          .where((w) => w.length >= 3 && !_salesWords.contains(w))
          .toSet();
      if (words.isEmpty) return '';
      bool match(String name) {
        final n = _norm(name);
        return words.any((w) => n.contains(w));
      }

      final products = (await _store.loadProducts())
          .where((p) => match(p.name))
          .map((p) => p.name)
          .take(5)
          .toList();
      final people = (await _store.loadDebts())
          .where((d) => match(d.name))
          .map((d) => d.name)
          .toSet()
          .take(5)
          .toList();
      final b = <String>[];
      if (products.isNotEmpty) b.add('Products in this store: ${products.join(', ')}');
      if (people.isNotEmpty) b.add('Customers in this store: ${people.join(', ')}');
      return b.isEmpty ? '' : '\n${b.join('\n')}\nUse these exact names when the user means them.\n';
    } catch (_) {
      return '';
    }
  }

  // ---------- ردود جاهزة للمجاملات (بدون الموديل) ----------
  // الموديل الصغير بيغلط كتير بالعربي، فالمجاملات بنردّ عليها بجمل مكتوبة
  // مسبقًا بدل ما نخليه يألّف رد.
  static const _helloWords = {
    'مرحبا', 'اهلا', 'اهلين', 'هلا', 'هلو', 'سلام', 'السلام', 'صباح', 'مساء', 'hello', 'hi', 'hey',
  };
  static const _thanksWords = {
    'شكرا', 'يسلمو', 'تسلم', 'تسلمو', 'مشكور', 'يعطيك', 'thanks', 'thx',
  };
  static const _howAreYou = ['كيفك', 'كيف حالك', 'شلونك', 'اخبارك', 'كيف الحال'];

  static const noToolReply =
      'ما فهمت طلبك. جرّب تكتبه بشكل أوضح، مثلًا:\n'
      '• كم بعت اليوم؟\n• كم دين أحمد؟\n• شو خلص من البضاعة؟';

  /// رد جاهز على المجاملات (ترحيب، شكر، سؤال عن الحال)، أو null.
  String? smallTalk(String question) {
    final q = _norm(question);
    final tokens = q
        .replaceAll(RegExp(r'[؟?!.،,]'), ' ')
        .split(' ')
        .where((t) => t.isNotEmpty)
        .toList();
    if (tokens.isEmpty || tokens.length > 4) return null;
    if (tokens.any(_thanksWords.contains)) return 'العفو، بالخدمة.';
    if (_howAreYou.any(q.contains)) return 'الحمد لله تمام، أنت كيفك؟ شو بتحب أساعدك فيه؟';
    if (tokens.any(_helloWords.contains)) return 'أهلًا فيك! شو بتحب أساعدك فيه بمتجرك؟';
    return null;
  }

  /// الطلبات الواضحة والشائعة بتنحل هون بقواعد ثابتة: أدق وأسرع من الموديل
  /// الصغير (اللي أحيانًا بيجاوب من راسه بدل ما يستعمل الأداة). بيرجّع null
  /// إذا مو متأكد، فبيروح الطلب للموديل.
  Map<String, dynamic>? quickRoute(String question) {
    final q = _norm(question);
    if (q.isEmpty) return null;
    bool has(List<String> w) => w.any(q.contains);
    Map<String, dynamic> call(String tool, [Map<String, dynamic> args = const {}]) =>
        {'tool': tool, 'args': Map<String, dynamic>.from(args)};
    final editVerbs = has(['سجل', 'سدد', 'ضيف', 'اضف', 'احذف', 'امسح', 'عدل']);

    if (has(['غوغل', 'جوجل', 'قوقل', 'google']) &&
        has(['بدل', 'غير', 'حول', 'انتقل', 'تبديل'])) {
      return call('switch_google_account');
    }
    // طلبات ما في أداة إلها (فواتير/واتساب): جواب واضح بدل ما الموديل يخمّن.
    if (!has(['مطور']) &&
        (has(['واتس', 'whatsapp']) ||
            (has(['فاتوره', 'فواتير']) &&
                has(['اعمل', 'سوي', 'انشئ', 'اطبع', 'ابعت', 'ارسل', 'صدر'])))) {
      return call('unsupported');
    }
    if (has(['نسخه احتياط', 'نسخ احتياط', 'باك اب', 'باكاب', 'backup'])) {
      return has(['استعاد', 'استرجع', 'استرجاع', 'رجع', 'ارجع'])
          ? call('restore_backup')
          : call('backup');
    }
    if (has(['اشتراك', 'توثيق', 'موثق']) && !editVerbs) return call('account_status');
    if (has(['اسم متجر', 'اسم محل']) && !has(['غير', 'بدل', 'عدل'])) return call('store_name');
    if (has(['مطور']) &&
        has(['رد', 'ردود', 'رسائل', 'رسايل']) &&
        !has(['ابعت', 'ارسل', 'قول'])) {
      return call('developer_replies');
    }
    // طلبات فيها اسم زبون أو منتج (كلمة وحدة): بنستخرج الاسم بقاعدة ثابتة.
    final c = q.replaceAll(RegExp(r'[؟?!.،,]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    String? name(String pattern) {
      final v = RegExp(pattern).firstMatch(c)?.group(1);
      return (v == null || _notNames.contains(v) || _salesWords.contains(v)) ? null : v;
    }

    if (!editVerbs) {
      final debtOf = name(r'^(?:كم|شو|ايش)\s+(?:دين|ديون)\s+(\S+)$') ??
          name(r'^كم\s+(?:على|علي)\s+(\S+)$');
      if (debtOf != null) return call('customer_debts', {'customer': debtOf});
      final boughtBy = name(r'^(?:شو|ايش)\s+(?:اشتري|شري|اخد|اخذ)\s+(\S+)$') ??
          name(r'^مشتريات\s+(\S+)$');
      if (boughtBy != null) return call('customer_history', {'customer': boughtBy});
      final stockOf = name(r'^(?:كم\s+)?(?:باقي|بقي|متبقي)\s+(?:من\s+)?(\S+)$') ??
          name(r'^(?:شو\s+|كم\s+)?سعر\s+(\S+)$');
      if (stockOf != null) return call('find_product', {'query': stockOf});
      final soldOf = name(
          r'^كم\s+(?:بعت|بعنا|انباع)\s+(?:من\s+)?(\S+)(?:\s+(?:اليوم|امس|مبارح|البارح|هلق|هالشهر|الشهر|هالاسبوع|الاسبوع))?$');
      // "لاحمد" غالبًا اسم زبون (مو منتج): منتركه للموديل.
      if (soldOf != null && !soldOf.startsWith('لا')) {
        return call('product_sales', {'name': soldOf, 'period': _periodOf(c)});
      }
    }

    if (has(['ديون']) && !editVerbs) return call('list_debts');
    if (has(['خلص', 'نفد', 'ناقص']) &&
        has(['شو', 'ايش', 'منتج', 'بضاع', 'مخزون', 'صنف', 'اصناف']) &&
        !editVerbs) {
      return call('low_stock');
    }
    if ((has(['جرد']) ||
            (has(['مخزون']) && has(['كم', 'شو', 'اعرض', 'وريني', 'عرض', 'ملخص']))) &&
        !editVerbs &&
        !has(['غير'])) {
      return call('inventory_overview');
    }
    if (has(['زبون', 'زبائن', 'عميل', 'عملاء']) && has(['اكتر', 'اكثر', 'افضل', 'اهم', 'اعلى'])) {
      return call('top_customers', {'period': _periodOf(q)});
    }
    if (has(['منتج', 'منتجات', 'صنف', 'اصناف', 'بضاع']) &&
        has(['اكتر', 'اكثر', 'افضل', 'اعلى']) &&
        has(['مبيع', 'بيع', 'انباع', 'بنباع', 'مطلوب'])) {
      return call('top_products', {'period': _periodOf(q)});
    }
    if (has(['اخر']) && has(['مبيعات', 'فواتير', 'فاتوره', 'عمليات'])) return call('last_sales');
    // ملخص المبيعات: فقط لو كل كلمات الجملة معروفة (حتى ما نغلط بطلب فيه اسم
    // زبون أو منتج).
    final tokens = c.split(' ').where((t) => t.isNotEmpty).toList();
    if (has(['بعت', 'بعنا', 'مبيع', 'ايراد', 'دخل', 'ربح']) &&
        tokens.every(_salesWords.contains)) {
      return call('sales_summary', {'period': _periodOf(q, fallback: 'today')});
    }
    return null;
  }

  /// يركّب تعليمات الموديل حسب موضوع الطلب: بيقلّل التوكنات وبيزيد الدقة
  /// لأن الموديل الصغير بيتلخبط لما تكون الأدوات كتير. إذا ما انطبقت أي
  /// كلمة مفتاحية بنعطيه كل الأدوات.
  String systemFor(String question) {
    final q = _norm(question);
    var picked = _groups.entries
        .where((e) => e.value.keys.any((k) => q.contains(_norm(k))))
        .toList();
    if (picked.isEmpty) picked = _groups.entries.toList();
    final tools = picked.map((e) => e.value.tools).join();
    String build(bool short) => picked
        .map((e) => short
            ? '${e.value.examples.split('\n').take(2).join('\n')}\n'
            : e.value.examples)
        .join();
    var prompt = '$_base$tools\nExamples:\n${build(false)}$_generalExamples';
    // نافذة السياق 1280 توكن (تعليمات + طلب + جواب مع خطوة التفكير): إذا طلع
    // الـ prompt طويل (طلب بيطابق مواضيع كتيرة) منقصّر الأمثلة لمثال لكل مجموعة.
    if (prompt.length > 2900) {
      prompt = '$_base$tools\nExamples:\n${build(true)}$_generalExamples';
    }
    return prompt;
  }
}
