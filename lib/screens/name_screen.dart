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

  @override
  State<NameScreen> createState() => _NameScreenState();
}

class _NameScreenState extends State<NameScreen> {
  final _controller = TextEditingController();
  String? _error;
  int _changeCount = 0;
  static const _maxChanges = 2;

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
    if (mounted) setState(() => _changeCount = count);
  }

  Future<void> _save() async {
    if (_limitReached) return;
    final val = _controller.text.trim();
    if (val.isEmpty) {
      setState(() => _error = 'الرجاء إدخال اسم');
      return;
    }
    await LocalStoreService.instance.setString(StorageKeys.username, val);
    StoreDirectoryService.instance.pushToDirectory();
    if (widget.editMode) {
      final newCount = _changeCount + 1;
      await LocalStoreService.instance
          .setString(StorageKeys.nameChangeCount, newCount.toString());
      // العميل عدّل اسمه بنفسه من داخل التطبيق — لازم ننعكس فورًا على
      // مستند الجهاز بفايرستور، وإلا بضل الاسم القديم (أول اسم انسجل)
      // ظاهر بلوحة الأدمن حتى لو غيّره العميل عدة مرات بعدها.
      try {
        final deviceId = await SubscriptionService.instance.getDeviceId();
        await FirestoreService.instance.updateDeviceName(deviceId, val);
      } catch (_) {
        // بدون إنترنت: الاسم بيضل محفوظ محليًا، وبينعكس على فايرستور
        // بأول مزامنة تفعيل/تشغيل لاحقة تلقائيًا.
      }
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
                  style: const TextStyle(color: AppColors.ivory),
                  onSubmitted: (_) => _save(),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.black.withOpacity(.3),
                    hintText: 'اسمك',
                    hintStyle: const TextStyle(color: Colors.white38),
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
                  child: ElevatedButton(
                    onPressed: _limitReached ? null : _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.goldBright,
                      foregroundColor: const Color(0xFF1B1206),
                      disabledBackgroundColor: AppColors.goldBright.withOpacity(.3),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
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
