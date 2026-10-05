import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/product.dart';
import '../models/sale.dart';
import '../models/debt.dart';

/// ⚠️ مؤقت للتشخيص فقط (هيشال بعد ما نحل مشكلة فقدان الاسم/الاشتراك
/// المتكرر) — بيسجّل خطوات switchToAccount وsyncDeviceStatusFromFirebase
/// حتى تظهر مباشرة على الشاشة (main.dart) بدل ما نحتاج وصول لـ logcat.
final ValueNotifier<String> debugDiagLog = ValueNotifier<String>('');

void logDiag(String msg) {
  final t = DateTime.now();
  final time =
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}:${t.second.toString().padLeft(2, '0')}';
  final lines = ['[$time] $msg', ...debugDiagLog.value.split('\n')]
      .where((l) => l.isNotEmpty)
      .take(8)
      .toList();
  debugDiagLog.value = lines.join('\n');
}

String shortId(String? id) {
  if (id == null) return 'null';
  return id.length > 6 ? id.substring(0, 6) : id;
}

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
  static const activeAccountUid = 'waterkeeper_active_account_uid_v1';
  // مفتاح على مستوى الجهاز (ليس لكل حساب — مقصود، ما لازم يكون ضمن
  // _accountDataKeys): true فقط بعد ما صاحب المحل ضغط فعليًا زر "تسجيل
  // الدخول بحساب جوجل" مرة واحدة على هذا الجهاز وخلص. يُستخدم لإجبار
  // ظهور شاشة التسجيل الإجباري أول مرة دايمًا، حتى لو جوجل بلاي سيرفس
  // سجّلت دخول صامت تلقائيًا بالخلفية بدون أي ضغطة من المستخدم (بيصير
  // على أجهزة فيها حساب جوجل واحد بس مع Credential Manager/One Tap).
  static const signinScreenShown = 'waterkeeper_signin_screen_shown_v1';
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

  // ---------- بيانات كل حساب جوجل منفصلة عن الباقي على نفس الجهاز ----------

  /// كل المفاتيح يلي بتخص "حساب" معيّن (منتجات/مبيعات/ديون/PIN/اسم/اشتراك/
  /// هوية) — deviceId مستثنى عمدًا لأنه يبقى ثابت للجهاز نفسه بغض النظر عن
  /// الحساب المسجّل دخول حاليًا.
  static const _accountDataKeys = [
    // نضيفه هون عمدًا: هيك كل حساب جوجل جديد كليًا على الجهاز بياخد
    // deviceId خاص فيه (يتولّد تلقائيًا أول مرة يُطلب فيها — انظر
    // getDeviceId بـ subscription_service.dart)، وإذا رجع نفس الحساب
    // القديم بيرجعله نفس الـ deviceId يلي كان إله (من ضمن نسخة الحساب
    // المحفوظة)، بدل ما يضل ثابت لكل الحسابات على هذا الجهاز.
    StorageKeys.deviceId,
    StorageKeys.items,
    StorageKeys.sales,
    StorageKeys.debts,
    StorageKeys.expiryDate,
    StorageKeys.deviceRegistered,
    StorageKeys.renewalCode,
    StorageKeys.blocked,
    StorageKeys.verified,
    StorageKeys.pin,
    StorageKeys.username,
    StorageKeys.biometricEnabled,
    StorageKeys.nameChangeCount,
    StorageKeys.uniqueCodeRequest,
    StorageKeys.identityEmail,
    StorageKeys.identityWhatsapp,
    StorageKeys.identityInstagram,
    StorageKeys.identityBuilt,
    StorageKeys.identityEditCount,
    StorageKeys.identityVisible,
  ];

  String _accountSnapshotKey(String uid) =>
      'waterkeeper_account_snapshot_$uid';

  /// يحفظ نسخة من كل بيانات الحساب الحالي تحت مفتاح خاص بهذا الحساب (uid)،
  /// حتى نقدر نرجّعها بالضبط لو رجع نفس الحساب يسجّل دخول تاني على نفس
  /// الجهاز — بدون ما نفقد شي.
  Future<void> _snapshotAccountData(String uid) async {
    final prefs = await _prefs;
    final snapshot = <String, dynamic>{};
    for (final key in _accountDataKeys) {
      if (prefs.containsKey(key)) snapshot[key] = prefs.get(key);
    }
    await prefs.setString(_accountSnapshotKey(uid), jsonEncode(snapshot));
  }

  /// يرجّع true لو عندنا نسخة محفوظة لهذا الحساب على هذا الجهاز، ويكتب كل
  /// مفاتيحه فوق البيانات الحالية. يرجّع false لو الحساب جديد كليًا على
  /// هذا الجهاز (ما إله نسخة محفوظة).
  Future<bool> _restoreAccountData(String uid) async {
    final prefs = await _prefs;
    final raw = prefs.getString(_accountSnapshotKey(uid));
    if (raw == null) return false;
    try {
      final snapshot = jsonDecode(raw) as Map<String, dynamic>;
      for (final key in _accountDataKeys) {
        await prefs.remove(key);
        final v = snapshot[key];
        if (v is bool) {
          await prefs.setBool(key, v);
        } else if (v is String) {
          await prefs.setString(key, v);
        } else if (v is int) {
          await prefs.setInt(key, v);
        }
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// ينده عند كل تسجيل دخول بجوجل (أول مرة أو بعد تبديل حساب). لو الحساب
  /// نفسه المسجّل دخول من قبل على هذا الجهاز ما تغيّر، ما بيعمل شي. لو
  /// تغيّر: يحفظ نسخة من بيانات الحساب القديم (حتى ترجع سليمة لو رجع)،
  /// وبعدين يجرّب يرجّع نسخة محفوظة للحساب الجديد إن وُجدت — وإذا ما
  /// وُجدت (حساب جديد كليًا على هذا الجهاز) يمسح المفاتيح الحالية حتى
  /// يبدأ تسلسل "أول مرة" (اسم/PIN/تحقق اتصال) من الصفر لهذا الحساب فقط،
  /// بدون أي تأثير على deviceId (الاشتراك يبقى مرتبط بالجهاز).
  Future<void> switchToAccount(String uid) async {
    final prefs = await _prefs;
    final previousUid = prefs.getString(StorageKeys.activeAccountUid);
    logDiag('switchToAccount: previousUid=${shortId(previousUid)} uid=${shortId(uid)}');
    if (previousUid == uid) return;
    if (previousUid == null) {
      // أول تشغيل لهذا المنطق على هذا الجهاز إطلاقًا — ما عندنا أي "حساب
      // سابق" مسجّل نرجع نحفظ نسخة منه. لو ضل هذا السطر يمسح المفاتيح
      // الحالية بافتراض إنه "حساب جديد كليًا"، وكان صاحب المتجر عنده
      // بيانات حقيقية (منتجات/مبيعات/ديون) محفوظة من قبل إضافة هذه
      // الميزة بالذات لنفس الحساب المسجّل دخوله حاليًا، كنا رح نمسحها
      // بالغلط أول مرة يفتح التطبيق بعد هذا التحديث. الأضمن: نعتبر أي
      // بيانات حالية موجودة فعلًا تخص هذا الحساب (uid) تحديدًا من الآن،
      // بدون مسح أي شيء.
      await prefs.setString(StorageKeys.activeAccountUid, uid);
      return;
    }
    await _snapshotAccountData(previousUid);
    final restored = await _restoreAccountData(uid);
    logDiag('switchToAccount: تبديل فعلي ${shortId(previousUid)}→${shortId(uid)} استعادة=$restored');
    if (!restored) {
      for (final key in _accountDataKeys) {
        await prefs.remove(key);
      }
    }
    await prefs.setString(StorageKeys.activeAccountUid, uid);
  }
}
