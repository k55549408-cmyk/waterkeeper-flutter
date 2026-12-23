import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'auth_service.dart';
import 'local_store_service.dart';
import 'subscription_service.dart';
import 'firestore_service.dart';
import '../models/product.dart';

/// يربط المتجر بجدول "دليل المتاجر" عبر Worker وسيط (وليس D1 مباشرة —
/// لا يوجد أي توكن قاعدة بيانات بهذا التطبيق إطلاقًا).
///
/// ⚠️ أمان: ما في أي سر مشترك داخل التطبيق. كل طلب كتابة بيحمل Firebase ID
/// token لحساب جوجل المسجَّل دخوله (Authorization: Bearer ...) والـWorker
/// بيتحقق منه بنفسه، وبياخد رقم المتجر وحالته (توثيق/اشتراك/إخفاء) من
/// مستند الحساب بفايرستور — مش من الطلب. يعني حتى لو حدا فك الـAPK ما
/// بيطلع بإيده أي مفتاح بينفع يعدّل فيه على متجر غيره.
class WorkerConfig {
  static const baseUrl = 'https://waterkeeper-directory-9e23.k55549408.workers.dev';
}

class StoreDirectoryService {
  StoreDirectoryService._();
  static final instance = StoreDirectoryService._();

  static const _storeCodeKey = StorageKeys.storeDirectoryCode;

  String? _reportAttemptedSig;

  // علامة محلية: الرقم هاد انحجز لهالحساب عند الـWorker (مرة وحدة بالعمر).
  static const _reservedKey = 'waterkeeper_reserved_code_v1';

  /// ترويسات الطلب مع توكن حساب جوجل الحالي (بيتجدد تلقائيًا كل ساعة).
  /// بترجّع null لو ما في حساب مسجّل دخوله أو تعذّر جلب التوكن.
  Future<Map<String, String>?> _authHeaders() async {
    final user = AuthService.instance.currentUser;
    if (user == null) return null;
    final token = await user.getIdToken();
    if (token == null || token.isEmpty) return null;
    return {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
  }

  /// يحجز الرقم لهالحساب عند الـWorker (أول حساب بياخد الرقم).
  /// true = الرقم إلنا، false = محجوز لحساب تاني، null = تعذّر الاتصال.
  /// بديل استعلام فايرستور القديم (where unique_code == X) يلي كان بيتطلب
  /// قراءة قائمة الحسابات كلها — وهاد كان بيكشف إيميلات كل التجار.
  Future<bool?> _reserveCode(String code) async {
    try {
      final headers = await _authHeaders();
      if (headers == null) return null;
      final res = await http
          .post(
            Uri.parse('${WorkerConfig.baseUrl}/store/reserve-code'),
            headers: headers,
            body: jsonEncode({'code': code}),
          )
          .timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) return true;
      if (res.statusCode == 409) return false;
      return null;
    } catch (_) {
      return null;
    }
  }

