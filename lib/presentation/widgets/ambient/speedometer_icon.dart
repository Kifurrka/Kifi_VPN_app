import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Minimalist speedometer: an open arc with a needle line.
class SpeedometerIcon extends StatelessWidget {
  final double size;
  final Color color;

  const SpeedometerIcon({super.key, this.size = 20, required this.color});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _SpeedometerPainter(color: color),
    );
  }
}

class _SpeedometerPainter extends CustomPainter {
  final Color color;

  const _SpeedometerPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    // Matches the visual weight of stock Material icons (~1.5px at 20).
    final stroke = size.width * 0.075;
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - stroke;

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    // Open arc with the gap at the bottom (135° -> 405°, sweep 270°).
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      math.pi * 0.75,
      math.pi * 1.5,
      false,
      paint,
    );

    // Needle pointing to the upper right.
    const needleAngle = -math.pi / 4;
    final needleEnd = center +
        Offset(math.cos(needleAngle), math.sin(needleAngle)) * radius * 0.62;
    canvas.drawLine(center, needleEnd, paint);

    // Pivot dot.
    canvas.drawCircle(
      center,
      stroke * 0.55,
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant _SpeedometerPainter oldDelegate) =>
      oldDelegate.color != color;
}
