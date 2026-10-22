import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../main.dart';
import '../app_version.dart';
import '../services/pin_service.dart';
import '../services/auth_service.dart';
import '../services/realtime_status_service.dart';
import '../services/subscription_service.dart';
import '../services/store_directory_service.dart';
import '../services/local_store_service.dart';
import '../services/sound_service.dart';
import 'change_pin_dialog.dart';
import '../screens/digital_identity_screen.dart';
import '../theme.dart';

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
                        // ⚠️ تصليح: كان النص "إعدادات التطبيق" الطويل بينقص
                        // من بدايته (بيبيّن "ادات التطبيق") لأنه ما بياخد
                        // مساحته الكافية بتوزيع التبويبات التلاتة المتساوي.
                        // قصّرناه حتى يبين كامل وواضح.
                        Tab(text: 'الإعدادات'),
                        Tab(text: 'الرقم الفريد'),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: AppColors.sage),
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
                  _SettingsTab(),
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
  final Widget? preview;
  const _GuideSection(this.title, this.icon, this.points, {this.preview});
}

class _GuideTab extends StatelessWidget {
  const _GuideTab();

  static const _sections = [
    _GuideSection('الشاشة الرئيسية', Icons.home_outlined, [
      'قطرة الماء بالأعلى: شعار التطبيق، للعرض فقط.',
      'اسم المتجر وجانبه شارة توثيق ذهبية: تظهر الشارة فقط إذا كان الاشتراك مفعّلًا ومُوثّقًا من المتجر (تفاصيل الشرط كاملة بقسم "شارة التوثيق" تحت) — الضغط على قلم التعديل بجانب الاسم يفتح شاشة تغيير الاسم (متاح مرتين كحد أقصى).',
      'باقي X يومًا: يعرض عدد أيام الاشتراك المتبقية، ويتحول للون الأحمر عند اقتراب الانتهاء (3 أيام أو أقل).',
      'أيقونة (؟): تفتح هذه النافذة (الدليل).',
      'أيقونة الرسالة: تفتح نافذة "الإبلاغ عن مشكلة" لإرسال ملاحظة أو مشكلة للمتجر مباشرة.',
      'بلاطة "المنتجات": فائدتها إدارة مخزونك بالكامل — إضافة منتجات جديدة، تعديل أنواعها وأسعارها، ومتابعة الكميات المتوفرة أولًا بأول.',
      'بلاطة "الزبون": فائدتها تسجيل عملية بيع جديدة بسرعة — تختار المنتجات والكميات، والتطبيق يحسب المجموع ويسجّله كفاتورة أو كدين حسب طريقة الدفع.',
      'بلاطة "الديون": فائدتها متابعة كل الديون المفتوحة على الزبائن باسم كل واحد، مع إمكانية تسجيل تسديد كامل أو جزئي لأي دين بأي وقت.',
      'بلاطة "سجل المبيعات": فائدتها الرجوع لأي فاتورة سابقة بتاريخها وتفاصيلها الكاملة، لأي مراجعة أو توثيق لاحق.',
      'بلاطة "الملخص": فائدتها إعطاؤك نظرة سريعة على أداء متجرك — مجموع المبيعات والديون الجديدة، مع تبديل فوري بين عرض اليوم، الأسبوع، أو الشهر.',
      'بلاطة "نسخة احتياطية": فائدتها حماية بياناتك من الضياع — تصدير كل شيء (منتجات، مبيعات، ديون) لملف واحد تقدر تحتفظ فيه أو تستعيده لاحقًا.',
    ]),
    _GuideSection(
      'شارة التوثيق',
      Icons.verified_rounded,
      [
        'الشكل: شارة ذهبية دائرية بعلامة صح ✓ بداخلها (شاهدها بالمعاينة فوق)، تظهر مباشرة بجانب اسم متجرك.',
        'أماكن ظهورها: بجانب اسم المتجر بالشاشة الرئيسية، وبجانب اسم متجرك عند أي زبون يبحث عنك بتطبيق الزبون.',
        'كيفية الحصول عليها: قرار إداري بحت من فريق التطبيق، وليس إجراءً تفعّله بنفسك من داخل التطبيق. الطريق: تطلب "الرقم الفريد" من تبويب "الرقم الفريد" أعلاه، وبعدها تقرر الإدارة توثيقك بناءً على تواصل مباشر معك (خارج التطبيق).',
        'شرط استمرارها: لازم يكون اشتراكك فعّالًا (غير منتهي) بالإضافة للتوثيق معًا — إذا انتهى الاشتراك تختفي الشارة تلقائيًا حتى لو كنت موثّقًا أصلًا، وترجع فور تجديد الاشتراك دون أي إجراء إضافي منك.',
        'تأثيرها على باقي أزرار وأيقونات التطبيق: زر "بناء هوية متجري" بتبويب "الرقم الفريد" ما يظهر إلا بعد التوثيق. لو انسحب التوثيق بعد ما كان فعّالًا، تظهر شاشة "تم إيقاف الرقم الفريد والهوية الرقمية" بدل محتوى التبويب وتطلب التواصل مع المطوّر. وعند الزبون، هي الفيصل بين ظهور متجرك كـ"موثّق" أو كمتجر عادي بنتيجة البحث وصفحة المنتجات.',
      ],
      preview: const Padding(
        padding: EdgeInsets.fromLTRB(4, 4, 12, 12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.panel,
            borderRadius: BorderRadius.all(Radius.circular(12)),
            border: Border(
              top: BorderSide(color: Color(0x4DC9A96E)),
              right: BorderSide(color: Color(0x4DC9A96E)),
              bottom: BorderSide(color: Color(0x4DC9A96E)),
              left: BorderSide(color: Color(0x4DC9A96E)),
            ),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('اسم متجرك',
                    style: TextStyle(color: AppColors.ivory, fontWeight: FontWeight.w700, fontSize: 15)),
                SizedBox(width: 6),
                Padding(
                  padding: EdgeInsets.only(top: 0, bottom: 2),
                  child: Icon(Icons.verified_rounded, color: AppColors.goldBright, size: 17),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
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
    _GuideSection('هوية المتجر الرقمية', Icons.badge_outlined, [
      'من زر "؟" بالشاشة الرئيسية، ثم تبويب "الرقم الفريد" أعلى النافذة، تقدر تبني "هوية متجر رقمية" تحتوي واتساب، إيميل، وإنستغرام متجرك.',
      'حقل واتساب لازم يحتوي مفتاح الدولة قبل الرقم بدون صفر البداية (مثال: 962791234567 للأردن)، وإلا زر واتساب عند الزبون ما رح يفتح المحادثة الصحيحة.',
      'زر "بناء هويتي" (أول مرة) أو "حفظ التعديلات" (بعد البناء): يحفظ البيانات محليًا ويرفعها لخادم التطبيق ليتم ربطها برقم متجرك.',
      'زر "تعديل بيانات هوية متجري" الذهبي: يفتح نفس شاشة البناء لتعديل البيانات. متاح مرتين كحد أقصى — بعد استنفاد المحاولتين يختفي هذا الزر تلقائيًا.',
      'زر "عرض بطاقة هويتي في تطبيق الزبون": يظهر مكان زر التعديل (تحته إذا كان لا يزال متاحًا، أو بمكانه إذا اختفى). الضغط عليه يفعّل ظهور بطاقة هويتك (واتساب/إيميل/إنستغرام) للزبائن الذين يبحثون عن متجرك بتطبيق الزبون.',
      'زر "إلغاء عرض بطاقة هويتي في تطبيق الزبون" (ذهبي معبّأ): يظهر مكان الزر السابق بعد تفعيله. الضغط عليه يخفي بطاقة الهوية عن الزبائن فورًا، ويعود تطبيق الزبون لعرض اسم المتجر وحالة التوثيق والمنتجات فقط، دون أي أثر على بيانات هويتك المحفوظة — تقدر تعيد التفعيل بأي وقت.',
    ]),
    _GuideSection('الرقم الفريد والتوثيق', Icons.confirmation_number_outlined, [
      'يفتح من زر "؟" بالشاشة الرئيسية، ثم تبويب "الرقم الفريد" أعلى نافذة الدليل.',
      'زر "طلب رقمي الفريد": يرسل طلبًا لإدارة التطبيق لمنحك رقمًا مميزًا يعرّف متجرك عند الزبائن (يُستخدم لاحقًا في تطبيق الزبون للبحث عن متجرك).',
      'حالة "بانتظار قرار الإدارة": بعد إرسال الطلب، يتعطّل الزر تلقائيًا ويظهر تنبيه بأن الطلب قيد المراجعة — ما في داعي ترسل الطلب أكثر من مرة.',
      'حالة "لم يُمنح": إذا رفضت الإدارة الطلب، تظهر رسالة حمراء توضح ذلك؛ التواصل مع المطوّر هو الطريقة لمعرفة السبب أو إعادة المحاولة.',
      'حالة "تم المنح": يظهر رقمك المميز باللون الأخضر. هذا وحده لا يفعّل الشارة الذهبية "موثّق" ولا زر "بناء هوية متجري" — هذول يحتاجون خطوة توثيق إضافية من الإدارة.',
      'إذا انسحب التوثيق بعد ما كان فعّالًا (مثلًا لمخالفة أو طلب من الإدارة)، تظهر شاشة "تم إيقاف الرقم الفريد والهوية الرقمية" تطلب منك التواصل مع المطوّر مباشرة.',
      'زر "بناء هوية متجري" يظهر فقط بعد اكتمال الشرطين معًا: رقم ممنوح + توثيق فعّال — وهو نفس المدخل لقسم "هوية المتجر الرقمية" أعلاه.',
    ]),
    _GuideSection('الدخول بالبصمة', Icons.fingerprint_rounded, [
      'يفتح من زر "؟" بالشاشة الرئيسية، ثم تبويب "البصمة" أعلى نافذة الدليل.',
      'شرط الظهور: جهازك لازم يدعم البصمة (أو أي قفل بيومتري) ويكون مفعّلًا من إعدادات النظام، ووجود قفل شاشة مضبوط أصلًا (نمط/رمز/بصمة). إذا الجهاز ما يستوفي هذا الشرط، يظهر تنبيه بذلك بدل زر التفعيل.',
      'زر "تفعيل البصمة": يطلب منك مصادقة بصمة فورية للتأكد؛ لو نجحت، يصير فتح التطبيق ممكنًا ببصمتك بدل كلمة المرور فقط.',
      'زر "تعطيل البصمة": يوقف هذه الميزة فورًا بدون الحاجة لأي مصادقة إضافية.',
      'رسائل خطأ محتملة تظهر بالعربي بنفس الشاشة لتوضيح السبب بالضبط: عدم وجود بصمة مسجّلة على الجهاز، قفل مؤقت بسبب محاولات خاطئة كثيرة، قفل نهائي يتطلب فتح الجهاز بكلمة المرور من إعداداته، أو عدم وجود قفل شاشة مضبوط أصلًا.',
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
                      children: [
                        if (s.preview != null) s.preview!,
                        ...s.points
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
                      ],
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
                  'الإصدار $kAppVersionName',
                  style: const TextStyle(
                      color: AppColors.goldBright, fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 28),
      ],
    );
  }
}


// ---------------- تبويب إعدادات التطبيق ----------------
class _SettingsTab extends StatefulWidget {
  const _SettingsTab();

  @override
  State<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<_SettingsTab> {
  bool _available = false;
  bool _enabled = false;
  bool _loading = true;
  bool _switching = false;
  bool _sounds = SoundService.instance.enabled;
  String? _pinMsg;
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

  Future<void> _onBiometricToggle(bool value) async {
    if (value) {
      setState(() => _error = null);
      try {
        final ok = await _localAuth.authenticate(
          localizedReason: 'تفعيل الدخول بالبصمة إلى المتجر الافتراضي',
        );
        if (ok) {
          await PinService.instance.setBiometricEnabled(true);
          setState(() => _enabled = true);
        } else {
          // المستخدم ألغى نافذة البصمة بدون ما يرمي استثناء (شائع ببعض
          // الأجهزة) — لازم نعمل setState هون رغم إنو _enabled ما تغيّر،
          // حتى يعيد الـ Switch نفسه لوضعه الصحيح (معطّل) بالواجهة، بدل
          // ما يضل ظاهر "مفعّل" بصريًا وهو فعليًا معطّل من الداخل.
          setState(() {});
        }
      } catch (e) {
        // نفس الفكرة: أي فشل هون لازم يترافق مع setState يعيد مزامنة شكل
        // الـ Switch مع القيمة الحقيقية.
        if (mounted) {
          setState(() => _error = _friendlyError(e));
        }
      }
    } else {
      await PinService.instance.setBiometricEnabled(false);
      setState(() => _enabled = false);
    }
  }

  Future<void> _switchGoogleAccount() async {
    setState(() {
      _switching = true;
      _error = null;
    });
    final oldUid = AuthService.instance.uid;
    try {
      final user = await AuthService.instance.switchAccount();
      if (user == null) {
        // المستخدم ضغط رجوع من نافذة اختيار الحساب — ما تغيّر شي، جلسته
        // القديمة ضلت شغالة زي ما هي (switchAccount ما بيلمسها إلا بعد
        // نجاح فعلي). نرجّع الزر لحالته الطبيعية بدون أي رسالة خطأ.
        if (mounted) setState(() => _switching = false);
        return;
      }
      if (user.uid == oldUid) {
        // اختار نفس الحساب يلي كان مسجّل فيه أصلًا (مثلًا لأنه ما في إلا
        // حساب واحد على الجهاز) — إعادة تشغيل التطبيق هون ما بتغيّر شي،
        // فنكتفي برسالة توضيحية بدل إعادة تشغيل بلا داعي.
        if (mounted) {
          setState(() {
            _switching = false;
            _error = 'هذا نفس الحساب المسجّل حاليًا. لإضافة حساب آخر، تأكد '
                'أنه مضاف على الجهاز نفسه (الإعدادات > الحسابات) واختره من '
                'قائمة جوجل بدل الحساب الحالي.';
          });
        }
        return;
      }
      // إعادة تشغيل التطبيق من الصفر (متل ما بيصير عند حذف الجهاز من
      // لوحة الأدمن) — حتى تطبّق بوابة تسجيل الدخول كل الفحوصات (ترحيل
      // الحساب القديم، فحص الحظر، مزامنة الاشتراك) على الحساب الجديد من
      // الصفر، بدل ما نكرر نفس المنطق هون.
      //
      // ⚠️ تصليح جوهري: هون بالذات (مكان الضغط الفعلي على "التبديل لحساب
      // جوجل آخر") كان لسا متروك على runApp(const WaterkeeperApp()) القديم
      // — تحديدًا نفس السطر يلي اكتشفنا إنه وهمي بالكامل (Flutter ما بيعيد
      // بناء الشجرة لأنها نفس النوع، فـ initState ما بينفّذ تاني)، وهاد كان
      // السبب الحقيقي وراء استمرار مشكلة "تبديل الحساب ما بيفصل البيانات"
      // رغم إصلاح نفس الخلل بكل الأماكن التانية (main.dart،
      // realtime_status_service.dart). استبدلناه بـ restartWaterkeeperApp()
      // (معرّفة بـ main.dart) يلي بتوصل مباشرة لنفس حالة بوابة الإقلاع
      // الحيّة وتصفّرها فعليًا.
      //
      // مهم: RealtimeStatusService.instance ثابت (static) وما بينعاد إنشاؤه
      // تلقائيًا — لو ضل الاستماع القديم شغال (من الحساب القديم)، شرط
      // "تشغيل مرة واحدة فقط" بداخل start() كان يمنع ربطه بحساب الدخول
      // الجديد، فيضل التحديث الفوري (حظر/تفعيل/توثيق) شغال على مستند
      // الحساب القديم للأبد. لازم نوقفه هون صريحًا قبل إعادة التشغيل.
      RealtimeStatusService.instance.stop();
      if (mounted) Navigator.of(context).pop();
      restartWaterkeeperApp();
    } catch (_) {
      if (mounted) {
        setState(() {
          _switching = false;
          _error = 'تعذّر تبديل الحساب. تأكد من الإنترنت وحاول مرة أخرى';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final auth = AuthService.instance;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('حساب جوجل المرتبط',
              style: AppFonts.tajawal(fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(height: 10),
          GoldGradientBorder(
            radius: 14,
            width: 1.1,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: AppColors.panel2,
                    backgroundImage:
                        auth.photoUrl != null ? NetworkImage(auth.photoUrl!) : null,
                    child: auth.photoUrl == null
                        ? const Icon(Icons.person_rounded, color: AppColors.goldBright)
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(auth.displayName ?? 'صاحب المتجر',
                            style: AppFonts.tajawal(fontWeight: FontWeight.w700, fontSize: 13.5),
                            overflow: TextOverflow.ellipsis),
                        Text(auth.email ?? '—',
                            style: AppFonts.tajawal(color: AppColors.sage, fontSize: 12),
                            overflow: TextOverflow.ellipsis),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: GlassButton(
              onPressed: _switching ? null : _switchGoogleAccount,
              height: 46,
              child: _switching
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF241705)))
                  : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.switch_account_outlined, size: 17),
                        SizedBox(width: 8),
                        Text('التبديل لحساب جوجل آخر'),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'إذا كان عندك أكثر من حساب جوجل مسجّل على هذا الجهاز رح يعرضلك جوجل قائمة الاختيار بينهم.',
            style: AppFonts.tajawal(color: AppColors.sage.withOpacity(.75), fontSize: 11),
          ),
          const SizedBox(height: 24),
          const LuxuryDivider(width: double.infinity, height: 1),
          const SizedBox(height: 20),
          Text('الدخول بالبصمة',
              style: AppFonts.tajawal(fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(height: 10),
          GoldGradientBorder(
            radius: 14,
            width: 1.1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                children: [
                  const Icon(Icons.fingerprint_rounded, size: 26, color: AppColors.goldBright),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _enabled ? 'الدخول بالبصمة مفعّل' : 'الدخول بالبصمة غير مفعّل',
                      style: AppFonts.tajawal(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ),
                  Switch(
                    value: _enabled,
                    onChanged: _available ? _onBiometricToggle : null,
                    activeColor: AppColors.goldBright,
                  ),
                ],
              ),
            ),
          ),
          if (!_available)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('جهازك لا يدعم البصمة أو لم تُفعَّل من إعدادات النظام.',
                  style: AppFonts.tajawal(color: AppColors.sage, fontSize: 12)),
            ),
          const SizedBox(height: 24),
          const LuxuryDivider(width: double.infinity, height: 1),
          const SizedBox(height: 20),
          Text('رمز الدخول (PIN)',
              style: AppFonts.tajawal(fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: GlassButton(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (_) => const ChangePinDialog(),
                );
                if (ok == true && mounted) {
                  setState(() => _pinMsg = 'تم تغيير رمز PIN بنجاح');
                }
              },
              height: 46,
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.lock_reset_rounded, size: 18),
                  SizedBox(width: 8),
                  Text('تغيير رمز PIN'),
                ],
              ),
            ),
          ),
          if (_pinMsg != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_pinMsg!,
                  style: AppFonts.tajawal(color: AppColors.sage, fontSize: 12)),
            ),
          const SizedBox(height: 24),
          const LuxuryDivider(width: double.infinity, height: 1),
          const SizedBox(height: 20),
          Text('الأصوات',
              style: AppFonts.tajawal(fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(height: 10),
          GoldGradientBorder(
            radius: 14,
            width: 1.1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                children: [
                  const Icon(Icons.volume_up_rounded, size: 26, color: AppColors.goldBright),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _sounds ? 'أصوات الأزرار مفعّلة' : 'أصوات الأزرار متوقفة',
                      style: AppFonts.tajawal(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ),
                  Switch(
                    value: _sounds,
                    onChanged: (v) async {
                      setState(() => _sounds = v);
                      await SoundService.instance.setEnabled(v);
                      if (v) SoundService.instance.click();
                    },
                    activeColor: AppColors.goldBright,
                  ),
                ],
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_error!,
                  style: AppFonts.tajawal(color: AppColors.danger, fontSize: 12)),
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
  String? _status; // null / pending / granted / denied / revoked
  int _attempts = 0;
  String? _code;
  bool _verified = false;
  bool _rawVerified = false;
  bool _expired = false;
  bool _built = false;
  int _editCount = 0;
  bool _identityVisible = false;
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
    final attempts = await SubscriptionService.instance.getUniqueCodeRequestAttempts();
    String? code;
    if (status == 'granted') {
      code = await StoreDirectoryService.instance.getOrCreateStoreCode();
    }
    final verified = await SubscriptionService.instance.shouldShowVerifiedBadge();
    final rawVerified = await SubscriptionService.instance.isVerified();
    final expired = await SubscriptionService.instance.isExpired();
    final built = await LocalStoreService.instance.getBool(StorageKeys.identityBuilt);
    final editRaw = await LocalStoreService.instance.getString(StorageKeys.identityEditCount);
    final identityVisible = await LocalStoreService.instance.getBool(StorageKeys.identityVisible);
    final name = await LocalStoreService.instance.getString(StorageKeys.username) ?? '';
    final email = await LocalStoreService.instance.getString(StorageKeys.identityEmail) ?? '';
    final whatsapp = await LocalStoreService.instance.getString(StorageKeys.identityWhatsapp) ?? '';
    final instagram = await LocalStoreService.instance.getString(StorageKeys.identityInstagram) ?? '';
    if (mounted) setState(() {
      _status = status;
      _attempts = attempts;
      _code = code;
      _verified = verified;
      _rawVerified = rawVerified;
      _expired = expired;
      _built = built;
      _editCount = int.tryParse(editRaw ?? '0') ?? 0;
      _identityVisible = identityVisible;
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
    final reached = await SubscriptionService.instance.requestUniqueCode();
    if (!reached) {
      // مستند هالحساب انحذف نهائيًا من لوحة المطوّر لكن هالنسخة لسا شغالة
      // ببياناتها القديمة — الطلب ما رح يوصل أبدًا. نصفّر ونعيد التسجيل من
      // جديد (نفس تصرّف الحذف النهائي)، وبعدها بيقدر يطلب رقمه من حساب
      // جديد فعلي ويوصل الطلب للوحة.
      await LocalStoreService.instance.resetKeepingDeviceIdentity();
      RealtimeStatusService.instance.stop();
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
      restartWaterkeeperApp();
      return;
    }
    final attempts = await SubscriptionService.instance.getUniqueCodeRequestAttempts();
    if (mounted) setState(() {
      _status = 'pending';
      _attempts = attempts;
      _requesting = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    // سحب الرقم الفريد (إجراء مستقل عن التوثيق) له الأولوية المطلقة: يقفل
    // هوية المتجر لو كانت موجودة، ويرجع لنفس رسالة الإخفاء لو ما كانت
    // موجودة أصلًا — بغض النظر عن verified/built.
    if (_status == 'revoked') {
      return _uniqueCodeRevokedView();
    }
    if (_status == 'granted' && _code != null && !_verified) {
      return _suspendedView(subscriptionExpiredOnly: _rawVerified && _expired);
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
                child: AppButton(
                  onPressed: _openIdentityScreen,
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.badge_outlined, size: 18),
                      SizedBox(width: 6),
                      Text('بناء هوية متجري'),
                    ],
                  ),
                ),
              ),
            ],
          ] else if (_status == 'denied')
            _deniedView()
          else if (_status == 'pending')
            Column(
              children: [
                const AppButton(
                  onPressed: null,
                  child: Text('طلب رقمي الفريد'),
                ),
                const SizedBox(height: 10),
                const Text('تم إرسال طلبك، بانتظار اتخاذ قرار من الإدارة',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.sage, fontSize: 12)),
              ],
            )
          else
            AppButton(
              onPressed: _requesting ? null : _request,
              height: 46,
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

  /// بعد الرفض: لسا في محاولة متبقية؟ نعرض "لم يتم الموافقة حتى الآن" مع
  /// زر لإعادة الطلب وعدد المحاولات المتبقية. خلصت المحاولات (محاولتين)؟
  /// هون بس بتظهر رسالة الرفض النهائية بالأحمر — مو فور أول رفض متل قبل.
  Widget _deniedView() {
    final remaining = SubscriptionService.uniqueCodeMaxAttempts - _attempts;
    if (remaining <= 0) {
      return const Text('لم يتم منحك رقم فريد بموجب قرار من إدارة التطبيق',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600));
    }
    return Column(
      children: [
        const Text('لم يتم الموافقة حتى الآن',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.sage, fontWeight: FontWeight.w600)),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: AppButton(
            onPressed: _requesting ? null : _request,
            height: 46,
            child: _requesting
                ? const SizedBox(
                    height: 16,
                    width: 16,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1B1206)))
                : Text(
                    'طلب رقمي الفريد مجددًا (بقي لك $remaining ${remaining == 1 ? "محاولة" : "محاولات"})'),
          ),
        ),
      ],
    );
  }

  Widget _uniqueCodeRevokedView() {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.lock_outline, size: 48, color: AppColors.danger),
          const SizedBox(height: 14),
          const Text('رقمك الفريد تم إبطال صلاحيته من قبل الإدارة',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.ivory, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          const Text('تم إخفاء متجرك من تطبيق الزبون لغاية إعادة صلاحية رقمك الفريد',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _suspendedView({required bool subscriptionExpiredOnly}) {
    if (subscriptionExpiredOnly) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.hourglass_bottom_rounded, size: 48, color: AppColors.danger),
            const SizedBox(height: 14),
            const Text('اشتراكك منتهي',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.ivory, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            const Text('جدّد اشتراكك لإعادة تفعيل التوثيق والشارة الذهبية والهوية الرقمية',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w600)),
          ],
        ),
      );
    }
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
          GoldGradientBorder(
            radius: 26,
            width: 1.4,
            innerGradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.panelHighlight, AppColors.panel2, AppColors.ink, Color(0xFF071C1F)],
              stops: [0, 0.3, 0.7, 1],
            ),
            child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24.6),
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
                      child: const Icon(Icons.verified_rounded, color: AppColors.goldBright, size: 17),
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
              child: GlassButton(
                onPressed: _openIdentityScreen,
                height: 46,
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.edit_outlined, size: 18),
                    SizedBox(width: 6),
                    Text('تعديل بيانات هوية متجري'),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: _identityVisible
                ? AppButton(
                    onPressed: _toggleIdentityVisibility,
                    height: 46,
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.visibility_off_outlined, size: 18),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text('إلغاء عرض بطاقة هويتي في تطبيق الزبون',
                              overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                  )
                : GlassButton(
                    onPressed: _toggleIdentityVisibility,
                    height: 46,
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.visibility_outlined, size: 18),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text('عرض بطاقة هويتي في تطبيق الزبون',
                              overflow: TextOverflow.ellipsis),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// يبدّل حالة ظهور بطاقة الهوية بتطبيق الزبون: لو فعّالة، الزبون يلي
  /// يبحث عن المتجر بيشوف بطاقة الهوية (واتساب/إيميل/إنستغرام) فوق
  /// المنتجات؛ لو معطّلة، بيشوف اسم المتجر وحالة التوثيق والمنتجات فقط.
  Future<void> _toggleIdentityVisibility() async {
    final newValue = !_identityVisible;
    setState(() => _identityVisible = newValue);
    await LocalStoreService.instance.setBool(StorageKeys.identityVisible, newValue);
    // نزامن الهوية + الظهور مع بعض ونتأكد إنه الرد نجح فعلًا. لو فشل (نت
    // ضعيف...) بنرجّع الزر لحالته السابقة ونعلم المستخدم، بدل ما يبين
    // مفعّل عنده وهو بالدليل لسا مخفي.
    final ok = await StoreDirectoryService.instance.syncIdentityNow();
    if (!ok && mounted) {
      setState(() => _identityVisible = !newValue);
      await LocalStoreService.instance.setBool(StorageKeys.identityVisible, !newValue);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذّر تحديث ظهور بطاقتك — تحقق من الإنترنت وحاول مرة أخرى')),
      );
    }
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
