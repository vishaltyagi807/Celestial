import 'dart:math' as math;

import 'package:celestial/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

class OrbitLogo extends StatefulWidget {
  const OrbitLogo({super.key, this.size = 24, this.animate = false});

  static const asset = 'assets/branding/logo.png';

  final double size;
  final bool animate;

  @override
  State<OrbitLogo> createState() => _OrbitLogoState();
}

class _OrbitLogoState extends State<OrbitLogo>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  AnimationController _ensureController() =>
      _controller ??= AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 2800),
      );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _ensureController().repeat();
  }

  @override
  void didUpdateWidget(covariant OrbitLogo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate) {
      final controller = _ensureController();
      if (!controller.isAnimating) controller.repeat();
    } else {
      _controller?.stop();
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final image = Image.asset(
      OrbitLogo.asset,
      width: widget.size,
      height: widget.size,
      filterQuality: FilterQuality.medium,
    );
    final controller = _controller;
    if (!widget.animate || controller == null) return image;
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: controller,
        child: image,
        builder: (context, child) {
          final wave = (math.sin(controller.value * math.pi * 2) + 1) / 2;
          return Container(
            decoration: BoxDecoration(
              boxShadow: [
                BoxShadow(
                  color: palette.primary.withValues(alpha: 0.12 + wave * 0.18),
                  blurRadius: widget.size * (0.25 + wave * 0.2),
                  spreadRadius: -widget.size * 0.12,
                ),
              ],
            ),
            child: Transform.scale(scale: 1 + wave * 0.025, child: child),
          );
        },
      ),
    );
  }
}