  /// كود مميز قصير (6 أرقام) يُنشأ مرة وحدة لكل حساب ويبقى ثابتًا بعدها.
  ///
  /// - لو ما في رقم محلي: بنحاول نتبنّى الرقم المحفوظ أصلًا بمستند الحساب على
  ///   السيرفر (حتى نفس الحساب بعد إعادة تثبيت/جهاز جديد يرجع لنفس رقمه ولا
  ///   يتولّد له رقم جديد يترك رقمه القديم يتيم بالدليل)، وإلا بنولّد رقم جديد.
  /// - بنحجز الرقم عند الـWorker؛ لو كان محجوز لحساب تاني بنولّد رقم جديد.
  ///   (الحجز بيصير مرة وحدة لكل رقم وبيتخزّن محليًا — بدون طلبات متكررة.)
  ///
  /// ملاحظة: الـWorker بياخد الرقم من مستند الحساب بفايرستور (unique_code)،
  /// فهالدالة لازم تنادى قبل أي رفع حتى ينكتب الرقم هناك.
  Future<String> getOrCreateStoreCode() async {
    final deviceId = await SubscriptionService.instance.getAccountKey();
    final local = LocalStoreService.instance;
    var code = (await local.getString(_storeCodeKey)) ?? '';

    if (code.isEmpty) {
      try {
        final doc = await FirestoreService.instance.fetchDeviceDoc(deviceId);
        final c = doc.data()?['unique_code'];
        if (!doc.metadata.isFromCache && c is String && c.trim().isNotEmpty) {
          code = c.trim();
        }
      } catch (_) {}
    }

    var needNew = code.isEmpty;
    if (!needNew) {
      final sig = '$deviceId|$code';
      if ((await local.getString(_reservedKey)) != sig) {
        final r = await _reserveCode(code);
        if (r == false) needNew = true;
        if (r == true) await local.setString(_reservedKey, sig);
        // r == null (بلا إنترنت): منكمل بالرقم الحالي ونعيد المحاولة لاحقًا
      }
    }

    if (needNew) {
      final rand = Random.secure();
      String candidate = (100000 + rand.nextInt(900000)).toString();
      for (var i = 0; i < 8; i++) {
        final r = await _reserveCode(candidate);
        if (r != false) {
          if (r == true) await local.setString(_reservedKey, '$deviceId|$candidate');
          break;
        }
        candidate = (100000 + rand.nextInt(900000)).toString();
      }
      code = candidate;
      await local.setString(_storeCodeKey, code);
    } else if ((await local.getString(_storeCodeKey)) != code) {
      await local.setString(_storeCodeKey, code);
    }

    // نكتب الرقم لمستند الحساب بفايرستور فقط لما يتغيّر (أو أول مرة)، مش بكل
    // مرة: كل كتابة بتنحسب من الحصة المجانية. وبالجلسة الواحدة منحاول مرة
    // وحدة بس لنفس الرقم — كتابة فايرستور بتبقى معلّقة بلا إنترنت (بتنبعت
    // لحالها لما يرجع النت)، فتكرار المحاولة كان بيكدّس كتابات مكرّرة.
    final reportSig = '$deviceId|$code';
    if (_reportAttemptedSig != reportSig) {
      final lastReported = await local.getString(StorageKeys.reportedUniqueCode);
      if (lastReported != reportSig) {
        _reportAttemptedSig = reportSig;
        try {
          final written = await FirestoreService.instance
              .reportUniqueCode(deviceId, code)
              .timeout(const Duration(seconds: 6));
          // لو المستند مش موجود (انحذف نهائيًا) ما منعتبره انكتب
          if (written) {
            await local.setString(StorageKeys.reportedUniqueCode, reportSig);
          }
        } catch (_) {}
      } else {
        _reportAttemptedSig = reportSig;
      }
    }
    return code;
  }

  /// الرقم الفريد المحفوظ محليًا فقط (بدون أي اتصال) — للعرض الفوري بدون نت.
  /// بيرجّع null لو ما انولد رقم لهالحساب بعد.
  Future<String?> getStoredStoreCode() async {
    final c = (await LocalStoreService.instance.getString(_storeCodeKey)) ?? '';
    return c.isEmpty ? null : c;
  }

  /// يسجّل اسم المتجر وإيميله ومعرّف حسابه عند الـ Worker قبل ما يفتح التاجر
  /// بوت الدعم، حتى يوصل صاحب التطبيق طلب فيه هالمعلومات. فشله ما بيمنع الفتح.
  /// (الـWorker بياخد المعرّف والإيميل من توكن الحساب، مش من الطلب.)
  Future<bool> registerSupportInfo({
    required String uid,
    required String name,
    required String email,
  }) async {
    try {
      return await _post('/support/info', {'name': name});
    } catch (_) {
      return false;
    }
  }

