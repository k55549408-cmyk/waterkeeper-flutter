import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'local_store_service.dart';

/// إخفاء أزرار التنقل السفلية لنظام أندرويد (رجوع / رئيسية / آخر التطبيقات)
/// حتى تنعرض الشاشات كاملة. شريط الحالة (الساعة والبطارية) بيضل ظاهر.
///
/// - بيتحكم فيه خيار بالإعدادات (الافتراضي: مخفية)، وحالته خاصة بالجهاز.
/// - أندرويد بيرجّع الأزرار مؤقتًا لما المستخدم يسحب من أسفل الشاشة أو يظهر
///   الكيبورد/حوار: بنعيد إخفاءها تلقائيًا بعد ثانيتين، وكمان لما يرجع
///   التطبيق للواجهة.
/// - أي فشل (منصة ما بتدعم، إلخ) بيتجاهل بصمت ولا بيأثر على التطبيق.
class SystemUiService with WidgetsBindingObserver {
  SystemUiService._();
  static final SystemUiService instance = SystemUiService._();

  bool _hide = true;
  bool _ready = false;

  bool get hidden => _hide;

  Future<void> init() async {
    if (_ready) return;
    _ready = true;
    try {
      _hide = await LocalStoreService.instance
          .getBool(StorageKeys.hideNavBar, fallback: true);
    } catch (_) {}
    try {
      WidgetsBinding.instance.addObserver(this);
      SystemChrome.setSystemUIChangeCallback(_onSystemUiChange);
    } catch (_) {}
    await apply();
  }

  Future<void> apply() async {
    try {
      if (_hide) {
        // immersiveSticky: اللمس العادي ما بيرجّع الأزرار (قبل كان بوضع manual
        // وعلى بعض الأجهزة كل لمسة بتظهّرها وبتختفي لحالها)؛ بتظهر بس بسحبة
        // من حافة الشاشة وبتختفي لحالها.
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      } else {
        await SystemChrome.setEnabledSystemUIMode(
          SystemUiMode.manual,
          overlays: SystemUiOverlay.values,
        );
      }
    } catch (_) {}
  }

  Future<void> setHidden(bool value) async {
    _hide = value;
    try {
      await LocalStoreService.instance.setBool(StorageKeys.hideNavBar, value);
    } catch (_) {}
    await apply();
  }

  Future<void> _onSystemUiChange(bool overlaysVisible) async {
    // ظهرت الأزرار مؤقتًا (سحب من الأسفل...): نعيد إخفاءها بعد مهلة قصيرة
    // حتى يلحق المستخدم يستعملها.
    if (!_hide || !overlaysVisible) return;
    await Future<void>.delayed(const Duration(seconds: 2));
    if (_hide) await apply();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _hide) apply();
  }
}
