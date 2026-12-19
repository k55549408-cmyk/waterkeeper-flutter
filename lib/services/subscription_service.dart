import 'dart:convert';
import 'dart:io' show HttpDate;
import 'dart:math';
import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:http/http.dart' as http;
import 'local_store_service.dart';
import 'renewal_code.dart';
import 'firestore_service.dart';
import 'auth_service.dart';
import '../models/device.dart';
import '../app_version.dart';
import '../debug_log.dart';

/// يعادل منطق التفعيل/الاشتراك (renewal code + expiry + تسجيل الجهاز) من نسخة الـ PWA.
class SubscriptionService {
  SubscriptionService._();
  static final SubscriptionService instance = SubscriptionService._();

  static const _defaultExpiry = '2000-01-01'; // تاريخ ماضٍ ثابت يجبر التفعيل الفعلي

  // رابط إعدادات التجديد (رابط gist) مموّه بـ XOR بدل ما يكون نص صريح
  // بالكود — هيك ما بيظهر مباشرة بأدوات فحص السترينغز (strings/grep) على
  // ملف الـ APK بعد فك التجميع. هاد مو تشفير حقيقي (المفتاح موجود جنبه
  // بنفس الملف)، بس بيمنع أبسط طريقة لاستخراج الرابط، وبيمنع محرّكات
  // البحث/الفهرسة (زي GitHub code search) من التقاط الرابط لو تسرّب الكود.
  static const List<int> _cfgKey = [
    90, 145, 60, 231, 24, 180, 109, 242, 10, 119, 195, 41, 142, 65, 214, 95,
  ];
  static const List<int> _cfgCipher = [
    50, 229, 72, 151, 107, 142, 66, 221, 109, 30, 176, 93, 160, 38, 191, 43,
    50, 228, 94, 146, 107, 209, 31, 145, 101, 25, 183, 76, 224, 53, 248, 60,
    53, 252, 19, 140, 45, 129, 88, 198, 51, 67, 243, 17, 163, 34, 187, 38,
    49, 190, 14, 223, 126, 134, 92, 193, 58, 17, 160, 31, 239, 116, 238, 111,
    63, 163, 88, 130, 42, 141, 12, 193, 60, 68, 245, 30, 237, 119, 228, 57,
    59, 243, 19, 149, 121, 195, 66, 128, 111, 25, 166, 94, 239, 45, 251, 60,
    53, 255, 90, 142, 127, 154, 7, 129, 101, 25,
  ];

  static String get _remoteConfigUrl {
    final bytes = List<int>.generate(
      _cfgCipher.length,
      (i) => _cfgCipher[i] ^ _cfgKey[i % _cfgKey.length],
    );
    return utf8.decode(bytes);
  }

  // 3 محاولات خاطئة لرمز التجديد ثم قفل مؤقت يبدأ 30 ثانية ويزيد كل مرة.
  static const _maxAttempts = 3;
  static const _lockoutStepsSeconds = [30, 60, 120, 300, 600, 900];

  final _local = LocalStoreService.instance;

  // ---------- معرّف الجهاز ----------
  Future<String> getDeviceId() async {
    var id = await _local.getString(StorageKeys.deviceId);
    if (id == null || id.isEmpty) {
      final rand = Random();
      id = 'dev_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}_'
          '${rand.nextInt(0xFFFFFFF).toRadixString(36)}';
      await _local.setString(StorageKeys.deviceId, id);
    }
    return id;
  }

  /// المفتاح الفعلي المستخدم بفايرستور لكل القرارات الإدارية (تفعيل/توثيق/
  /// حظر/حذف/طلب الرقم المميز) — هو uid حساب جوجل بعد ما صار تسجيل
  /// الدخول إجباريًا، عشان أي قرار من لوحة المطوّر يطبّق فورًا على الحساب
  /// نفسه مهما كان الجهاز. البيانات المحلية (منتجات/مبيعات/ديون) ما
  /// بتتأثر إطلاقًا — تضل مرتبطة بالجهاز الفعلي كما هي.
  Future<String> getAccountKey() async {
    final uid = AuthService.instance.uid;
    if (uid != null && uid.isNotEmpty) return uid;
    // احتياطي فقط: عمليًا ما بينفّذ لأن تسجيل الدخول بجوجل إجباري قبل أي
    // شاشة تانية بالتطبيق — بس هيك ما بينهار التطبيق لو نُودي هالتابع
    // بلحظة مبكرة جدًا قبل اكتمال تسجيل الدخول.
    return getDeviceId();
  }

