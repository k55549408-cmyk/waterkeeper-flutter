import 'dart:convert';
import 'package:http/http.dart' as http;
import 'local_store_service.dart';
import 'subscription_service.dart';
import '../models/product.dart';

/// يربط المتجر بجدول "دليل المتاجر" على Cloudflare D1، عشان يصير عندك رقم
/// مميز لكل متجر قابل للاستخدام لاحقًا من تطبيق الزبون (بدون أي علاقة
/// بحصة Firestore إطلاقًا — D1 خدمة منفصلة كليًا).
///
/// ⚠️ لازم تعبّي الثلاث قيم تحت من لوحة تحكم Cloudflare (Workers & Pages →
/// D1 → قاعدة البيانات → واجهة REST API) قبل ما تشتغل الميزة:
class D1Config {
  static const accountId = '8033e00cfa8b4803216edbce26fa76c4';
  static const databaseId = '356b54f6-b1df-4f93-b484-0e87ab5237e3';
  static const apiToken = 'cfat_U87tT0YGVdN2yAB39lMXQSTMQY1LscqxErCpDXtU81d7068b';

  static Uri get _endpoint => Uri.parse(
      'https://api.cloudflare.com/client/v4/accounts/$accountId/d1/database/$databaseId/query');
}

class StoreDirectoryService {
  StoreDirectoryService._();
  static final instance = StoreDirectoryService._();

  static const _storeCodeKey = 'store_directory_code_v1';

