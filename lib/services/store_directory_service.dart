import 'dart:convert';
import 'package:http/http.dart' as http;
import 'local_store_service.dart';
import 'subscription_service.dart';
import 'firestore_service.dart';
import '../models/product.dart';

/// يربط المتجر بجدول "دليل المتاجر" عبر Worker وسيط (وليس D1 مباشرة —
/// لا يوجد أي توكن قاعدة بيانات بهذا التطبيق إطلاقًا). التوكن الحقيقي
/// موجود فقط على Cloudflare كـD1 binding بالـWorker.
///
/// ⚠️ بعد نشر الـWorker (شوف worker/README.md)، عبّي القيمتين تحت من
/// نفس القيم يلي استخدمتها هناك:
class WorkerConfig {
  static const baseUrl = 'https://waterkeeper-directory-9e23.k55549408.workers.dev';
  static const appSecret = 'Wk9x4mQp2Zv7Rt3nLc8Jh6Fs1Ey5Ab';
}

class StoreDirectoryService {
  StoreDirectoryService._();
  static final instance = StoreDirectoryService._();

  static const _storeCodeKey = 'store_directory_code_v1';

  /// كود مميز قصير (6 أرقام) يُنشأ مرة وحدة لكل متجر ويبقى ثابتًا بعدها.
  Future<String> getOrCreateStoreCode() async {
    final existing = await LocalStoreService.instance.getString(_storeCodeKey);
    final String code;
    if (existing != null && existing.isNotEmpty) {
      code = existing;
    } else {
      code = (100000 + DateTime.now().millisecondsSinceEpoch % 900000).toString();
      await LocalStoreService.instance.setString(_storeCodeKey, code);
    }
    // نبعت الرقم لمستند الحساب بفايرستور بكل مرة (مش فقط لحظة توليده) —
    // لو فشلت أول محاولة (بلا إنترنت تلك اللحظة)، كان الكود يبقى محفوظ
    // محليًا للأبد بدون ما يوصل فايرستور إطلاقًا، فتبويب "المتاجر ذوات
    // الرقم الفريد" بلوحة المطوّر يضل عرض "—" للأبد حتى لو صاحب المحل
    // فاتح تطبيقه عادي كل يوم. الكتابة idempotent (merge) فما بيأثر
    // تكرارها.
    try {
      final deviceId = await SubscriptionService.instance.getAccountKey();
      await FirestoreService.instance.reportUniqueCode(deviceId, code);
    } catch (_) {}
    return code;
  }

  Future<void> _post(String path, Map<String, Object?> body) async {
    await http.post(
      Uri.parse('${WorkerConfig.baseUrl}$path'),
      headers: {
        'Content-Type': 'application/json',
        'X-App-Secret': WorkerConfig.appSecret,
      },
      body: jsonEncode(body),
    );
  }

  /// يرفع/يحدّث كتالوج منتجات المتجر بالكامل عبر الـWorker (اسم، فئة،
  /// سعر، توفر) — يُستدعى بعد أي تعديل فعلي على قائمة المنتجات (إضافة،
  /// تعديل، حذف، أو نقص مخزون تلقائي وقت البيع). نفس شرط pushToDirectory:
  /// ما بيصير شي إلا إذا الطلب "granted" فعليًا من الإدارة.
  Future<void> pushProducts(List<Product> products) async {
    try {
      final requestStatus = await SubscriptionService.instance.getUniqueCodeRequestStatus();
      if (requestStatus != 'granted') return;
      final code = await getOrCreateStoreCode();
      final payload = <Map<String, Object?>>[];
      for (final p in products) {
        if (p.variants.isNotEmpty) {
          for (final v in p.variants) {
            payload.add({
              'id': p.id,
              'variantId': v.id,
              'name': p.name,
              'variantName': v.name,
              'category': p.category,
              'price': v.price,
              'available': v.stock > 0,
            });
          }
        } else {
          payload.add({
            'id': p.id,
            'variantId': '',
            'name': p.name,
            'variantName': '',
            'category': p.category,
            'price': p.price,
            'available': p.inStock,
          });
        }
      }
      await _post('/products/push', {'code': code, 'products': payload});
    } catch (_) {
      // نفس فلسفة pushToDirectory: فشل الرفع ما لازم يعطّل استخدام
      // صاحب المحل للتطبيق — بتنرفع بيانات محدّثة بأول عملية حفظ لاحقة.
    }
  }