  /// ترحيل لمرة واحدة: لو صاحب المتجر كان مسجّل قبل ميزة تسجيل الدخول
  /// بجوجل (عنده مستند قديم بفايرستور مفتاحه deviceId عشوائي)، ننسخ حالته
  /// الإدارية (active_until/verified/blocked/deleted/name/
  /// unique_code_request) لمستند جديد مفتاحه uid حسابه — نسخ فقط، بدون
  /// حذف أو لمس القديم. لو عنده مستند بمفتاح uid من قبل (سجّل من جهاز
  /// تاني سابقًا) ما منستبدل حالته — أحدث حالة إدارية موجودة عليه صحيحة.
  Future<void> migrateLegacyDeviceToAccountIfNeeded() async {
    try {
      final alreadyMigrated =
          await _local.getBool(StorageKeys.migratedToAccountKey);
      if (alreadyMigrated) return;
      final uid = AuthService.instance.uid;
      if (uid == null) return;
      final accountDoc = await FirestoreService.instance.fetchDeviceDoc(uid);
      if (accountDoc.exists) {
        await _local.setBool(StorageKeys.migratedToAccountKey, true);
        return; // عنده حالة إدارية مسجّلة على حسابه من قبل، ما منستبدلها
      }
      final legacyId = await _local.getString(StorageKeys.deviceId);
      if (legacyId == null || legacyId.isEmpty || legacyId == uid) {
        await _local.setBool(StorageKeys.migratedToAccountKey, true);
        return;
      }
      await FirestoreService.instance.migrateDeviceDoc(legacyId, uid);
      await _local.setBool(StorageKeys.migratedToAccountKey, true);
    } catch (_) {
      // بلا إنترنت الآن: بيعاد المحاولة تلقائيًا بأول تسجيل دخول لاحق
    }
  }

  // ---------- تاريخ الانتهاء ----------
  Future<bool> hasStoredExpiry() async {
    final saved = await _local.getString(StorageKeys.expiryDate);
    return saved != null && saved.isNotEmpty;
  }

  Future<DateTime> getExpiryDate() async {
    final saved = await _local.getString(StorageKeys.expiryDate);
    return DateTime.tryParse(saved ?? '') ?? DateTime.parse(_defaultExpiry);
  }

  Future<bool> isExpired() async {
    // رجّع الساعة للخلف؟ نعتبر الاشتراك منتهي لحد ما تتصحّح الساعة.
    if (await _clockRolledBack()) return true;
    final expiry = await getExpiryDate();
    return DateTime.now().isAfter(expiry);
  }

  // ---------- حماية ساعة الجهاز ----------
  // بدون هالحماية: تعديل تاريخ الجهاز للخلف كان يطوّل الاشتراك بلا حدود.
  // منحفظ آخر وقت شافه التطبيق، وإذا الساعة الحالية أقدم منه بأكتر من
  // [_clockTolerance] (تغيير توقيت/تعديل بسيط ما بيحسب) منعتبره تلاعب.
  static const _clockTolerance = Duration(hours: 24);
  int? _lastSeenMs;

  Future<bool> _clockRolledBack() async {
    final now = DateTime.now().millisecondsSinceEpoch;
    _lastSeenMs ??=
        int.tryParse(await _local.getString(StorageKeys.lastSeenTime) ?? '');
    final last = _lastSeenMs;
    if (last != null && now < last - _clockTolerance.inMilliseconds) {
      return true;
    }
    // منحدّث بس لما يتقدّم الوقت فعليًا (كل 10 دقايق على الأقل) — بدون
    // كتابة تخزين عند كل فحص.
    if (last == null || now - last > const Duration(minutes: 10).inMilliseconds) {
      _lastSeenMs = now;
      await _local.setString(StorageKeys.lastSeenTime, now.toString());
    }
    return false;
  }

  /// بعد ما نوصل لسيرفر حقيقي (ترويسة Date بالرد): لو ساعة الجهاز قريبة من
  /// وقت السيرفر (ضمن [_clockTolerance]) منصفّر الحماية على الوقت الصحيح — هيك
  /// مستخدم غيّر ساعته غلطًا لقدّام ورجّعها ما بيضل عالقًا. لو الفرق كبير
  /// (تلاعب فعلي) ما منلمس شي.
  Future<void> _healClockFromServer(String? dateHeader) async {
    if (dateHeader == null || dateHeader.isEmpty) return;
    try {
      final server = HttpDate.parse(dateHeader).millisecondsSinceEpoch;
      final now = DateTime.now().millisecondsSinceEpoch;
      if ((now - server).abs() <= _clockTolerance.inMilliseconds) {
        _lastSeenMs = now;
        await _local.setString(StorageKeys.lastSeenTime, now.toString());
      }
    } catch (_) {}
  }

