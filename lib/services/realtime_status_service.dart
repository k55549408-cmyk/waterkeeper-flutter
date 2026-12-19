import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'firestore_service.dart';
import 'local_store_service.dart';
import 'subscription_service.dart';
import 'nav_service.dart';
import 'issues_watcher_service.dart';
import '../models/device.dart';
import '../screens/blocked_screen.dart';
import '../screens/expiry_screen.dart';
import '../main.dart';

/// يعادل مستمع onSnapshot (applyRealtimeDeviceSnapshot) بالـ PWA الأصلي: يراقب
/// مستند الجهاز على Firestore بشكل مستمر بعد الوصول للشاشة الرئيسية، ويتصرف
/// فورًا (بدون انتظار إعادة فتح التطبيق) عند حظر/فك حظر/انتهاء/تفعيل/حذف نهائي
/// يصدر من لوحة تحكم المطوّر.
class RealtimeStatusService {
  RealtimeStatusService._();
  static final RealtimeStatusService instance = RealtimeStatusService._();

  final _local = LocalStoreService.instance;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _sub;
  bool _isFirstSnapshot = true;

  /// يحدّث بها الودجت المعروضة (شارة التوثيق + عدّاد الأيام) بدون الحاجة لتنقّل
  /// كامل بين الشاشات — يعادل استدعاء updateVerifiedBadge()/updateExpiryCountdown()
  /// الصامت بالـ PWA عند كل تحديث.
  final ValueNotifier<int> statusTick = ValueNotifier<int>(0);

  /// يبدأ الاستماع مرة واحدة فقط — يعادل استدعاء startBackgroundStatusCheck()
  /// من داخل showClosureWarning (أي فقط بعد الوصول فعليًا للشاشة الرئيسية).
  Future<void> start() async {
    if (_sub != null) return; // يشتغل مرة وحدة بس
    _isFirstSnapshot = true;
    final deviceId = await SubscriptionService.instance.getAccountKey();
    _sub = FirestoreService.instance.watchDevice(deviceId).listen(
      _onSnapshot,
      onError: (_) {
        // فشل اتصال بالمستمع نفسه — نتجاهل، القيم المحلية تبقى معتمدة كما هي.
      },
    );
  }

  Future<void> _onSnapshot(DocumentSnapshot<Map<String, dynamic>> snap) async {
    final isFirst = _isFirstSnapshot;
    _isFirstSnapshot = false;
    final fromCache = snap.metadata.isFromCache;

    if (!snap.exists) {
      // غياب مؤكد من السيرفر (مش كاش) لجهاز كان مسجّل فعليًا = حذف نهائي من
      // لوحة الأدمن: تصفير محلي كامل وإعادة تشغيل. جهاز جديد لسا ما تسجّل
      // (deviceRegistered=false) أو رد من الكاش بنتجاهله زي قبل.
      if (!fromCache && await _local.getBool(StorageKeys.deviceRegistered)) {
        await _local.resetKeepingDeviceIdentity();
        _restartApp();
      }
      return;
    }

    // شبكة أمان ثانية لبريد الحساب: لو المستند (من السيرفر) ناقصه البريد أو
    // مختلف عن حساب جوجل الحالي، منكتبه فورًا بدون انتظار إعادة تشغيل
    // التطبيق. ما بيعمل حلقة: بعد الكتابة بيصير مطابق فبيوقف.
    if (!fromCache) {
      SubscriptionService.instance.syncEmailToAccountDoc(snap.id, snap.data());
    }

    final status = DeviceStatus.fromMap(snap.id, snap.data()!);

    if (!fromCache) {
      await _local.setBool(StorageKeys.deviceRegistered, true);
    }

    if (status.deleted) {
      // نفس القاعدة: ما منصفّر بناءً على نسخة كاش قديمة — بس بتأكيد السيرفر.
      if (fromCache) return;
      await _local.resetKeepingDeviceIdentity();
      _restartApp();
      return;
    }

    final wasBlockedBefore = await _local.getBool(StorageKeys.blocked);
    final wasExpiredBefore = await SubscriptionService.instance.isExpired();

    if (!fromCache) {
      await SubscriptionService.instance
          .reconcileRenewalSerial(status.deviceId, status.renewalSerial);
    }
    if (status.activeUntil != null) {
      await _local.setString(StorageKeys.expiryDate, status.activeUntil!);
    } else {
      // ⚠️ نفس التصليح يلي بـ subscription_service.dart: active_until:
      // null صراحة (زر "إيقاف" من لوحة الأدمن) كان يُتجاهل هون كمان،
      // فيضل تاريخ الانتهاء المحلي القديم فعّال وكأنه ما صار شي.
      await SubscriptionService.instance.clearExpiry();
    }
    await _local.setBool(StorageKeys.blocked, status.blocked);
    await _local.setBool(StorageKeys.verified, status.verified);
    // نفس آلية verified/blocked: نحدّث حالة الرقم الفريد فورًا (granted/
    // revoked/denied/pending) حتى تبويب "الرقم الفريد" وشاشة الهوية عند
    // صاحب المتجر ينعكس عليهم القفل أو الاستعادة بدون إعادة فتح التطبيق.
    // طلب لسا ما وصل السيرفر: ما منكتب فوقه بقيمة السيرفر القديمة، وبنعيد
    // إرساله (لو السيرفر مؤكّد، مش كاش).
    final unsentReq =
        await SubscriptionService.instance.hasUnsentUniqueCodeRequest();
    if (status.uniqueCodeRequest != null && !unsentReq) {
      await _local.setString(StorageKeys.uniqueCodeRequest, status.uniqueCodeRequest!);
    }
    if (unsentReq && !fromCache) {
      SubscriptionService.instance.flushUnsentUniqueCodeRequest();
    }

    // رد من الكاش أو أول رد بعد فتح التطبيق: نحدّث القيم بصمت فقط، بدون أي
    // تنقّل فوري — تفاديًا لطرد المستخدم من شاشته الحالية بسبب كاش قديم أو
    // تأكيد عادي لحالة معروفة أصلًا.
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
      // فك الحظر لا يعني تفعيلًا تلقائيًا — يعيد العميل لشاشة التجديد لو ما زال
      // الاشتراك منتهيًا، أو للرئيسية لو صار مفعّلًا بنفس اللحظة.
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
    // تغيّر التوثيق وحده (بدون حظر/انتهاء) لا يستدعي أي تنقّل — الشارة
    // تحدّثت بالفعل أعلاه عبر statusTick.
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
    IssuesWatcher.instance.stop();
    // runApp() هون كان وهمي بالكامل: Flutter ما كان فعليًا يعيد بناء بوابة
    // الإقلاع من الصفر (نفس نوع الشجرة بالضبط) — restartWaterkeeperApp()
    // (بملف main.dart) بيصفّر نفس حالة البوابة الحيّة مباشرة، مضمون 100%.
    restartWaterkeeperApp();
  }

  void stop() {
    _sub?.cancel();
    _sub = null;
  }
}
