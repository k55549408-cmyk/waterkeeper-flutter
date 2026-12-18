import 'package:audioplayers/audioplayers.dart';
import 'local_store_service.dart';

/// أصوات التطبيق: نقرة ناعمة لكل الأزرار + نغمة فرح عند نجاح كود التجديد.
///
/// - كل الاستدعاءات "أطلق وانسَ" ومغلّفة بـ try/catch: أي مشكلة بالصوت
///   (جهاز بلا مخرج صوت، ملف ناقص...) ما بتأثر على التطبيق إطلاقًا.
/// - الصوت بيمزج مع الموسيقى الشغّالة بدل ما يوقفها (mixWithOthers).
/// - المستخدم بيقدر يطفيها من الإعدادات؛ الحالة محفوظة على الجهاز.
class SoundService {
  SoundService._();
  static final SoundService instance = SoundService._();

  static const _clickAsset = 'images/click_soft.wav';
  static const _joyAsset = 'images/success_joy.wav';
  static const _unlockAsset = 'images/unlock_lock.wav';

  bool _enabled = true;
  bool _ready = false;
  AudioPlayer? _click;
  AudioPlayer? _joy;
  AudioPlayer? _unlock;

  bool get enabled => _enabled;

  Future<void> init() async {
    if (_ready) return;
    _ready = true;
    try {
      _enabled = await LocalStoreService.instance
          .getBool(StorageKeys.soundsEnabled, fallback: true);
    } catch (_) {}
    try {
      await AudioPlayer.global.setAudioContext(
        AudioContextConfig(focus: AudioContextConfigFocus.mixWithOthers).build(),
      );
    } catch (_) {}
    try {
      _click = AudioPlayer();
      await _click!.setPlayerMode(PlayerMode.lowLatency);
      _joy = AudioPlayer();
      _unlock = AudioPlayer();
    } catch (_) {}
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    try {
      await LocalStoreService.instance
          .setBool(StorageKeys.soundsEnabled, value);
    } catch (_) {}
  }

  /// نقرة ناعمة قصيرة للأزرار.
  void click() {
    if (!_enabled) return;
    try {
      _click?.play(AssetSource(_clickAsset), volume: 0.55).catchError((_) {});
    } catch (_) {}
  }

  /// نغمة فرح (حوالي ثانيتين) لنجاح تجديد الاشتراك.
  void joy() {
    if (!_enabled) return;
    try {
      _joy?.play(AssetSource(_joyAsset), volume: 0.9).catchError((_) {});
    } catch (_) {}
  }

  /// صوت فتح القفل (حوالي ثانيتين): لحظة ما القفل الصغير ينفتح بشاشة التفعيل.
  void unlock() {
    if (!_enabled) return;
    try {
      _unlock?.play(AssetSource(_unlockAsset), volume: 0.9).catchError((_) {});
    } catch (_) {}
  }
}
