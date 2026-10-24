import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/issue.dart';
import 'firestore_service.dart';
import 'local_store_service.dart';
import 'subscription_service.dart';

/// مراقب فوري واحد لبلاغات الحساب الحالي (محادثته مع المطوّر)، مشترك بين
/// الشاشة الرئيسية (نقطة "رد جديد" على زر الإبلاغ) وشاشة "بلاغاتي" (القائمة).
///
/// ليش مراقب واحد مشترك:
///  - القراءة الأولى = عدد بلاغات الحساب مرة وحدة بالجلسة، وبعدها بس
///    المستندات اللي تتغيّر. قبل هيك كل فتح لشاشة "بلاغاتي" كان get() كامل،
///    وبعد كل إرسال get() تاني.
///  - شاشة "بلاغاتي" بتفتح فورًا من القيمة الموجودة (0 قراءات إضافية)
///    وبتتحدّث لحالها لما يرد المطوّر، بدون ما المستخدم يطلع ويرجع.
///
/// منطق "رد جديد": بنخزّن محليًا توقيت آخر رد للمطوّر شافه المستخدم
/// (نفس ساعة الأدمن اللي كتب `at`، فما في مشكلة اختلاف ساعات). النقطة
/// بتظهر لما يكون في رد للمطوّر أحدث من هاد التوقيت.
class IssuesWatcher {
  IssuesWatcher._();
  static final IssuesWatcher instance = IssuesWatcher._();

  /// null = لسا ما وصل أول رد من السيرفر/الكاش.
  final ValueNotifier<List<Issue>?> issues = ValueNotifier<List<Issue>?>(null);

  /// true = في رد جديد من المطوّر لسا ما انشاف.
  final ValueNotifier<bool> hasUnread = ValueNotifier<bool>(false);

  StreamSubscription<List<Issue>>? _sub;
  String? _deviceId;
  bool _starting = false;
  bool _viewing = false;
  int _seenAt = 0;
  int _lastAdminReplyAt = 0;

  String _seenKey(String id) => 'waterkeeper_issues_seen_at_v1_$id';

  /// آمنة للنداء أكتر من مرة: ما بتعمل شي إذا المراقب شغّال لنفس الحساب،
  /// وبتعيد الاشتراك إذا تغيّر الحساب أو انقطع المستمع بخطأ.
  Future<void> start() async {
    if (_starting) return;
    _starting = true;
    try {
      final id = await SubscriptionService.instance.getAccountKey();
      if (_sub != null && _deviceId == id) return;
      await _sub?.cancel();
      _sub = null;
      _deviceId = id;
      _lastAdminReplyAt = 0;
      issues.value = null;
      hasUnread.value = false;
      _seenAt = int.tryParse(
              await LocalStoreService.instance.getString(_seenKey(id)) ?? '0') ??
          0;
      _sub = FirestoreService.instance.watchIssuesForDevice(id).listen(
        _onData,
        onError: (_) {
          // فشل المستمع (صلاحيات/اتصال): بنعرض قائمة فاضية بدل دوّامة للأبد،
          // وبنفك الاشتراك حتى start() الجاية تعيد المحاولة.
          if (issues.value == null) issues.value = <Issue>[];
          _sub?.cancel();
          _sub = null;
        },
      );
    } catch (_) {
      if (issues.value == null) issues.value = <Issue>[];
    } finally {
      _starting = false;
    }
  }

  void _onData(List<Issue> list) {
    var last = 0;
    for (final i in list) {
      for (final r in i.replies) {
        if (r.from == 'admin' && r.at > last) last = r.at;
      }
    }
    _lastAdminReplyAt = last;
    issues.value = list;
    if (_viewing) {
      markSeen();
    } else {
      hasUnread.value = _lastAdminReplyAt > _seenAt;
    }
  }

  /// تُنادى من شاشة "بلاغاتي" عند الفتح/الإغلاق: طول ما الشاشة مفتوحة أي رد
  /// جديد بيتعلّم "مشاف" فورًا.
  void setViewing(bool viewing) {
    _viewing = viewing;
    if (viewing) markSeen();
  }

  Future<void> markSeen() async {
    if (_lastAdminReplyAt > _seenAt) {
      _seenAt = _lastAdminReplyAt;
      final id = _deviceId;
      if (id != null) {
        await LocalStoreService.instance
            .setString(_seenKey(id), _seenAt.toString());
      }
    }
    hasUnread.value = false;
  }

  /// يوقف المراقب ويصفّر الحالة (مثلًا عند إعادة تشغيل التطبيق بعد حذف الحساب).
  void stop() {
    _sub?.cancel();
    _sub = null;
    _deviceId = null;
    _lastAdminReplyAt = 0;
    issues.value = null;
    hasUnread.value = false;
  }
}
