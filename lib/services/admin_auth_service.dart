import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'local_store_service.dart';

/// يطابق آلية التحقق من كلمة سر الأدمن بالأصل: لا يوجد أي هاش محفوظ محليًا
/// إطلاقًا — التحقق يصير بمحاولة كتابة فعلية على admin_config/verify_probe،
/// وقواعد Firestore (firestore.rules) هي من ترفض/تقبل حسب تطابق الهاش
/// سيرفر-سايد. هذا يمنع أي محاولة فك هاش offline على جهاز المستخدم.
class AdminAuthService {
  AdminAuthService._();
  static final AdminAuthService instance = AdminAuthService._();

  static const maxAttempts = 3;
  static const lockoutStepsSeconds = [60, 300, 900, 1800, 3600];

  final _local = LocalStoreService.instance;
  static const _attemptsKey = 'waterkeeper_admin_attempts_v1';
  static const _lockoutUntilKey = 'waterkeeper_admin_lockout_until_v1';
  static const _lockoutRoundKey = 'waterkeeper_admin_lockout_round_v1';

  // الهاش المُتحقَّق منه بالجلسة الحالية فقط — بالذاكرة، غير محفوظ على القرص
  // إطلاقًا (يُصفَّر تلقائيًا عند إغلاق التطبيق). لازم يُرفق مع أي إجراء
  // إداري فعلي (حظر/توثيق/حذف...) لأن قواعد Firestore تتطلبه حرفيًا.
  String? _verifiedHash;
  String? get verifiedHash => _verifiedHash;

  Future<int> _getInt(String key) async =>
      int.tryParse(await _local.getString(key) ?? '0') ?? 0;
  Future<void> _setInt(String key, int v) => _local.setString(key, v.toString());

  Future<bool> isLockedOut() async {
    final until = await _getInt(_lockoutUntilKey);
    return DateTime.now().millisecondsSinceEpoch < until;
  }

  Future<int> lockoutSecondsRemaining() async {
    final until = await _getInt(_lockoutUntilKey);
    return ((until - DateTime.now().millisecondsSinceEpoch) / 1000).ceil();
  }

  /// يعيد true عند نجاح التحقق. يرمي [AdminAuthOffline] لو ما في اتصال.
  Future<bool> submitPassword(String password) async {
    if (await isLockedOut()) return false;
    final trimmed = password.trim();
    if (trimmed.isEmpty) return false;

    final hash = sha256.convert(utf8.encode(trimmed)).toString();
    bool ok;
    try {
      await FirebaseFirestore.instance
          .collection('admin_config')
          .doc('verify_probe')
          .set({'adminHash': hash, 'ts': DateTime.now().millisecondsSinceEpoch});
      ok = true;
    } catch (_) {
      ok = false;
    }

    if (ok) {
      _verifiedHash = hash;
      await _setInt(_attemptsKey, 0);
      await _setInt(_lockoutRoundKey, 0);
      return true;
    }

    final attempts = await _getInt(_attemptsKey) + 1;
    await _setInt(_attemptsKey, attempts);
    if (attempts >= maxAttempts) {
      final round = await _getInt(_lockoutRoundKey);
      final step = round.clamp(0, lockoutStepsSeconds.length - 1);
      final seconds = lockoutStepsSeconds[step];
      await _setInt(_lockoutUntilKey,
          DateTime.now().millisecondsSinceEpoch + seconds * 1000);
      await _setInt(_lockoutRoundKey, round + 1);
      await _setInt(_attemptsKey, 0);
    }
    return false;
  }
}
