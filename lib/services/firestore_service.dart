import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/device.dart';
import '../models/issue.dart';

/// يغطي مجموعات Firebase المستخدمة فعليًا في نسخة الـ PWA:
/// devices / issues
class FirestoreService {
  FirestoreService._();
  static final FirestoreService instance = FirestoreService._();

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // ---------- devices ----------
  Future<DeviceStatus?> fetchDeviceStatus(String deviceId) async {
    final doc = await _db.collection('devices').doc(deviceId).get();
    if (!doc.exists) return null;
    return DeviceStatus.fromMap(doc.id, doc.data()!);
  }

  /// يرجّع المستند الخام (بما فيه metadata.isFromCache) — يُستخدم لقرارات
  /// حساسة (مثل هل نسجّل الجهاز ذاتيًا من جديد) لا يجوز اتخاذها بناءً على
  /// رد من الكاش المحلي، تمامًا كما بالـ PWA الأصلي.
  Future<DocumentSnapshot<Map<String, dynamic>>> fetchDeviceDoc(
    String deviceId,
  ) {
    return _db.collection('devices').doc(deviceId).get();
  }

  /// مستمع فوري (realtime) على مستند الجهاز — يعادل onSnapshot بالـ PWA.
  Stream<DocumentSnapshot<Map<String, dynamic>>> watchDevice(
    String deviceId,
  ) {
    return _db.collection('devices').doc(deviceId).snapshots();
  }

  /// ⚠️ تصليح مهم: هاد يُنادى من الجهاز نفسه (العميل) للتسجيل الذاتي/تفعيل
  /// اشتراكه — بدون أي adminHash. قواعد فايرستور (حسب تعليق _adminAuth
  /// تحت) بترفض أي كتابة تلمس verified/blocked/deleted بدون الهاش، وترفض
  /// الكتابة *كاملة* (مش فقط الحقل المخالف) لو في حقل واحد يخالف. كانت
  /// هاي الدالة تحاول تكتب verified:false/blocked:false/deleted:false
  /// بنفس الوقت — فكانت الكتابة كلها (وبالتالي active_until كمان) تُرفض
  /// بالكامل من فايرستور بصمت، ويضل مستند الجهاز غير موجود للأبد مهما
  /// فعّل العميل اشتراكه محليًا. الحل: العميل يكتب فقط active_until/name
  /// (المسموح له بهم فعليًا)، وما بيحاول يكتب الحقول المحجوزة للأدمن —
  /// مستند جديد أصلًا بدون هالحقول بيعتبرهم false افتراضيًا بـ DeviceStatus.fromMap.
  // ⚠️ ملاحظة: أضفنا email هون (لعرضه بلوحة الأدمن تحت المعرّف). بما إنه
  // name كان أصلًا مسموح للعميل يكتبه من قبل، المفروض email يمشي بنفس
  // المنطق (قواعد فايرستور عندك — حسب التعليق فوق — بترفض verified/
  // blocked/deleted تحديدًا بدون الهاش، مو أي حقل جديد). لو طلع البريد ما
  // عم يظهر بلوحة الأدمن بعد البناء، هيدا أول مكان نتأكد منه.
  Future<void> registerOrUpdateDevice(
    String deviceId, {
    required String activeUntil,
    String? name,
    String? email,
  }) async {
    await _db.collection('devices').doc(deviceId).set({
      'active_until': activeUntil,
      if (name != null) 'name': name,
      if (email != null) 'email': email,
    }, SetOptions(merge: true));
  }

  /// ⚠️ كتابة "تحديث فقط" لمستند موجود: بعكس set(merge) ما بتنشئ مستند
  /// جديد لو المستند مش موجود (not-found بتنتجاهل بصمت). هيك ما بيرجع
  /// يظهر كرت أدمن "شبح" لمتجر انحذف نهائيًا — سابقًا أي كتابة جزئية من
  /// تطبيق الزبون (الرقم المميز عند كل رفع منتجات، الاسم، الإيميل، طلب
  /// الرقم) كانت تعيد إنشاء المستند المحذوف بحقل واحد، فيبدو "الحذف
  /// النهائي" كأنه ما اشتغل. الإنشاء الفعلي الأول بيضل حصرًا عبر
  /// registerOrUpdateDevice.
  /// يرجّع true إذا انكتب التحديث، و false إذا المستند مش موجود فعليًا على
  /// السيرفر (not-found).
  Future<bool> _updateIfExists(String deviceId, Map<String, dynamic> data) async {
    try {
      await _db.collection('devices').doc(deviceId).update(data);
      return true;
    } on FirebaseException catch (e) {
      if (e.code == 'not-found') return false;
      rethrow;
    }
  }

