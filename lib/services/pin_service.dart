import 'dart:math';
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'local_store_service.dart';

class PinService {
  PinService._();
  static final PinService instance = PinService._();

  static const _maxAttempts = 5;
  static const _lockoutStepsSeconds = [30, 60, 120, 300, 600, 900];
  static const pinLength = 4;

  final _local = LocalStoreService.instance;

  String _hash(String pin) => sha256.convert(utf8.encode(pin)).toString();

  Future<bool> hasPin() async {
    final saved = await _local.getString(StorageKeys.pin);
    return saved != null && saved.isNotEmpty;
  }

  Future<void> setPin(String pin) async {
    await _local.setString(StorageKeys.pin, _hash(pin));
  }

  Future<bool> verifyPin(String pin) async {
    final saved = await _local.getString(StorageKeys.pin);
    return saved != null && saved == _hash(pin);
  }

  Future<int> _getInt(String key) async =>
      int.tryParse(await _local.getString(key) ?? '0') ?? 0;
  Future<void> _setInt(String key, int v) async =>
      _local.setString(key, v.toString());

  Future<int> getFailedAttempts() => _getInt('waterkeeper_pin_attempts_v1');
  Future<void> setFailedAttempts(int n) => _setInt('waterkeeper_pin_attempts_v1', n);
  Future<int> getLockoutUntil() => _getInt('waterkeeper_pin_lockout_until_v1');
  Future<void> setLockoutUntil(int ts) => _setInt('waterkeeper_pin_lockout_until_v1', ts);
  Future<int> getLockoutRound() => _getInt('waterkeeper_pin_lockout_round_v1');
  Future<void> setLockoutRound(int n) => _setInt('waterkeeper_pin_lockout_round_v1', n);

  Future<bool> isLockedOut() async {
    final until = await getLockoutUntil();
    return DateTime.now().millisecondsSinceEpoch < until;
  }

  /// يعيد null عند النجاح، أو PinCheckResult بالخطأ/مدة القفل.
  Future<PinCheckResult> attempt(String pin) async {
    if (await isLockedOut()) {
      final until = await getLockoutUntil();
      final remaining =
          ((until - DateTime.now().millisecondsSinceEpoch) / 1000).ceil();
      return PinCheckResult(success: false, lockoutSeconds: remaining);
    }
    final ok = await verifyPin(pin);
    if (ok) {
      await setFailedAttempts(0);
      await setLockoutRound(0);
      return PinCheckResult(success: true);
    }
    final attempts = await getFailedAttempts() + 1;
    await setFailedAttempts(attempts);
    final remaining = _maxAttempts - attempts;
    if (remaining <= 0) {
      final round = await getLockoutRound();
      final stepIndex = min(round, _lockoutStepsSeconds.length - 1);
      final duration = _lockoutStepsSeconds[stepIndex];
      await setLockoutUntil(
          DateTime.now().millisecondsSinceEpoch + duration * 1000);
      await setLockoutRound(round + 1);
      return PinCheckResult(success: false, lockoutSeconds: duration);
    }
    return PinCheckResult(success: false, remainingAttempts: remaining);
  }

  Future<bool> isBiometricEnabled() =>
      _local.getBool(StorageKeys.biometricEnabled);
  Future<void> setBiometricEnabled(bool v) =>
      _local.setBool(StorageKeys.biometricEnabled, v);
}

class PinCheckResult {
  final bool success;
  final int? remainingAttempts;
  final int? lockoutSeconds;
  PinCheckResult({required this.success, this.remainingAttempts, this.lockoutSeconds});
}
