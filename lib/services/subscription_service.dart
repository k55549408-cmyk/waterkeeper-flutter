import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;
import 'local_store_service.dart';
import 'firestore_service.dart';
import '../models/device.dart';
import '../app_version.dart';

/// يعادل منطق التفعيل/الاشتراك (renewal code + expiry + تسجيل الجهاز) من نسخة الـ PWA.
class SubscriptionService {
  SubscriptionService._();
  static final SubscriptionService instance = SubscriptionService._();

  static const _defaultRenewalCode = 'المتجر-الافتراضي-2026';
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

  static const _maxAttempts = 5;
  static const _lockoutStepsSeconds = [30, 60, 120, 300, 600, 900];

  final _local = LocalStoreService.instance;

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
      final doc = await FirestoreService.instance.fetchDeviceDoc(deviceId);
      final name = await _local.getString(StorageKeys.username) ?? '';
      if (doc.exists) {
        await FirestoreService.instance
            .registerOrUpdateDevice(deviceId, activeUntil: iso);
      } else {
        if (doc.metadata.isFromCache) return;
        final alreadyRegistered =
            await _local.getBool(StorageKeys.deviceRegistered);
        if (alreadyRegistered) return;
        await FirestoreService.instance.registerOrUpdateDevice(
          deviceId,
          activeUntil: iso,
          name: name,
        );
      }
      await _local.setBool(StorageKeys.deviceRegistered, true);
    } catch (_) {}
  }

  Future<bool> syncDeviceStatusFromFirebase() async {
    try {
      final deviceId = await getDeviceId();
      final doc = await FirestoreService.instance.fetchDeviceDoc(deviceId);
      if (!doc.exists) {
        if (doc.metadata.isFromCache) return false;
        final alreadyRegistered =
            await _local.getBool(StorageKeys.deviceRegistered);
        if (alreadyRegistered) return false;
        final name = await _local.getString(StorageKeys.username) ?? '';
        await FirestoreService.instance.registerOrUpdateDevice(
          deviceId,
          activeUntil: _defaultExpiry,
          name: name,
        );
        await _local.setBool(StorageKeys.deviceRegistered, true);
        await _local.setBool(StorageKeys.blocked, false);
        await _local.setBool(StorageKeys.verified, false);
        return false;
      }
      if (!doc.metadata.isFromCache) {
        await _local.setBool(StorageKeys.deviceRegistered, true);
      }
      final status = DeviceStatus.fromMap(doc.id, doc.data()!);
      if (status.deleted) {
        await _local.resetKeepingDeviceIdentity();
        return true;
      }
      if (status.activeUntil != null) {
        await _local.setString(StorageKeys.expiryDate, status.activeUntil!);
      }
      await _local.setBool(StorageKeys.blocked, status.blocked);
      await _local.setBool(StorageKeys.verified, status.verified);
      return false;
    } catch (_) {
      return false;
    }
  }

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
      if (data is! Map) return;
      final code = data['renewal_code'];
      if (code is String && code.trim().isNotEmpty) {
        await _local.setString(StorageKeys.renewalCode, code.trim());
      }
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
    } catch (_) {}
  }

  static const _minBuildKey = 'waterkeeper_min_build_v1';
  static const _updateUrlKey = 'waterkeeper_update_url_v1';

  Future<bool> isUpdateRequired() async {
    final minBuild = await _getInt(_minBuildKey);
    return minBuild > kAppBuildNumber;
  }

  Future<String?> getUpdateDownloadUrl() => _local.getString(_updateUrlKey);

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
      await _local.getBool(StorageKeys.verified, fallback: false);

  Future<bool> shouldShowVerifiedBadge() async {
    final expired = await isExpired();
    final verified = await isVerified();
    return !expired && verified;
  }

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
