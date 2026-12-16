import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/theme/celestial_palette.dart';
import 'package:celestial/features/workspace/domain/api_request.dart';
import 'package:flutter/material.dart';

Color methodColor(HttpMethod method, CelestialPalette palette) {
  return switch (method) {
    HttpMethod.get => palette.success,
    HttpMethod.post => palette.warning,
    HttpMethod.put => palette.primary,
    HttpMethod.patch => palette.secondary,
    HttpMethod.delete => palette.danger,
    HttpMethod.head || HttpMethod.options => palette.textMuted,
  };
}

class MethodLabel extends StatelessWidget {
  const MethodLabel(
    this.method, {
    super.key,
    this.width = 40,
    this.fontSize = 10,
    this.short = true,
  });

  final HttpMethod method;
  final double? width;
  final double fontSize;
  final bool short;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      short ? method.shortLabel : method.label,
      maxLines: 1,
      overflow: TextOverflow.clip,
      style: AppTheme.mono(
        size: fontSize,
        color: methodColor(method, context.palette),
        weight: FontWeight.w700,
      ),
    );
    return width == null ? text : SizedBox(width: width, child: text);
  }
}
