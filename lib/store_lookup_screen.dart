import 'package:flutter/material.dart';
import '../services/store_lookup_service.dart';
import 'store_products_screen.dart';
import '../theme.dart';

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
      if (result != null && result.verified && mounted) {
        Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => StoreProductsScreen(storeCode: code, store: result),
        ));
      }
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
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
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
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: r.name,
                      style: AppFonts.tajawal(fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                    if (r.verified)
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Icon(Icons.verified, color: AppColors.goldBright, size: 16),
                        ),
                      ),
                  ],
                ),
                textAlign: TextAlign.center,
              ),
              if (r.verified) ...[
                const SizedBox(height: 6),
                Text('متجر موثّق', style: AppFonts.tajawal(color: AppColors.sage, fontSize: 12)),
              ],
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
}
