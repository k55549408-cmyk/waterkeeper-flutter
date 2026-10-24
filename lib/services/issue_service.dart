import 'package:uuid/uuid.dart';
import '../models/issue.dart';
import 'firestore_service.dart';
import 'local_store_service.dart';
import 'subscription_service.dart';

class IssueSendResult {
  final bool ok;
  final String? error;
  const IssueSendResult.success()
      : ok = true,
        error = null;
  const IssueSendResult.failure(this.error) : ok = false;
}

/// إرسال بلاغ جديد (نفس منطق نافذة الإبلاغ): فحص الإيقاف، الحد اليومي
/// (محلي + سيرفر)، ثم الكتابة بفايرستور. مفصول هون حتى تستعمله خانة الكتابة
/// المباشرة بشاشة "بلاغاتي" بدون نافذة منبثقة.
class IssueService {
  IssueService._();
  static final IssueService instance = IssueService._();

  /// الحد الأقصى للبلاغات باليوم الواحد لكل حساب (بتوقيت الجهاز).
  static const maxPerDay = 3;

  /// فحص حيّ من السيرفر: هل الحساب موقوف عن إرسال الشكاوى؟
  Future<bool> isBlocked() async {
    try {
      return (await SubscriptionService.instance.checkIssuesBlockedFresh()) == true;
    } catch (_) {
      return false;
    }
  }

  String _todayKey() {
    final n = DateTime.now();
    return '${n.year}-${n.month.toString().padLeft(2, '0')}-${n.day.toString().padLeft(2, '0')}';
  }

  String _dayKey(String deviceId) => 'waterkeeper_issues_day_v1_$deviceId';

  Future<int> _localSentToday(String deviceId) async {
    final raw = await LocalStoreService.instance.getString(_dayKey(deviceId));
    if (raw == null) return 0;
    final parts = raw.split(':');
    if (parts.length != 2 || parts[0] != _todayKey()) return 0;
    return int.tryParse(parts[1]) ?? 0;
  }

  /// [checkBlocked]: false لما المُنادي (نافذة الإبلاغ) فحص الإيقاف أصلًا
  /// وقت فتحها — بنوفّر قراءة سيرفر زيادة عند كل إرسال.
  Future<IssueSendResult> send(String rawText, {bool checkBlocked = true}) async {
    final text = rawText.trim();
    if (text.isEmpty) return const IssueSendResult.failure('اكتب تفاصيل المشكلة أولًا');
    try {
      if (checkBlocked && await isBlocked()) {
        return const IssueSendResult.failure(
            'تم إيقاف إمكانية إرسال الشكاوى لهذا الحساب من قبل المتجر');
      }
      final deviceId = await SubscriptionService.instance.getAccountKey();
      final today = _todayKey();
      // count() على السيرفر = قراءة وحدة تقريبًا (بدل تحميل كل بلاغات الحساب
      // عند كل إرسال). بنعدّ الأكبر بين عدّاد السيرفر والعدّاد المحلي.
      final serverToday =
          await FirestoreService.instance.countIssuesOnDay(deviceId, today);
      final localToday = await _localSentToday(deviceId);
      final sentToday = serverToday > localToday ? serverToday : localToday;
      if (sentToday >= maxPerDay) {
        return const IssueSendResult.failure(
            'وصلت للحد اليومي ($maxPerDay بلاغات). يتجدد الحد غدًا.');
      }
      final name = await LocalStoreService.instance.getString(StorageKeys.username) ?? '';
      await FirestoreService.instance.submitIssue(Issue(
        id: const Uuid().v4(),
        deviceId: deviceId,
        name: name,
        text: text,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        day: today,
      ));
      await LocalStoreService.instance
          .setString(_dayKey(deviceId), '$today:${sentToday + 1}');
      return const IssueSendResult.success();
    } catch (_) {
      return const IssueSendResult.failure('تعذّر الإرسال — تحقق من الاتصال');
    }
  }
}
