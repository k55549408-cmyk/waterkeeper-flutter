import 'package:flutter/material.dart';
import '../services/local_store_service.dart';
import '../services/firestore_service.dart';
import '../services/subscription_service.dart';
import '../services/store_directory_service.dart';
import '../theme.dart';

class NameScreen extends StatefulWidget {
  final bool editMode;
  final VoidCallback? onSaved;
  const NameScreen({super.key, this.editMode = false, this.onSaved});

  /// عدد مرات تعديل الاسم المسموحة. بعدها القلم بيختفي من الرئيسية
  /// وشاشة التعديل ما عاد تفتح.
  static const maxChanges = 2;

  /// أقصى عدد أحرف للاسم (مع المسافات) لحتى يضل متناسق بكبسولة الرئيسية.
  static const maxNameLength = 20;

  @override
  State<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends State<NameScreen> {
  final _controller = TextEditingController();
  String? _error;
  int _changeCount = 0;
  static const _maxChanges = NameScreen.maxChanges;

  bool get _limitReached => widget.editMode && _changeCount >= _maxChanges;

  @override
  void initState() {
    super.initState();
    if (widget.editMode) _loadExisting();
  }

  Future<void> _loadExisting() async {
    final name = await LocalStoreService.instance
        .getString(StorageKeys.username);
    if (name != null) _controller.text = name;
    final raw = await LocalStoreService.instance
        .getString(StorageKeys.nameChangeCount);
    final count = int.tryParse(raw ?? '0') ?? 0;
    if (!mounted) return;
    // حماية إضافية: لو انفتحت الشاشة بأي طريقة بعد استهلاك التغييرات،
    // بتسكّر حالها فورًا بدل ما تبين.
    if (count >= _maxChanges) {
      Navigator.of(context).maybePop();
      return;
    }
    setState(() => _changeCount = count);
  }

  Future<void> _save() async {
    if (_limitReached) return;
    final val = _controller.text.trim();
    if (val.isEmpty) {
      setState(() => _error = 'الرجاء إدخال اسم');
      return;
    }
    if (val.characters.length > NameScreen.maxNameLength) {
      setState(() => _error = 'الاسم لازم ما يزيد عن ${NameScreen.maxNameLength} حرف');
      return;
    }
    await LocalStoreService.instance.setString(StorageKeys.username, val);
    StoreDirectoryService.instance.pushToDirectory();
    if (widget.editMode) {
      final newCount = _changeCount + 1;
      await LocalStoreService.instance
          .setString(StorageKeys.nameChangeCount, newCount.toString());
    }
    // ⚠️ تصليح مهم: سابقًا هاد الجزء كان محصور بـ widget.editMode بس —
    // يعني أول إدخال لاسم (مش تعديل لاحق) ما كان يوصل لفايرستور إطلاقًا
    // هون. بالعادة هاد مش مشكلة لأن أول تسجيل بينعكس اسمه عبر إنشاء
    // المستند بمسار التفعيل. بس لو المستند أصلًا موجود من قبل (حساب
    // اتحذف واتاستعاد مثلًا)، باقي مسارات المزامنة ما بترفع الاسم إلا
    // وقت إنشاء مستند جديد من الصفر — فكان بضل الاسم القديم ظاهر بلوحة
    // الأدمن للأبد رغم إدخال اسم جديد كليًا. هلق بننعكس دايمًا، أول مرة
    // أو تعديل لاحق، بلا فرق.
    try {
      final deviceId = await SubscriptionService.instance.getAccountKey();
      await FirestoreService.instance.updateDeviceName(deviceId, val);
    } catch (_) {
      // بدون إنترنت: الاسم بيضل محفوظ محليًا، وبينعكس على فايرستور
      // بأول مزامنة تفعيل/تشغيل لاحقة تلقائيًا.
    }
    if (!mounted) return;
    if (widget.editMode) {
      Navigator.of(context).pop();
    } else {
      widget.onSaved?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return LuxuryBackground(
      child: Scaffold(
      backgroundColor: Colors.transparent,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.editMode ? 'تعديل الاسم' : 'مرحبًا بك',
                  style: const TextStyle(
                    color: AppColors.ivory,
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'ما اسمك؟',
                  style: TextStyle(color: AppColors.sage, fontSize: 14),
                ),
                const SizedBox(height: 22),
                TextField(
                  controller: _controller,
                  enabled: !_limitReached,
                  textAlign: TextAlign.center,
                  autofocus: true,
                  maxLength: NameScreen.maxNameLength,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  style: const TextStyle(color: AppColors.ivory),
                  onSubmitted: (_) => _save(),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: AppColors.panel,
                    hintText: 'اسمك',
                    hintStyle: const TextStyle(color: Colors.black38),
                    counterStyle: const TextStyle(color: AppColors.sage, fontSize: 11),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 14),
                  ),
                ),
                if (widget.editMode) ...[
                  const SizedBox(height: 8),
                  Text(
                    _limitReached
                        ? 'عزيزي العميل لقد وصلت للحد الأقصى لتغيير اسم متجرك، لا يمكن تعديل الاسم بعد الآن'
                        : 'باقيلك ${_maxChanges - _changeCount} من ${_maxChanges} تغييرات للاسم.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: _limitReached ? AppColors.danger : AppColors.sage,
                        fontSize: 11),
                  ),
                ],
                const SizedBox(height: 10),
                SizedBox(
                  height: 20,
                  child: Text(
                    _error ?? '',
                    style: const TextStyle(color: AppColors.danger, fontSize: 13),
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: AppButton(
                    onPressed: _limitReached ? null : _save,
                    child: const Text('حفظ'),
                  ),
                ),
                if (widget.editMode) ...[
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('إلغاء',
                        style: TextStyle(color: AppColors.sage)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
    );
  }
}
