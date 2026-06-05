import 'package:flutter/material.dart';
import 'package:vless_vpn_app/core/theme/app_theme.dart';

class TechGridBackground extends StatelessWidget {
  final Widget child;
  final bool showGlow;

  const TechGridBackground({
    super.key,
    required this.child,
    this.showGlow = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.background,
            gradient: showGlow
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      AppColors.primary.withValues(alpha: context.isDarkTheme ? 0.08 : 0.05),
                      colors.background,
                      AppColors.accent.withValues(alpha: context.isDarkTheme ? 0.05 : 0.03),
                    ],
                  )
                : null,
          ),
        ),
        CustomPaint(
          painter: _GridPainter(color: colors.grid.withValues(alpha: 0.55)),
        ),
        child,
      ],
    );
  }
}

class _GridPainter extends CustomPainter {
  final Color color;

  const _GridPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 0.5;

    const step = 28.0;
    for (double x = 0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter oldDelegate) =>
      oldDelegate.color != color;
}
