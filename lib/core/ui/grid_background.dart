import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/theme/celestial_palette.dart';
import 'package:flutter/material.dart';

class GridBackground extends StatelessWidget {
  const GridBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _GridPainter(context.palette), child: child);
  }
}

class _GridPainter extends CustomPainter {
  _GridPainter(this.palette);

  final CelestialPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = palette.background);

    final glowStrength = palette.isDark ? 0.12 : 0.07;
    canvas.drawRect(
      rect,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                palette.primary.withValues(alpha: glowStrength),
                palette.primary.withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromCircle(
                center: Offset(size.width * 0.12, -size.height * 0.05),
                radius: size.longestSide * 0.6,
              ),
            ),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader =
            RadialGradient(
              colors: [
                palette.secondary.withValues(alpha: glowStrength * 0.8),
                palette.secondary.withValues(alpha: 0),
              ],
            ).createShader(
              Rect.fromCircle(
                center: Offset(size.width * 0.95, size.height * 1.05),
                radius: size.longestSide * 0.55,
              ),
            ),
    );

    const step = 28.0;
    final line = Paint()
      ..color = palette.border.withValues(alpha: palette.isDark ? 0.28 : 0.4)
      ..strokeWidth = 0.5;
    for (var x = 0.0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    }
    for (var y = 0.0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }

    final cross = Paint()
      ..color = palette.primary.withValues(alpha: 0.22)
      ..strokeWidth = 1;
    for (var x = 0.0; x <= size.width; x += step * 4) {
      for (var y = 0.0; y <= size.height; y += step * 4) {
        canvas.drawLine(Offset(x - 3, y), Offset(x + 3, y), cross);
        canvas.drawLine(Offset(x, y - 3), Offset(x, y + 3), cross);
      }
    }
  }

  @override
  bool shouldRepaint(_GridPainter oldDelegate) =>
      oldDelegate.palette != palette;
}
