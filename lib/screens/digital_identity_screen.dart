import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../services/local_store_service.dart';
import '../services/store_directory_service.dart';
import '../theme.dart';

const whatsappBrandSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">
  <circle cx="16" cy="16" r="16" fill="#25D366"/>
  <path fill="#FFFFFF" d="M16 6c-5.5 0-10 4.5-10 10 0 1.8.5 3.5 1.3 5L6 26l5.2-1.4c1.4.8 3.1 1.2 4.8 1.2 5.5 0 10-4.5 10-10S21.5 6 16 6zm5.9 14.3c-.2.7-1.4 1.3-2 1.4-.5.1-1.1.1-1.8-.1-.4-.1-1-.3-1.7-.6-3-1.3-4.9-4.3-5.1-4.5-.1-.2-1.2-1.6-1.2-3.1s.8-2.2 1.1-2.5c.3-.3.6-.4.8-.4h.6c.2 0 .5 0 .7.5.3.7.9 2.2 1 2.4.1.2.1.4 0 .6-.1.2-.2.4-.4.6-.2.2-.4.5-.6.6-.2.2-.4.4-.2.8.2.4 1 1.6 2.1 2.6 1.4 1.3 2.6 1.7 3 1.9.4.2.6.1.8-.1.2-.2.9-1 1.1-1.4.2-.4.5-.3.8-.2.3.1 2 1 2.4 1.1.4.2.6.3.7.5.1.2.1.9-.1 1.6z"/>
</svg>
''';

const instagramBrandSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">
  <defs>
    <linearGradient id="ig" x1="0%" y1="100%" x2="100%" y2="0%">
      <stop offset="0%" stop-color="#FFDB73"/>
      <stop offset="25%" stop-color="#F58529"/>
      <stop offset="50%" stop-color="#DD2A7B"/>
      <stop offset="75%" stop-color="#8134AF"/>
      <stop offset="100%" stop-color="#515BD4"/>
    </linearGradient>
  </defs>
  <rect x="0" y="0" width="32" height="32" rx="9" fill="url(#ig)"/>
  <rect x="8" y="8" width="16" height="16" rx="5" fill="none" stroke="#FFFFFF" stroke-width="2"/>
  <circle cx="16" cy="16" r="4" fill="none" stroke="#FFFFFF" stroke-width="2"/>
  <circle cx="21.5" cy="10.5" r="1.2" fill="#FFFFFF"/>
</svg>
''';

const mailBrandSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">
  <rect x="0" y="0" width="32" height="32" rx="9" fill="#3B82F6"/>
  <path fill="none" stroke="#FFFFFF" stroke-width="2" stroke-linejoin="round" d="M7 10h18v12H7z"/>
  <path fill="none" stroke="#FFFFFF" stroke-width="2" stroke-linejoin="round" d="M7 10l9 7 9-7"/>
</svg>
''';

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
    return LuxuryBackground(
      child: Scaffold(
      backgroundColor: Colors.transparent,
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
                    _field(_email, 'الإيميل (اختياري)', mailBrandSvg, TextInputType.emailAddress),
                    const SizedBox(height: 14),
                    _field(
                      _whatsapp,
                      'رقم واتساب (اختياري)',
                      whatsappBrandSvg,
                      TextInputType.phone,
                      helperText: 'لازم تضيف مفتاح الدولة قبل الرقم بدون صفر البداية، مثال: 962791234567',
                    ),
                    const SizedBox(height: 14),
                    _field(_instagram, 'رابط إنستغرام (اختياري)', instagramBrandSvg, TextInputType.url),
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
    ),
    );
  }

  /// الكرت نفسه — شكل هوية شخصية حقيقية: مستطيل، حواف مذهّبة، الاسم
  /// وشارة التوثيق أعلاه، الرقم الفريد بخط ذهبي أسفله.
  Widget _idCard() {
    return GoldGradientBorder(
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
                child: const Icon(Icons.verified, color: AppColors.goldBright, size: 17),
              ),
              const SizedBox(width: 7),
              Flexible(
                child: Text(
                  widget.storeName,
                  style: AppFonts.tajawal(fontSize: 19, fontWeight: FontWeight.w700).copyWith(height: 1),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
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
          Text(
            widget.storeCode,
            style: const TextStyle(
              color: AppColors.goldBright,
              fontWeight: FontWeight.w800,
              fontSize: 26,
              letterSpacing: 4,
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, String iconSvg, TextInputType type, {String? helperText}) {
    return TextField(
      controller: c,
      keyboardType: type,
      style: AppFonts.tajawal(color: AppColors.ivory),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: AppColors.sage),
        helperText: helperText,
        helperMaxLines: 2,
        helperStyle: const TextStyle(color: AppColors.sage, fontSize: 11.5),
        prefixIcon: Padding(
          padding: const EdgeInsets.all(10),
          child: SvgPicture.string(iconSvg, width: 26, height: 26),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 46, minHeight: 46),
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
