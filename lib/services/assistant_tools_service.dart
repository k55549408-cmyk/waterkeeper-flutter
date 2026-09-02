import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import '../models/product.dart';
import '../models/sale.dart';
import '../models/debt.dart';
import 'local_store_service.dart';
import 'backup_service.dart';
import 'nav_service.dart';
import '../screens/products_screen.dart';
import '../screens/customer_screen.dart';
import '../screens/debts_screen.dart';
import '../screens/sales_screen.dart';
import '../widgets/backup_dialog.dart';

/// ينفّذ أدوات المساعد الفائق فعليًا على بيانات المتجر — يطابق
/// chatExecuteTool بالأصل (عدا أدوات السلة الحيّة بشاشة "الزبون" التي
/// تحتاج حالة واجهة مباشرة ولم تُربط بعد).
class AssistantToolsService {
  AssistantToolsService._();
  static final AssistantToolsService instance = AssistantToolsService._();

  static const allowedCategories = ['غذائي', 'تنظيف', 'أدوات تعليمية', 'سناكات'];

  static List<Map<String, dynamic>> get schemas => [
        {
          'type': 'function',
          'function': {
            'name': 'search_products',
            'description': 'يبحث عن منتجات موجودة بالمتجر بالاسم، أو يرجع كل المنتجات لو ما في نص بحث.',
            'parameters': {
              'type': 'object',
              'properties': {'query': {'type': 'string'}}
            }
          }
        },
        {
          'type': 'function',
          'function': {
            'name': 'add_product',
            'description': 'يضيف منتج جديد بنوع واحد (سعر وكمية).',
            'parameters': {
              'type': 'object',
              'properties': {
                'name': {'type': 'string'},
                'category': {'type': 'string', 'enum': allowedCategories},
                'variantName': {'type': 'string'},
                'price': {'type': 'number'},
                'stock': {'type': 'number'},
              },
              'required': ['name', 'category', 'variantName', 'price']
            }
          }
        },
        {
          'type': 'function',
          'function': {
            'name': 'add_product_variant',
            'description': 'يضيف نوع جديد لمنتج موجود مسبقًا.',
            'parameters': {
              'type': 'object',
              'properties': {
                'productName': {'type': 'string'},
                'variantName': {'type': 'string'},
                'price': {'type': 'number'},
                'stock': {'type': 'number'},
              },
              'required': ['productName', 'variantName', 'price']
            }
          }
        },
        {
          'type': 'function',
          'function': {
            'name': 'update_stock',
            'description': 'يعدّل الكمية المتوفرة لمنتج أو نوع منه.',
            'parameters': {
              'type': 'object',
              'properties': {
                'productName': {'type': 'string'},
                'variantName': {'type': 'string'},
                'newStock': {'type': 'number'},
              },
              'required': ['productName', 'newStock']
            }
          }
        },
        {
          'type': 'function',
          'function': {
            'name': 'update_price',
            'description': 'يعدّل سعر منتج أو نوع منه.',
            'parameters': {
              'type': 'object',
              'properties': {
                'productName': {'type': 'string'},
                'variantName': {'type': 'string'},
                'newPrice': {'type': 'number'},
              },
              'required': ['productName', 'newPrice']
            }
          }
        },
        {
          'type': 'function',
          'function': {
            'name': 'delete_product',
            'description':
                'يحذف منتج نهائيًا — لازم تسأل المستخدم للتأكيد أولًا ولا تنادي هذه الأداة بـconfirm:true إلا بعد موافقته الصريحة.',
            'parameters': {
              'type': 'object',
              'properties': {
                'productName': {'type': 'string'},
                'confirm': {'type': 'boolean'},
              },
              'required': ['productName', 'confirm']
            }
          }
        },
        {
          'type': 'function',
          'function': {
            'name': 'list_debts',
            'description': 'يعرض الديون المسجّلة حاليًا، يقدر يفلتر باسم الزبون.',
            'parameters': {
              'type': 'object',
              'properties': {'query': {'type': 'string'}}
            }
          }
        },
        {
          'type': 'function',
          'function': {
            'name': 'record_debt_payment',
            'description': 'يسجّل مبلغ مقبوض من زبون على دين موجود، وينمسح الدين تلقائيًا لو خلص المتبقي.',
            'parameters': {
              'type': 'object',
              'properties': {
                'debtName': {'type': 'string'},
                'amount': {'type': 'number'},
              },
              'required': ['debtName', 'amount']
            }
          }
        },
        {
          'type': 'function',
          'function': {
            'name': 'add_debt_direct',
            'description': 'يسجّل دين مباشرة باسم ومبلغ فقط.',
            'parameters': {
              'type': 'object',
              'properties': {
                'name': {'type': 'string'},
                'amount': {'type': 'number'},
              },
              'required': ['name', 'amount']
            }
          }
        },
        {
          'type': 'function',
          'function': {
            'name': 'list_sales',
            'description': 'يعرض آخر عمليات البيع، يقدر يفلتر باسم الزبون.',
            'parameters': {
              'type': 'object',
              'properties': {
                'query': {'type': 'string'},
                'limit': {'type': 'number'},
              }
            }
          }
        },
        {
          'type': 'function',
          'function': {
            'name': 'navigate_to',
            'description': 'يفتح شاشة معيّنة بالتطبيق للمستخدم.',
            'parameters': {
              'type': 'object',
              'properties': {
                'screen': {
                  'type': 'string',
                  'enum': ['home', 'products', 'customer', 'debts', 'sales', 'backup']
                }
              },
              'required': ['screen']
            }
          }
        },
        {
          'type': 'function',
          'function': {
            'name': 'export_backup',
            'description': 'ينزّل نسخة احتياطية من كل بيانات المتجر الحالية.',
            'parameters': {'type': 'object', 'properties': {}}
          }
        },
      ];

