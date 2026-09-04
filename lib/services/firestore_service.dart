import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/device.dart';
import '../models/issue.dart';
import 'admin_auth_service.dart';
 
/// يغطي مجموعات Firebase المستخدمة فعليًا في نسخة الـ PWA:
/// devices / issues / assistant_kb / assistant_kb_unanswered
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
 
  Future<void> registerOrUpdateDevice(
    String deviceId, {
    required String activeUntil,
    String? name,
  }) async {
    await _db.collection('devices').doc(deviceId).set({
      'active_until': activeUntil,
      if (name != null) 'name': name,
      'verified': false,
      'blocked': false,
      'deleted': false,
    }, SetOptions(merge: true));
  }
 
  /// يحدّث اسم الجهاز فقط (بدون لمس active_until/verified/blocked) — يُستخدم
  /// لما العميل نفسه يعدّل اسمه من داخل التطبيق، عشان ينعكس فورًا بلوحة الأدمن.
  Future<void> updateDeviceName(String deviceId, String name) async {
    await _db.collection('devices').doc(deviceId).set({
      'name': name,
    }, SetOptions(merge: true));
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
  Map<String, dynamic> get _adminAuth =>
      {'adminHash': AdminAuthService.instance.verifiedHash};
 
  Future<void> adminSetActiveUntil(String deviceId, DateTime? until) =>
      _db.collection('devices').doc(deviceId).set({
        'active_until': until?.toIso8601String(),
        ..._adminAuth,
      }, SetOptions(merge: true));
 
  Future<void> adminSetBlocked(String deviceId, bool blocked) =>
      _db.collection('devices').doc(deviceId).set(
          {'blocked': blocked, ..._adminAuth}, SetOptions(merge: true));
 
  Future<void> adminSetVerified(String deviceId, bool verified) =>
      _db.collection('devices').doc(deviceId).set(
          {'verified': verified, ..._adminAuth}, SetOptions(merge: true));
 
  Future<void> adminSoftDeleteDevice(String deviceId) =>
      _db.collection('devices').doc(deviceId).set(
          {'deleted': true, ..._adminAuth}, SetOptions(merge: true));
 
  Future<void> adminRestoreDevice(String deviceId) =>
      _db.collection('devices').doc(deviceId).set(
          {'deleted': false, ..._adminAuth}, SetOptions(merge: true));
 
  Future<void> adminPermanentlyDeleteDevice(String deviceId) =>
      _db.collection('devices').doc(deviceId).delete();
 
  // ---------- issues ----------
  Future<void> submitIssue(Issue issue) async {
    await _db.collection('issues').doc(issue.id).set(issue.toMap());
  }
 
  Future<List<Issue>> fetchIssuesForDevice(String deviceId) async {
    final snap = await _db
        .collection('issues')
        .where('deviceId', isEqualTo: deviceId)
        .get();
    return snap.docs.map((d) => Issue.fromMap(d.id, d.data())).toList();
  }
 
  Future<List<Issue>> fetchAllIssues() async {
    final snap = await _db.collection('issues').get();
    return snap.docs.map((d) => Issue.fromMap(d.id, d.data())).toList();
  }
 
  Future<void> adminReplyToIssue(String issueId, String text) async {
    final ref = _db.collection('issues').doc(issueId);
    final snap = await ref.get();
    if (!snap.exists) return;
    final issue = Issue.fromMap(issueId, snap.data()!);
    issue.replies.add(IssueReply(
        from: 'admin', text: text, at: DateTime.now().millisecondsSinceEpoch));
    await ref.set({
      'replies': issue.replies.map((r) => r.toMap()).toList(),
      'read': true,
    }, SetOptions(merge: true));
  }
 
  Future<void> adminMarkIssueRead(String issueId) =>
      _db.collection('issues').doc(issueId).set({'read': true}, SetOptions(merge: true));
 
  Future<void> adminDeleteIssue(String issueId) =>
      _db.collection('issues').doc(issueId).delete();
 
  // ---------- assistant_kb ----------
  Future<List<KbEntry>> fetchKbEntries() async {
    final snap = await _db.collection('assistant_kb').get();
    return snap.docs.map((d) => KbEntry.fromMap(d.id, d.data())).toList();
  }
 
  Future<void> publishKbEntry(KbEntry entry) async {
    await _db
        .collection('assistant_kb')
        .doc(entry.id)
        .set({...entry.toMap(), ..._adminAuth});
  }
 
  Future<void> deleteKbEntry(String id) =>
      _db.collection('assistant_kb').doc(id).delete();
 
  Future<void> updateKbEntry(String id, {required String question, required String answer}) =>
      _db.collection('assistant_kb').doc(id).set(
          {'question': question, 'answer': answer, ..._adminAuth},
          SetOptions(merge: true));
 
  // ---------- assistant_kb_unanswered ----------
  Future<void> logUnansweredQuestion(UnansweredQuestion q) async {
    await _db
        .collection('assistant_kb_unanswered')
        .doc(q.id)
        .set(q.toMap());
  }
 
  Future<List<UnansweredQuestion>> fetchUnansweredQuestions() async {
    final snap = await _db.collection('assistant_kb_unanswered').get();
    return snap.docs.map((d) => UnansweredQuestion.fromMap(d.id, d.data())).toList();
  }
 
  Future<void> dismissUnansweredQuestion(String id) =>
      _db.collection('assistant_kb_unanswered').doc(id).delete();
}
 
