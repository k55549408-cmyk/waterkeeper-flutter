import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:local_auth/local_auth.dart';
import '../services/pin_service.dart';
import '../services/subscription_service.dart';
import '../services/store_directory_service.dart';
import '../services/local_store_service.dart';
import '../screens/digital_identity_screen.dart';
import '../theme.dart';
import '../app_version.dart';

/// نافذة الدليل: تبويبان (دليل استخدام شامل / البصمة)، تُفتح من زر "؟"
/// بالشاشة الرئيسية.
class AppGuideOverlay extends StatefulWidget {
  const AppGuideOverlay({super.key});

  @override
  State<AppGuideOverlay> createState() => _AppGuideOverlayState();
}

class _AppGuideOverlayState extends State<AppGuideOverlay>
    with SingleTickerProviderStateMixin {
  late final TabController _tab = TabController(length: 3, vsync: this);

  @override
  void dispose() {
    _tab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.panel2,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * .78,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 4, 0),
              child: Row(
                children: [
                  Expanded(
                    child: TabBar(
                      controller: _tab,
                      labelColor: AppColors.goldBright,
                      unselectedLabelColor: AppColors.sage,
                      indicatorColor: AppColors.goldBright,
                      tabs: const [
                        Tab(text: 'الدليل'),
                        Tab(text: 'البصمة'),
                        Tab(text: 'الرقم الفريد'),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: AppColors.sage),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(color: Colors.white12, height: 1),
            Expanded(
              child: TabBarView(
                controller: _tab,
                children: const [
                  _GuideTab(),
                  _BiometricTab(),
                  _UniqueCodeTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------- تبويب الدليل ----------------
class _GuideSection {
  final String title;
  final IconData icon;
  final List<String> points;
  const _GuideSection(this.title, this.icon, this.points);
}

class _GuideTab extends StatelessWidget {
  const _GuideTab();

  static const _sections = [
    _GuideSection('الشاشة الرئيسية', Icons.home_outlined, [
      'قطرة الماء بالأعلى: شعار التطبيق، للعرض فقط.',
      'اسم المتجر وجانبه شارة توثيق ذهبية: تظهر الشارة فقط إذا كان الاشتراك مفعّلًا ومُوثّقًا من المتجر — الضغط على قلم التعديل بجانب الاسم يفتح شاشة تغيير الاسم (متاح مرتين كحد أقصى).',
      'باقي X يومًا: يعرض عدد أيام الاشتراك المتبقية، ويتحول للون الأحمر عند اقتراب الانتهاء (3 أيام أو أقل).',
      'أيقونة (؟): تفتح هذه النافذة (الدليل).',
      'أيقونة الرسالة: تفتح نافذة "الإبلاغ عن مشكلة" لإرسال ملاحظة أو مشكلة للمتجر مباشرة.',
      'المربعات الأربعة (الزبون، المنتجات، سجل المبيعات، الديون): تفتح كل شاشة من شاشات التطبيق الرئيسية.',
      'زر "نسخة احتياطية": يفتح نافذة تصدير بياناتك لملف أو استيراد نسخة محفوظة سابقًا.',
      'زر "الملخص": يفتح ملخصًا لمجموع المبيعات والديون الجديدة، مع إمكانية التبديل بين اليوم والأسبوع والشهر.',
    ]),
    _GuideSection('المنتجات', Icons.inventory_2_outlined, [
      'زر الإضافة (+): يفتح نافذة إضافة منتج جديد.',
      'شرط الحفظ: يجب إضافة نوع واحد على الأقل لكل منتج، وتحديد سعره الخاص. زر "+ إضافة نوع" يضيف نوعًا جديدًا للمنتج (مثلًا: حجم أو لون مختلف).',
      'أيقونتا + و− بجانب كل نوع: لزيادة أو إنقاص الكمية المتوفرة منه.',
      'أيقونة الحذف بجانب كل نوع: تحذف هذا النوع من المنتج.',
      'قائمة "ترتيب": تفرز المنتجات حسب الاسم، السعر (الأقل/الأعلى)، أو الأكثر طلبًا.',
      'خانة البحث: تفلتر المنتجات المعروضة فورًا أثناء الكتابة.',
    ]),
    _GuideSection('الزبون', Icons.storefront_outlined, [
      'اختيار المنتجات والكمية يضيفها لقائمة الزبون (السلة) بالأسفل.',
      'أيقونة الحذف بجانب أي عنصر بالسلة: تزيله من القائمة.',
      'زر "سعر المشتريات": يحسب المجموع الكلي لكل ما بالسلة.',
      'زر "تم الدفع": يسجّل العملية كفاتورة مكتملة الدفع في سجل المبيعات. شرطه: يجب أن تحتوي القائمة على منتج واحد على الأقل.',
      'زر "دين": يسجّل قيمة العملية كدين على اسم الزبون بدل الدفع الفوري، وتظهر لاحقًا في شاشة الديون. له نفس شرط زر "تم الدفع".',
    ]),
    _GuideSection('الديون', Icons.checklist_outlined, [
      'زر "+ إضافة دين": يسجّل دينًا جديدًا. شرطه: كتابة اسم الزبون وإدخال مبلغ أكبر من صفر.',
      'أيقونة الحذف بجانب أي غرض مرتبط بالدين: تحذف هذا الغرض من قائمة الدين.',
      'الضغط على أي دين مسجّل يفتح نافذة "تعديل / تسديد الدين" لعرض الأغراض المرتبطة والمبلغ المتبقي.',
      'زر "تطبيق" داخل نافذة التعديل: يحفظ التسديد الكامل أو الجزئي الذي أدخلته.',
    ]),
    _GuideSection('سجل المبيعات', Icons.receipt_long_outlined, [
      'يعرض كل الفواتير المسجّلة سابقًا بتاريخها وتفاصيلها وسعرها النهائي.',
      'زر "حذف الفاتورة": يحذف فاتورة معينة نهائيًا من السجل.',
    ]),
    _GuideSection('نسخة احتياطية', Icons.backup_outlined, [
      'زر "تنزيل نسخة احتياطية": يحفظ نسخة من كل بياناتك (منتجات، مبيعات، ديون) في ملف على جهازك.',
      'زر "استيراد من ملف": يستعيد بيانات من نسخة احتياطية محفوظة مسبقًا. تنبيه: هذا الإجراء يستبدل بياناتك الحالية بالكامل، ويطلب تأكيدًا صريحًا قبل التنفيذ لأنه لا يمكن التراجع عنه.',
    ]),
    _GuideSection('الإبلاغ عن مشكلة', Icons.chat_bubble_outline, [
      'اكتب مشكلتك أو ملاحظتك وأرسلها مباشرة للمتجر.',
      'زر "عرض رسائلي وردود المتجر": يعرض المحادثة السابقة وأي ردود وصلتك.',
      'قد تكون إمكانية الإرسال موقوفة مؤقتًا من قبل المتجر لبعض الحسابات؛ في هذه الحالة تظهر رسالة توضيحية بدل نافذة الإرسال.',
    ]),
    _GuideSection('تعديل الاسم', Icons.edit_outlined, [
      'يمكن تغيير اسم المتجر من هنا مرتين كحد أقصى فقط. بعد الوصول لهذا الحد، يظهر تنبيه بأن التعديل لم يعد متاحًا ويُعطَّل زر "حفظ".',
    ]),
    _GuideSection('تجديد الاشتراك', Icons.vpn_key_outlined, [
      'عند انتهاء الاشتراك تظهر شاشة تطلب رمز التجديد.',
      'إدخال رمز خاطئ عدة مرات متتالية يؤدي لقفل مؤقت يزداد تدريجيًا كإجراء حماية.',
      'أثناء إرسال الرمز يُعطَّل زر "تجديد" مؤقتًا لمنع أي ضغط مكرر قد يمدّد الاشتراك أكثر من مرة بالخطأ.',
    ]),
  ];

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ..._sections.map((s) => Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                leading: Icon(s.icon, color: AppColors.goldBright, size: 20),
                title: Text(s.title,
                    style: const TextStyle(color: AppColors.ivory, fontWeight: FontWeight.w700)),
                iconColor: AppColors.goldBright,
                collapsedIconColor: AppColors.sage,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 12, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: s.points
                          .map((p) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.only(top: 3, left: 6),
                                      child: Icon(Icons.circle, size: 5, color: AppColors.sage),
                                    ),
                                    Expanded(
                                      child: Text(p,
                                          style: const TextStyle(
                                              color: AppColors.sage, fontSize: 13, height: 1.5)),
                                    ),
                                  ],
                                ),
                              ))
                          .toList(),
                    ),
                  ),
                ],
              ),
            )),
        const SizedBox(height: 16),
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.panel,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: AppColors.goldBright.withOpacity(.5)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform.translate(
                  offset: const Offset(0, -2),
                  child: const Icon(Icons.verified_outlined, size: 13, color: AppColors.goldBright),
                ),
                const SizedBox(width: 6),
                Text(
                  'الإصدار $kAppVersionName ($kAppBuildNumber)',
                  style: const TextStyle(
                      color: AppColors.goldBright, fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------- تبويب البصمة ----------------
class _BiometricTab extends StatefulWidget {
  const _BiometricTab();

  @override
  State<_BiometricTab> createState() => _BiometricTabState();
}

class _BiometricTabState extends State<_BiometricTab> {
  bool _available = false;
  bool _enabled = false;
  bool _loading = true;
  String? _error;
  final _localAuth = LocalAuthentication();

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    bool available = false;
    try {
      available = await _localAuth.canCheckBiometrics;
    } catch (_) {}
    final enabled = await PinService.instance.isBiometricEnabled();
    setState(() {
      _available = available;
      _enabled = enabled;
      _loading = false;
    });
  }

  /// يحوّل كود الخطأ التقني إلى رسالة عربية مفهومة، بدل ما نعرض للعميل نص
  /// الاستثناء الخام (PlatformException(...)).
  String _friendlyError(Object e) {
    if (e is PlatformException) {
      switch (e.code) {
        case 'NotAvailable':
          return 'البصمة غير متاحة على هذا الجهاز حاليًا.';
        case 'NotEnrolled':
          return 'ما في بصمة مسجّلة على الجهاز — سجّل بصمة من إعدادات الجهاز أولاً.';
        case 'LockedOut':
          return 'محاولات كثيرة خاطئة بالبصمة — انتظر قليلًا وحاول مجددًا.';
        case 'PermanentlyLockedOut':
          return 'تم قفل البصمة نهائيًا لكثرة المحاولات — افتح الجهاز بكلمة المرور لإعادة تفعيلها من إعدادات الجهاز.';
        case 'PasscodeNotSet':
          return 'يجب ضبط قفل شاشة على الجهاز أولاً (نمط أو رمز أو بصمة) قبل تفعيل هذه الميزة.';
        default:
          return 'تعذّر تفعيل البصمة — تأكد من إعدادات البصمة بالجهاز وحاول مرة أخرى.\n(كود تقني: ${e.code})';
      }
    }
    return 'تعذّر تفعيل البصمة — حاول مرة أخرى.\n($e)';
  }

  Future<void> _enable() async {
    setState(() => _error = null);
    try {
      final ok = await _localAuth.authenticate(
        localizedReason: 'تفعيل الدخول بالبصمة إلى المتجر الافتراضي',
      );
      if (ok) {
        await PinService.instance.setBiometricEnabled(true);
        setState(() => _enabled = true);
      }
    } catch (e) {
      // كانت الأخطاء تُبلع بصمت هون، فكان الزر يبين وكأنه "ما بيتفاعل".
      // منعرض رسالة عربية واضحة داخل نفس التبويب (مو عبر SnackBar) لأن
      // ScaffoldMessenger بيربط بالـ Scaffold يلي تحت النافذة المنبثقة، فكان
      // التنبيه يظهر خلف النافذة بدل فوقها.
      if (mounted) {
        setState(() => _error = _friendlyError(e));
      }
    }
  }

  Future<void> _disable() async {
    await PinService.instance.setBiometricEnabled(false);
    setState(() => _enabled = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.fingerprint, size: 48, color: AppColors.goldBright),
          const SizedBox(height: 14),
          Text(
            _enabled ? 'الدخول بالبصمة مفعّل' : 'الدخول بالبصمة غير مفعّل',
            style: const TextStyle(color: AppColors.ivory, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          if (!_available)
            const Text('جهازك لا يدعم البصمة أو لم تُفعَّل من إعدادات النظام.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.sage, fontSize: 12)),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppColors.danger, fontSize: 12)),
            ),
          const SizedBox(height: 20),
          if (_available)
            ElevatedButton(
              onPressed: _enabled ? _disable : _enable,
              style: ElevatedButton.styleFrom(
                backgroundColor: _enabled ? AppColors.danger : AppColors.goldBright,
                foregroundColor: _enabled ? AppColors.ivory : const Color(0xFF1B1206),
              ),
              child: Text(_enabled ? 'تعطيل البصمة' : 'تفعيل البصمة'),
            ),
        ],
      ),
    );
  }
}

