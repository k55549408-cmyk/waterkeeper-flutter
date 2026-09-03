import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'firestore_service.dart';
import 'local_store_service.dart';
import 'subscription_service.dart';
import 'nav_service.dart';
import '../models/device.dart';
import '../screens/blocked_screen.dart';
import '../screens/expiry_screen.dart';
import '../main.dart';

class RealtimeStatusService {
  RealtimeStatusService._();
  static final RealtimeStatusService instance = RealtimeStatusService._();

  final _local = LocalStoreService.instance;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;
  bool _isFirstSnapshot = true;

  final ValueNotifier<int> statusTick = ValueNotifier<int>(0);

  Future<void> start() async {
    if (_sub != null) return;
    _isFirstSnapshot = true;
    final deviceId = await SubscriptionService.instance.getDeviceId();
    _sub = FirestoreService.instance.watchDevice(deviceId).listen(
      _onSnapshot,
      onError: (_) {},
    );
  }

  Future<void> _onSnapshot(DocumentSnapshot<Map<String, dynamic>> snap) async {
    final isFirst = _isFirstSnapshot;
    _isFirstSnapshot = false;
    final fromCache = snap.metadata.isFromCache;

    if (!snap.exists) return;

    final status = DeviceStatus.fromMap(snap.id, snap.data()!);

    if (!fromCache) {
      await _local.setBool(StorageKeys.deviceRegistered, true);
    }

    if (status.deleted) {
      await _local.resetKeepingDeviceIdentity();
      _restartApp();
      return;
    }

    final wasBlockedBefore = await _local.getBool(StorageKeys.blocked);
    final wasExpiredBefore = await SubscriptionService.instance.isExpired();

    if (status.activeUntil != null) {
      await _local.setString(StorageKeys.expiryDate, status.activeUntil!);
    }
    await _local.setBool(StorageKeys.blocked, status.blocked);
    await _local.setBool(StorageKeys.verified, status.verified);

    if (fromCache || isFirst) {
      statusTick.value++;
      return;
    }

    final isExpiredNow = await SubscriptionService.instance.isExpired();
    statusTick.value++;

    if (!wasBlockedBefore && status.blocked) {
      _pushFullScreen(const BlockedScreen());
      return;
    }
    if (wasBlockedBefore && !status.blocked) {
      if (isExpiredNow) {
        _pushFullScreen(ExpiryScreen(onActivated: _goHome));
      } else {
        _goHome();
      }
      return;
    }
    if (!wasExpiredBefore && isExpiredNow) {
      _pushFullScreen(ExpiryScreen(onActivated: _goHome));
      return;
    }
    if (wasExpiredBefore && !isExpiredNow) {
      _goHome();
      return;
    }
  }

  void _pushFullScreen(Widget screen) {
    final nav = NavService.key.currentState;
    if (nav == null) return;
    nav.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => screen),
      (route) => route.isFirst,
    );
  }

  void _goHome() {
    final nav = NavService.key.currentState;
    if (nav == null) return;
    nav.popUntil((route) => route.isFirst);
  }

  void _restartApp() {
    stop();
    runApp(const WaterkeeperApp());
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
  }
}