  Future<void> pushToDirectory() async {
    try {
      final requestStatus = await SubscriptionService.instance.getUniqueCodeRequestStatus();
      // 'revoked' مستثناة عمدًا من الشرط: لازم نوصل هون حتى نبعت hidden:true
      // ونخفي المتجر فعليًا من تطبيق الزبون، مش بس نوقف الرفع ونخلي بياناته
      // القديمة ضاهرة بالدليل كأنه ما زال مرئي.
      if (requestStatus != 'granted' && requestStatus != 'revoked') return;
      final code = await getOrCreateStoreCode();
      final name =
          await LocalStoreService.instance.getString(StorageKeys.username) ?? '';
      final verified = await SubscriptionService.instance.shouldShowVerifiedBadge();
      // منفصل عن verified عمدًا: اشتراك منتهٍ لازم يوصل لتطبيق الزبون
      // كحالة "اشتراك منتهي" وليس "توثيق موقوف"، حتى لو verified صارت
      // false تلقائيًا بنفس اللحظة (verified = !expired && rawVerified).
      final subscriptionActive = !await SubscriptionService.instance.isExpired();
      if (name.isEmpty) return;
      await _post('/store/push', {
        'code': code,
        'name': name,
        'verified': verified,
        'subscriptionActive': subscriptionActive,
        // ⚠️ يحتاج عمود/منطق مطابق بالـWorker (schema.sql + worker.js) حتى
        // ياخد تأثير فعلي بنتيجة بحث تطبيق الزبون — شوف الرسالة المرفقة.
        'hidden': requestStatus == 'revoked',
      });
    } catch (_) {
      // نفس فلسفة sync الحالية بالتطبيق: فشل التزامن هون ما لازم يوقف أو
      // يعطّل استخدام صاحب المحل للتطبيق — الدليل هيتحدّث بالمحاولة الجاية.
    }
  }

  /// ⚠️ للأدمن فقط (الحذف النهائي): يشيل المتجر من دليل تطبيق الزبون عبر
  /// كوده القديم — لأن حذف مستند فايرستور ما بيلمس جدول الـWorker/D1، وبدونه
  /// كان يضل المتجر المحذوف ظاهر بالدليل بكوده القديم للأبد.
  /// أولًا بنحاول الحذف الفعلي (POST /store/delete: يمسح صف المتجر ومنتجاته)،
  /// ولو الـWorker القديم لسا ما اتحدّث (404) بنرجع لإخفائه (push مع
  /// hidden:true، نفس آلية "سحب الرقم الفريد"). يرجع true إذا نجح أيٌّ منهما.
  Future<bool> adminHideStoreByCode(String code, String name) async {
    final headers = {
      'Content-Type': 'application/json',
      'X-App-Secret': WorkerConfig.appSecret,
    };
    bool ok(http.Response r) => r.statusCode >= 200 && r.statusCode < 300;
    try {
      final del = await http
          .post(Uri.parse('${WorkerConfig.baseUrl}/store/delete'),
              headers: headers, body: jsonEncode({'code': code}))
          .timeout(const Duration(seconds: 8));
      if (ok(del)) return true;
    } catch (_) {}
    try {
      final hide = await http
          .post(Uri.parse('${WorkerConfig.baseUrl}/store/push'),
              headers: headers,
              body: jsonEncode({
                'code': code,
                'name': name,
                'verified': false,
                'subscriptionActive': false,
                'hidden': true,
              }))
          .timeout(const Duration(seconds: 8));
      return ok(hide);
    } catch (_) {
      return false;
    }
  }

  /// يرفع حقول "الهوية الرقمية" الاختيارية (إيميل / واتساب / إنستغرام).
  Future<void> pushIdentity({
    required String email,
    required String whatsapp,
    required String instagram,
  }) async {
    try {
      final requestStatus = await SubscriptionService.instance.getUniqueCodeRequestStatus();
      if (requestStatus != 'granted') return;
      final code = await getOrCreateStoreCode();
      await _post('/store/identity', {
        'code': code,
        'email': email,
        'whatsapp': whatsapp,
        'instagram': instagram,
      });
    } catch (_) {
      // نفس فلسفة باقي دوال المزامنة: فشل الرفع ما بيعطّل استخدام صاحب
      // المحل للتطبيق.
    }
  }

  /// يفعّل/يعطّل ظهور بطاقة الهوية (واتساب/إيميل/إنستغرام) لصاحب المتجر
  /// بتطبيق الزبون. لما تكون معطّلة، الزبون بيشوف اسم المتجر وحالة
  /// التوثيق والمنتجات فقط، بدون بطاقة الهوية.
  Future<void> pushIdentityVisibility(bool visible) async {
    try {
      final requestStatus = await SubscriptionService.instance.getUniqueCodeRequestStatus();
      if (requestStatus != 'granted') return;
      final code = await getOrCreateStoreCode();
      await _post('/store/identity-visibility', {'code': code, 'visible': visible});
    } catch (_) {
      // نفس فلسفة باقي دوال المزامنة: فشل الرفع ما بيعطّل استخدام صاحب
      // المحل للتطبيق.
    }
  }
}
