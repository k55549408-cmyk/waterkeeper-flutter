import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/pin_service.dart';
import '../theme.dart';

enum _Step { current, fresh, confirm }

/// تغيير رمز PIN بثلاث خطوات: الرمز الحالي ← الرمز الجديد ← تأكيده.
/// التحقق من الرمز الحالي بيمرّ عبر PinService.attempt فبيطبّق نفس حد
/// المحاولات والقفل المؤقت يلي بشاشة القفل (ما بتصير ثغرة تخمين من هون).
/// بيرجع true لما يتغيّر الرمز فعلًا.
class ChangePinDialog extends StatefulWidget {
  const ChangePinDialog({super.key});

  @override
  State<ChangePinDialog> createState() => _ChangePinDialogState();
}

class _ChangePinDialogState extends State<ChangePinDialog> {
  _Step _step = _Step.current;
  final _c = TextEditingController();
  String _newPin = '';
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  String get _title => switch (_step) {
        _Step.current => 'أدخل الرمز الحالي',
        _Step.fresh => 'أدخل الرمز الجديد',
        _Step.confirm => 'أعد إدخال الرمز الجديد',
      };

  String get _button => _step == _Step.confirm ? 'حفظ الرمز' : 'التالي';

  Future<void> _next() async {
    final v = _c.text.trim();
    if (v.length != PinService.pinLength) {
      setState(() => _error = 'الرمز لازم يكون ${PinService.pinLength} أرقام');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_step == _Step.current) {
        final r = await PinService.instance.attempt(v);
        if (!mounted) return;
        _c.clear();
        if (r.success) {
          setState(() {
            _step = _Step.fresh;
            _busy = false;
          });
        } else {
          setState(() {
            _busy = false;
            _error = r.lockoutSeconds != null
                ? 'تم قفل المحاولات مؤقتًا، جرّب بعد ${r.lockoutSeconds} ثانية'
                : 'الرمز غير صحيح — تبقّى ${r.remainingAttempts} محاولات';
          });
        }
      } else if (_step == _Step.fresh) {
        final same = await PinService.instance.verifyPin(v);
        if (!mounted) return;
        if (same) {
          _c.clear();
          setState(() {
            _busy = false;
            _error = 'الرمز الجديد لازم يختلف عن الحالي';
          });
        } else {
          _newPin = v;
          _c.clear();
          setState(() {
            _step = _Step.confirm;
            _busy = false;
          });
        }
      } else {
        if (v != _newPin) {
          _c.clear();
          setState(() {
            _step = _Step.fresh;
            _newPin = '';
            _busy = false;
            _error = 'الرمزان غير متطابقين، أعد إدخال الرمز الجديد';
          });
          return;
        }
        await PinService.instance.setPin(v);
        if (mounted) Navigator.of(context).pop(true);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'حدث خطأ، حاول مرة أخرى';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppColors.panel2,
      title: Text('تغيير رمز PIN', style: AppFonts.tajawal(fontWeight: FontWeight.w800, fontSize: 17, color: AppColors.goldBright)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_title,
              style: AppFonts.tajawal(fontSize: 13.5, color: AppColors.sage)),
          const SizedBox(height: 14),
          TextField(
            controller: _c,
            autofocus: true,
            obscureText: true,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            maxLength: PinService.pinLength,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: const TextStyle(
                color: AppColors.ivory, fontSize: 24, letterSpacing: 12),
            decoration: const InputDecoration(counterText: ''),
            onSubmitted: (_) => _busy ? null : _next(),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(_error!,
                  textAlign: TextAlign.center,
                  style: AppFonts.tajawal(color: AppColors.danger, fontSize: 12)),
            ),
        ],
      ),
      actionsAlignment: MainAxisAlignment.spaceBetween,
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('إلغاء'),
        ),
        SizedBox(
          width: 130,
          child: AppButton(
            height: 44,
            onPressed: _busy ? null : _next,
            child: _busy
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Color(0xFF241705)))
                : Text(_button, style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ),
      ],
    );
  }
}
