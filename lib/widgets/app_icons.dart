import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// أيقونات مطابقة تمامًا (نفس الـ path) للأيقونات المستخدمة بالنسخة الأصلية.
class AppIcon extends StatelessWidget {
  final String path; // svg <path>/<line>/<polyline> elements only
  final double size;
  final Color color;

  const AppIcon(this.path, {super.key, this.size = 30, required this.color});

  static const products =
      'M20 7l-8-4-8 4m16 0l-8 4m8-4v10l-8 4m0-10L4 7m8 4v10M4 7v10l8 4';
  static const customerOuter = 'M6 2L3 6v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6l-3-4z';
  static const salesCheck = 'M9 11l3 3L22 4';
  static const salesBox = 'M21 12v7a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11';
  static const backupTray = 'M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4';

  @override
  Widget build(BuildContext context) {
    final hex = '#${color.value.toRadixString(16).substring(2)}';
    final svg = '''
<svg width="$size" height="$size" viewBox="0 0 24 24" fill="none" stroke="$hex" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <path d="$path"/>
</svg>
''';
    return SvgPicture.string(svg, width: size, height: size);
  }
}

/// أيقونة الزبون (حقيبة تسوّق) — تحتاج أكثر من عنصر واحد.
class CustomerIcon extends StatelessWidget {
  final double size;
  final Color color;
  const CustomerIcon({super.key, this.size = 30, required this.color});

  @override
  Widget build(BuildContext context) {
    final hex = '#${color.value.toRadixString(16).substring(2)}';
    final svg = '''
<svg width="$size" height="$size" viewBox="0 0 24 24" fill="none" stroke="$hex" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <path d="M6 2L3 6v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6l-3-4z"/>
  <line x1="3" y1="6" x2="21" y2="6"/>
  <path d="M16 10a4 4 0 0 1-8 0"/>
</svg>
''';
    return SvgPicture.string(svg, width: size, height: size);
  }
}

/// أيقونة الديون ($ دولار كامل: خط عمودي + منحنى S).
/// قبل هيك كانت مرسومة بمنحنى S لحاله بدون الخط العمودي، فكانت تطلع بشكل
/// حرف "S" وليس علامة "$" الحقيقية.
class DebtsIcon extends StatelessWidget {
  final double size;
  final Color color;
  const DebtsIcon({super.key, this.size = 30, required this.color});

  @override
  Widget build(BuildContext context) {
    final hex = '#${color.value.toRadixString(16).substring(2)}';
    final svg = '''
<svg width="$size" height="$size" viewBox="0 0 24 24" fill="none" stroke="$hex" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <line x1="12" y1="1" x2="12" y2="23"/>
  <path d="M17 5H9.5a3.5 3.5 0 0 0 0 7h5a3.5 3.5 0 0 1 0 7H6"/>
</svg>
''';
    return SvgPicture.string(svg, width: size, height: size);
  }
}

/// أيقونة "؟" (المساعدة) — نفس أسلوب الرسم بالخطوط (feather-style) المستخدم
/// بباقي الأيقونات المخصصة، بدل أيقونة Material الافتراضية غير المتناسقة.
class HelpIcon extends StatelessWidget {
  final double size;
  final Color color;
  const HelpIcon({super.key, this.size = 20, required this.color});

  @override
  Widget build(BuildContext context) {
    final hex = '#${color.value.toRadixString(16).substring(2)}';
    final svg = '''
<svg width="$size" height="$size" viewBox="0 0 24 24" fill="none" stroke="$hex" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <circle cx="12" cy="12" r="10"/>
  <path d="M9.09 9a3 3 0 0 1 5.83 1c0 2-3 3-3 3"/>
  <line x1="12" y1="17" x2="12.01" y2="17"/>
</svg>
''';
    return SvgPicture.string(svg, width: size, height: size);
  }
}

/// أيقونة "الإبلاغ عن مشكلة" (فقاعة محادثة) — بنفس أسلوب رسم الخطوط الموحّد.
class ChatIcon extends StatelessWidget {
  final double size;
  final Color color;
  const ChatIcon({super.key, this.size = 20, required this.color});

  @override
  Widget build(BuildContext context) {
    final hex = '#${color.value.toRadixString(16).substring(2)}';
    final svg = '''
<svg width="$size" height="$size" viewBox="0 0 24 24" fill="none" stroke="$hex" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <path d="M21 11.5a8.38 8.38 0 0 1-.9 3.8 8.5 8.5 0 0 1-7.6 4.7 8.38 8.38 0 0 1-3.8-.9L3 21l1.9-5.7a8.38 8.38 0 0 1-.9-3.8 8.5 8.5 0 0 1 4.7-7.6 8.38 8.38 0 0 1 3.8-.9h.5a8.48 8.48 0 0 1 8 8v.5z"/>
</svg>
''';
    return SvgPicture.string(svg, width: size, height: size);
  }
}

/// أيقونة تعديل الاسم (قلم) — بنفس أسلوب رسم الخطوط الموحّد.
class EditIcon extends StatelessWidget {
  final double size;
  final Color color;
  const EditIcon({super.key, this.size = 14, required this.color});

  @override
  Widget build(BuildContext context) {
    final hex = '#${color.value.toRadixString(16).substring(2)}';
    final svg = '''
<svg width="$size" height="$size" viewBox="0 0 24 24" fill="none" stroke="$hex" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <path d="M17 3a2.83 2.83 0 1 1 4 4L7.5 20.5 2 22l1.5-5.5z"/>
</svg>
''';
    return SvgPicture.string(svg, width: size, height: size);
  }
}
/// أيقونة سجل المبيعات (مستطيل مفتوح + علامة صح).
class SalesIcon extends StatelessWidget {
  final double size;
  final Color color;
  const SalesIcon({super.key, this.size = 30, required this.color});

  @override
  Widget build(BuildContext context) {
    final hex = '#${color.value.toRadixString(16).substring(2)}';
    final svg = '''
<svg width="$size" height="$size" viewBox="0 0 24 24" fill="none" stroke="$hex" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <path d="M9 11l3 3L22 4"/>
  <path d="M21 12v7a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h11"/>
</svg>
''';
    return SvgPicture.string(svg, width: size, height: size);
  }
}

/// أيقونة النسخة الاحتياطية (تنزيل إلى صندوق).
class BackupIcon extends StatelessWidget {
  final double size;
  final Color color;
  const BackupIcon({super.key, this.size = 30, required this.color});

  @override
  Widget build(BuildContext context) {
    final hex = '#${color.value.toRadixString(16).substring(2)}';
    final svg = '''
<svg width="$size" height="$size" viewBox="0 0 24 24" fill="none" stroke="$hex" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" xmlns="http://www.w3.org/2000/svg">
  <path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/>
  <polyline points="7 10 12 15 17 10"/>
  <line x1="12" y1="15" x2="12" y2="3"/>
</svg>
''';
    return SvgPicture.string(svg, width: size, height: size);
  }
}
