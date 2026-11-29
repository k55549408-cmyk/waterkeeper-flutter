import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/sound_service.dart';
import '../theme.dart';

/// يحوّل الأرقام العربية (٠-٩) والفارسية (۰-۹) لأرقام لاتينية ويمنع أي حرف
/// غير رقم — لأنو كيبورد الهاتف العربي ممكن يكتب أرقام هندية.
class _DigitsFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final b = StringBuffer();
    for (final r in newValue.text.runes) {
      if (r >= 0x30 && r <= 0x39) {
        b.writeCharCode(r);
      } else if (r >= 0x660 && r <= 0x669) {
        b.writeCharCode(r - 0x660 + 0x30);
      } else if (r >= 0x6F0 && r <= 0x6F9) {
        b.writeCharCode(r - 0x6F0 + 0x30);
      }
    }
    final t = b.toString();
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

/// أداة الكمية: زر "−" وخانة رقم تنكتب مباشرة وزر "+".
/// الأب هو اللي بيقرّر القيمة النهائية (مثلاً بيقصّها حسب المخزون)، والأداة
/// بتتزامن مع القيمة الجديدة بعد كل تحديث.
class QtyStepper extends StatefulWidget {
  final int qty;
  final int min; // أقل قيمة مسموحة (1 للسلة، 0 لمخزون المنتج)
  final ValueChanged<int> onChanged;
  const QtyStepper({super.key, required this.qty, required this.onChanged, this.min = 1});

  @override
  State<QtyStepper> createState() => _QtyStepperState();
}

class _QtyStepperState extends State<QtyStepper> {
  late final TextEditingController _c = TextEditingController(text: '${widget.qty}');
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      // لما يطلع من الخانة وهي فاضية أو غلط، منرجّع آخر كمية صحيحة.
      if (!_focus.hasFocus) _sync(force: true);
    });
  }

  @override
  void didUpdateWidget(covariant QtyStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    // التعديل بعد انتهاء البناء حتى ما يصير setState أثناء build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sync();
    });
  }

  void _sync({bool force = false}) {
    if (int.tryParse(_c.text) == widget.qty) return;
    // أثناء الكتابة: لا تمسح الخانة لو هي فاضية (المستخدم عم يكتب رقم جديد).
    if (!force && _focus.hasFocus && _c.text.isEmpty) return;
    final t = '${widget.qty}';
    _c.value = TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// زر +/−: مساحة لمس 48×48 (الشكل المرئي 40×40) مع ripple حقيقي وصوت/اهتزاز.
  Widget _btn(IconData icon, VoidCallback? onTap) {
    final enabled = onTap != null;
    return SizedBox(
      width: 48,
      height: 48,
      child: Center(
        child: Material(
          color: enabled ? AppColors.teal : AppColors.panel2,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: enabled
                ? () {
                    SoundService.instance.click();
                    HapticFeedback.selectionClick();
                    onTap!();
                  }
                : null,
            splashColor: Colors.white.withOpacity(.25),
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(icon, size: 22, color: enabled ? Colors.white : AppColors.sage.withOpacity(.5)),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _btn(Icons.remove_rounded, widget.qty > widget.min ? () => widget.onChanged(widget.qty - 1) : null),
        const SizedBox(width: 2),
        SizedBox(
          width: 64,
          height: 40,
          child: TextField(
            controller: _c,
            focusNode: _focus,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            inputFormatters: [_DigitsFormatter(), LengthLimitingTextInputFormatter(7)],
            style: const TextStyle(color: AppColors.ivory, fontWeight: FontWeight.w700, fontSize: 14),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: AppColors.panel,
              contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: AppColors.goldSoft.withOpacity(.3)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: AppColors.goldSoft.withOpacity(.3)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.goldBright, width: 1.3),
              ),
            ),
            onChanged: (t) {
              final v = int.tryParse(t);
              if (v == null || v < widget.min) return; // فاضية/أقل من الحد: ننتظر لحد ما يكتب رقم صحيح
              widget.onChanged(v);
            },
            onSubmitted: (_) => _sync(force: true),
          ),
        ),
        const SizedBox(width: 2),
        _btn(Icons.add_rounded, () => widget.onChanged(widget.qty + 1)),
      ],
    );
  }
}
