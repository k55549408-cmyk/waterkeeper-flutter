import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/store_lookup_service.dart';
import '../services/local_cache_service.dart';
import 'store_products_screen.dart';
import '../theme.dart';

const _whatsappSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">
  <circle cx="16" cy="16" r="16" fill="#25D366"/>
  <path fill="#FFFFFF" d="M16 6c-5.5 0-10 4.5-10 10 0 1.8.5 3.5 1.3 5L6 26l5.2-1.4c1.4.8 3.1 1.2 4.8 1.2 5.5 0 10-4.5 10-10S21.5 6 16 6zm5.9 14.3c-.2.7-1.4 1.3-2 1.4-.5.1-1.1.1-1.8-.1-.4-.1-1-.3-1.7-.6-3-1.3-4.9-4.3-5.1-4.5-.1-.2-1.2-1.6-1.2-3.1s.8-2.2 1.1-2.5c.3-.3.6-.4.8-.4h.6c.2 0 .5 0 .7.5.3.7.9 2.2 1 2.4.1.2.1.4 0 .6-.1.2-.2.4-.4.6-.2.2-.4.5-.6.6-.2.2-.4.4-.2.8.2.4 1 1.6 2.1 2.6 1.4 1.3 2.6 1.7 3 1.9.4.2.6.1.8-.1.2-.2.9-1 1.1-1.4.2-.4.5-.3.8-.2.3.1 2 1 2.4 1.1.4.2.6.3.7.5.1.2.1.9-.1 1.6z"/>
</svg>
''';

const _instagramSvg = '''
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

const _mailSvg = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32">
  <rect x="0" y="0" width="32" height="32" rx="9" fill="#3B82F6"/>
  <path fill="none" stroke="#FFFFFF" stroke-width="2" stroke-linejoin="round" d="M7 10h18v12H7z"/>
  <path fill="none" stroke="#FFFFFF" stroke-width="2" stroke-linejoin="round" d="M7 10l9 7 9-7"/>
