import 'dart:math';
import 'package:flutter/material.dart';
import '../theme.dart';

/// يطابق celebrateOverlay + playRenewalCelebration بالأصل: أنميشن كونفيتي
/// يظهر عند نجاح إدخال كود التفعيل (أول مرة أو أي تجديد لاحق).
class CelebrationOverlay extends StatefulWidget {
  final VoidCallback onDone;
  const CelebrationOverlay({super.key, required this.onDone});

  @override
  State<CelebrationOverlay> createState() => _CelebrationOverlayState();
}

class _ConfettiPiece {
  double x, y, vx, vy, rotation, rotationSpeed, size;
  Color color;
  _ConfettiPiece({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.rotation,
    required this.rotationSpeed,
    required this.size,
    required this.color,
  });
}

class _CelebrationOverlayState extends State<CelebrationOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  final _rand = Random();
  late final List<_ConfettiPiece> _pieces;

  static const _colors = [
    Color(0xFFEACB84),
    Color(0xFFC6A15B),
    Color(0xFF8A6B2E),
    Color(0xFFF3EFE6),
    Color(0xFF8FCFC4),
  ];

  @override
  void initState() {
    super.initState();
    _pieces = List.generate(140, (_) => _spawnPiece());
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..addListener(_step);
    _controller.forward();
    Future.delayed(const Duration(milliseconds: 2200), () {
      if (mounted) widget.onDone();
    });
  }

  _ConfettiPiece _spawnPiece() {
    return _ConfettiPiece(
      x: _rand.nextDouble(),
      y: -_rand.nextDouble() * 0.4,
      vx: (_rand.nextDouble() - 0.5) * 0.002,
      vy: 0.004 + _rand.nextDouble() * 0.004,
      rotation: _rand.nextDouble() * pi * 2,
      rotationSpeed: (_rand.nextDouble() - 0.5) * 0.2,
      size: 5 + _rand.nextDouble() * 6,
      color: _colors[_rand.nextInt(_colors.length)],
    );
  }

  void _step() {
    for (final p in _pieces) {
      p.x += p.vx;
      p.y += p.vy;
      p.rotation += p.rotationSpeed;
    }
    setState(() {});
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.black.withOpacity(.55),
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(painter: _ConfettiPainter(_pieces)),
          ),
          Center(
            child: GoldGradientBorder(
              radius: 18,
              width: 1.3,
              innerGradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.panelHighlight, AppColors.panel2],
              ),
              child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 26),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('تم التفعيل بنجاح', style: AppFonts.amiri(fontSize: 22)),
                  const SizedBox(height: 6),
                  Text('جدد الله عليك بالخير',
                      style: AppFonts.tajawal(color: AppColors.sage, fontSize: 13)),
                ],
              ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  final List<_ConfettiPiece> pieces;
  _ConfettiPainter(this.pieces);

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in pieces) {
      final dx = p.x * size.width;
      final dy = p.y * size.height;
      if (dy < -20 || dy > size.height + 20) continue;
      canvas.save();
      canvas.translate(dx, dy);
      canvas.rotate(p.rotation);
      final paint = Paint()..color = p.color;
      canvas.drawRect(
        Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.5),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) => true;
}