  /// يحدّث اسم الجهاز فقط (بدون لمس active_until/verified/blocked) — يُستخدم
  /// لما العميل نفسه يعدّل اسمه من داخل التطبيق، عشان ينعكس فورًا بلوحة الأدمن.
  /// يرجّع true إذا انكتب الاسم فعلًا على السيرفر.
  Future<bool> updateDeviceName(String deviceId, String name) =>
      _updateIfExists(deviceId, {'name': name});

  /// ⚠️ مكتوبة لحالها (مش مع active_until أو name بنفس الكتابة) لأن قاعدة
  /// الأمان بفايرستور (`allow update`) بتسمح فقط بتعديل حقل واحد معروف
  /// بكل كتابة (active_until لحاله أو name لحاله) — أي كتابة بتلمس أكتر من
  /// حقل بنفس الوقت بترفضها القاعدة كليًا بصمت. هيدا بالضبط كان سبب عدم
  /// وصول البريد أبدًا، وكمان كان ممكن يكسر تجديد الاشتراك نفسه لو بقي
  /// مدموج معه. لازم تضاف قاعدة `hasOnly(['email'])` مطابقة لقاعدة name.
  Future<void> updateDeviceEmail(String deviceId, String email) =>
      _updateIfExists(deviceId, {'email': email});

