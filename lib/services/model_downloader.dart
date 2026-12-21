import 'package:background_downloader/background_downloader.dart' as bd;

enum ModelDlStatus { running, paused, complete, failed, canceled }

class ModelDlEvent {
  final ModelDlStatus? status;
  final double? progress; // 0..1
  const ModelDlEvent({this.status, this.progress});
}

/// تنزيل ملف المساعد بمدير تنزيل أصلي (WorkManager): بيكمل لحاله حتى لو انسحب
/// التطبيق من قائمة التطبيقات الأخيرة، وإشعار التقدّم فيه إيقاف مؤقت/استئناف
/// وإلغاء. كل التعامل مع مكتبة background_downloader محصور بهالملف.
class ModelDownloader {
  ModelDownloader._();

  static const taskId = 'assistant_model';
  static bool _started = false;
  static void Function(ModelDlEvent)? _onEvent;

  static ModelDlStatus? _map(bd.TaskStatus s) {
    switch (s) {
      case bd.TaskStatus.enqueued:
      case bd.TaskStatus.running:
      case bd.TaskStatus.waitingToRetry:
        return ModelDlStatus.running;
      case bd.TaskStatus.paused:
        return ModelDlStatus.paused;
      case bd.TaskStatus.complete:
        return ModelDlStatus.complete;
      case bd.TaskStatus.canceled:
        return ModelDlStatus.canceled;
      case bd.TaskStatus.failed:
      case bd.TaskStatus.notFound:
        return ModelDlStatus.failed;
      default:
        return null;
    }
  }

  /// بيفعّل المتابعة (مرة وحدة) ويضبط الإشعار. [onEvent] بينادى بكل تغيّر.
  static Future<void> start(void Function(ModelDlEvent) onEvent) async {
    _onEvent = onEvent;
    if (_started) return;
    _started = true;
    final d = bd.FileDownloader();
    try {
      await d.configure(globalConfig: [
        (
          bd.Config.localize,
          {
            'Cancel': 'إلغاء',
            'Pause': 'إيقاف مؤقت',
            'Resume': 'استئناف',
          }
        ),
      ]);
    } catch (_) {}
    d.configureNotification(
      running: const bd.TaskNotification(
          'تنزيل المساعد الذكي', 'التقدّم: {progress}'),
      paused: const bd.TaskNotification(
          'تنزيل المساعد الذكي', 'متوقف مؤقتًا'),
      complete: const bd.TaskNotification(
          'المساعد الذكي', 'اكتمل التنزيل'),
      error: const bd.TaskNotification(
          'المساعد الذكي', 'توقف التنزيل'),
      progressBar: true,
    );
    d.updates.listen((u) {
      if (u.task.taskId != taskId) return;
      if (u is bd.TaskStatusUpdate) {
        final s = _map(u.status);
        if (s != null) _onEvent?.call(ModelDlEvent(status: s));
      } else if (u is bd.TaskProgressUpdate) {
        if (u.progress >= 0 && u.progress <= 1) {
          _onEvent?.call(ModelDlEvent(progress: u.progress));
        }
      }
    });
    await d.start();
  }

  /// إذن الإشعارات (أندرويد 13+). لو رفضه التاجر التنزيل بيكمّل عادي بس بدون
  /// إشعار.
  static Future<void> askNotificationPermission() async {
    try {
      final p = bd.FileDownloader().permissions;
      final s = await p.status(bd.PermissionType.notifications);
      if (s != bd.PermissionStatus.granted) {
        await p.request(bd.PermissionType.notifications);
      }
    } catch (_) {}
  }

  static Future<bool> enqueue({
    required String url,
    required String directory,
    required String filename,
  }) {
    return bd.FileDownloader().enqueue(bd.DownloadTask(
      taskId: taskId,
      url: url,
      filename: filename,
      directory: directory,
      baseDirectory: bd.BaseDirectory.applicationSupport,
      updates: bd.Updates.statusAndProgress,
      retries: 5,
      allowPause: true,
      displayName: 'المساعد الذكي',
    ));
  }

  /// آخر حالة محفوظة للتنزيل (بتضل حتى لو انسكّر التطبيق وانفتح من جديد).
  static Future<ModelDlEvent?> snapshot() async {
    final rec = await bd.FileDownloader().database.recordForId(taskId);
    if (rec == null) return null;
    return ModelDlEvent(status: _map(rec.status), progress: rec.progress);
  }

  /// مسار الملف المنزّل (لو اختلف عن المتوقع).
  static Future<String?> filePath() async {
    final rec = await bd.FileDownloader().database.recordForId(taskId);
    if (rec == null) return null;
    return rec.task.filePath();
  }

  static Future<void> pause() async {
    final rec = await bd.FileDownloader().database.recordForId(taskId);
    final t = rec?.task;
    if (t is bd.DownloadTask) await bd.FileDownloader().pause(t);
  }

  static Future<void> resume() async {
    final rec = await bd.FileDownloader().database.recordForId(taskId);
    final t = rec?.task;
    if (t is bd.DownloadTask) await bd.FileDownloader().resume(t);
  }

  static Future<void> cancel() async {
    await bd.FileDownloader().cancelTasksWithIds([taskId]);
  }
}