  /// يرجّع true فقط إذا رد الـWorker بنجاح (2xx).
  Future<bool> _post(String path, Map<String, Object?> body) async {
    final headers = await _authHeaders();
    if (headers == null) return false;
    final res = await http
        .post(
          Uri.parse('${WorkerConfig.baseUrl}$path'),
          headers: headers,
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 12));
    return res.statusCode >= 200 && res.statusCode < 300;
  }

  /// يرفع/يحدّث كتالوج منتجات المتجر بالكامل عبر الـWorker (اسم، فئة،
  /// سعر، توفر) — يُستدعى بعد أي تعديل فعلي على قائمة المنتجات (إضافة،
  /// تعديل، حذف، أو نقص مخزون تلقائي وقت البيع). نفس شرط pushToDirectory:
  /// ما بيصير شي إلا إذا الطلب "granted" فعليًا من الإدارة.
  Future<void> pushProducts(List<Product> products) async {
    try {
      final requestStatus = await SubscriptionService.instance.getUniqueCodeRequestStatus();
      if (requestStatus != 'granted') return;
      // بنتأكد إنه الرقم انكتب لمستند الحساب (الـWorker بياخده من هناك).
      await getOrCreateStoreCode();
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
      await _post('/products/push', {'products': payload});
    } catch (_) {
      // نفس فلسفة pushToDirectory: فشل الرفع ما لازم يعطّل استخدام
      // صاحب المحل للتطبيق — بتنرفع بيانات محدّثة بأول عملية حفظ لاحقة.
    }
  }

  /// يرجّع true إذا انطبقت المزامنة بالكامل (أو ما كان في داعي لها لأن
  /// المتجر مش بالدليل أصلًا)، و false إذا فشل أي جزء منها.
  Future<bool> pushToDirectory() async {
    try {
      final requestStatus = await SubscriptionService.instance.getUniqueCodeRequestStatus();
      // 'revoked' مستثناة عمدًا من الشرط: لازم نوصل هون حتى الـWorker يخفي
      // المتجر فعليًا من تطبيق الزبون، مش بس نوقف الرفع ونخلي بياناته
      // القديمة ضاهرة بالدليل كأنه ما زال مرئي.
      if (requestStatus != 'granted' && requestStatus != 'revoked') return true;
      final code = await getOrCreateStoreCode();
      final name =
          await LocalStoreService.instance.getString(StorageKeys.username) ?? '';
      if (name.isEmpty) return true;
      // ⚠️ التوثيق وانتهاء الاشتراك والإخفاء (hidden) ما بنرسلهم: الـWorker
      // بيحسبهم لحاله من مستند الحساب بفايرستور (verified / active_until /
      // unique_code_request)، فما حدا بيقدر يزوّرهم من التطبيق.
      final pushed = await _post('/store/push', {'name': name});
      // ⚠️ الهوية ما بتنرفع مع كل مزامنة (كانت بتنرفع كل فتحة رئيسية، فأي حالة
      // محلية فاضية — مثل بعد تبديل حساب أو تصفير — كانت تمسح هوية المتجر من
      // الدليل). هلق بتنرفع فقط لما: (1) التاجر عدّلها/غيّر ظهورها ولسا ما
      // وصلت، أو (2) الإدارة اتخذت قرار جديد (تغيّر الرقم الفريد أو التوثيق).
      // غير هيك بتضل آخر حالة محفوظة بالدليل بدون أي لمس.
      var identityOk = true;
      {
        final store = LocalStoreService.instance;
        // التوقيع بيتبع قرارات الإدارة فقط: حالة الرقم الفريد + التوثيق الخام
        // (isVerified). عمدًا مو "verified" المحسوبة (اللي بتصير false
        // تلقائيًا لما الاشتراك ينتهي): انتهاء الاشتراك أو تجديده مو قرار
        // إدارة وما لازم يلمس هوية المتجر بالدليل.
        final rawVerified = await SubscriptionService.instance.isVerified();
        final signature = 'v2|$requestStatus|$rawVerified';
        final lastSig = await store.getString(StorageKeys.identitySyncState);
        final dirty = await store.getBool(StorageKeys.identityDirty);
        final built = await store.getBool(StorageKeys.identityBuilt);
        if (requestStatus == 'granted') {
          // توقيع قديم (قبل v2) أو أول مرة: منسجّل الحالة الحالية بدون رفع،
          // وبتضل الهوية على آخر حالة محفوظة بالدليل.
          final firstTime = lastSig == null || !lastSig.startsWith('v2|');
          final adminChanged = !firstTime && lastSig != signature && built;
          if (dirty || adminChanged) {
            identityOk = await _resyncIdentity(code);
            if (identityOk) await store.setBool(StorageKeys.identityDirty, false);
          }
          if (identityOk) await store.setString(StorageKeys.identitySyncState, signature);
        } else {
          // سحب الرقم الفريد: منسجّل الحالة بس (بدون رفع هوية)، حتى لما
          // يرجع الرقم (granted) يصير التوقيع مختلف وتنرفع آخر حالة محفوظة.
          await store.setString(StorageKeys.identitySyncState, signature);
        }
      }
      return pushed && identityOk;
    } catch (_) {
      // نفس فلسفة sync الحالية بالتطبيق: فشل التزامن هون ما لازم يوقف أو
      // يعطّل استخدام صاحب المحل للتطبيق — الدليل هيتحدّث بالمحاولة الجاية.
      return false;
    }
  }

  /// يرفع الهوية الرقمية وخيار الظهور مع بعض (الاثنين بالتتابع) ويرجّع true
  /// إذا نجحوا. بيعيد المحاولة مرة وحدة لو فشلوا.
  Future<bool> _resyncIdentity(String code) async {
    final store = LocalStoreService.instance;
    final email = (await store.getString(StorageKeys.identityEmail) ?? '').trim();
    final whatsapp = (await store.getString(StorageKeys.identityWhatsapp) ?? '').trim();
    final instagram = (await store.getString(StorageKeys.identityInstagram) ?? '').trim();
    final visible = await store.getBool(StorageKeys.identityVisible);
    // ما بنفعّل ظهور البطاقة إلا إذا في حقل واحد على الأقل معبّى.
    final hasAny = email.isNotEmpty || whatsapp.isNotEmpty || instagram.isNotEmpty;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        // بنرفعها دايمًا حتى لو فاضية: لو الرقم كان لمتجر محذوف قبل، هيك
        // بنمسح أي إيميل/واتس/إنستا قديمة بقيت بالدليل.
        final ok1 = await _post('/store/identity', {
          'email': email,
          'whatsapp': whatsapp,
          'instagram': instagram,
        });
        final ok2 = await _post('/store/identity-visibility',
            {'visible': visible && hasAny});
        if (ok1 && ok2) return true;
      } catch (_) {}
    }
    return false;
  }

  /// يزامن الهوية الرقمية + خيار الظهور فورًا مع الدليل (يُستخدم عند تبديل
  /// "عرض/إلغاء عرض بطاقة هويتي"). يرجّع true إذا انطبق التغيير فعلًا.
  Future<bool> syncIdentityNow() async {
    try {
      final requestStatus = await SubscriptionService.instance.getUniqueCodeRequestStatus();
      if (requestStatus != 'granted') return false;
      final code = await getOrCreateStoreCode();
      final ok = await _resyncIdentity(code);
      if (ok) {
        await LocalStoreService.instance.setBool(StorageKeys.identityDirty, false);
      }
      return ok;
    } catch (_) {
      return false;
    }
  }

  /// للأدمن فقط: كل متاجر دليل الـWorker (code/name/hidden) + أكواد منتجات
  /// بلا متجر. يرجع null لو فشل الطلب (مو أدمن، أو بلا نت).
  Future<Map<String, dynamic>?> adminListStores() async {
    try {
      final headers = await _authHeaders();
      if (headers == null) return null;
      final res = await http
          .get(Uri.parse('${WorkerConfig.baseUrl}/admin/stores'), headers: headers)
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final body = jsonDecode(res.body);
      final r = body is Map ? body['result'] : null;
      return r is Map<String, dynamic> ? r : null;
    } catch (_) {
      return null;
    }
  }

  /// للأدمن فقط: بعد أي قرار إداري (توثيق، إلغاء توثيق، تفعيل، إيقاف، سحب أو
  /// استعادة الرقم الفريد) بنطلب من الـWorker يحدّث حالة المتجر بدليل الزبائن
  /// فورًا، بدون ما ننتظر التاجر يفتح تطبيقه. الـWorker بيقرأ حالة هالحساب من
  /// فايرستور بنفسه (توثيق، اشتراك، سحب) — الأدمن بس بيحدد أي حساب (uid)،
  /// وبيتحقق الـWorker إنه فعلًا أدمن من توكن حسابه.
  ///
  /// المتجر يلي ما عنده رقم فريد (granted/revoked) مو بالدليل أصلًا فبنتخطّاه.
  /// الاسم الفاضي ما بيمسح الاسم الحالي بالدليل.
  /// يرجع true إذا نجح الرفع أو ما كان في داعي له، و false إذا فشل.
  Future<bool> adminSyncStoreState(String deviceId) async {
    try {
      final doc = await FirestoreService.instance.fetchDeviceDoc(deviceId);
      final d = doc.data();
      if (d == null || d['deleted'] == true) return true;
      final code = (d['unique_code'] ?? '').toString().trim();
      final status = d['unique_code_request'];
      if (code.isEmpty || (status != 'granted' && status != 'revoked')) return true;
      return await _post('/store/push', {'uid': deviceId});
    } catch (_) {
      return false;
    }
  }

  /// ⚠️ للأدمن فقط (الحذف النهائي): يشيل المتجر من دليل تطبيق الزبون عبر
  /// كوده القديم — لأن حذف مستند فايرستور ما بيلمس جدول الـWorker/D1، وبدونه
  /// كان يضل المتجر المحذوف ظاهر بالدليل بكوده القديم للأبد.
  /// بيمسح صف المتجر ومنتجاته (POST /store/delete). [name] متروك للتوافق.
  Future<bool> adminHideStoreByCode(String code, String name) async {
    try {
      return await _post('/store/delete', {'code': code});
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
      // تعديل التاجر: منعلّمها "غير مُرسَلة" أول شي، وبتنشال العلامة فقط لما
      // الرفع ينجح (لو فشل أو لسا مش granted، بتنرفع تلقائيًا بأول مزامنة لاحقة).
      await LocalStoreService.instance.setBool(StorageKeys.identityDirty, true);
      final requestStatus = await SubscriptionService.instance.getUniqueCodeRequestStatus();
      if (requestStatus != 'granted') return;
      await getOrCreateStoreCode();
      final ok = await _post('/store/identity', {
        'email': email,
        'whatsapp': whatsapp,
        'instagram': instagram,
      });
      if (ok) {
        await LocalStoreService.instance.setBool(StorageKeys.identityDirty, false);
      }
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
      await getOrCreateStoreCode();
      await _post('/store/identity-visibility', {'visible': visible});
    } catch (_) {
      // نفس فلسفة باقي دوال المزامنة: فشل الرفع ما بيعطّل استخدام صاحب
      // المحل للتطبيق.
    }
  }
}