</svg>
''';

class StoreLookupScreen extends StatefulWidget {
  const StoreLookupScreen({super.key});

  @override
  State<StoreLookupScreen> createState() => _StoreLookupScreenState();
}

enum _SearchState { idle, loading, found, notFound, suspended, error }

class _StoreLookupScreenState extends State<StoreLookupScreen> {
  final _controller = TextEditingController();
  _SearchState _state = _SearchState.idle;
  StoreResult? _result;
  String? _errorMessage;
  (String, StoreResult)? _lastStore;

  @override
  void initState() {
    super.initState();
    LocalCacheService.instance.getLastStore().then((v) {
      if (mounted) setState(() => _lastStore = v);
    });
  }

  Future<void> _search() async {
    final code = _controller.text.trim();
    if (code.isEmpty) return;
    setState(() => _state = _SearchState.loading);
    try {
      final result = await StoreLookupService.instance.lookup(code);
      setState(() {
        if (result != null && !result.verified) {
          _result = result;
          _state = _SearchState.suspended;
        } else if (result != null) {
          _result = result;
          _state = _SearchState.found;
        } else {
          _state = _SearchState.notFound;
        }
      });
    } catch (e) {
      setState(() {
        _state = _SearchState.error;
        _errorMessage = 'تعذّر الاتصال. تأكد من الإنترنت وحاول مرة أخرى';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgGradientBottom,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [AppColors.bgGradientTop, AppColors.bgGradientBottom],
          ),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Column(
              children: [
                const SizedBox(height: 60),
                Container(
                  width: 72,
                  height: 72,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.gold.withOpacity(.6)),
                  ),
                  child: const Icon(Icons.water_drop_outlined, color: AppColors.goldBright, size: 32),
                ),
                const SizedBox(height: 20),
                Text('ابحث عن متجرك', style: AppFonts.amiri(fontSize: 26)),
                const SizedBox(height: 6),
                Text('أدخل الرقم الفريد الذي أعطاك إياه صاحب المتجر',
                    textAlign: TextAlign.center,
                    style: AppFonts.tajawal(color: AppColors.sage, fontSize: 13)),
                const SizedBox(height: 32),
                TextField(
                  controller: _controller,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  style: AppFonts.tajawal(fontSize: 20, color: AppColors.ivory),
                  decoration: InputDecoration(
                    counterText: '',
                    hintText: '------',
                    hintStyle: const TextStyle(color: Colors.white24, letterSpacing: 6),
                    filled: true,
                    fillColor: AppColors.panel,
                    contentPadding: const EdgeInsets.symmetric(vertical: 16),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onSubmitted: (_) => _search(),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _state == _SearchState.loading ? null : _search,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.goldBright,
                      foregroundColor: const Color(0xFF1B1206),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                    ),
                    child: _state == _SearchState.loading
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF1B1206)))
                        : const Text('بحث'),
                  ),
                ),
                const SizedBox(height: 28),
                _resultArea(),
                const SizedBox(height: 24),
                Text(
                  'إذا كان جهازك غير متصل بالإنترنت سيظهر آخر متجر بحثت عنه، ولكن إذا عدّل صاحب المتجر أسعار منتجاته لن تتحدث إلا عند اتصالك بالإنترنت',
                  textAlign: TextAlign.center,
                  style: AppFonts.tajawal(color: AppColors.sage, fontSize: 11.5),
                ),
                if (_lastStore != null) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => StoreProductsScreen(
                            storeCode: _lastStore!.$1,
                            store: _lastStore!.$2,
                          ),
                        ));
                      },
                      icon: const Icon(Icons.history, color: AppColors.goldBright),
                      label: const Text('متابعة', style: TextStyle(color: AppColors.goldBright)),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.goldBright),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _resultArea() {
    switch (_state) {
      case _SearchState.found:
        final r = _result!;
        return Container(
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
                      r.name,
                      style: AppFonts.tajawal(fontSize: 18, fontWeight: FontWeight.w700).copyWith(height: 1),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (r.verified) ...[
                    const SizedBox(width: 6),
                    const Icon(Icons.verified, color: AppColors.goldBright, size: 16),
                  ],
                ],
              ),
              if (r.verified) ...[
                const SizedBox(height: 6),
                Text('متجر موثّق', style: AppFonts.tajawal(color: AppColors.sage, fontSize: 12)),
              ],
              if (r.whatsapp.isNotEmpty || r.email.isNotEmpty || r.instagram.isNotEmpty) ...[
                const SizedBox(height: 14),
                if (r.whatsapp.isNotEmpty) _identityRow(_whatsappSvg, r.whatsapp, _openWhatsapp),
                if (r.email.isNotEmpty) _identityRow(_mailSvg, r.email, _openEmail),
                if (r.instagram.isNotEmpty) _identityRow(_instagramSvg, r.instagram, _openInstagram),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    final code = _controller.text.trim();
                    await LocalCacheService.instance.saveLastStore(code, r);
                    if (!mounted) return;
                    Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => StoreProductsScreen(storeCode: code, store: r),
                    ));
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.goldBright,
                    foregroundColor: const Color(0xFF1B1206),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                  ),
                  child: const Text('عرض المنتجات'),
                ),
              ),
            ],
          ),
        );
      case _SearchState.notFound:
        return Text('لم يتم العثور على متجر بهذا الرقم',
            textAlign: TextAlign.center, style: AppFonts.tajawal(color: AppColors.danger));
      case _SearchState.suspended:
        return Text(
            'المتجر الذي تتعامل معه تم إيقاف توثيقه، ستتوفر معلومات منتجاته بمجرد إعادة توثيق حسابه',
            textAlign: TextAlign.center, style: AppFonts.tajawal(color: AppColors.danger));
      case _SearchState.error:
        return Text(_errorMessage ?? 'حدث خطأ',
            textAlign: TextAlign.center, style: AppFonts.tajawal(color: AppColors.danger));
      case _SearchState.idle:
      case _SearchState.loading:
        return const SizedBox.shrink();
    }
  }

  Future<void> _openWhatsapp(String value) async {
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    await launchUrl(Uri.parse('https://wa.me/$digits'), mode: LaunchMode.externalApplication);
  }

  Future<void> _openEmail(String value) async {
    await launchUrl(Uri(scheme: 'mailto', path: value));
  }

  Future<void> _openInstagram(String value) async {
    final url = value.startsWith('http') ? value : 'https://instagram.com/$value';
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  Widget _identityRow(String iconSvg, String text, Future<void> Function(String) onTap) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => onTap(text),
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
      ),
    );
  }
}