// ---------------- تبويب الرقم الفريد ----------------
class _UniqueCodeTab extends StatefulWidget {
  const _UniqueCodeTab();

  @override
  State<_UniqueCodeTab> createState() => _UniqueCodeTabState();
}

class _UniqueCodeTabState extends State<_UniqueCodeTab> {
  bool _loading = true;
  bool _requesting = false;
  String? _status; // null / pending / granted / denied
  String? _code;
  bool _verified = false;
  bool _built = false;
  int _editCount = 0;
  String _name = '';
  String _email = '';
  String _whatsapp = '';
  String _instagram = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final status = await SubscriptionService.instance.getUniqueCodeRequestStatus();
    String? code;
    if (status == 'granted') {
      code = await StoreDirectoryService.instance.getOrCreateStoreCode();
    }
    final verified = await SubscriptionService.instance.shouldShowVerifiedBadge();
    final built = await LocalStoreService.instance.getBool(StorageKeys.identityBuilt);
    final editRaw = await LocalStoreService.instance.getString(StorageKeys.identityEditCount);
    final name = await LocalStoreService.instance.getString(StorageKeys.username) ?? '';
    final email = await LocalStoreService.instance.getString(StorageKeys.identityEmail) ?? '';
    final whatsapp = await LocalStoreService.instance.getString(StorageKeys.identityWhatsapp) ?? '';
    final instagram = await LocalStoreService.instance.getString(StorageKeys.identityInstagram) ?? '';
    if (mounted) setState(() {
      _status = status;
      _code = code;
      _verified = verified;
      _built = built;
      _editCount = int.tryParse(editRaw ?? '0') ?? 0;
      _name = name;
      _email = email;
      _whatsapp = whatsapp;
      _instagram = instagram;
      _loading = false;
    });
  }

  Future<void> _openIdentityScreen() async {
    final result = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => DigitalIdentityScreen(storeName: _name, storeCode: _code ?? ''),
    ));
    if (result == true) _load();
  }

  Future<void> _request() async {
    setState(() => _requesting = true);
    await SubscriptionService.instance.requestUniqueCode();
    if (mounted) setState(() {
      _status = 'pending';
      _requesting = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_status == 'granted' && _code != null && !_verified) {
      return _suspendedView();
    }
    if (_status == 'granted' && _code != null && _verified && _built) {
      return _identityBuiltView();
    }
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.confirmation_number_outlined, size: 48, color: AppColors.goldBright),
          const SizedBox(height: 14),
          const Text('الرقم الفريد لمتجرك',
              style: TextStyle(color: AppColors.ivory, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          const Text('رقم مميز يعرّف متجرك، يمكن منحه من قبل إدارة التطبيق.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.sage, fontSize: 12)),
          const SizedBox(height: 20),
          if (_status == 'granted' && _code != null) ...[
            Text(_code!,
                style: const TextStyle(
                    color: Color(0xFF6FCF97), fontWeight: FontWeight.w800, fontSize: 26)),
            if (_verified) ...[
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _openIdentityScreen,
                  icon: const Icon(Icons.badge_outlined),
                  label: const Text('بناء هوية متجري'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.goldBright,
                    foregroundColor: const Color(0xFF1B1206),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                ),
              ),
            ],
          ] else if (_status == 'denied')
            const Text('لم يتم منحك رقم فريد بموجب قرار من إدارة التطبيق',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600))
          else if (_status == 'pending')
            Column(
              children: [
                ElevatedButton(
                  onPressed: null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.goldBright.withOpacity(.4),
                    foregroundColor: const Color(0xFF1B1206),
                  ),
                  child: const Text('طلب رقمي الفريد'),
                ),
                const SizedBox(height: 10),
                const Text('تم إرسال طلبك، بانتظار اتخاذ قرار من الإدارة',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.sage, fontSize: 12)),
              ],
            )
          else
            ElevatedButton(
              onPressed: _requesting ? null : _request,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.goldBright,
                foregroundColor: const Color(0xFF1B1206),
              ),
              child: _requesting
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1B1206)))
                  : const Text('طلب رقمي الفريد'),
            ),
        ],
      ),
    );
  }

  Widget _suspendedView() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.lock_outline, size: 48, color: AppColors.danger),
          const SizedBox(height: 14),
          const Text('تم إيقاف الرقم الفريد والهوية الرقمية',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.ivory, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          const Text('تواصل مع المطور واطلب التوثيق',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _identityBuiltView() {
    final remaining = 2 - _editCount;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Text('هوية المتجر الرقمية', style: AppFonts.amiri(fontSize: 20)),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.panel2, AppColors.ink, Color(0xFF071C1F)],
              ),
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: AppColors.goldBright.withOpacity(.7), width: 1.1),
              boxShadow: [
                BoxShadow(color: AppColors.goldBright.withOpacity(.16), blurRadius: 26, spreadRadius: 1),
              ],
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Transform.translate(
                      offset: const Offset(0, -2),
                      child: const Icon(Icons.verified, color: AppColors.goldBright, size: 17),
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        _name,
                        style: AppFonts.tajawal(fontSize: 19, fontWeight: FontWeight.w700).copyWith(height: 1),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                if (_email.isNotEmpty || _whatsapp.isNotEmpty || _instagram.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Column(
                    children: [
                      if (_whatsapp.isNotEmpty) _infoRow(whatsappBrandSvg, _whatsapp),
                      if (_email.isNotEmpty) _infoRow(mailBrandSvg, _email),
                      if (_instagram.isNotEmpty) _infoRow(instagramBrandSvg, _instagram),
                    ],
                  ),
                ],
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(child: Divider(color: AppColors.goldBright.withOpacity(.3))),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Icon(Icons.diamond_outlined, color: AppColors.goldBright.withOpacity(.7), size: 13),
                    ),
                    Expanded(child: Divider(color: AppColors.goldBright.withOpacity(.3))),
                  ],
                ),
                const SizedBox(height: 16),
                Text('الرقم الفريد', style: AppFonts.tajawal(color: AppColors.sage, fontSize: 11)),
                const SizedBox(height: 4),
                Text(_code ?? '',
                    style: const TextStyle(
                        color: AppColors.goldBright, fontWeight: FontWeight.w800, fontSize: 26, letterSpacing: 4)),
              ],
            ),
          ),
          if (_editCount < 2) ...[
            const SizedBox(height: 20),
            Text(
              remaining == 1 ? 'متبقٍ لك تعديل واحد فقط على بيانات هويتك' : 'متبقٍ لك تعديلان على بيانات هويتك',
              textAlign: TextAlign.center,
              style: AppFonts.tajawal(color: AppColors.sage, fontSize: 12),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _openIdentityScreen,
                icon: const Icon(Icons.edit_outlined, color: AppColors.goldBright),
                label: const Text('تعديل بيانات هوية متجري', style: TextStyle(color: AppColors.goldBright)),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: AppColors.goldBright),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _showCustomerPreview,
              icon: const Icon(Icons.visibility_outlined, color: AppColors.goldBright),
              label: const Text('عرض بطاقة هويتي في تطبيق الزبون', style: TextStyle(color: AppColors.goldBright)),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppColors.goldBright),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showCustomerPreview() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        initialChildSize: 0.55,
        minChildSize: 0.35,
        maxChildSize: 0.85,
        expand: false,
        builder: (context, scrollController) => Container(
          decoration: const BoxDecoration(
            color: AppColors.bgGradientBottom,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: SingleChildScrollView(
            controller: scrollController,
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 18),
                  decoration: BoxDecoration(
                    color: AppColors.sage.withOpacity(.4),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Text('هيك بالضبط بيشوفك الزبون', style: AppFonts.amiri(fontSize: 18)),
                const SizedBox(height: 4),
                Text('معاينة بطاقة هويتك في تطبيق الزبون',
                    textAlign: TextAlign.center,
                    style: AppFonts.tajawal(color: AppColors.sage, fontSize: 12)),
                const SizedBox(height: 20),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppColors.panel,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.gold.withOpacity(.4)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              _name,
                              style: AppFonts.tajawal(fontSize: 18, fontWeight: FontWeight.w700).copyWith(height: 1),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Transform.translate(
                            offset: const Offset(0, -2),
                            child: const Icon(Icons.verified, color: AppColors.goldBright, size: 16),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text('متجر موثّق', style: AppFonts.tajawal(color: AppColors.sage, fontSize: 12)),
                      if (_whatsapp.isNotEmpty || _email.isNotEmpty || _instagram.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        if (_whatsapp.isNotEmpty) _infoRow(whatsappBrandSvg, _whatsapp),
                        if (_email.isNotEmpty) _infoRow(mailBrandSvg, _email),
                        if (_instagram.isNotEmpty) _infoRow(instagramBrandSvg, _instagram),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String iconSvg, String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: AppColors.goldBright.withOpacity(.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.goldBright.withOpacity(.25)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SvgPicture.string(iconSvg, width: 20, height: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text,
                  style: AppFonts.tajawal(fontSize: 12.5, color: AppColors.ivory),
                  overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    );
  }
}
