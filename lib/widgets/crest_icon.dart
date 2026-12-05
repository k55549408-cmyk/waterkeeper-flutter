import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/widgets.dart';

/// شعار التطبيق (دائرة + قطرة ماء) — فحمي بالكامل.
/// [showRing] = false يخفي الحلقة الداخلية (للاستخدام داخل إطار دائري جاهز).
class CrestIcon extends StatelessWidget {
  final double size;
  final String ringColor;
  final String dropStroke;
  final String dropFill;
  final bool showRing;

  const CrestIcon({
    super.key,
    this.size = 52,
    this.ringColor = '#2A2C2E',
    this.dropStroke = '#2A2C2E',
    this.dropFill = 'rgba(42,44,46,0.12)',
    this.showRing = true,
  });

  /// الحالة العادية (فحمي).
  const CrestIcon.gold({super.key, this.size = 52, this.showRing = true})
      : ringColor = '#2A2C2E',
        dropStroke = '#2A2C2E',
        dropFill = 'rgba(42,44,46,0.12)';

  /// حالة الحظر (فحمي) — شكل مختلف: خط X بدل القطرة.
  factory CrestIcon.blocked({double size = 52}) => CrestIcon._danger(size: size);

  const CrestIcon._danger({this.size = 52})
      : ringColor = '#2A2C2E',
        dropStroke = '#2A2C2E',
        dropFill = '',
        showRing = true;

  @override
  Widget build(BuildContext context) {
    final isBlocked = dropFill.isEmpty;
    final ring = showRing
        ? '<circle cx="26" cy="26" r="24" stroke="$ringColor" stroke-width="1.4" opacity="0.6" fill="none"/>'
        : '';
    final svg = isBlocked
        ? '''
<svg viewBox="0 0 52 52" xmlns="http://www.w3.org/2000/svg">
  $ring
  <path d="M17 17l18 18M35 17L17 35" stroke="$dropStroke" stroke-width="2.4" stroke-linecap="round"/>
</svg>
'''
        : '''
<svg viewBox="0 0 52 52" xmlns="http://www.w3.org/2000/svg">
  $ring
  <path d="M26 12c6 8 10 13.5 10 19a10 10 0 0 1-20 0c0-5.5 4-11 10-19z" stroke="$dropStroke" stroke-width="1.6" fill="$dropFill"/>
</svg>
''';
    return SvgPicture.string(svg, width: size, height: size);
  }
}
