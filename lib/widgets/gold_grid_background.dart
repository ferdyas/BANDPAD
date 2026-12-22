import 'package:flutter/material.dart';

/// Shared Black–Gold gradient background with subtle dim-gold grid lines.
class GoldGridBackground extends StatelessWidget {
  const GoldGridBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1A1A1A), Color(0xFF0D0D0D), Color(0xFF080808)],
        ),
      ),
      child: CustomPaint(
        painter: _GoldGridPainter(),
        child: child,
      ),
    );
  }
}

class _GoldGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = const Color(0xFFFFD54F).withValues(alpha: 0.045)
      ..strokeWidth = 0.8;

    const double step = 44;
    for (double x = 0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