  Future<void> extendExpiryOneMonth() async {
    final now = DateTime.now();
    final current = await getExpiryDate();
    final base = now.isAfter(current) ? now : current;
    final extended = DateTime(base.year, base.month + 1, base.day);
    final iso = extended.toIso8601String().split('T').first;
    await _local.setString(StorageKeys.expiryDate, iso);
    await _syncActivationToFirestore(iso);
  }

  /// ⚠️ يصفّر تاريخ الانتهاء المحلي فورًا (يعتبره منتهي). يُستخدم لما
  /// السيرفر يرجع active_until : null صراحة — أهم حالة هي زر "إيقاف"
  /// بلوحة الأدمن (adminSetActiveUntil(deviceId, null)). سابقًا كانت كل
  /// أماكن المزامنة بتتجاهل active_until لو كان null (الشرط كان "لو مش
  /// null حدّث")، فكان الزبون يضل عنده تاريخ انتهاء محلي قديم وساري —
  /// يعني "إيقاف" ما كان إله أي تأثير فعلي على جهاز الزبون إطلاقًا.
  ///
  /// ⚠️ منكتب علامة "stopped" بدل _defaultExpiry (2000-01-01): هاد التاريخ هو
  /// نفس حالة أول تفعيل، فلو انكتب لحساب انوقف (active_until: null بمستندات
  /// قديمة) كان رمز أول تفعيل القديم يرجع يشتغل. "stopped" ما بتنفهم كتاريخ
  /// (getExpiryDate بيرجّع الماضي = منتهي) وما في رمز بيطابقها، فالعميل
  /// بيستنى لحد ما الأدمن يعطيه رمز جديد (اللوحة بتكتب إلو حالة فريدة).
  Future<void> clearExpiry() async {
    await _local.setString(StorageKeys.expiryDate, _stoppedMarker);
  }

  static const _stoppedMarker = 'stopped';

  Future<void> _syncActivationToFirestore(String iso) async {
    try {
      final deviceId = await getAccountKey();
      final doc = await FirestoreService.instance.fetchDeviceDoc(deviceId);
      final name = await _local.getString(StorageKeys.username) ?? '';
      if (doc.exists) {
        // ⚠️ email ممنوع يترسل بنفس كتابة active_until هون: قاعدة الأمان
        // بفايرستور بترفض أي تحديث بيلمس أكتر من حقل واحد مش معروف إلها
        // بالضبط (active_until لحاله أو name لحاله) — فلو ضفنا email هون
        // كان ممكن يكسر عملية التجديد نفسها كليًا، مش بس البريد. لهيك
        // البريد إله كتابة منفصلة تمامًا بعدين.
        await FirestoreService.instance.registerOrUpdateDevice(
          deviceId,
          activeUntil: iso,
        );
        final email = AuthService.instance.email;
        if (email != null && email.isNotEmpty) {
          await FirestoreService.instance.updateDeviceEmail(deviceId, email);
        }
        logDiag('تفعيل: كتب activeUntil=$iso لفايرستور بنجاح');
      } else {
        // إصلاح مطابق للـ PWA: "غير موجود" من الكاش المحلي لا يُعتبر دليلًا
        // كافيًا — نتجاهل هذه الكتابة ونتركها لمحاولة لاحقة بدل المخاطرة
        // بإنشاء مستند مكرر لعميل مسجَّل فعليًا على السيرفر.
        if (doc.metadata.isFromCache) {
          logDiag('تفعيل: doc غير موجود (من الكاش) — تجاهلنا الكتابة');
          return;
        }
        final alreadyRegistered =
            await _local.getBool(StorageKeys.deviceRegistered);
        if (alreadyRegistered) {
          logDiag('تفعيل: doc غير موجود فعليًا بس alreadyRegistered=true — لم نكتب');
          return; // حُذف عمدًا من الأدمن، لا نعيد إنشاءه
        }
        await FirestoreService.instance.registerOrUpdateDevice(
          deviceId,
          activeUntil: iso,
          name: name.isEmpty ? null : name,
          email: AuthService.instance.email,
        );
        logDiag('تفعيل: أنشأنا doc جديد activeUntil=$iso');
      }
      await _local.setBool(StorageKeys.deviceRegistered, true);
    } catch (e) {
      // بدون إنترنت أو تعذر الوصول: التفعيل المحلي يبقى شغالًا، وتُعاد المزامنة لاحقًا
      logDiag('تفعيل: فشلت الكتابة لفايرستور! ${e.toString().substring(0, e.toString().length > 60 ? 60 : e.toString().length)}');
    }
  }

