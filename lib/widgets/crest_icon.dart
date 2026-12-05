import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter/widgets.dart';

/// شعار التطبيق (دائرة + قطرة ماء) — نفس SVG المستخدم بكل الشاشات بالأصل
/// (الرأسية، القفل، الحظر، الانتهاء)، بيتغيّر لونه فقط حسب الحالة.
class CrestIcon extends StatelessWidget {
  final double size;
  final String ringColor;
  final String dropStroke;
  final String dropFill;
  /// false = قطرة بس بدون الحلقة الداخلية (للرئيسية، لأن الإطار الخارجي
  /// إله حلقته الخاصة، فما بتطلع حلقتين).
  final bool showRing;

  const CrestIcon({
    super.key,
    this.size = 52,
    this.ringColor = '#0A5555',
    this.dropStroke = '#0A5555',
    this.dropFill = 'rgba(10,85,85,0.12)',
    this.showRing = true,
  });

  /// شعار الشاشة الرئيسية: رمادي فحمي، قطرة بس بدون حلقة داخلية.
  const CrestIcon.home({super.key, this.size = 52})
      : ringColor = '#2A2C2E',
        dropStroke = '#2A2C2E',
        dropFill = 'rgba(42,44,46,0.12)',
        showRing = false;

  /// حالة القفل العادية والرأسية (تركوازي).
  const CrestIcon.gold({super.key, this.size = 52})
      : ringColor = '#0A5555',
        dropStroke = '#0A5555',
        dropFill = 'rgba(10,85,85,0.12)',
        showRing = true;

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
