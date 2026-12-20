import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Pixel-perfect vector Google "G" logo painter.
/// Renders standard brand colors (Blue, Green, Yellow, Red) natively without external assets.
class GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final Offset center = Offset(w / 2, h / 2);
    final double radius = w / 2;

    final double strokeWidth = w * 0.22;

    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;

    final Rect arcRect = Rect.fromCircle(center: center, radius: radius - strokeWidth / 2);

    // 1. Red top arc (-210 to -315 deg / ~3.66 to 5.5 rad)
    paint.color = const Color(0xFFEA4335);
    canvas.drawArc(arcRect, -math.pi * 0.75, math.pi * 0.5, false, paint);

    // 2. Yellow left arc (-135 to -210 deg)
    paint.color = const Color(0xFFFBBC05);
    canvas.drawArc(arcRect, -math.pi * 1.15, math.pi * 0.4, false, paint);

    // 3. Green bottom arc (45 to 135 deg / 0.78 to 2.35 rad)
    paint.color = const Color(0xFF34A853);
    canvas.drawArc(arcRect, math.pi * 0.25, math.pi * 0.5, false, paint);

    // 4. Blue right arc and horizontal bar
    paint.color = const Color(0xFF4285F4);
    canvas.drawArc(arcRect, -math.pi * 0.25, math.pi * 0.5, false, paint);

    // Horizontal blue bar
    final Paint barPaint = Paint()
      ..style = PaintingStyle.fill
      ..color = const Color(0xFF4285F4);

    final double barHeight = strokeWidth;
    final Rect barRect = Rect.fromLTWH(
      w * 0.48,
      h * 0.5 - barHeight / 2,
      w * 0.52,
      barHeight,
    );
    canvas.drawRect(barRect, barPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class GoogleIcon extends StatelessWidget {
  final double size;

  const GoogleIcon({super.key, this.size = 20});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: GoogleLogoPainter(),
      ),
    );
  }
}