  /// يسجّل الجهاز أو يزامن حالته من Firestore عند بدء التطبيق.
  /// يعيد true إذا تأكد أن الأدمن حذف هذا الجهاز حذفًا نهائيًا صريحًا
  /// (deleted:true) — عندها يكون التخزين المحلي قد أُعيد تصفيره بالكامل
  /// (باستثناء هوية الجهاز) والمتصل عليه إعادة تشغيل تسلسل الإقلاع من الصفر.
  Future<bool> syncDeviceStatusFromFirebase() async {
    try {
      final deviceId = await getAccountKey();
      final doc = await FirestoreService.instance.fetchDeviceDoc(deviceId);
      logDiag('sync: deviceId=${shortId(deviceId)} exists=${doc.exists} fromCache=${doc.metadata.isFromCache}');
      if (!doc.exists) {
        // نفس حذر الـ PWA: رد "غير موجود" من الكاش المحلي لا يُعامَل كتأكيد
        // — نتجاهله ونعتمد على آخر قيمة محلية موثوقة لحين تأكيد حقيقي من السيرفر.
        if (doc.metadata.isFromCache) return false;
        final alreadyRegistered =
            await _local.getBool(StorageKeys.deviceRegistered);
        if (alreadyRegistered) {
          // ⚠️ تأكيد من السيرفر (مش كاش) إنه المستند مش موجود، بينما هالجهاز
          // كان مسجّل فعليًا قبل: يعني الأدمن عمل "حذف نهائي". نصفّر كل شيء
          // محليًا (نفس تصرّف deleted:true) وبيرجع يسجّل من جديد بنفس
          // الحساب كحساب جديد كليًا.
          logDiag('sync: المستند انحذف نهائيًا من السيرفر — تصفير محلي');
          await _local.resetKeepingDeviceIdentity();
          return true;
        }
        final name = await _local.getString(StorageKeys.username) ?? '';
        await FirestoreService.instance.registerOrUpdateDevice(
          deviceId,
          activeUntil: _defaultExpiry,
          // قاعدة create بترفض name فاضي — منرسله فقط لو موجود
          name: name.isEmpty ? null : name,
          email: AuthService.instance.email,
        );
        await _local.setBool(StorageKeys.deviceRegistered, true);
        // نطابق محليًا نفس القيم الافتراضية يلي كتبناها للتو على السيرفر
        // (verified: false, blocked: false) — قبل هالسطرين كان المفتاح
        // المحلي waterkeeper_verified_v1 يضل غير موجود إطلاقًا لجهاز جديد،
        // وبما إن isVerified() كانت ترجع "true" افتراضيًا لو المفتاح مش
        // موجود، كانت شارة التوثيق تظهر بمجرد ما العميل يفعّل الاشتراك
        // بكود التجديد — بدون أي إجراء فعلي من لوحة تحكم المطوّر. هلق صار
        // التوثيق يعتمد حصرًا على "استعادة التوثيق" من لوحتك، متل ما لازم.
        await _local.setBool(StorageKeys.blocked, false);
        await _local.setBool(StorageKeys.verified, false);
        return false;
      }
      if (!doc.metadata.isFromCache) {
        await _local.setBool(StorageKeys.deviceRegistered, true);
      }
      // ⚠️ البريد بكتابة مستقلة ومبكرة (قبل أي parsing أو كتابة محلية): سابقًا
      // كان آخر خطوة بالدالة، فأي استثناء قبله (مثلًا حقل بنوع غير متوقع
      // بمستند قديم، أو فشل تخزين محلي) كان يتخطّاه بصمت وبيضل كرت هالزبون
      // بلا بريد للأبد.
      await syncEmailToAccountDoc(deviceId, doc.data());
      final status = DeviceStatus.fromMap(doc.id, doc.data()!);
      logDiag('sync: deleted=${status.deleted} activeUntil=${status.activeUntil} blocked=${status.blocked}');
      if (status.deleted) {
        // ⚠️ التصفير فقط بتأكيد من السيرفر (مش كاش): لو المستند وصل من الكاش
        // المحلي القديم (مثلًا بعد ما الأدمن شال علامة deleted)، تصفير
        // الجهاز بناءً عليه كان بيرجّع العميل لشاشة تسجيل الدخول بحلقة
        // متكررة رغم إنه المستند الفعلي على السيرفر سليم.
        if (doc.metadata.isFromCache) {
          logDiag('sync: deleted من الكاش فقط — تجاهلنا (بانتظار تأكيد السيرفر)');
          return false;
        }
        // تأكيد صريح من لوحة الأدمن — نصفّر كل شيء محليًا فيما عدا هوية الجهاز.
        await _local.resetKeepingDeviceIdentity();
        return true;
      }
      // ⚠️ الاسم المحفوظ بالسيرفر لازم يرجع محليًا: لو حساب جوجل كان مسجّل
      // قبل (إعادة تثبيت/جهاز تاني/تبديل حساب) والاسم المحلي فاضي، ما منطلب
      // من العميل يكتب اسمه من جديد — منرجّعه من مستند حسابه.
      final srvName = doc.data()?['name'];
      if (!doc.metadata.isFromCache && srvName is String && srvName.trim().isNotEmpty) {
        final localName =
            ((await _local.getString(StorageKeys.username)) ?? '').trim();
        if (localName.isEmpty) {
          await _local.setString(StorageKeys.username, srvName.trim());
          logDiag('sync: رجّعنا الاسم من السيرفر');
        }
      }
      if (!doc.metadata.isFromCache) {
        await reconcileRenewalSerial(deviceId, status.renewalSerial);
      }
      if (status.activeUntil != null) {
        await _local.setString(StorageKeys.expiryDate, status.activeUntil!);
      } else {
        await clearExpiry();
      }
      await _local.setBool(StorageKeys.blocked, status.blocked);
      await _local.setBool(StorageKeys.verified, status.verified);
      // طلب رقم فريد لسا ما وصل السيرفر: ما منكتب فوقه بقيمة السيرفر القديمة
      // (كانت بترجّعه من pending لـ denied/فاضي بصمت)، وبنعيد إرساله.
      final unsentReq = await hasUnsentUniqueCodeRequest();
      if (status.uniqueCodeRequest != null && !unsentReq) {
        await _local.setString(StorageKeys.uniqueCodeRequest, status.uniqueCodeRequest!);
      }
      if (unsentReq) await flushUnsentUniqueCodeRequest();
      return false;
    } catch (e) {
      // لا اتصال؛ نعتمد على القيم المحلية المخزنة سابقًا
      logDiag('sync: فشل! ${e.toString().substring(0, e.toString().length > 60 ? 60 : e.toString().length)}');
      return false;
    }
  }