  Product? _findProduct(List<Product> products, String? query) {
    if (query == null || query.trim().isEmpty) return null;
    final q = query.trim().toLowerCase();
    for (final p in products) {
      if (p.name.toLowerCase() == q) return p;
    }
    for (final p in products) {
      if (p.name.toLowerCase().contains(q)) return p;
    }
    return null;
  }

  ProductVariant? _findVariant(Product p, String? variantName) {
    if (p.variants.isEmpty) return null;
    if (variantName == null || variantName.trim().isEmpty) return p.variants.first;
    final q = variantName.trim().toLowerCase();
    for (final v in p.variants) {
      if (v.name.toLowerCase() == q) return v;
    }
    for (final v in p.variants) {
      if (v.name.toLowerCase().contains(q)) return v;
    }
    return p.variants.first;
  }

  Debt? _findDebt(List<Debt> debts, String? query) {
    if (query == null || query.trim().isEmpty) return null;
    final q = query.trim().toLowerCase();
    for (final d in debts) {
      if (d.name.toLowerCase() == q) return d;
    }
    for (final d in debts) {
      if (d.name.toLowerCase().contains(q)) return d;
    }
    return null;
  }

  Future<Map<String, dynamic>> execute(String toolName, Map<String, dynamic> args) async {
    try {
      switch (toolName) {
        case 'search_products':
          {
            final products = await LocalStoreService.instance.loadProducts();
            final q = (args['query'] ?? '').toString().trim().toLowerCase();
            final results = products
                .where((p) => q.isEmpty || p.name.toLowerCase().contains(q))
                .take(15)
                .map((p) => {
                      'name': p.name,
                      'category': p.category,
                      'variants': p.variants.isNotEmpty
                          ? p.variants.map((v) => {'name': v.name, 'price': v.price, 'stock': v.stock}).toList()
                          : [{'name': 'عادي', 'price': p.price, 'stock': p.stock}],
                    })
                .toList();
            return {'ok': true, 'count': results.length, 'products': results};
          }

        case 'add_product':
          {
            final name = args['name']?.toString().trim();
            final category = args['category']?.toString();
            final variantName = args['variantName']?.toString().trim();
            final price = args['price'] == null ? null : num.tryParse(args['price'].toString());
            final stock = args['stock'] == null ? 1 : (num.tryParse(args['stock'].toString())?.toInt() ?? 1);
            if (name == null || name.isEmpty || category == null || variantName == null || variantName.isEmpty || price == null) {
              return {'ok': false, 'error': 'بيانات ناقصة أو غير صالحة'};
            }
            if (!allowedCategories.contains(category)) {
              return {'ok': false, 'error': 'الفئة غير معروفة، الفئات المتاحة: ${allowedCategories.join('، ')}'};
            }
            final products = await LocalStoreService.instance.loadProducts();
            products.add(Product(
              id: const Uuid().v4(),
              name: name,
              price: price.toDouble(),
              desc: '',
              category: category,
              stock: stock.clamp(0, 1 << 30),
              variants: [ProductVariant(id: const Uuid().v4(), name: variantName, price: price.toDouble(), stock: stock.clamp(0, 1 << 30))],
            ));
            await LocalStoreService.instance.saveProducts(products);
            return {'ok': true, 'message': 'تمت إضافة المنتج'};
          }

        case 'add_product_variant':
          {
            final products = await LocalStoreService.instance.loadProducts();
            final p = _findProduct(products, args['productName']?.toString());
            if (p == null) return {'ok': false, 'error': 'ما لقيت منتج بهذا الاسم'};
            final variantName = args['variantName']?.toString().trim();
            final price = args['price'] == null ? null : num.tryParse(args['price'].toString());
            if (variantName == null || variantName.isEmpty || price == null) {
              return {'ok': false, 'error': 'بيانات ناقصة'};
            }
            final stock = args['stock'] == null ? 1 : (num.tryParse(args['stock'].toString())?.toInt() ?? 1);
            p.variants.add(ProductVariant(id: const Uuid().v4(), name: variantName, price: price.toDouble(), stock: stock.clamp(0, 1 << 30)));
            await LocalStoreService.instance.saveProducts(products);
            return {'ok': true, 'message': 'تمت إضافة النوع للمنتج'};
          }

        case 'update_stock':
          {
            final products = await LocalStoreService.instance.loadProducts();
            final p = _findProduct(products, args['productName']?.toString());
            if (p == null) return {'ok': false, 'error': 'ما لقيت منتج بهذا الاسم'};
            final newStock = num.tryParse(args['newStock']?.toString() ?? '')?.toInt();
            if (newStock == null) return {'ok': false, 'error': 'كمية غير صالحة'};
            if (p.variants.isNotEmpty) {
              final v = _findVariant(p, args['variantName']?.toString());
              if (v == null) return {'ok': false, 'error': 'ما لقيت هذا النوع بالمنتج'};
              final idx = p.variants.indexOf(v);
              p.variants[idx] = ProductVariant(id: v.id, name: v.name, price: v.price, stock: newStock.clamp(0, 1 << 30));
            }
            await LocalStoreService.instance.saveProducts(products);
            return {'ok': true, 'message': 'تم تحديث الكمية'};
          }

        case 'update_price':
          {
            final products = await LocalStoreService.instance.loadProducts();
            final p = _findProduct(products, args['productName']?.toString());
            if (p == null) return {'ok': false, 'error': 'ما لقيت منتج بهذا الاسم'};
            final newPrice = num.tryParse(args['newPrice']?.toString() ?? '');
            if (newPrice == null || newPrice < 0) return {'ok': false, 'error': 'سعر غير صالح'};
            if (p.variants.isNotEmpty) {
              final v = _findVariant(p, args['variantName']?.toString());
              if (v == null) return {'ok': false, 'error': 'ما لقيت هذا النوع بالمنتج'};
              final idx = p.variants.indexOf(v);
              p.variants[idx] = ProductVariant(id: v.id, name: v.name, price: newPrice.toDouble(), stock: v.stock);
            }
            await LocalStoreService.instance.saveProducts(products);
            return {'ok': true, 'message': 'تم تحديث السعر'};
          }

        case 'delete_product':
          {
            if (args['confirm'] != true) {
              return {'ok': false, 'needs_confirmation': true, 'error': 'لازم تأكيد صريح من المستخدم قبل الحذف'};
            }
            final products = await LocalStoreService.instance.loadProducts();
            final p = _findProduct(products, args['productName']?.toString());
            if (p == null) return {'ok': false, 'error': 'ما لقيت منتج بهذا الاسم'};
            products.removeWhere((x) => x.id == p.id);
            await LocalStoreService.instance.saveProducts(products);
            return {'ok': true, 'message': 'تم حذف المنتج'};
          }

        case 'list_debts':
          {
            final debts = await LocalStoreService.instance.loadDebts();
            final q = (args['query'] ?? '').toString().trim().toLowerCase();
            final results = debts
                .where((d) => q.isEmpty || d.name.toLowerCase().contains(q))
                .map((d) => {'name': d.name, 'amount': d.amount})
                .toList();
            return {'ok': true, 'count': results.length, 'debts': results};
          }

        case 'record_debt_payment':
          {
            final debts = await LocalStoreService.instance.loadDebts();
            final d = _findDebt(debts, args['debtName']?.toString());
            if (d == null) return {'ok': false, 'error': 'ما لقيت دين بهذا الاسم'};
            final amount = num.tryParse(args['amount']?.toString() ?? '');
            if (amount == null || amount <= 0) return {'ok': false, 'error': 'مبلغ غير صالح'};
            if (amount > d.amount) return {'ok': false, 'error': 'المبلغ أكبر من المتبقي على الدين'};
            final sales = await LocalStoreService.instance.loadSales();
            sales.insert(0, Sale(
              id: const Uuid().v4(),
              customerName: d.name,
              items: [SaleItem(name: 'دفعة على الحساب', price: amount.toDouble())],
              total: amount.toDouble(),
              date: DateTime.now(),
            ));
            await LocalStoreService.instance.saveSales(sales);
            d.amount -= amount;
            if (d.amount <= 0) {
              debts.removeWhere((x) => x.id == d.id);
            }
            await LocalStoreService.instance.saveDebts(debts);
            return {'ok': true, 'message': 'تم تسجيل الدفعة', 'remaining': d.amount <= 0 ? 0 : d.amount};
          }

        case 'add_debt_direct':
          {
            final name = args['name']?.toString().trim();
            final amount = num.tryParse(args['amount']?.toString() ?? '');
            if (name == null || name.isEmpty || amount == null || amount <= 0) {
              return {'ok': false, 'error': 'بيانات ناقصة أو غير صالحة'};
            }
            final debts = await LocalStoreService.instance.loadDebts();
            debts.insert(0, Debt(id: const Uuid().v4(), name: name, amount: amount.toDouble(), items: const [], date: DateTime.now()));
            await LocalStoreService.instance.saveDebts(debts);
            return {'ok': true, 'message': 'تم تسجيل الدين'};
          }

        case 'list_sales':
          {
            final sales = await LocalStoreService.instance.loadSales();
            final q = (args['query'] ?? '').toString().trim().toLowerCase();
            final limit = num.tryParse(args['limit']?.toString() ?? '')?.toInt() ?? 10;
            final results = sales                                                                                                                                                                                                                                                                      
              .where((s) => q.isEmpty || (s.customerName ?? '').toLowerCase().contains(q))  
              .take(limit.clamp(1, 50))
                .map((s) => {'customerName': s.customerName, 'total': s.total, 'date': s.date.toIso8601String()})
                .toList();
            return {'ok': true, 'count': results.length, 'sales': results};
          }

        case 'navigate_to':
          {
            final screen = args['screen']?.toString();
            final ctx = NavService.context;
            if (ctx == null) return {'ok': false, 'error': 'تعذّر فتح الشاشة'};
            Widget? target;
            switch (screen) {
              case 'products':
                target = const ProductsScreen();
                break;
              case 'customer':
                target = const CustomerScreen();
                break;
              case 'debts':
                target = const DebtsScreen();
                break;
              case 'sales':
                target = const SalesScreen();
                break;
              case 'backup':
                showDialog(context: ctx, builder: (_) => const BackupDialog());
                return {'ok': true, 'message': 'تم فتح النسخة الاحتياطية'};
              case 'home':
                Navigator.of(ctx).popUntil((r) => r.isFirst);
                return {'ok': true, 'message': 'تم الرجوع للرئيسية'};
            }
            if (target == null) return {'ok': false, 'error': 'شاشة غير معروفة'};
            Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => target!));
            return {'ok': true, 'message': 'تم فتح الشاشة'};
          }

        case 'export_backup':
          {
            await BackupService.instance.exportBackup();
            return {'ok': true, 'message': 'تم تنزيل النسخة الاحتياطية'};
          }

        default:
          return {'ok': false, 'error': 'أداة غير معروفة'};
      }
    } catch (e) {
      return {'ok': false, 'error': 'خطأ غير متوقع: $e'};
    }
  }
}