  /// كود مميز قصير (6 أرقام) يُنشأ مرة وحدة لكل متجر ويبقى ثابتًا بعدها.
  Future<String> getOrCreateStoreCode() async {
    final existing = await LocalStoreService.instance.getString(_storeCodeKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final code = (100000 + DateTime.now().millisecondsSinceEpoch % 900000).toString();
    await LocalStoreService.instance.setString(_storeCodeKey, code);
    return code;
  }

  Future<void> _query(String sql, List<Object?> params) async {
    await http.post(
      D1Config._endpoint,
      headers: {
        'Authorization': 'Bearer ${D1Config.apiToken}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({'sql': sql, 'params': params}),
    );
  }

  /// يرفع/يحدّث بيانات المتجر (الاسم وحالة التوثيق) بجدول D1، بالاعتماد على
  /// الاسم وحالة التوثيق المخزّنين محليًا أصلًا. استدعها بعد أي تغيير على
  /// الاسم، أو دوريًا عند فتح التطبيق، حتى يضل الدليل محدّثًا.
  /// يرفع/يحدّث كتالوج منتجات المتجر بالكامل على D1 (اسم، فئة، سعر،
  /// توفر) — يُستدعى بعد أي تعديل فعلي على قائمة المنتجات (إضافة، تعديل،
  /// حذف، أو نقص مخزون تلقائي وقت البيع). نفس شرط pushToDirectory: ما
  /// بيصير شي إلا إذا الطلب "granted" فعليًا من الإدارة.
  Future<void> pushProducts(List<Product> products) async {
    try {
      final requestStatus = await SubscriptionService.instance.getUniqueCodeRequestStatus();
      if (requestStatus != 'granted') return;
      final code = await getOrCreateStoreCode();
      await _query('DELETE FROM products WHERE store_code = ?', [code]);
      final now = DateTime.now().toIso8601String();
      for (final p in products) {
        if (p.variants.isNotEmpty) {
          for (final v in p.variants) {
            await _query(
              '''
              INSERT INTO products (store_code, id, variant_id, name, variant_name, category, price, available, updated_at)
              VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
              ''',
              [code, p.id, v.id, p.name, v.name, p.category, v.price, v.stock > 0 ? 1 : 0, now],
            );
          }
        } else {
          await _query(
            '''
            INSERT INTO products (store_code, id, variant_id, name, variant_name, category, price, available, updated_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            ''',
            [code, p.id, '', p.name, '', p.category, p.price, p.inStock ? 1 : 0, now],
          );
        }
      }
    } catch (_) {
      // نفس فلسفة pushToDirectory: فشل الرفع ما لازم يعطّل استخدام
      // صاحب المحل للتطبيق — بتنرفع بيانات محدّثة بأول عملية حفظ لاحقة.
    }
  }

  Future<void> pushToDirectory() async {
    try {
      final requestStatus = await SubscriptionService.instance.getUniqueCodeRequestStatus();
      if (requestStatus != 'granted') return;
      final code = await getOrCreateStoreCode();
      final name =
          await LocalStoreService.instance.getString(StorageKeys.username) ?? '';
      final verified = await SubscriptionService.instance.shouldShowVerifiedBadge();
      // منفصل عن verified عمدًا: اشتراك منتهٍ لازم يوصل لتطبيق الزبون
      // كحالة "اشتراك منتهي" وليس "توثيق موقوف"، حتى لو verified صارت
      // false تلقائيًا بنفس اللحظة (verified = !expired && rawVerified).
      final subscriptionActive = !await SubscriptionService.instance.isExpired();
      if (name.isEmpty) return;
      // ⚠️ يتطلب وجود عمود subscription_active بجدول stores — لو ما ضفته
      // بعد، شغّل على D1: ALTER TABLE stores ADD COLUMN subscription_active
      // INTEGER DEFAULT 1;
      await _query(
        '''
        INSERT INTO stores (code, name, verified, subscription_active, updated_at)
        VALUES (?, ?, ?, ?, ?)
        ON CONFLICT(code) DO UPDATE SET
          name = excluded.name,
          verified = excluded.verified,
          subscription_active = excluded.subscription_active,
          updated_at = excluded.updated_at
        ''',
        [code, name, verified ? 1 : 0, subscriptionActive ? 1 : 0, DateTime.now().toIso8601String()],
      );
    } catch (_) {
      // نفس فلسفة sync الحالية بالتطبيق: فشل التزامن هون ما لازم يوقف أو
      // يعطّل استخدام صاحب المحل للتطبيق — الدليل هيتحدّث بالمحاولة الجاية.
    }
  }

  /// يرفع حقول "الهوية الرقمية" الاختيارية (إيميل / واتساب / إنستغرام)
  /// لسطر المتجر بجدول stores. يتطلب وجود الأعمدة email/whatsapp/instagram
  /// بالجدول — لو ما ضفتهم بعد، شغّل على D1:
  /// ALTER TABLE stores ADD COLUMN email TEXT;
  /// ALTER TABLE stores ADD COLUMN whatsapp TEXT;
  /// ALTER TABLE stores ADD COLUMN instagram TEXT;
  Future<void> pushIdentity({
    required String email,
    required String whatsapp,
    required String instagram,
  }) async {
    try {
      final requestStatus = await SubscriptionService.instance.getUniqueCodeRequestStatus();
      if (requestStatus != 'granted') return;
      final code = await getOrCreateStoreCode();
      await _query(
        'UPDATE stores SET email = ?, whatsapp = ?, instagram = ? WHERE code = ?',
        [email, whatsapp, instagram, code],
      );
    } catch (_) {
      // نفس فلسفة باقي دوال المزامنة: فشل الرفع ما بيعطّل استخدام صاحب
      // المحل للتطبيق.
    }
  }

  /// يفعّل/يعطّل ظهور بطاقة الهوية (واتساب/إيميل/إنستغرام) لصاحب المتجر
  /// بتطبيق الزبون. لما تكون معطّلة، الزبون بيشوف اسم المتجر وحالة
  /// التوثيق والمنتجات فقط، بدون بطاقة الهوية. يتطلب وجود عمود
  /// identity_visible بجدول stores — لو ما ضفته بعد، شغّل على D1:
  /// ALTER TABLE stores ADD COLUMN identity_visible INTEGER DEFAULT 0;
  Future<void> pushIdentityVisibility(bool visible) async {
    try {
      final requestStatus = await SubscriptionService.instance.getUniqueCodeRequestStatus();
      if (requestStatus != 'granted') return;
      final code = await getOrCreateStoreCode();
      await _query(
        'UPDATE stores SET identity_visible = ? WHERE code = ?',
        [visible ? 1 : 0, code],
      );
    } catch (_) {
      // نفس فلسفة باقي دوال المزامنة: فشل الرفع ما بيعطّل استخدام صاحب
      // المحل للتطبيق.
    }
  }
}
