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

  /// عدد مرات تعديل الاسم المسموحة (بعدها يختفي القلم من الرئيسية).
  static const maxChanges = 2;

  /// أقصى عدد أحرف للاسم (مع المسافات).
  static const maxNameLength = 15;

  @override
  State<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends State<NameScreen> {
  final _controller = TextEditingController();
  String? _error;
  int _changeCount = 0;
  bool _saving = false;
  String _oldName = '';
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
    final raw = await LocalStoreService.instance
        .getString(StorageKeys.nameChangeCount);
    final count = int.tryParse(raw ?? '0') ?? 0;
    if (!mounted) return;
    // حماية: لو التغييرات خلصت ما بتظهر الشاشة أبدًا.
    if (count >= _maxChanges) {
      Navigator.of(context).maybePop();
      return;
    }
    if (name != null) {
      _oldName = name.trim();
      // الاسم القديم الأطول من الحد بيتقصّ بالحقل عشان يقدر يعدّله.
      _controller.text = name.characters.take(NameScreen.maxNameLength).toString();
    }
    setState(() => _changeCount = count);
  }

  Future<void> _save() async {
    if (_limitReached || _saving) return;
    final val = _controller.text.trim();
    if (val.isEmpty) {
      setState(() => _error = 'الرجاء إدخال اسم');
      return;
    }
    if (val.characters.length > NameScreen.maxNameLength) {
      setState(() => _error =
          'الاسم لازم ما يزيد عن ${NameScreen.maxNameLength} حرف');
      return;
    }
    if (widget.editMode) {
      await _saveEdit(val);
    } else {
      await _saveFirst(val);
    }
  }

  /// أول إدخال للاسم (مش تعديل): نفس السلوك الأصلي.
  Future<void> _saveFirst(String val) async {
    await LocalStoreService.instance.setString(StorageKeys.username, val);
    StoreDirectoryService.instance.pushToDirectory();
    try {
      final deviceId = await SubscriptionService.instance.getAccountKey();
      await FirestoreService.instance.updateDeviceName(deviceId, val);
    } catch (_) {
      // بدون إنترنت: الاسم بيضل محفوظ محليًا، وبينعكس على فايرستور
      // بأول مزامنة تفعيل/تشغيل لاحقة تلقائيًا.
    }
    if (!mounted) return;
    widget.onSaved?.call();
  }

  /// تعديل الاسم: فوري وبدون إعادة تشغيل، لكن ما بينحفظ ولا بينحسب من
  /// التغييرات المسموحة إلا بعد ما يوصل لكل مكان: السيرفر (لوحة المطوّر)،
  /// ودليل المتاجر (تطبيق الزبون والهوية الرقمية). لو فشل أي جزء بنرجّع
  /// الاسم القديم كما كان ولا بنخسّر العميل أي محاولة.
  Future<void> _saveEdit(String val) async {
    if (val == _oldName) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final local = LocalStoreService.instance;
    String? deviceId;
    var serverTouched = false;
    var localTouched = false;
    var ok = false;
    try {
      deviceId = await SubscriptionService.instance.getAccountKey();
      // 1) السيرفر (لوحة المطوّر).
      final written = await FirestoreService.instance
          .updateDeviceName(deviceId, val)
          .timeout(const Duration(seconds: 12));
      serverTouched = true;
      if (written) {
        // 2) محليًا (لازم قبل الدليل لأنه بيقرأ الاسم من التخزين المحلي).
        await local.setString(StorageKeys.username, val);
        localTouched = true;
        // 3) دليل المتاجر → تطبيق الزبون + الهوية الرقمية.
        ok = await StoreDirectoryService.instance.pushToDirectory();
      }
    } catch (_) {
      ok = false;
    }
    if (ok) {
      await local.setString(
          StorageKeys.nameChangeCount, (_changeCount + 1).toString());
      if (!mounted) return;
      Navigator.of(context).pop();
      return;
    }
    // فشل: رجوع كامل للاسم القديم بكل مكان انلمس.
    if (localTouched) {
      await local.setString(StorageKeys.username, _oldName);
    }
    if (serverTouched && deviceId != null && _oldName.isNotEmpty) {
      try {
        await FirestoreService.instance
            .updateDeviceName(deviceId, _oldName)
            .timeout(const Duration(seconds: 8));
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _error = 'تعذّر تحديث الاسم. تأكد من الإنترنت وحاول مرة أخرى';
    });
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
                  enabled: !_limitReached && !_saving,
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
                    counterStyle:
                        const TextStyle(color: AppColors.sage, fontSize: 11),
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
                  height: 36,
                  child: Text(
                    _error ?? '',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.danger, fontSize: 13),
                  ),
                ),
                SizedBox(
                  width: double.infinity,
                  child: AppButton(
                    onPressed: _limitReached ? null : _save,
                    loading: _saving,
                    child: const Text('حفظ'),
                  ),
                ),
                if (widget.editMode) ...[
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: _saving ? null : () => Navigator.of(context).pop(),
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
