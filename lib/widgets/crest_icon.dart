import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/widgets.dart';

/// شعار التطبيق (دائرة + قطرة ماء) — نفس SVG المستخدم بكل الشاشات بالأصل
/// (الرأسية، القفل، الحظر، الانتهاء)، بيتغيّر لونه فقط حسب الحالة.
class CrestIcon extends StatelessWidget {
  final double size;
  final String ringColor;
  final String dropStroke;
  final String dropFill;

  const CrestIcon({
    super.key,
    this.size = 52,
    this.ringColor = '#0A5555',
    this.dropStroke = '#0A5555',
    this.dropFill = 'rgba(10,85,85,0.12)',
  });

  /// حالة القفل العادية والرأسية (تركوازي).
  const CrestIcon.gold({super.key, this.size = 52})
      : ringColor = '#0A5555',
        dropStroke = '#0A5555',
        dropFill = 'rgba(10,85,85,0.12)';

  /// القطرة فقط بدون أي حلقة، بالرمادي الفحمي (للشاشة الرئيسية).
  const CrestIcon.drop({super.key, this.size = 52})
      : ringColor = '',
        dropStroke = '#2A2C2E',
        dropFill = 'drop';

  /// حالة الحظر (فحمي) — شكل مختلف: خط X بدل القطرة.
  factory CrestIcon.blocked({double size = 52}) => CrestIcon._danger(size: size);

  const CrestIcon._danger({this.size = 52})
      : ringColor = '#2A2C2E',
        dropStroke = '#2A2C2E',
        dropFill = '';

  @override
  Widget build(BuildContext context) {
    final isBlocked = dropFill.isEmpty;
    final dropOnly = dropFill == 'drop';
    final svg = dropOnly
        ? '''
<svg viewBox="12 9 28 36" xmlns="http://www.w3.org/2000/svg">
  <path d="M26 12c6 8 10 13.5 10 19a10 10 0 0 1-20 0c0-5.5 4-11 10-19z" stroke="$dropStroke" stroke-width="1.8" fill="rgba(42,44,46,0.12)" stroke-linejoin="round"/>
</svg>
'''
        : isBlocked
        ? '''
<svg viewBox="0 0 52 52" xmlns="http://www.w3.org/2000/svg">
  <circle cx="26" cy="26" r="24" stroke="$ringColor" stroke-width="1.4" opacity="0.6" fill="none"/>
  <path d="M17 17l18 18M35 17L17 35" stroke="$dropStroke" stroke-width="2.4" stroke-linecap="round"/>
</svg>
'''
        : '''
<svg viewBox="0 0 52 52" xmlns="http://www.w3.org/2000/svg">
  <circle cx="26" cy="26" r="24" stroke="$ringColor" stroke-width="1.4" opacity="0.6" fill="none"/>
  <path d="M26 12c6 8 10 13.5 10 19a10 10 0 0 1-20 0c0-5.5 4-11 10-19z" stroke="$dropStroke" stroke-width="1.6" fill="rgba(10,85,85,0.12)"/>
</svg>
''';
    return SvgPicture.string(svg, width: size, height: size);
  }
}