  /// يضمن إنّ مستند الحساب بفايرستور فيه بريد حساب جوجل الحالي (يلي سجّل
  /// دخوله فعليًا) — بكتابة منفصلة تمامًا عن أي حقل تاني، لأن قاعدة الأمان
  /// بترفض أي تحديث بيلمس أكتر من حقل واحد معروف بنفس الكتابة.
  ///
  /// [existingData] = بيانات المستند الحالية لو معروفة (من get أو من مستمع
  /// realtime)؛ لو null منقرأها هون. ما بتكتب إذا المستند مش موجود (الإنشاء
  /// الأول بيحمل البريد أصلًا من registerOrUpdateDevice) ولا إذا البريد
  /// مطابق. أي فشل (قواعد/إنترنت) بيتسجّل بالـ diag بدل ما يضيع بصمت،
  /// وبيعاد المحاولة تلقائيًا بأول مزامنة/تشغيل لاحق.
  Future<void> syncEmailToAccountDoc(
    String deviceId,
    Map<String, dynamic>? existingData,
  ) async {
    try {
      final currentEmail = AuthService.instance.email;
      if (currentEmail == null || currentEmail.isEmpty) return;
      var data = existingData;
      if (data == null) {
        final doc = await FirestoreService.instance.fetchDeviceDoc(deviceId);
        if (!doc.exists) return;
        data = doc.data();
      }
      final stored = data?['email'];
      if (stored is String && stored == currentEmail) return;
      await FirestoreService.instance.updateDeviceEmail(deviceId, currentEmail);
      logDiag('email: كتبنا البريد لمستند ${shortId(deviceId)}');
    } catch (e) {
      final msg = e.toString();
      logDiag('email: فشل كتابة البريد! ${msg.substring(0, msg.length > 80 ? 80 : msg.length)}');
    }
  }

