import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/ui/chamfer_border.dart';
import 'package:flutter/material.dart';

class HudFrame extends StatelessWidget {
  const HudFrame({
    super.key,
    required this.child,
    this.cut = 12,
    this.color,
    this.borderColor,
    this.accentColor,
    this.glow = false,
    this.brackets = true,
    this.padding = EdgeInsets.zero,
  });

  final Widget child;
  final double cut;
  final Color? color;
  final Color? borderColor;
  final Color? accentColor;
  final bool glow;
  final bool brackets;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final accent = accentColor ?? p.primary;
    return DecoratedBox(
      decoration: ShapeDecoration(
        color: color ?? p.surface,
        shape: ChamferBorder(
          cut: cut,
          side: BorderSide(color: borderColor ?? p.border),
        ),
        shadows: glow
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: p.isDark ? 0.18 : 0.12),
                  blurRadius: 28,
                ),
              ]
            : null,
      ),
      child: CustomPaint(
        foregroundPainter: brackets ? _BracketPainter(accent, cut) : null,
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: ChamferBorder(cut: cut)),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class _BracketPainter extends CustomPainter {
  _BracketPainter(this.color, this.cut);

  final Color color;
  final double cut;

  @override
  void paint(Canvas canvas, Size size) {
    final strong = Paint()
      ..color = color.withValues(alpha: 0.9)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    final soft = Paint()
      ..color = color.withValues(alpha: 0.45)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke;
    final c = cut.clamp(0.0, size.shortestSide / 2);
    const arm = 18.0;
    const tick = 8.0;

    canvas.drawPath(
      Path()
        ..moveTo(0.5, c + arm)
        ..lineTo(0.5, c)
        ..lineTo(c, 0.5)
        ..lineTo(c + arm, 0.5),
      strong,
    );
    canvas.drawPath(
      Path()
        ..moveTo(size.width - 0.5, size.height - c - arm)
        ..lineTo(size.width - 0.5, size.height - c)
        ..lineTo(size.width - c, size.height - 0.5)
        ..lineTo(size.width - c - arm, size.height - 0.5),
      strong,
    );
    canvas.drawPath(
      Path()
        ..moveTo(size.width - tick, 0.5)
        ..lineTo(size.width - 0.5, 0.5)
        ..lineTo(size.width - 0.5, tick),
      soft,
    );
    canvas.drawPath(
      Path()
        ..moveTo(0.5, size.height - tick)
        ..lineTo(0.5, size.height - 0.5)
        ..lineTo(tick, size.height - 0.5),
      soft,
    );
  }

  @override
  bool shouldRepaint(_BracketPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.cut != cut;
}
