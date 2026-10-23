import 'package:flutter/material.dart';
import '../models/issue.dart';
import '../theme.dart';

/// رسالة واحدة ضمن محادثة (سواء رسالة بلاغ أو رد).
class ChatMsg {
  final int at; // ميلي ثانية
  final String text;
  final bool fromUser; // true = صاحب المتجر، false = المطوّر
  const ChatMsg(this.at, this.text, this.fromUser);
}

/// يبني رسائل محادثة بشكل تطبيقات التواصل، مشترك بين شاشة "بلاغاتي" عند
/// صاحب المتجر وشاشة الشكاوى عند المطوّر:
///  - الرسائل مرتّبة من الأقدم للأحدث (الأحدث دايمًا بالآخر).
///  - شارة التاريخ بتظهر مرة وحدة بس: قبل أول رسالة بكل يوم.
///  - رسائل صاحب المتجر على اليمين بلون زيتي، وردود المطوّر على اليسار
///    بلون ذهبي، مع الوقت تحت كل رسالة.
class ChatThread {
  ChatThread._();

  /// يحوّل مجموعة بلاغات (محادثة وحدة أو أكتر) لرسائل: نص كل بلاغ + ردوده.
  static List<ChatMsg> messagesFromIssues(Iterable<Issue> issues) {
    final out = <ChatMsg>[];
    for (final i in issues) {
      out.add(ChatMsg(i.createdAt, i.text, true));
      for (final r in i.replies) {
        out.add(ChatMsg(r.at, r.text, r.from != 'admin'));
      }
    }
    return sorted(out);
  }

  /// ترتيب زمني ثابت (عند تساوي الوقت بنحافظ على ترتيب الإدخال).
  static List<ChatMsg> sorted(List<ChatMsg> msgs) {
    final idx = <ChatMsg, int>{};
    for (var k = 0; k < msgs.length; k++) {
      idx[msgs[k]] = k;
    }
    final copy = [...msgs];
    copy.sort((a, b) {
      final c = a.at.compareTo(b.at);
      return c != 0 ? c : idx[a]!.compareTo(idx[b]!);
    });
    return copy;
  }

  static String _hm(int ms) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  static String _dayLabel(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'اليوم';
    if (diff == 1) return 'أمس';
    return '${d.year}/${d.month}/${d.day}';
  }

  // ألوان بشكل واتساب بالوضع الداكن، مضبوطة على ثيم التطبيق (تيل/ذهبي).
  // رسائل صاحب المتجر بفقاعة ذهبية (هوية التطبيق)، وردود المطوّر بفقاعة غامقة.
  static const _outTop = Color(0xFFF0CE8A);
  static const _outBottom = Color(0xFFD9B06A);
  static const _outText = Color(0xFF2B1F08);
  static const _inBubble = Color(0xFF1B2D33); // ردود المطوّر
  static const _tickRead = Color(0xFF1565C0); // أزرق غامق يبين فوق الذهبي

  /// ودجتات المحادثة (شارات تاريخ + فقاعات) بترتيب من الأقدم للأحدث.
  /// [otherLabel]: الاسم الصغير فوق ردود المطوّر (مثلًا "المتجر" أو "ردّك").
  /// [showTicks]: علامتَي الصح على رسائل صاحب المتجر (رمادي = أُرسلت،
  /// أزرق = ردّ عليها المطوّر).
  static List<Widget> build(
    BuildContext context,
    List<ChatMsg> msgs, {
    String otherLabel = 'المتجر',
    bool showTicks = false,
  }) {
    final out = <Widget>[];
    final list = sorted(msgs);
    String? lastDay;
    ChatMsg? prev;
    for (final m in list) {
      final d = DateTime.fromMillisecondsSinceEpoch(m.at);
      final key = '${d.year}-${d.month}-${d.day}';
      final newDay = key != lastDay;
      if (newDay) {
        out.add(_dateChip(_dayLabel(d)));
        lastDay = key;
      }
      // أول رسالة بمجموعة متتالية من نفس المرسل = بتاخد "ذيل" الفقاعة.
      final first = prev == null || newDay || prev.fromUser != m.fromUser;
      final read = m.fromUser && list.any((x) => !x.fromUser && x.at >= m.at);
      out.add(_bubble(context, m, otherLabel, first, showTicks && m.fromUser, read));
      prev = m;
    }
    return out;
  }

  static Widget _dateChip(String label) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFF1B2D33).withOpacity(.92),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(label,
              style: const TextStyle(color: AppColors.sage, fontSize: 11.5)),
        ),
      ),
    );
  }

  static Widget _bubble(BuildContext context, ChatMsg m, String otherLabel,
      bool first, bool ticks, bool read) {
    final mine = m.fromUser;
    final maxWidth = MediaQuery.of(context).size.width * 0.78;
    final color = mine ? _outTop : _inBubble; // لون الذيل
    const r = Radius.circular(12);
    // الزاوية العلوية جهة الذيل مربّعة لأول رسالة بالمجموعة.
    final radius = BorderRadius.only(
      topLeft: (!mine && first) ? Radius.zero : r,
      topRight: (mine && first) ? Radius.zero : r,
      bottomLeft: r,
      bottomRight: r,
    );
    final bubble = Container(
      constraints: BoxConstraints(maxWidth: maxWidth),
      padding: const EdgeInsets.fromLTRB(11, 7, 11, 5),
      decoration: BoxDecoration(
        color: mine ? null : _inBubble,
        gradient: mine
            ? const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [_outTop, _outBottom],
              )
            : null,
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(.22),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!mine && first)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(otherLabel,
                  style: const TextStyle(
                      color: AppColors.goldBright,
                      fontSize: 12,
                      fontWeight: FontWeight.w700)),
            ),
          Text(m.text,
              style: TextStyle(
                  color: mine ? _outText : AppColors.ivory,
                  fontSize: 14.5,
                  height: 1.4)),
          const SizedBox(height: 2),
          Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Text(_hm(m.at),
                  style: TextStyle(
                      color: (mine ? _outText : AppColors.ivory).withOpacity(.6),
                      fontSize: 10.5)),
              if (ticks) ...[
                const SizedBox(width: 3),
                Icon(Icons.done_all_rounded,
                    size: 15,
                    color: read ? _tickRead : _outText.withOpacity(.55)),
              ],
            ],
          ),
        ],
      ),
    );

    // Alignment (مش AlignmentDirectional) = يمين/يسار فعلي بغض النظر عن RTL.
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(
        padding: EdgeInsets.only(
          top: first ? 8 : 2,
          left: mine ? 0 : 8,
          right: mine ? 8 : 0,
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            bubble,
            if (first)
              Positioned(
                top: 0,
                right: mine ? -7 : null,
                left: mine ? null : -7,
                child: CustomPaint(
                  size: const Size(8, 12),
                  painter: _TailPainter(color, mine),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// ذيل صغير للفقاعة (مثلث) على زاويتها العلوية الخارجية.
class _TailPainter extends CustomPainter {
  final Color color;
  final bool right;
  _TailPainter(this.color, this.right);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    if (right) {
      path
        ..moveTo(0, 0)
        ..lineTo(size.width, 0)
        ..lineTo(0, size.height)
        ..close();
    } else {
      path
        ..moveTo(size.width, 0)
        ..lineTo(0, 0)
        ..lineTo(size.width, size.height)
        ..close();
    }
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _TailPainter old) =>
      old.color != color || old.right != right;
}