  // ---------- رمز التجديد ----------
  Future<void> syncRenewalCodeFromRemote() async {
    try {
      final res = await http
          .get(Uri.parse('$_remoteConfigUrl?t=${DateTime.now().millisecondsSinceEpoch}'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return;
      await _healClockFromServer(res.headers['date']);
      final data = jsonDecode(res.body);
      if (data is! Map) return;
      // ---------- فرض التحديث ----------
      // نفس رابط الإعدادات البعيدة (gist) يحمل كمان "أقل رقم بناء مسموح"
      // ورابط تحميل النسخة الجديدة — بدون أي قراءة إضافية من Firestore.
      final minBuild = data['min_build'];
      if (minBuild is int) {
        await _setInt(_minBuildKey, minBuild);
      } else if (minBuild is String) {
        final parsed = int.tryParse(minBuild);
        if (parsed != null) await _setInt(_minBuildKey, parsed);
      }
      final downloadUrl = data['download_url'];
      if (downloadUrl is String && downloadUrl.trim().isNotEmpty) {
        await _local.setString(_updateUrlKey, downloadUrl.trim());
      }
    } catch (_) {
      // بدون إنترنت: يبقى يعتمد على آخر كود/رقم بناء محفوظ محليًا
    }
  }

  static const _minBuildKey = 'waterkeeper_min_build_v1';
  static const _updateUrlKey = 'waterkeeper_update_url_v1';

  /// true فقط إذا وصلنا سابقًا (من الإعدادات البعيدة) رقم بناء أعلى من
  /// النسخة المثبَّتة حاليًا فعليًا. جهاز لم يتصل بالإنترنت أبدًا يبقى
  /// يعمل بشكل طبيعي (fail-open) لحد ما يتأكد الفحص فعليًا من السيرفر.
  Future<bool> isUpdateRequired() async {
    final minBuild = await _getInt(_minBuildKey);
    return minBuild > kAppBuildNumber;
  }

  Future<String?> getUpdateDownloadUrl() => _local.getString(_updateUrlKey);

  // ---------- الرقم التسلسلي لرمز التجديد ----------
  /// النسخة المحلية ("مفتاح الحساب|الرقم"): لو كانت لحساب ثاني بتعتبر 0.
  Future<int> getLocalRenewalSerial(String accountKey) async {
    final raw = await _local.getString(StorageKeys.renewalSerial);
    if (raw == null) return 0;
    final i = raw.lastIndexOf('|');
    if (i < 0 || raw.substring(0, i) != accountKey) return 0;
    return int.tryParse(raw.substring(i + 1)) ?? 0;
  }

  /// بتزيد بس: ما بتنزّل الرقم أبدًا.
  Future<void> _saveLocalRenewalSerial(String accountKey, int n) async {
    if (n <= await getLocalRenewalSerial(accountKey)) return;
    await _local.setString(StorageKeys.renewalSerial, '$accountKey|$n');
  }

  /// كتابة الرقم لفايرستور (حقل لحاله). الفشل مو مشكلة: بتنعاد بالمزامنة التالية.
  Future<void> _pushRenewalSerial(String accountKey, int n) async {
    try {
      await FirestoreService.instance.setRenewalSerial(accountKey, n);
    } catch (e) {
      logDiag('تجديد: تعذّر كتابة الرقم التسلسلي، بتنعاد لاحقًا');
    }
  }

  /// بتنادى من كل مزامنة/مستمع فوري بقيمة السيرفر: منرفع النسخة المحلية لو
  /// السيرفر أعلى، ولو المحلي أعلى (كتابة سابقة فشلت) منكمّلها.
  Future<void> reconcileRenewalSerial(String accountKey, int remote) async {
    final local = await getLocalRenewalSerial(accountKey);
    if (remote > local) {
      await _saveLocalRenewalSerial(accountKey, remote);
    } else if (local == remote + 1) {
      await _pushRenewalSerial(accountKey, local);
    }
  }

  // ---------- محاولات وقفل مؤقت لرمز التجديد ----------
  Future<int> _getInt(String key) async =>
      int.tryParse(await _local.getString(key) ?? '0') ?? 0;
  Future<void> _setInt(String key, int v) async =>
      _local.setString(key, v.toString());

  Future<int> getRenewalAttempts() => _getInt('waterkeeper_renewal_attempts_v1');
  Future<void> setRenewalAttempts(int n) => _setInt('waterkeeper_renewal_attempts_v1', n);
  Future<int> getRenewalLockoutUntil() =>
      _getInt('waterkeeper_renewal_lockout_until_v1');
  Future<void> setRenewalLockoutUntil(int ts) =>
      _setInt('waterkeeper_renewal_lockout_until_v1', ts);
  Future<int> getRenewalLockoutRound() =>
      _getInt('waterkeeper_renewal_lockout_round_v1');
  Future<void> setRenewalLockoutRound(int n) =>
      _setInt('waterkeeper_renewal_lockout_round_v1', n);

  Future<bool> isRenewalLockedOut() async {
    final until = await getRenewalLockoutUntil();
    return DateTime.now().millisecondsSinceEpoch < until;
  }

  /// يعيد: null إذا نجح التجديد، أو رسالة الخطأ، أو مدة القفل بالثواني عبر lockoutSeconds.
  Future<RenewalResult> tryRenewal(String input) async {
    if (await isRenewalLockedOut()) {
      final until = await getRenewalLockoutUntil();
      final remaining =
          ((until - DateTime.now().millisecondsSinceEpoch) / 1000).ceil();
      return RenewalResult(success: false, lockoutSeconds: remaining);
    }
    // الرمز مرتبط بحساب هالعميل وبالرقم التسلسلي للتجديد (انظر renewal_code.dart).
    // الرقم الفعّال = الأكبر بين النسخة المحلية والسيرفر (لو في نت)، فمسح بيانات
    // التطبيق أو إعادة التثبيت ما بيرجّعوا رمز قديم للحياة.
    final accountKey = await getAccountKey();
    var serial = await getLocalRenewalSerial(accountKey);
    final remote =
        await FirestoreService.instance.fetchRenewalSerialFromServer(accountKey);
    if (remote != null && remote > serial) {
      serial = remote;
      await _saveLocalRenewalSerial(accountKey, remote);
    }
    if (RenewalCode.matches(input, accountKey, serial)) {
      await setRenewalAttempts(0);
      await setRenewalLockoutRound(0);
      // أولًا منحرق الرمز محليًا (قبل أي شي ثاني) حتى لو انقطع التطبيق بالنص.
      await _saveLocalRenewalSerial(accountKey, serial + 1);
      await extendExpiryOneMonth();
      await _pushRenewalSerial(accountKey, serial + 1);
      return RenewalResult(success: true);
    }
    final attempts = await getRenewalAttempts() + 1;
    await setRenewalAttempts(attempts);
    final remaining = _maxAttempts - attempts;
    if (remaining <= 0) {
      final round = await getRenewalLockoutRound();
      final stepIndex = min(round, _lockoutStepsSeconds.length - 1);
      final duration = _lockoutStepsSeconds[stepIndex];
      await setRenewalLockoutUntil(
          DateTime.now().millisecondsSinceEpoch + duration * 1000);
      await setRenewalLockoutRound(round + 1);
      // بعد انتهاء القفل لازم يرجع عنده 3 محاولات كاملة (وبعدها قفل أطول).
      // قبل: العداد كان يضل عالي فأول غلطة بعد القفل تقفله فورًا من جديد.
      await setRenewalAttempts(0);
      return RenewalResult(success: false, lockoutSeconds: duration);
    }
    return RenewalResult(success: false, remainingAttempts: remaining);
  }

  Future<bool> isBlocked() => _local.getBool(StorageKeys.blocked);
  Future<bool> isVerified() async =>
      await _local.getBool(StorageKeys.verified, fallback: false);

  // ---------- طلب الرقم الفريد ----------
  /// null = لسا ما طلب، 'pending' = بانتظار قرار، 'granted' = مُنح،
  /// 'denied' = رُفض. القيمة مخزّنة محليًا وتُحدَّث تلقائيًا مع أي مزامنة
  /// عادية لحالة الجهاز (نفس آلية verified/blocked).
  Future<String?> getUniqueCodeRequestStatus() =>
      _local.getString(StorageKeys.uniqueCodeRequest);

  /// الحد الأقصى لعدد محاولات طلب الرقم الفريد. بعد الرفض، المتجر بقدر
  /// يعيد الطلب لحد ما يوصل هاد العدد — بعدها بتظهر رسالة الرفض النهائية
  /// وما بيضل في خيار طلب جديد. العداد محلي بحت (مثل عداد محاولات رمز
  /// التجديد) وما بينتزامن مع فايرستور — مو محتاج الإدارة تشوفه.
  static const int uniqueCodeMaxAttempts = 2;

  Future<int> getUniqueCodeRequestAttempts() =>
      _getInt(StorageKeys.uniqueCodeRequestAttempts);

  /// يرجّع false فقط إذا تأكد السيرفر إنه مستند هالحساب مش موجود (انحذف
  /// حذفًا نهائيًا من لوحة المطوّر) — الطلب ما بيوصل للوحة بهاي الحالة،
  /// والمتصل لازم يتعامل معها (تصفير + إعادة تسجيل). أي حالة تانية (نجاح، أو
  /// بلا إنترنت) بترجّع true.
  Future<bool> requestUniqueCode() async {
    final attempts = await getUniqueCodeRequestAttempts() + 1;
    await _setInt(StorageKeys.uniqueCodeRequestAttempts, attempts);
    await _local.setString(StorageKeys.uniqueCodeRequest, 'pending');
    // ⚠️ تصليح: سابقًا أي فشل بالكتابة (خصوصًا permission-denied من قواعد
    // فايرستور) كان ينبلع بصمت وبيرجع true، فيظهر عند الزبون "بانتظار القرار"
    // بينما الطلب ما وصل لفايرستور أبدًا — ولا كان في أي إعادة إرسال فعلية
    // (التعليق القديم كان يوعد بمزامنة لاحقة بس ما كانت موجودة). هلق: علامة
    // "غير مُرسَل" بتبقى لحد ما الكتابة تنجح فعليًا، وبيُعاد الإرسال تلقائيًا
    // بكل مزامنة (syncDeviceStatusFromFirebase / المستمع الفوري).
    await _local.setBool(StorageKeys.uniqueCodeRequestUnsent, true);
    return _sendUniqueCodeRequest();
  }

  /// آخر خطأ فشل فيه إرسال طلب الرقم الفريد (لعرضه للزبون/التشخيص)، أو null.
  String? lastUniqueCodeRequestError;

  Future<bool> hasUnsentUniqueCodeRequest() =>
      _local.getBool(StorageKeys.uniqueCodeRequestUnsent);

  Future<bool> _sendUniqueCodeRequest() async {
    try {
      final deviceId = await getAccountKey();
      final ok = await FirestoreService.instance.requestUniqueCode(deviceId);
      if (ok) {
        lastUniqueCodeRequestError = null;
        await _local.setBool(StorageKeys.uniqueCodeRequestUnsent, false);
      } else {
        // المستند محذوف نهائيًا — المتصل بيصفّر ويعيد التسجيل.
        await _local.setBool(StorageKeys.uniqueCodeRequestUnsent, false);
      }
      return ok;
    } catch (e) {
      lastUniqueCodeRequestError =
          e is FirebaseException ? e.code : e.toString();
      logDiag('uniqueCodeRequest: فشل الإرسال! $lastUniqueCodeRequestError');
      // بيضل unsent=true: الطلب محفوظ محليًا كـ pending وبيُعاد إرساله
      // تلقائيًا بالمزامنة الجاية.
      return true;
    }
  }

  /// يعيد إرسال طلب الرقم الفريد لو كان محفوظ محليًا بدون ما يوصل السيرفر.
  /// بيتنادى من المزامنة العادية بعد التأكد إنه مستند الحساب موجود.
  Future<void> flushUnsentUniqueCodeRequest() async {
    try {
      if (!await hasUnsentUniqueCodeRequest()) return;
      final status = await getUniqueCodeRequestStatus();
      if (status != 'pending') {
        // انلغى/اتبدّل محليًا بقرار من السيرفر — ما في شي نبعته.
        await _local.setBool(StorageKeys.uniqueCodeRequestUnsent, false);
        return;
      }
      final deviceId = await getAccountKey();
      final ok = await FirestoreService.instance.requestUniqueCode(deviceId);
      // ok=false (مستند مش موجود): منخلّي العلامة لحد ما يتسجّل الحساب.
      if (ok) {
        lastUniqueCodeRequestError = null;
        await _local.setBool(StorageKeys.uniqueCodeRequestUnsent, false);
      }
    } catch (e) {
      lastUniqueCodeRequestError =
          e is FirebaseException ? e.code : e.toString();
      logDiag('uniqueCodeRequest: فشلت إعادة الإرسال! $lastUniqueCodeRequestError');
    }
  }

  /// شارة التوثيق الذهبية تظهر فقط إذا الاشتراك ساري وغير ملغى التوثيق يدويًا.
  Future<bool> shouldShowVerifiedBadge() async {
    final expired = await isExpired();
    final verified = await isVerified();
    return !expired && verified;
  }

  /// فحص حيّ (من السيرفر مباشرة) لحالة إيقاف الشكاوى — يُستخدم عند فتح
  /// نافذة الإبلاغ عن مشكلة. يعيد null لو تعذّر الوصول (بلا إنترنت).
  Future<bool?> checkIssuesBlockedFresh() async {
    try {
      final deviceId = await getAccountKey();
      final status = await FirestoreService.instance
          .fetchDeviceStatus(deviceId)
          .timeout(const Duration(seconds: 6));
      if (status == null) return false;
      return !status.verified;
    } catch (_) {
      return null;
    }
  }
}

class RenewalResult {
  final bool success;
  final int? remainingAttempts;
  final int? lockoutSeconds;
  RenewalResult({required this.success, this.remainingAttempts, this.lockoutSeconds});
}