  /// الرقم التسلسلي لرمز التجديد من السيرفر مباشرة (مش الكاش). يرجّع null إذا
  /// ما قدرنا نوصل للسيرفر (بدون نت/مهلة)، و 0 إذا المستند/الحقل غير موجود.
  Future<int?> fetchRenewalSerialFromServer(String deviceId) async {
    try {
      final doc = await _db
          .collection('devices')
          .doc(deviceId)
          .get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 6));
      final v = doc.data()?['renewal_serial'];
      return v is num ? v.toInt() : 0;
    } catch (_) {
      return null;
    }
  }

  /// ⚠️ كتابة لحقل واحد فقط (قاعدة فايرستور بتقبل حقل واحد بكل كتابة) والقاعدة
  /// بتقبل بس القيمة = القديمة + 1 (أو 1 إذا ما في قيمة). ما بتنشئ مستند.
  Future<bool> setRenewalSerial(String deviceId, int serial) =>
      _updateIfExists(deviceId, {'renewal_serial': serial});

  /// العميل بيطلب رقمه المميز من واجهة الدليل — حالة "pending" لحد ما
  /// يقرر المطوّر (منح/عدم منح) من لوحة تحكمه.
  /// يرجّع false إذا مستند الحساب مش موجود على السيرفر (انحذف حذفًا نهائيًا)
  /// — يعني الطلب ما وصل ولن يوصل أبدًا للوحة المطوّر.
  Future<bool> requestUniqueCode(String deviceId) =>
      _updateIfExists(deviceId, {'unique_code_request': 'pending'});

  Future<void> adminGrantUniqueCode(String deviceId) =>
      _db.collection('devices').doc(deviceId).set(
          {'unique_code_request': 'granted', ..._adminAuth}, SetOptions(merge: true));

  Future<void> adminDenyUniqueCode(String deviceId) =>
      _db.collection('devices').doc(deviceId).set(
          {'unique_code_request': 'denied', ..._adminAuth}, SetOptions(merge: true));

  /// سحب الرقم الفريد من متجر كان ممنوح له من قبل — بدون تغيير الرقم نفسه
  /// (يبقى محفوظ محليًا عند صاحب المتجر)، بس بيقفل هوية المتجر الرقمية
  /// وبيخفي المتجر من تطبيق الزبون لغاية إعادة الصلاحية.
  Future<void> adminRevokeUniqueCode(String deviceId) =>
      _db.collection('devices').doc(deviceId).set(
          {'unique_code_request': 'revoked', ..._adminAuth}, SetOptions(merge: true));

  /// إعادة صلاحية رقم كان مسحوب — نفس تأثير المنح (نرجّع الحالة لـ
  /// granted) بس بمسمّى مستقل بواجهة المطوّر لأنه سياق مختلف (استعادة،
  /// مش منح أول مرة). الرقم نفسه ما بيتغيّر لأنه أصلاً لا يُخزَّن هون.
  Future<void> adminRestoreUniqueCode(String deviceId) =>
      adminGrantUniqueCode(deviceId);

  /// العميل (صاحب المتجر) بيكتب رقمه المميز بمستنده فور توليده محليًا —
  /// حتى تقدر واجهة المطوّر تعرضه بدون ما تحتاج تتواصل مع الـ Worker/D1.
  Future<bool> reportUniqueCode(String deviceId, String code) =>
      _updateIfExists(deviceId, {'unique_code': code});

  /// معرّفات كل مستندات الحسابات يلي رقمها الفريد = [code] (لفحص التكرار).
  Future<List<String>> deviceIdsWithUniqueCode(String code) async {
    final snap = await _db
        .collection('devices')
        .where('unique_code', isEqualTo: code)
        .get();
    return snap.docs.map((d) => d.id).toList();
  }

  /// كل الأجهزة يلي طلبت رقمها المميز ولسا بانتظار قرار (pending) — تُعرض
  /// كبطاقات بواجهة المطوّر المخصصة لهاد الطلبات.
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
      fetchPendingUniqueCodeRequests() async {
    final snap = await _db
        .collection('devices')
        .where('unique_code_request', isEqualTo: 'pending')
        .get(const GetOptions(source: Source.server));
    return snap.docs;
  }

  /// كل المتاجر يلي عندها رقم فريد فعّال أو مسحوب (granted/revoked) — تُعرض
  /// بتبويب "الرقم الفريد" الجديد بلوحة المطوّر، مع زر السحب أو الاستعادة
  /// حسب حالة كل واحد.
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
      fetchUniqueCodeStores() async {
    final snap = await _db
        .collection('devices')
        .where('unique_code_request', whereIn: ['granted', 'revoked'])
        .get(const GetOptions(source: Source.server));
    return snap.docs;
  }

  // ---------- devices (admin) ----------
  static const adminPageSize = 20;

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> fetchDevicesPage({
    DocumentSnapshot<Map<String, dynamic>>? startAfter,
  }) async {
    Query<Map<String, dynamic>> q = _db
        .collection('devices')
        .orderBy(FieldPath.documentId)
        .limit(adminPageSize);
    if (startAfter != null) q = q.startAfterDocument(startAfter);
    final snap = await q.get(const GetOptions(source: Source.server));
    return snap.docs;
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
      fetchAllDevices() async {
    final snap = await _db
        .collection('devices')
        .get(const GetOptions(source: Source.server));
    return snap.docs;
  }

  // بيرفق الهاش المُتحقَّق منه بالجلسة الحالية — قواعد Firestore بترفض أي
  // تغيير على هالحقول بدونه (عدا active_until لحاله، بس منرفقه دائمًا كمان
  // لضمان التوافق حتى لو تغيّرت القاعدة لاحقًا).
  // الصلاحيات الإدارية صارت بقواعد فايرستور حسب uid حساب جوجل (isAdmin)،
  // فما عاد في داعي نكتب الهاش داخل مستندات الحسابات (كان مكشوف للقراءة العامة).
  Map<String, dynamic> get _adminAuth => const {};

  /// ⚠️ ممنوع نكتب null هون أبدًا: "إيقاف" (until == null) كان يكتب null
  /// فيرجع تاريخ العميل لـ 2000-01-01 = نفس حالة أول تفعيل، فرمز التجديد
  /// القديم كان يرجع يشتغل. هلق "إيقاف" بيكتب وقتًا فريدًا بالماضي (قبل يوم
  /// عشان فرق الساعة/المنطقة الزمنية ما يخلّي العميل يضل فعّال)، فكل إيقاف
  /// بيعطي حالة ورمز جديدين ما انصرفوا قبل.
  Future<void> adminSetActiveUntil(String deviceId, DateTime? until) {
    final value = until ?? DateTime.now().subtract(const Duration(days: 1));
    return _db.collection('devices').doc(deviceId).set({
      'active_until': value.toIso8601String(),
      ..._adminAuth,
    }, SetOptions(merge: true));
  }

  Future<void> adminSetBlocked(String deviceId, bool blocked) =>
      _db.collection('devices').doc(deviceId).set(
          {'blocked': blocked, ..._adminAuth}, SetOptions(merge: true));

  Future<void> adminSetVerified(String deviceId, bool verified) =>
      _db.collection('devices').doc(deviceId).set(
          {'verified': verified, ..._adminAuth}, SetOptions(merge: true));

  /// الحذف الوحيد المتبقي (النهائي). خطوتين:
  /// 1) نكتب deleted:true + adminHash — لأن قاعدة delete بتسمح فقط لو
  ///    المستند عليه deleted==true أو adminHash مخزّن فيه، وكرت ما لمسه
  ///    الأدمن قبل هيك ما عنده ولا واحد منهم (فكان الحذف بيترفض). وكمان
  ///    بتوصل للعميل المفتوح إشارة حذف فورية قبل ما يغيب المستند.
  /// 2) نحذف المستند فعليًا. تطبيق الزبون بيكتشف الحذف ويصفّر نفسه (انظر
  ///    syncDeviceStatusFromFirebase / RealtimeStatusService).
  Future<void> adminPermanentlyDeleteDevice(String deviceId) async {
    // نمسح بلاغات/محادثات هالحساب كمان (collection issues) — "محو كامل".
    // فشلها ما بيوقف حذف الحساب نفسه.
    try {
      await deleteAllIssuesForDevice(deviceId);
    } catch (_) {}
    final ref = _db.collection('devices').doc(deviceId);
    await ref.set({'deleted': true, ..._adminAuth}, SetOptions(merge: true));
    await ref.delete();
  }

  /// فحص إجباري لا يمكن الالتفاف عليه بإعادة تثبيت التطبيق: بما إنو مفتاح
  /// مستند فايرستور صار uid حساب جوجل نفسه (مو deviceId عشوائي)، أي حظر
  /// على الحساب بيطبّق فورًا على أي جهاز/تثبيت جديد يسجّل بنفس الحساب —
  /// بلا مفر.
  Future<bool> isAccountBlocked(String uid) async {
    final doc = await fetchDeviceDoc(uid);
    if (!doc.exists) return false;
    return (doc.data()?['blocked'] as bool?) ?? false;
  }

  /// ترحيل لمرة واحدة: نسخ الحالة الإدارية من مستند قديم (مفتاحه deviceId
  /// عشوائي، من قبل ميزة تسجيل الدخول بجوجل) إلى مستند جديد مفتاحه uid
  /// الحساب. نسخ فقط — القديم يبقى كما هو، ما بيُحذف ولا يُلمس.
  Future<void> migrateDeviceDoc(String oldKey, String newKey) async {
    final oldDoc = await fetchDeviceDoc(oldKey);
    if (!oldDoc.exists) return;
    final data = Map<String, dynamic>.from(oldDoc.data() ?? {});
    await _db.collection('devices').doc(newKey).set(data, SetOptions(merge: true));
  }

  // ---------- issues ----------
  Future<void> submitIssue(Issue issue) async {
    final ref = _db.collection('issues').doc(issue.id);
    try {
      await ref.set(issue.toMap());
    } on FirebaseException catch (e) {
      // قواعد فايرستور القديمة ممكن تحصر حقول البلاغ — لو رفضت الحقل الجديد
      // `day` نرسل البلاغ بدونه (العدّ اليومي بيضل شغّال محليًا بهالحالة).
      if (e.code != 'permission-denied' || issue.day.isEmpty) rethrow;
      final map = issue.toMap()..remove('day');
      await ref.set(map);
    }
  }

  Future<List<Issue>> fetchIssuesForDevice(String deviceId) async {
    final snap = await _db
        .collection('issues')
        .where('deviceId', isEqualTo: deviceId)
        .get();
    return snap.docs.map((d) => Issue.fromMap(d.id, d.data())).toList();
  }

  /// مستمع فوري لبلاغات هالحساب (محادثته مع المطوّر). القراءة الأولى = عدد
  /// بلاغاته مرة وحدة، وبعدها بنتحمّل فقط المستندات اللي تتغيّر — بدل get()
  /// كامل عند كل فتح شاشة.
  Stream<List<Issue>> watchIssuesForDevice(String deviceId) {
    return _db
        .collection('issues')
        .where('deviceId', isEqualTo: deviceId)
        .snapshots()
        .map((snap) =>
            snap.docs.map((d) => Issue.fromMap(d.id, d.data())).toList());
  }

  /// عدد بلاغات هالحساب باليوم [dayKey] (yyyy-MM-dd) من السيرفر — باستعلام
  /// تجميعي count() بدل تحميل كل المستندات: بيحاسَب كقراءة وحدة تقريبًا
  /// (لكل 1000 مدخل فهرس) مهما كثرت بلاغات الحساب. شرطين تساوي فقط، فما
  /// بنحتاج فهرس مركّب. بلاغات النسخ القديمة (بدون حقل day) ما بتنعدّ.
  Future<int> countIssuesOnDay(String deviceId, String dayKey) async {
    final agg = await _db
        .collection('issues')
        .where('deviceId', isEqualTo: deviceId)
        .where('day', isEqualTo: dayKey)
        .count()
        .get();
    return agg.count ?? 0;
  }

  /// يحذف كل بلاغات هالجهاز (ومحادثاتها مع المطوّر) من السيرفر نهائيًا —
  /// قاعدة issues بتسمح بالحذف. بدفعات (حد Firestore 500 عملية بالدفعة).
  Future<void> deleteAllIssuesForDevice(String deviceId) async {
    final snap = await _db
        .collection('issues')
        .where('deviceId', isEqualTo: deviceId)
        .get(const GetOptions(source: Source.server));
    final docs = snap.docs;
    for (var i = 0; i < docs.length; i += 400) {
      final batch = _db.batch();
      for (final d in docs.skip(i).take(400)) {
        batch.delete(d.reference);
      }
      await batch.commit();
    }
  }

  /// حجم صفحة الأدمن لقائمة الشكاوى.
  static const adminIssuesPageSize = 100;

  /// صفحة من البلاغات مرتّبة من الأحدث للأقدم. [beforeCreatedAt]: لجلب
  /// الصفحة الأقدم من هاد التوقيت (بدل قراءة المجموعة كلها عند كل فتح).
  Future<List<Issue>> fetchIssuesPage({int? beforeCreatedAt}) async {
    Query<Map<String, dynamic>> q = _db
        .collection('issues')
        .orderBy('createdAt', descending: true)
        .limit(adminIssuesPageSize);
    if (beforeCreatedAt != null) q = q.startAfter([beforeCreatedAt]);
    final snap = await q.get(const GetOptions(source: Source.server));
    return snap.docs.map((d) => Issue.fromMap(d.id, d.data())).toList();
  }

  /// ردّ الأدمن: arrayUnion ذرّي بدون قراءة مسبقة للمستند (كان get ثم set
  /// = قراءة زيادة + احتمال ضياع رد لو انكتب ردّين بنفس اللحظة).
  Future<IssueReply> adminReplyToIssue(String issueId, String text) async {
    final reply = IssueReply(
        from: 'admin', text: text, at: DateTime.now().millisecondsSinceEpoch);
    await _db.collection('issues').doc(issueId).set({
      'replies': FieldValue.arrayUnion([reply.toMap()]),
      'read': true,
    }, SetOptions(merge: true));
    return reply;
  }

  Future<void> adminMarkIssueRead(String issueId) =>
      _db.collection('issues').doc(issueId).set({'read': true}, SetOptions(merge: true));

  Future<void> adminDeleteIssue(String issueId) =>
      _db.collection('issues').doc(issueId).delete();
}
