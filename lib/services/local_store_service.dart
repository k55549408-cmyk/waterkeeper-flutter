import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/product.dart';
import '../models/sale.dart';
import '../models/debt.dart';

/// يعادل مفاتيح localStorage في نسخة الـ PWA الأصلية.
class StorageKeys {
  static const items = 'waterkeeper_store_items_v1';
  static const sales = 'waterkeeper_sales_log_v1';
  static const debts = 'waterkeeper_debts_v1';
  static const expiryDate = 'waterkeeper_expiry_date_v1';
  static const deviceRegistered = 'waterkeeper_device_registered_v1';
  static const renewalCode = 'waterkeeper_renewal_code_v1';
  static const deviceId = 'waterkeeper_device_id_v1';
  static const blocked = 'waterkeeper_blocked_v1';
  static const verified = 'waterkeeper_verified_v1';
  static const pin = 'waterkeeper_pin_v1';
  static const username = 'waterkeeper_username_v1';
  static const biometricEnabled = 'waterkeeper_biometric_enabled_v1';
  static const nameChangeCount = 'waterkeeper_name_change_count_v1';
  static const uniqueCodeRequest = 'waterkeeper_unique_code_request_v1';
  static const identityEmail = 'waterkeeper_identity_email_v1';
  static const identityWhatsapp = 'waterkeeper_identity_whatsapp_v1';
  static const identityInstagram = 'waterkeeper_identity_instagram_v1';
  static const identityBuilt = 'waterkeeper_identity_built_v1';
  static const identityEditCount = 'waterkeeper_identity_edit_count_v1';
  static const identityVisible = 'waterkeeper_identity_visible_v1';
  static const migratedToAccountKey = 'waterkeeper_migrated_to_account_v1';
  static const linkedAccountUid = 'waterkeeper_linked_account_uid_v1';
}

class LocalStoreService {
  LocalStoreService._();
  static final LocalStoreService instance = LocalStoreService._();

  Future<SharedPreferences> get _prefs async =>
      SharedPreferences.getInstance();

  // ---------- المنتجات ----------
  Future<List<Product>> loadProducts() async {
    final prefs = await _prefs;
    final raw = prefs.getString(StorageKeys.items);
    if (raw == null) return _defaultProducts();
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => Product.fromJson(e)).toList();
    } catch (_) {
      return _defaultProducts();
    }
  }

  Future<void> saveProducts(List<Product> products) async {
    final prefs = await _prefs;
    await prefs.setString(
      StorageKeys.items,
      jsonEncode(products.map((p) => p.toJson()).toList()),
    );
  }

  List<Product> _defaultProducts() => [];

  /// ينقص كمية المخزون (المتوفر) لكل عنصر تم بيعه أو تسجيله كدين، بالاعتماد
  /// على productId/variantId المخزّنين مع كل SaleItem. عناصر بدون معرّف
  /// (فواتير/ديون قديمة، أو منتج تم حذفه لاحقًا) تُتجاهل بأمان. الكمية لا
  /// تنزل تحت الصفر أبدًا.
  Future<void> decrementStockForItems(List<SaleItem> items) async {
    if (items.isEmpty) return;
    final products = await loadProducts();
    var changed = false;
    for (final item in items) {
      if (item.productId == null) continue;
      final pIndex = products.indexWhere((p) => p.id == item.productId);
      if (pIndex == -1) continue;
      final product = products[pIndex];
      if (item.variantId != null) {
        final vIndex =
            product.variants.indexWhere((v) => v.id == item.variantId);
        if (vIndex == -1) continue;
        final v = product.variants[vIndex];
        if (v.stock <= 0) continue;
        product.variants[vIndex] = ProductVariant(
          id: v.id,
          name: v.name,
          price: v.price,
          stock: v.stock - 1,
        );
        changed = true;
      } else if (product.stock > 0) {
        product.stock -= 1;
        changed = true;
      }
    }
    if (changed) await saveProducts(products);
  }

  // ---------- المبيعات ----------
  Future<List<Sale>> loadSales() async {
    final prefs = await _prefs;
    final raw = prefs.getString(StorageKeys.sales);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => Sale.fromJson(e)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveSales(List<Sale> sales) async {
    final prefs = await _prefs;
    await prefs.setString(
      StorageKeys.sales,
      jsonEncode(sales.map((s) => s.toJson()).toList()),
    );
  }

  // ---------- الديون ----------
  Future<List<Debt>> loadDebts() async {
    final prefs = await _prefs;
    final raw = prefs.getString(StorageKeys.debts);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => Debt.fromJson(e)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveDebts(List<Debt> debts) async {
    final prefs = await _prefs;
    await prefs.setString(
      StorageKeys.debts,
      jsonEncode(debts.map((d) => d.toJson()).toList()),
    );
  }

  // ---------- إعدادات عامة (نص/بوليان) ----------
  Future<String?> getString(String key) async => (await _prefs).getString(key);
  Future<void> setString(String key, String value) async =>
      (await _prefs).setString(key, value);
  Future<bool> getBool(String key, {bool fallback = false}) async =>
      (await _prefs).getBool(key) ?? fallback;
  Future<void> setBool(String key, bool value) async =>
      (await _prefs).setBool(key, value);

  /// يعادل localStorage.clear() + إعادة كتابة DEVICE_ID_KEY (و DEVICE_REGISTERED_KEY)
  /// فقط، بالضبط كما تفعل applyRealtimeDeviceSnapshot/syncDeviceStatusFromFirebase
  /// بالـ PWA عند تأكيد حذف نهائي صريح (deleted:true) من لوحة الأدمن. يمسح كل شيء
  /// آخر (PIN، الاسم، تاريخ الانتهاء، بيانات المنتجات/المبيعات/الديون) حتى يعود
  /// التطبيق لتسلسل "أول مرة" تمامًا.
  Future<void> resetKeepingDeviceIdentity() async {
    final prefs = await _prefs;
    final deviceId = prefs.getString(StorageKeys.deviceId);
    final wasRegistered = prefs.getBool(StorageKeys.deviceRegistered);
    await prefs.clear();
    if (deviceId != null) await prefs.setString(StorageKeys.deviceId, deviceId);
    if (wasRegistered != null) {
      await prefs.setBool(StorageKeys.deviceRegistered, wasRegistered);
    }
  }

  /// يمسح كل البيانات المحلية بلا استثناء (بما فيها deviceId نفسه)،
  /// يُستخدم فقط عند تبديل حساب جوجل المرتبط بالجهاز لحساب مختلف — حتى
  /// يبدأ صاحب المتجر من الصفر تمامًا كأول تسجيل دخول إطلاقًا، بدون أي
  /// أثر من الحساب أو الجهاز القديم (لا منتجات، لا PIN، لا اسم، ولا
  /// ربط بمستند فايرستور قديم).
  Future<void> clearAllLocalData() async {
    final prefs = await _prefs;
    await prefs.clear();
  }
}
