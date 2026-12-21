import 'package:flutter_foreground_task/flutter_foreground_task.dart';

/// خدمة أندرويد أمامية (مع إشعار) بتخلّي التطبيق حيّ أثناء تنزيل المساعد، حتى
/// لو التاجر طلع من التطبيق أو قفل الشاشة. التنزيل نفسه بيضل بـ LlmService؛
/// هالخدمة بس بتمنع النظام من إيقاف التطبيق وبتعرض التقدّم بالإشعار.
class BackgroundDownload {
  BackgroundDownload._();

  static bool _inited = false;

  /// لازم يتنادى مرة وحدة بـ main() قبل runApp.
  static void initPort() {
    try {
      FlutterForegroundTask.initCommunicationPort();
    } catch (_) {}
  }

  static void _init() {
    if (_inited) return;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'assistant_download',
        channelName: 'تنزيل المساعد',
        channelDescription: 'تقدّم تنزيل المساعد الذكي',
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(30000),
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
    _inited = true;
  }

  /// إذن الإشعارات (أندرويد 13+). لو رفضه التاجر التنزيل بيكمّل عادي، بس
  /// الإشعار ما بيظهر.
  static Future<void> askNotificationPermission() async {
    try {
      final p = await FlutterForegroundTask.checkNotificationPermission();
      if (p != NotificationPermission.granted) {
        await FlutterForegroundTask.requestNotificationPermission();
      }
    } catch (_) {}
  }

  static Future<void> start() async {
    try {
      _init();
      if (await FlutterForegroundTask.isRunningService) return;
      await FlutterForegroundTask.startService(
        serviceId: 7410,
        notificationTitle: 'تنزيل المساعد الذكي',
        notificationText: 'جاري التنزيل…',
        callback: bgDownloadCallback,
      );
    } catch (_) {}
  }

  static Future<void> update(String text) async {
    try {
      if (!await FlutterForegroundTask.isRunningService) return;
      await FlutterForegroundTask.updateService(notificationText: text);
    } catch (_) {}
  }

  static Future<void> stop() async {
    try {
      if (await FlutterForegroundTask.isRunningService) {
        await FlutterForegroundTask.stopService();
      }
    } catch (_) {}
  }
}

/// معالج فاضي: ما منحتاج شغل بعزلة الخدمة، بس المكتبة بتطلب callback.
class _IdleHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}

@pragma('vm:entry-point')
void bgDownloadCallback() {
  FlutterForegroundTask.setTaskHandler(_IdleHandler());
}
