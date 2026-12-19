import '../debug_log.dart';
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
  static const uniqueCodeRequestAttempts = 'waterkeeper_unique_code_request_attempts_v1';
  // true = طلب الرقم الفريد انحفظ محليًا (pending) لكنه لسا ما وصل فايرستور
  // فعليًا (فشل/رُفض/بلا نت) — بيُعاد إرساله تلقائيًا بكل مزامنة لحد ما ينجح.
  static const uniqueCodeRequestUnsent = 'waterkeeper_unique_code_request_unsent_v1';
  // true = تعديل التاجر على هويته الرقمية (أو ظهورها) لسا ما وصل الدليل — بيُرسل
  // من جديد لحد ما ينجح. بغيره الهوية ما بتنرفع تلقائيًا (تضل آخر حالة محفوظة).
  static const identityDirty = 'waterkeeper_identity_dirty_v1';
  // آخر "حالة إدارية" (حالة الرقم الفريد + التوثيق) انرفعت الهوية بعدها — لنعرف
  // لما الإدارة تتخذ قرار جديد (سحب/توثيق) ونعيد رفعها مرة وحدة.
  static const identitySyncState = 'waterkeeper_identity_sync_state_v1';
  static const identityEmail = 'waterkeeper_identity_email_v1';
  static const identityWhatsapp = 'waterkeeper_identity_whatsapp_v1';
  static const identityInstagram = 'waterkeeper_identity_instagram_v1';
  static const identityBuilt = 'waterkeeper_identity_built_v1';
  static const identityEditCount = 'waterkeeper_identity_edit_count_v1';
  // تشغيل/إيقاف أصوات الأزرار — خاص بالجهاز (مش بالحساب)، الافتراضي مفعّل.
  static const soundsEnabled = 'waterkeeper_sounds_enabled_v1';
  // إخفاء أزرار التنقل السفلية لأندرويد — خاص بالجهاز، الافتراضي مخفية.
  static const hideNavBar = 'waterkeeper_hide_nav_bar_v1';
  static const identityVisible = 'waterkeeper_identity_visible_v1';
  static const migratedToAccountKey = 'waterkeeper_migrated_to_account_v1';
  static const activeAccountUid = 'waterkeeper_active_account_uid_v1';
  static const signinScreenShown = 'waterkeeper_signin_screen_shown_v1';
  // الرقم الفريد للمتجر (دليل المتاجر) — خاص بكل حساب جوجل، مش بالجهاز.
  static const storeDirectoryCode = 'store_directory_code_v1';
  // حماية ساعة الجهاز: آخر وقت شافه التطبيق (خاص بالجهاز، مش بالحساب).
  static const lastSeenTime = 'waterkeeper_last_seen_ms_v1';
  // آخر رقم فريد انكتب فعليًا لمستند الحساب بفايرستور ("حساب|رقم") — حتى ما
  // نكتبه من جديد بكل مرة (كل كتابة بتنحسب من الحصة المجانية).
  static const reportedUniqueCode = 'waterkeeper_reported_unique_code_v1';
  // الرقم التسلسلي لرمز التجديد ("مفتاح الحساب|الرقم") — نسخة محلية بتزيد بس
  // (الأصل بفايرستور: renewal_serial). انظر renewal_code.dart.
  static const renewalSerial = 'waterkeeper_renewal_serial_v1';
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
  /// المتوفر بالمخزون لمنتج/نوع معيّن، أو null لو المنتج ما انوجد (محذوف) —
  /// وقتها ما منمنع شي لأنو الخصم أصلاً بيتجاهل المنتجات المحذوفة.
  static int? availableStock(
      List<Product> products, String? productId, String? variantId) {
    if (productId == null) return null;
    final pIndex = products.indexWhere((p) => p.id == productId);
    if (pIndex == -1) return null;
    final product = products[pIndex];
    if (variantId != null) {
      final vIndex = product.variants.indexWhere((v) => v.id == variantId);
      if (vIndex == -1) return null;
      return product.variants[vIndex].stock;
    }
    return product.stock;
  }

  /// يتحقق إنو المخزون بيكفي لكل الأصناف بالقائمة (مجمّعة حسب المنتج/النوع،
  /// لأنو نفس الصنف ممكن يتكرر بأكتر من سطر). يرجّع نص الخطأ العربي أو null
  /// إذا كله تمام. يُستدعى قبل حفظ الفاتورة/الدين.
  Future<String?> validateStock(List<SaleItem> items) async {
    final products = await loadProducts();
    final wanted = <String, int>{};
    final names = <String, String>{};
    for (final it in items) {
      if (it.productId == null) continue;
      final key = '${it.productId}|${it.variantId ?? ''}';
      wanted[key] = (wanted[key] ?? 0) + it.qty;
      names[key] = it.name;
    }
    for (final e in wanted.entries) {
      final parts = e.key.split('|');
      final avail = availableStock(
          products, parts[0], parts[1].isEmpty ? null : parts[1]);
      if (avail != null && e.value > avail) {
        return 'المخزون لا يكفي لـ "${names[e.key]}" — المتوفر: $avail والمطلوب: ${e.value}';
      }
    }
    return null;
  }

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
          stock: v.stock - item.qty < 0 ? 0 : v.stock - item.qty,
        );
        changed = true;
      } else if (product.stock > 0) {
        product.stock = product.stock - item.qty < 0 ? 0 : product.stock - item.qty;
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
    // ⚠️ بدل prefs.clear() (كانت تمسح كل شي بالتخزين، بما فيه سجل الموديل
    // المنزّل لمكتبة المساعد الذكي flutter_gemma فيضطر التاجر ينزّل 1.6 جيجا
    // من جديد بعد الحذف النهائي): منمسح بس مفاتيح التطبيق نفسه، وأي مفاتيح
    // تانية (سجل الموديل أو غيره من المكتبات) بتضل زي ما هي.
    for (final key in prefs.getKeys().toList()) {
      if (_isAppKey(key)) await prefs.remove(key);
    }
    if (deviceId != null) await prefs.setString(StorageKeys.deviceId, deviceId);
    // ⚠️ علامة "مسجّل" بتنمسح عمدًا (كانت بتنحفظ سابقًا): بعد الحذف النهائي
    // لازم العميل يقدر يسجّل من جديد بنفس الحساب كصفحة بيضا (اسم جديد،
    // بيانات جديدة). لو ضلت true كان التطبيق يعتبر إنه "انحذف عمدًا" ولا
    // ينشئ له مستند أبدًا.
    // وعلامة الترحيل بتنحط true حتى ما يعاد نسخ مستند قديم (مفتاحه
    // deviceId) فوق الحساب الجديد النظيف.
    await prefs.setBool(StorageKeys.migratedToAccountKey, true);
  }

  /// مفاتيح التطبيق كلها بتبدأ بـ waterkeeper_ (ما عدا رقم الدليل الفريد).
  static bool _isAppKey(String key) =>
      key.startsWith('waterkeeper_') || key == StorageKeys.storeDirectoryCode;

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
    StorageKeys.uniqueCodeRequestAttempts,
    StorageKeys.uniqueCodeRequestUnsent,
    StorageKeys.identityDirty,
    StorageKeys.identitySyncState,
    StorageKeys.identityEmail,
    StorageKeys.identityWhatsapp,
    StorageKeys.identityInstagram,
    StorageKeys.identityBuilt,
    StorageKeys.identityEditCount,
    StorageKeys.identityVisible,
    // ⚠️ الرقم الفريد لازم يتبع الحساب مش الجهاز: لما كان خارج هالقائمة كان
    // يضل محفوظ لما العميل يبدّل حساب جوجل، فالحساب الجديد ياخد نفس رقم
    // الحساب القديم ويصير عندنا متجرين بنفس الرقم الفريد.
    StorageKeys.storeDirectoryCode,
  ];

  static const _pendingSnapshotKey = 'waterkeeper_pending_switch_snapshot_v1';

  /// ينده لحظة ضغط "تبديل الحساب" وقبل فتح قائمة حسابات جوجل: يحفظ نسخة كاملة
  /// من بيانات الحساب الحالي (هوية رقمية، منتجات، ديون...) ويعلّمها كنسخة
  /// "قبل التبديل" حتى ما تنكتب فوقها نسخة لاحقة. إذا لغى المستخدم أو اختار
  /// نفس الحساب لازم ننده [cancelSnapshotBeforeSwitch].
  Future<void> saveSnapshotBeforeSwitch(String uid) async {
    final prefs = await _prefs;
    await _snapshotAccountData(uid);
    await prefs.setString(_pendingSnapshotKey, uid);
    logDiag('حساب: حفظنا نسخة الحساب الحالي قبل التبديل');
  }

  Future<void> cancelSnapshotBeforeSwitch() async {
    final prefs = await _prefs;
    await prefs.remove(_pendingSnapshotKey);
  }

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

  /// ⚠️ تصليح "أول تبديل حساب بيمسح الـ PIN والهوية": لو ما كان في حساب نشط
  /// مسجّل (activeAccountUid فاضي) لحظة التبديل، switchToAccount كان يعتبر
  /// الحساب الجديد هو صاحب البيانات الحالية (فرع previousUid == null) — فيرث
  /// الحساب الجديد كل بيانات القديم بما فيها deviceRegistered=true، ولأنه
  /// مستنده مش موجود بفايرستور، المزامنة كانت تفسّر هالشي "حذف نهائي من
  /// الأدمن" وبتصفّر كل شي (PIN + هوية + بيانات). هلق قبل ما نبدّل بنسجّل
  /// الحساب الحالي كنشط (بدون مسح أي شي) حتى ينحفظ له snapshot صح.
  Future<void> ensureActiveAccountRecorded(String uid) async {
    final prefs = await _prefs;
    final current = prefs.getString(StorageKeys.activeAccountUid);
    if (current == null || current.isEmpty) {
      await prefs.setString(StorageKeys.activeAccountUid, uid);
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
    final pending = prefs.getString(_pendingSnapshotKey);
    if (previousUid == uid) {
      await prefs.remove(_pendingSnapshotKey);
      return;
    }
    if (previousUid == null) {
      await prefs.remove(_pendingSnapshotKey);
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
    // لو النسخة انحفظت أصلًا قبل التبديل (saveSnapshotBeforeSwitch) منحافظ
    // عليها ولا منكتب فوقها: بين تسجيل الدخول بالحساب الجديد وإعادة التشغيل
    // ممكن أي كود شغال يلمس المفاتيح المحلية، ونسخة الإقلاع ما بتضمن سلامتها.
    // (علامة pending بتتحط من uid الحساب الفعلي لحظة الضغط، فهي أصدق من
    // activeAccountUid لو كان هذا الأخير قديم أو غلط.)
    if (pending != null && pending.isNotEmpty) {
      logDiag('حساب: استعملنا النسخة المحفوظة قبل التبديل');
    } else {
      await _snapshotAccountData(previousUid);
    }
    final restored = await _restoreAccountData(uid);
    logDiag('حساب: استعادة نسخة الحساب الجديد = $restored');
    if (!restored) {
      for (final key in _accountDataKeys) {
        await prefs.remove(key);
      }
    }
    await prefs.setString(StorageKeys.activeAccountUid, uid);
    // نشيل علامة "النسخة قبل التبديل" بس بعد ما خلصت الاستعادة بالكامل: لو
    // انقطعت العملية بنص الطريق (مهلة الإقلاع 5 ثواني) بتضل النسخة محمية
    // وبتنعاد الاستعادة بالفتحة الجاية بدل ما تنكتب فوقها نسخة ناقصة.
    await prefs.remove(_pendingSnapshotKey);
  }
}
