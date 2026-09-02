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
    this.ringColor = '#C6A15B',
    this.dropStroke = '#DDBD7C',
    this.dropFill = 'rgba(198,161,91,0.12)',
  });

  /// حالة القفل العادية والرأسية (ذهبي).
  const CrestIcon.gold({super.key, this.size = 52})
      : ringColor = '#C6A15B',
        dropStroke = '#DDBD7C',
        dropFill = 'rgba(198,161,91,0.12)';

  /// حالة الحظر (أحمر) — شكل مختلف: خط X بدل القطرة.
  factory CrestIcon.blocked({double size = 52}) => CrestIcon._danger(size: size);

  const CrestIcon._danger({this.size = 52})
      : ringColor = '#C6685B',
        dropStroke = '#E1998E',
        dropFill = '';

  @override
  Widget build(BuildContext context) {
    final isBlocked = dropFill.isEmpty;
    final svg = isBlocked
        ? '''
<svg viewBox="0 0 52 52" xmlns="http://www.w3.org/2000/svg">
  <circle cx="26" cy="26" r="24" stroke="$ringColor" stroke-width="1.4" opacity="0.6" fill="none"/>
  <path d="M17 17l18 18M35 17L17 35" stroke="$dropStroke" stroke-width="2.4" stroke-linecap="round"/>
</svg>
'''
        : '''
<svg viewBox="0 0 52 52" xmlns="http://www.w3.org/2000/svg">
  <circle cx="26" cy="26" r="24" stroke="$ringColor" stroke-width="1.4" opacity="0.6" fill="none"/>
  <path d="M26 12c6 8 10 13.5 10 19a10 10 0 0 1-20 0c0-5.5 4-11 10-19z" stroke="$dropStroke" stroke-width="1.6" fill="rgba(198,161,91,0.12)"/>
</svg>
''';
    return SvgPicture.string(svg, width: size, height: size);
  }
}
