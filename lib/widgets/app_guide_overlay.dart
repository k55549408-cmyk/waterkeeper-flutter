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
import '../services/system_ui_service.dart';
import 'app_toast.dart';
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
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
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
            const Divider(color: Colors.black12, height: 1),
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
      'في الأعلى اسم التطبيق «المتجر الافتراضي»، وتحته ست بلاطات: المنتجات، الزبون، الديون، سجل المبيعات، الملخص، نسخة احتياطية.',
      'أعلى اليمين: عدد أيام الاشتراك المتبقية («باقي 12 يومًا»، «باقي يومان»، «باقي يوم واحد»، ثم «انتهت الصلاحية»).',
      'أعلى اليسار: اسم متجرك، وبجانبه شارة التوثيق ✓ إن كان حسابك موثّقًا. قلم التعديل يتيح تغيير الاسم مرتين فقط طوال عمر الحساب، بحد أقصى 15 حرفًا، ويحتاج اتصالًا بالإنترنت. بعد المرتين لا يمكن تعديل الاسم.',
      'أيقونة المحادثة: تفتح شاشة فيها تبويبان: «المطوّر» للمراسلة المباشرة، و«المساعد» وهو مساعد المتجر الذكي. تظهر عليها نقطة تنبيه عند وصول رد جديد من المطوّر. التفاصيل في قسمَي «المحادثة مع المطوّر» و«المساعد الذكي».',
      'أيقونة (؟): هذا الدليل، وفيه تبويب «الإعدادات» وتبويب «الرقم الفريد».',
      'بيانات متجرك (المنتجات والمبيعات والديون) محفوظة على جهازك وتعمل بدون إنترنت. راجع قسم «بدون إنترنت» لمعرفة ما يحتاج اتصالًا.',
    ]),
    _GuideSection('المنتجات', Icons.inventory_2_outlined, [
      'زر الإضافة: اسم المنتج مطلوب، واختر الفئة (غذائي، تنظيف، أدوات تعليمية، سناكات).',
      'كل منتج يحتاج نوعًا واحدًا على الأقل (مثال: كبير، صغير)، ولكل نوع سعره وكميته الخاصة. زر «إضافة نوع» يضيف أنواعًا أخرى، ولا يمكن حذف النوع الأخير.',
      'الأنواع التي بلا اسم أو سعرها صفر لا تُحفظ. إذا لم يبقَ نوع صالح تظهر الرسالة: «يرجى إدخال اسم المنتج ونوع واحد على الأقل بسعر صحيح».',
      'كمية المنتج الكلية هي مجموع كميات أنواعه. بجانب كل منتج يظهر «متوفر (العدد)» أو «غير متوفر». المنتج غير المتوفر لا يظهر في بحث شاشة الزبون ولا يمكن بيعه، حتى تزيد كميته من «تعديل».',
      'على بطاقة المنتج زرّان: «تعديل» و«حذف». الحذف يزيل المنتج من القائمة، ولا يمسّ الفواتير القديمة.',
      'البحث بالاسم، والفلترة بالفئة (الكل، غذائي، تنظيف…)، والترتيب: الاسم، السعر الأقل، السعر الأعلى، الأكثر طلبًا. يظهر العدد «عرض X من أصل Y منتجًا».',
      'إذا منحتك إدارة التطبيق رقمًا فريدًا (انظر تبويب «الرقم الفريد»)، يُرسَل كتالوج منتجاتك (الاسم، الفئة، السعر، التوفر) إلى تطبيق الزبون تلقائيًا بعد كل إضافة أو تعديل أو حذف أو بيع. هذا يحتاج اتصالًا بالإنترنت.',
    ]),
    _GuideSection('الزبون (البيع)', Icons.storefront_outlined, [
      'اكتب اسم الزبون: اختياري عند الدفع (يُسجَّل «بدون اسم» إن تركته فارغًا)، وإلزامي عند تسجيل دين.',
      'ابحث عن المنتج في خانة البحث: تظهر حتى 8 منتجات متوفرة فقط. إذا كان للمنتج أنواع تختار النوع المطلوب. إضافة الصنف نفسه مرة ثانية تزيد كميته بدل سطر جديد.',
      'لا يمكن أن تزيد الكمية عن المتوفر: تظهر الرسالة «المخزون لا يكفي لـ … — المتوفر: N» وتُعاد الكمية إلى أقصى متوفر.',
      '«سعر المشتريات»: يعرض المجموع فقط دون تسجيل أي شيء.',
      '«تم الدفع»: يسجّل فاتورة في سجل المبيعات، ويخصم الكميات من المخزون، ويفرّغ السلة.',
      '«دين»: يسجّل المبلغ دينًا على اسم الزبون (الاسم مطلوب)، ويخصم الكميات من المخزون أيضًا، ويفرّغ السلة.',
      'إذا كانت السلة فارغة تظهر «يرجى إضافة منتجات أولاً إلى القائمة».',
    ]),
    _GuideSection('الديون', Icons.checklist_outlined, [
      'إضافة دين: اسم الزبون ومبلغ أكبر من صفر. يمكنك إضافة المنتجات التي أخذها الزبون فيُحسب المبلغ تلقائيًا (ويمكن تعديله من خانة «السعر النهائي»)، وتُخصم كمياتها من المخزون بشرط أن تكفي. ويمكن تسجيل دين بمبلغ فقط بدون منتجات.',
      'ابحث باسم الزبون في قائمة الديون. يظهر لكل دين التاريخ والأغراض والمبلغ المتبقي.',
      '«تم السداد»: تسديد كامل. يُحذف الدين ويُسجَّل في سجل المبيعات.',
      '«تعديل»: يتيح تغيير اسم الزبون، وتسجيل مبلغ مقبوض (سداد جزئي أو كامل) فينقص المتبقي ويُسجَّل في المبيعات باسم «دفعة على الحساب». يختفي الدين عندما يصل المتبقي إلى صفر. لا يُقبل مبلغ أكبر من المتبقي («المبلغ المقبوض أكبر من المتبقي على الدين»).',
      'داخل «تعديل» أيقونة «أعاد الزبون هذا الغرض»: تزيل الغرض من الدين وتنقص مبلغه، لكن كميته لا تعود تلقائيًا إلى المخزون، فعدّلها يدويًا من شاشة المنتجات.',
      '«حذف»: يلغي الدين فورًا دون رسالة تأكيد، ولا تعود الكميات إلى المخزون.',
    ]),
    _GuideSection('سجل المبيعات', Icons.receipt_long_outlined, [
      'كل الفواتير بتاريخها واسم الزبون والأغراض والسعر النهائي، والأحدث أولًا، مع عدد الفواتير في الأعلى.',
      'يدخل في السجل: البيع المدفوع من شاشة الزبون، وسداد الديون (كاملًا أو دفعات).',
      '«حذف الفاتورة»: يزيلها فورًا دون تأكيد ولا يمكن التراجع، ولا تعود الكميات إلى المخزون. وتتغير أرقام «الملخص» بعد الحذف لأنها تُحسب من هذا السجل.',
    ]),
    _GuideSection('الملخص', Icons.summarize_outlined, [
      'ثلاث فترات: اليوم، الأسبوع، الشهر. لكل فترة عدد الفواتير ومجموع المبيعات، وعدد الديون الجديدة ومجموعها.',
      'يتضمن رسمًا لاتجاه المبيعات خلال آخر 7 أيام.',
      'الأرقام تُحسب من سجل المبيعات وقائمة الديون، فأي حذف يؤثر عليها.',
    ]),
    _GuideSection('نسخة احتياطية', Icons.backup_outlined, [
      'بيانات المتجر (المنتجات، سجل المبيعات، الديون) محفوظة على هذا الجهاز فقط وليست على الإنترنت. إذا ضاع الجهاز أو حُذف التطبيق دون نسخة احتياطية تضيع بياناتك.',
      '«تنزيل نسخة احتياطية»: يحفظ ملفًا فيه المنتجات والمبيعات والديون. احتفظ به خارج جهازك، وجدّده بين فترة وأخرى وقبل تغيير الجهاز.',
      '«استيراد من ملف»: يستبدل كل بياناتك الحالية نهائيًا بعد رسالة «تأكيد الاستعادة». يجب أن يكون الملف نسخة احتياطية صحيحة وإلا تظهر «هذا الملف غير صالح».',
    ]),
    _GuideSection('الدخول وحساب جوجل', Icons.account_circle_outlined, [
      'تسجيل الدخول بحساب جوجل إجباري ولا يمكن استخدام التطبيق بدونه، ويحتاج اتصالًا بالإنترنت.',
      'بياناتك واشتراكك مرتبطان بحساب جوجل، فيمكنك استخدام التطبيق على جهاز آخر بنفس الحساب.',
      'عند فتح التطبيق بحساب مختلف عن الحساب السابق على الجهاز، تُحفظ بيانات الحساب القديم وتُفتح بيانات الحساب الجديد، أو يبدأ من جديد إن لم يكن له بيانات.',
      'بعد تسجيل الدخول تظهر شاشة اسم المتجر («ما اسمك؟») بحد أقصى 15 حرفًا، ثم تُنشئ رمز PIN لحماية التطبيق.',
      'تبديل الحساب من تبويب «الإعدادات» في هذا الدليل، ويحتاج إنترنت. إن اخترت الحساب نفسه تظهر رسالة تطلب إضافة حساب آخر على الجهاز أولًا.',
      'عند فتح التطبيق على جهاز جديد أو عند انتهاء الاشتراك، يطلب التطبيق إنترنت لمرة واحدة للتحقق من حالة حسابك، ولا يعمل بدونه في هذه الحالة.',
    ]),
    _GuideSection('رمز PIN والبصمة', Icons.lock_outline, [
      'رمز PIN من 4 أرقام تُنشئه مرة واحدة وتؤكده، ويُطلب عند كل فتح للتطبيق.',
      'خمس محاولات خاطئة تقفل التطبيق مؤقتًا: 30 ثانية، ثم دقيقة، ثم دقيقتين، ثم 5 و10 و15 دقيقة. يتصاعد القفل مع تكرار الخطأ، وتبقى بياناتك محفوظة.',
      'البصمة اختيارية من تبويب «الإعدادات». تشترط أن يكون على جهازك قفل شاشة وبصمة مسجّلة، وإلا يعتذر التطبيق عن تفعيلها. رمز PIN يبقى بديلًا دائمًا.',
      'تغيير الرمز من «الإعدادات»: أدخل الرمز الحالي، ثم الجديد (يجب أن يختلف عن الحالي)، ثم أكّده.',
      'تبويب «الإعدادات» فيه أيضًا تفعيل وإيقاف أصوات الأزرار، وإخفاء أو إظهار أزرار التنقل السفلية للموبايل (مخفية افتراضيًا لعرض الشاشات كاملة، واسحب من أسفل الشاشة لإظهارها مؤقتًا).',
    ]),
    _GuideSection('الاشتراك وكود التجديد', Icons.vpn_key_outlined, [
      'الأيام المتبقية تظهر أعلى الشاشة الرئيسية. عند الانتهاء تظهر شاشة «تفعيل التطبيق» ولا تُفتح الشاشات الأخرى حتى تجدّد.',
      'رمز التجديد يُطلب من إدارة التطبيق، ولا يمكنك الحصول عليه من داخل التطبيق. الرمز الصحيح يمدّد الاشتراك شهرًا واحدًا.',
      'الرمز من 12 خانة (أحرف إنكليزية كبيرة وأرقام) مثل XXXX-XXXX-XXXX، ويُكتب بلوحة المفاتيح الإنكليزية. هو خاص بحسابك أنت فقط ويعمل مرة واحدة، ولا ينفع لغيرك ولا يصلح لإعادة الاستخدام.',
      'تظهر شاشة التفعيل ثلاث خطط (أسبوعية، شهرية، سنوية). المتاحة الآن هي الشهرية فقط، والأسبوعية والسنوية «قريبًا». اضغط الخطة الشهرية ثم اكتب المفتاح في الكبسولة واضغط «فتح القفل».',
      'المفتاح الخاطئ تظهر معه رسالة «المفتاح غير صحيح». بعد ثلاث محاولات خاطئة تتعطّل الكبسولة وزر «فتح القفل» مؤقتًا: 30 ثانية، ثم دقيقة، ثم دقيقتين، ثم 5 و10 و15 دقيقة. القفل يبقى محسوبًا حتى لو أغلقت التطبيق، وعند انتهائه تعود لك ثلاث محاولات جديدة.',
      'انتهاء الاشتراك يوقف أيضًا التوثيق وشارته والهوية الرقمية، وتعود كلها بعد التجديد.',
      'بياناتك (منتجات، مبيعات، ديون) لا تُحذف عند انتهاء الاشتراك، وتعود كما هي بعد التجديد.',
    ]),
    _GuideSection('الشاشات المتوقفة (الحظر والتحديث)', Icons.block_outlined, [
      'شاشة «انتهت صلاحية دخولك — الرجاء التواصل مع الجهة المسؤولة»: تظهر عند إيقاف حسابك. لا يعمل شيء في التطبيق وتتوقف كل الشاشات. يُرفع الإيقاف من إدارة التطبيق فقط، وبمجرد رفعه يُفتح التطبيق مباشرة إن كان مفتوحًا وبه اتصال، وإلا عند الفتح التالي.',
      'تُفحص حالة الحظر مباشرة بعد تسجيل جوجل وقبل رمز PIN، ويسري على أي جهاز تدخل منه بنفس الحساب.',
      'شاشة «في تحديث جديد للتطبيق»: تظهر عندما تكون نسختك أقدم من أقل نسخة مسموح بها. لا تُفتح شاشات التطبيق قبل التحديث. استخدم «فتح رابط التحديث»، وإن تعذّر فاستخدم «نسخ رابط التحديث» وافتحه من المتصفح.',
      'شاشة «تفعيل التطبيق»: عند انتهاء الاشتراك (انظر قسم الاشتراك).',
      'شاشة طلب الإنترنت: عند أول فتح على جهاز جديد أو عند انتهاء الاشتراك. زر «متابعة» يعيد المحاولة بعد تشغيل الإنترنت.',
      'شاشة «التطبيق مقفل مؤقتًا»: بعد محاولات خاطئة كثيرة لرمز PIN أو لرمز التجديد. انتظر انتهاء المدة المعروضة.',
      'إيقاف إرسال البلاغات للمطوّر (إن حدث لحسابك) يوقف المراسلة فقط ويظهر «إرسال البلاغات متوقف لهذا الحساب»، وباقي التطبيق يعمل.',
    ]),
    _GuideSection('الرقم الفريد والتوثيق', Icons.verified_outlined, [
      'الرقم الفريد من 6 أرقام يمثّل متجرك في تطبيق الزبون. يُطلب من تبويب «الرقم الفريد» في هذا الدليل، ويُمنح أو يُرفض بقرار من إدارة التطبيق.',
      'حالات الطلب: «بانتظار القرار»، «مرفوض» (يمكنك إعادة الطلب، وبحد أقصى محاولتين في المجموع، ثم يصبح الرفض نهائيًا)، «ممنوح»، أو «مُبطل» (يُخفى متجرك عن تطبيق الزبون حتى تعيده الإدارة).',
      'إذا لم يصل طلبك للإدارة بسبب انقطاع الإنترنت، يعيد التطبيق إرساله تلقائيًا عند عودة الاتصال.',
      'بعد منح الرقم تُرسَل منتجاتك (الاسم والفئة والسعر والتوفر) إلى تطبيق الزبون تلقائيًا مع كل تغيير، وتحتاج إنترنت.',
      'التوثيق (شارة ✓ بجانب اسم متجرك) يُطلب من المطوّر عبر المحادثة، ولا يُفعَّل إلا بموافقة الإدارة.',
      'إن كان لديك رقم فريد وحسابك غير موثّق فالرقم والهوية الرقمية موقوفان، وتظهر رسالة «تواصل مع المطوّر واطلب التوثيق».',
      'إن كان حسابك موثّقًا واشتراكك منتهيًا فالتوثيق متوقف، ويعود بتجديد الاشتراك.',
      'الهوية الرقمية للمتجر (تتطلب رقمًا فريدًا ممنوحًا وحسابًا موثّقًا واشتراكًا ساريًا): بريد إلكتروني، واتساب (رمز الدولة بدون صفر، مثل 962791234567)، وحساب إنستغرام، وكلها اختيارية. تعديلها مسموح مرتين فقط بعد الإنشاء.',
      'يمكنك عرض بطاقة هويتك في تطبيق الزبون أو إخفاؤها بزر «عرض / إلغاء عرض بطاقة هويتي»، ويحتاج إنترنت.',
      'بطاقة هويتك تبقى على آخر حالة حفظتها، ولا تتغيّر في تطبيق الزبون إلا إذا عدّلتها أنت، أو اتخذت الإدارة قرارًا بإلغاء التوثيق أو سحب الرقم الفريد. انتهاء الاشتراك وتجديده وفتح التطبيق وإغلاقه لا يغيّرونها.',
    ]),
    _GuideSection('المحادثة مع المطوّر', Icons.forum_outlined, [
      'أيقونة المحادثة في الشاشة الرئيسية ← تبويب «المطوّر». تكتب مشكلتك أو اقتراحك وتصلك الردود في المحادثة نفسها، وتظهر نقطة تنبيه حتى تقرأ الرد.',
      'الرسالة حتى 500 حرف، وحدك اليومي 3 بلاغات (يتجدد غدًا). تحتاج إنترنت للإرسال، وتظهر «بانتظار الرد…» حتى يصل الرد.',
      'زر سلة المحذوفات في تبويب «المطوّر» يحذف كل بلاغاتك وردودها نهائيًا بعد تأكيد، ويحتاج إنترنت.',
      'من هنا أيضًا تطلب التوثيق أو أي أمر يحتاج موافقة الإدارة.',
    ]),
    _GuideSection('المساعد الذكي', Icons.smart_toy_outlined, [
      'تبويب «المساعد» في شاشة المحادثة. يشتغل على جهازك بدون إنترنت ولا يحدّد عدد أسئلتك، وبيانات متجرك لا تغادر الجهاز.',
      'يحتاج تفعيلًا لمرة واحدة: زر «تفعيل المساعد الذكي (مجاني)» ينزّل نموذجه (حوالي 1.6 جيجا) على مراحل. يُفضّل Wi-Fi وإبقاء التطبيق مفتوحًا. إذا انقطع التنزيل يكمل من حيث توقف. بعد اكتمال التنزيل يُجمَّع النموذج ويُفحَص ثم يعمل.',
      'يجيب عن: المبيعات (اليوم، أمس، الأسبوع، الشهر)، ديون وحساب أي زبون، سعر المنتج وكميته، المنتجات القليلة، جرد المخزن، أكثر المنتجات والزبائن، آخر الفواتير، حالة الاشتراك، اسم المتجر، ردود المطوّر.',
      'ينفّذ عنك: إضافة منتج، تسجيل بيع أو دين، تسديد دين، تغيير سعر أو كمية، إرسال رسالة للمطوّر، استعادة نسخة احتياطية، تبديل حساب جوجل. يعرض لك «تأكيد العملية» قبل أي تنفيذ.',
      'إذا نقصه سعر أو كمية أو مبلغ أو اسم يسألك ولا يخمّن، فاكتب القيمة المطلوبة أو «إلغاء».',
      'لا يستطيع إصدار فواتير مطبوعة ولا إرسال رسائل واتساب، ويخبرك بذلك. ولا يصلح للدردشة العامة، بل يرد على التحية والشكر ويرشدك لما يستطيعه.',
      'الإساءة له تنتهي بتحذيرين، ثم إيقاف المساعد 24 ساعة على هذا الجهاز.',
      'زر المسح في تبويب المساعد يمسح المحادثة من الشاشة فقط ولا يمسّ بيانات متجرك.',
    ]),
    _GuideSection('بدون إنترنت', Icons.wifi_off_outlined, [
      'يعمل بدون إنترنت: المنتجات، الزبون، الديون، سجل المبيعات، الملخص، النسخة الاحتياطية، والمساعد الذكي بعد تفعيله.',
      'يحتاج إنترنت: تسجيل جوجل وتبديل الحساب، أول فتح على جهاز جديد، تجديد الاشتراك، تغيير اسم المتجر، طلب الرقم الفريد، مزامنة الكتالوج وبطاقة الهوية، المحادثة مع المطوّر، تنزيل المساعد الذكي.',
      'بدون إنترنت يعتمد التطبيق على آخر حالة محفوظة للاشتراك والحظر، فلا يغلق عليك دون سبب. تُطبَّق التغييرات (حظر، تجديد، رفع حظر) عند عودة الاتصال.',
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
  bool _hideNav = SystemUiService.instance.hidden;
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
      // نسجّل الحساب الحالي كنشط قبل التبديل (لو ما كان مسجّل) — بدونه أول
      // تبديل كان يخلّي الحساب الجديد يرث بيانات القديم ثم تنمسح كلها.
      if (oldUid != null) {
        await LocalStoreService.instance.ensureActiveAccountRecorded(oldUid);
        // نحفظ نسخة كاملة من بيانات الحساب (بما فيها الهوية الرقمية) قبل أي
        // تبديل، وقبل ما يتغيّر أي شي بعد تسجيل الدخول بالحساب الجديد.
        await LocalStoreService.instance.saveSnapshotBeforeSwitch(oldUid);
      }
      final user = await AuthService.instance.switchAccount();
      if (user == null) {
        await LocalStoreService.instance.cancelSnapshotBeforeSwitch();
        // المستخدم ضغط رجوع من نافذة اختيار الحساب — ما تغيّر شي، جلسته
        // القديمة ضلت شغالة زي ما هي (switchAccount ما بيلمسها إلا بعد
        // نجاح فعلي). نرجّع الزر لحالته الطبيعية بدون أي رسالة خطأ.
        if (mounted) setState(() => _switching = false);
        return;
      }
      if (user.uid == oldUid) {
        await LocalStoreService.instance.cancelSnapshotBeforeSwitch();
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
      await LocalStoreService.instance.cancelSnapshotBeforeSwitch();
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
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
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
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          GoldGradientBorder(
            radius: 14,
            width: 1.1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Row(
                children: [
                  const Icon(Icons.fullscreen_rounded, size: 26, color: AppColors.goldBright),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _hideNav
                          ? 'أزرار التنقل السفلية مخفية'
                          : 'أزرار التنقل السفلية ظاهرة',
                      style: AppFonts.tajawal(fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                  ),
                  Switch(
                    value: _hideNav,
                    onChanged: (v) async {
                      setState(() => _hideNav = v);
                      await SystemUiService.instance.setHidden(v);
                    },
                  ),
                ],
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 6, right: 4),
            child: Text(
              'لما تكون مخفية، اسحب من أسفل الشاشة لإظهارها مؤقتًا.',
              style: TextStyle(color: AppColors.sage, fontSize: 12),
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
      // ⚠️ العرض لازم يكون من المحفوظ محليًا فورًا (الهوية على آخر حالة
      // محفوظة). قبل كان بينتظر فايرستور فيعلّق للأبد بدون إنترنت.
      code = await StoreDirectoryService.instance.getStoredStoreCode();
      if (code == null) {
        try {
          code = await StoreDirectoryService.instance
              .getOrCreateStoreCode()
              .timeout(const Duration(seconds: 5));
        } catch (_) {}
      }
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
    final unsent = await SubscriptionService.instance.hasUnsentUniqueCodeRequest();
    if (mounted) setState(() {
      _status = 'pending';
      _attempts = attempts;
      _requesting = false;
    });
    // الطلب انحفظ محليًا بس ما وصل للإدارة (رفض قواعد/بلا نت) — منعلم الزبون
    // بدل ما نخليه يظن إنه وصل، وبيُعاد الإرسال تلقائيًا بالمزامنة الجاية.
    if (unsent && mounted) {
      final err = SubscriptionService.instance.lastUniqueCodeRequestError;
      AppToast.show(
          context,
          'لم يصل طلبك للإدارة بعد، سنعيد المحاولة تلقائيًا'
          '${err == null ? '' : ' ($err)'}');
    }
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
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(_code!,
                  maxLines: 1,
                  style: const TextStyle(
                      color: AppColors.teal, fontWeight: FontWeight.w800, fontSize: 26)),
            ),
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
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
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
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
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
            const Text('جدّد اشتراكك لإعادة تفعيل التوثيق وشارته والهوية الرقمية',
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
            child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24.6),
              boxShadow: [
                BoxShadow(color: Colors.black.withOpacity(.05), blurRadius: 10),
              ],
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Transform.translate(
 offset: const Offset(0, kBadgeLift),
                      child: const Icon(Icons.verified_rounded, color: AppColors.charcoal, size: 17),
                    ),
                    const SizedBox(width: 7),
                    Flexible(
                      child: Text(
                        _name,
                        style: AppFonts.tajawal(fontSize: 19, fontWeight: FontWeight.w700, color: AppColors.charcoal).copyWith(height: 1),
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
                    Expanded(child: Divider(color: AppColors.charcoal.withOpacity(.3))),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Icon(Icons.diamond_outlined, color: AppColors.charcoal.withOpacity(.7), size: 13),
                    ),
                    Expanded(child: Divider(color: AppColors.charcoal.withOpacity(.3))),
                  ],
                ),
                const SizedBox(height: 16),
                Text('الرقم الفريد', style: AppFonts.tajawal(color: AppColors.charcoal, fontSize: 11)),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(_code ?? '',
                      maxLines: 1,
                      style: const TextStyle(
                          color: AppColors.charcoal, fontWeight: FontWeight.w800, fontSize: 26, letterSpacing: 4)),
                ),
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
          color: AppColors.charcoal.withOpacity(.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.charcoal.withOpacity(.35)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SvgPicture.string(iconSvg, width: 20, height: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(text,
                  style: AppFonts.tajawal(fontSize: 12.5, color: AppColors.charcoal),
                  overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    );
  }
}
