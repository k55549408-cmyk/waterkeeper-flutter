import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'local_store_service.dart';
import 'firestore_service.dart';
import '../models/device.dart';

/// يعادل منطق التفعيل/الاشتراك (renewal code + expiry + تسجيل الجهاز) من نسخة الـ PWA.
class SubscriptionService {
  SubscriptionService._();
  static final SubscriptionService instance = SubscriptionService._();

  static const _defaultRenewalCode = 'المتجر-الافتراضي-2026';
  static const _defaultExpiry = '2000-01-01'; // تاريخ ماضٍ ثابت يجبر التفعيل الفعلي
  static const _remoteConfigUrl =
      'https://gist.githubusercontent.com/k55549408-cmyk/28f2130fc6a580e2de29a36367c62fab/raw/renewal-config.json';

  static const _maxAttempts = 5;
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
    final expiry = await getExpiryDate();
    return DateTime.now().isAfter(expiry);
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

  Future<void> _syncActivationToFirestore(String iso) async {
    try {
      final deviceId = await getDeviceId();
      final existing = await FirestoreService.instance.fetchDeviceStatus(deviceId);
      final name = await _local.getString(StorageKeys.username) ?? '';
      if (existing != null) {
        await FirestoreService.instance
            .registerOrUpdateDevice(deviceId, activeUntil: iso);
      } else {
        final alreadyRegistered =
            await _local.getBool(StorageKeys.deviceRegistered);
        if (alreadyRegistered) return; // حُذف عمدًا من الأدمن، لا نعيد إنشاءه
        await FirestoreService.instance.registerOrUpdateDevice(
          deviceId,
          activeUntil: iso,
          name: name,
        );
      }
      await _local.setBool(StorageKeys.deviceRegistered, true);
    } catch (_) {
      // بدون إنترنت أو تعذر الوصول: التفعيل المحلي يبقى شغالًا، وتُعاد المزامنة لاحقًا
    }
  }

  /// يسجّل الجهاز أو يزامن حالته من Firestore عند بدء التطبيق.
  Future<void> syncDeviceStatusFromFirebase() async {
    try {
      final deviceId = await getDeviceId();
      final status = await FirestoreService.instance.fetchDeviceStatus(deviceId);
      if (status == null) {
        final alreadyRegistered =
            await _local.getBool(StorageKeys.deviceRegistered);
        if (alreadyRegistered) return;
        final name = await _local.getString(StorageKeys.username) ?? '';
        await FirestoreService.instance.registerOrUpdateDevice(
          deviceId,
          activeUntil: _defaultExpiry,
          name: name,
        );
        await _local.setBool(StorageKeys.deviceRegistered, true);
        return;
      }
      await _local.setBool(StorageKeys.deviceRegistered, true);
      if (status.activeUntil != null) {
        await _local.setString(StorageKeys.expiryDate, status.activeUntil!);
      }
      await _local.setBool(StorageKeys.blocked, status.blocked);
      await _local.setBool(StorageKeys.verified, status.verified);
    } catch (_) {
      // لا اتصال؛ نعتمد على القيم المحلية المخزنة سابقًا
    }
  }

  // ---------- رمز التجديد ----------
  Future<String> getRenewalCode() async {
    return await _local.getString(StorageKeys.renewalCode) ?? _defaultRenewalCode;
  }

  Future<void> syncRenewalCodeFromRemote() async {
    try {
      final res = await http
          .get(Uri.parse('$_remoteConfigUrl?t=${DateTime.now().millisecondsSinceEpoch}'))
          .timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return;
      final data = jsonDecode(res.body);
      final code = data is Map ? data['renewal_code'] : null;
      if (code is String && code.trim().isNotEmpty) {
        await _local.setString(StorageKeys.renewalCode, code.trim());
      }
    } catch (_) {
      // بدون إنترنت: يبقى يعتمد على آخر كود محفوظ محليًا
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
    final code = await getRenewalCode();
    if (input.trim() == code) {
      await setRenewalAttempts(0);
      await setRenewalLockoutRound(0);
      await extendExpiryOneMonth();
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
      return RenewalResult(success: false, lockoutSeconds: duration);
    }
    return RenewalResult(success: false, remainingAttempts: remaining);
  }

  Future<bool> isBlocked() => _local.getBool(StorageKeys.blocked);
  Future<bool> isVerified() async =>
      await _local.getBool(StorageKeys.verified, fallback: true);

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
      final deviceId = await getDeviceId();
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
