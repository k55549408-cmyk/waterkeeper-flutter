import 'package:flutter/material.dart';
import '../services/local_store_service.dart';
import '../services/store_directory_service.dart';
import '../theme.dart';

/// شاشة "بناء الهوية الرقمية" — كرت بشكل هوية شخصية حقيقية (مستطيلة)،
/// تظهر فقط للمتاجر الموثقة الحاصلة على رقمها الفريد. الاسم وشارة
/// التوثيق والرقم الفريد معروضة دومًا (غير قابلة للتعديل من هنا)، والحقول
/// الثلاث (إيميل / واتساب / إنستغرام) اختيارية وقابلة للتعديل والحفظ.
class DigitalIdentityScreen extends StatefulWidget {
  final String storeName;
  final String storeCode;
  const DigitalIdentityScreen({
    super.key,
    required this.storeName,
    required this.storeCode,
  });

  @override
  State<DigitalIdentityScreen> createState() => _DigitalIdentityScreenState();
}

class _DigitalIdentityScreenState extends State<DigitalIdentityScreen> {
  final _email = TextEditingController();
  final _whatsapp = TextEditingController();
  final _instagram = TextEditingController();
  bool _loading = true;
  bool _saving = false;
  bool _alreadyBuilt = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _email.text = await LocalStoreService.instance.getString(StorageKeys.identityEmail) ?? '';
    _whatsapp.text = await LocalStoreService.instance.getString(StorageKeys.identityWhatsapp) ?? '';
    _instagram.text = await LocalStoreService.instance.getString(StorageKeys.identityInstagram) ?? '';
    final built = await LocalStoreService.instance.getBool(StorageKeys.identityBuilt);
    if (mounted) setState(() {
      _alreadyBuilt = built;
      _loading = false;
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    await LocalStoreService.instance.setString(StorageKeys.identityEmail, _email.text.trim());
    await LocalStoreService.instance.setString(StorageKeys.identityWhatsapp, _whatsapp.text.trim());
    await LocalStoreService.instance.setString(StorageKeys.identityInstagram, _instagram.text.trim());
    await StoreDirectoryService.instance.pushIdentity(
      email: _email.text.trim(),
      whatsapp: _whatsapp.text.trim(),
      instagram: _instagram.text.trim(),
    );
    final alreadyBuilt = await LocalStoreService.instance.getBool(StorageKeys.identityBuilt);
    if (!alreadyBuilt) {
      await LocalStoreService.instance.setBool(StorageKeys.identityBuilt, true);
    } else {
      final raw = await LocalStoreService.instance.getString(StorageKeys.identityEditCount);
      final count = int.tryParse(raw ?? '0') ?? 0;
      await LocalStoreService.instance.setString(StorageKeys.identityEditCount, (count + 1).toString());
    }
    if (mounted) {
      setState(() => _saving = false);
      Navigator.of(context).pop(true);
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _whatsapp.dispose();
    _instagram.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgGradientBottom,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text('الهوية الرقمية'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    _idCard(),
                    const SizedBox(height: 28),
                    _field(_email, 'الإيميل (اختياري)', Icons.email_outlined, TextInputType.emailAddress),
                    const SizedBox(height: 14),
                    _field(_whatsapp, 'رقم واتساب (اختياري)', Icons.chat_outlined, TextInputType.phone),
                    const SizedBox(height: 14),
                    _field(_instagram, 'رابط إنستغرام (اختياري)', Icons.camera_alt_outlined, TextInputType.url),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _saving ? null : _save,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.goldBright,
                          foregroundColor: const Color(0xFF1B1206),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                        ),
                        child: _saving
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1B1206)))
                            : Text(_alreadyBuilt ? 'حفظ التعديلات' : 'بناء هوية متجري'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  /// الكرت نفسه — شكل هوية شخصية حقيقية: مستطيل، حواف مذهّبة، الاسم
  /// وشارة التوثيق أعلاه، الرقم الفريد بخط ذهبي أسفله.
  Widget _idCard() {
    return AspectRatio(
      aspectRatio: 1.58, // نسبة بطاقة هوية قياسية
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.panel2, AppColors.ink],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.goldBright, width: 1.4),
          boxShadow: [
            BoxShadow(color: AppColors.goldBright.withOpacity(.18), blurRadius: 20, spreadRadius: 1),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.gold.withOpacity(.6)),
                  ),
                  child: const Icon(Icons.water_drop_outlined, color: AppColors.goldBright, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(
                        text: widget.storeName,
                        style: AppFonts.tajawal(fontSize: 17, fontWeight: FontWeight.w700),
                      ),
                      const WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Icon(Icons.verified, color: AppColors.goldBright, size: 16),
                        ),
                      ),
                    ]),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const Spacer(),
            Divider(color: AppColors.goldBright.withOpacity(.25)),
            const SizedBox(height: 6),
            Text('الرقم الفريد', style: AppFonts.tajawal(color: AppColors.sage, fontSize: 11)),
            const SizedBox(height: 2),
            Text(
              widget.storeCode,
              style: const TextStyle(
                color: AppColors.goldBright,
                fontWeight: FontWeight.w800,
                fontSize: 24,
                letterSpacing: 2,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, IconData icon, TextInputType type) {
    return TextField(
      controller: c,
      keyboardType: type,
      style: AppFonts.tajawal(color: AppColors.ivory),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: AppColors.sage),
        prefixIcon: Icon(icon, color: AppColors.sage),
        filled: true,
        fillColor: AppColors.panel,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}
