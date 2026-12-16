import 'package:celestial/core/theme/celestial_palette.dart';
import 'package:flutter/material.dart';

class PaletteTheme extends ThemeExtension<PaletteTheme> {
  const PaletteTheme(this.palette);

  final CelestialPalette palette;

  @override
  PaletteTheme copyWith({CelestialPalette? palette}) =>
      PaletteTheme(palette ?? this.palette);

  @override
  PaletteTheme lerp(covariant ThemeExtension<PaletteTheme>? other, double t) =>
      other is PaletteTheme && t >= 0.5 ? other : this;
}

extension PaletteContext on BuildContext {
  CelestialPalette get palette =>
      Theme.of(this).extension<PaletteTheme>()?.palette ??
      CelestialPalettes.nebula;
}

class AppTheme {
  AppTheme._();

  static const uiFont = 'Segoe UI';
  static const monoFont = 'Cascadia Code';
  static const monoFallback = [
    'Cascadia Mono',
    'Consolas',
    'JetBrains Mono',
    'Menlo',
    'monospace',
  ];

  static TextStyle mono({
    double size = 12.5,
    Color? color,
    FontWeight weight = FontWeight.w400,
    double? height,
  }) {
    return TextStyle(
      fontFamily: monoFont,
      fontFamilyFallback: monoFallback,
      fontSize: size,
      color: color,
      fontWeight: weight,
      height: height,
    );
  }

  static TextStyle label(
    CelestialPalette palette, {
    Color? color,
    double size = 11,
  }) {
    return TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.8,
      color: color ?? palette.text,
    );
  }

  static ThemeData build(CelestialPalette p) {
    final scheme = ColorScheme(
      brightness: p.brightness,
      primary: p.primary,
      onPrimary: p.background,
      secondary: p.secondary,
      onSecondary: p.background,
      error: p.danger,
      onError: p.background,
      surface: p.surface,
      onSurface: p.text,
      onSurfaceVariant: p.textMuted,
      outline: p.border,
      outlineVariant: p.border,
      surfaceTint: Colors.transparent,
      surfaceContainerLowest: p.background,
      surfaceContainerLow: p.surface,
      surfaceContainer: p.surface,
      surfaceContainerHigh: p.surfaceRaised,
      surfaceContainerHighest: p.surfaceRaised,
    );
    final base = ThemeData(brightness: p.brightness, useMaterial3: true);
    final radius = BorderRadius.circular(2);

    OutlineInputBorder outline(Color color, [double width = 1]) {
      return OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: color, width: width),
      );
    }

    return ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      colorScheme: scheme,
      fontFamily: uiFont,
      scaffoldBackgroundColor: p.background,
      canvasColor: p.surface,
      dividerColor: p.border,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      hoverColor: p.primary.withValues(alpha: 0.06),
      focusColor: p.primary.withValues(alpha: 0.10),
      visualDensity: VisualDensity.compact,
      extensions: [PaletteTheme(p)],
      textTheme: base.textTheme.apply(
        bodyColor: p.text,
        displayColor: p.text,
        fontFamily: uiFont,
      ),
      iconTheme: IconThemeData(color: p.textMuted, size: 18),
      dividerTheme: DividerThemeData(color: p.border, thickness: 1, space: 1),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: p.background.withValues(alpha: p.isDark ? 0.55 : 0.7),
        hoverColor: p.primary.withValues(alpha: 0.03),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 10,
          vertical: 11,
        ),
        hintStyle: TextStyle(
          color: p.textMuted.withValues(alpha: 0.65),
          fontSize: 13,
        ),
        labelStyle: TextStyle(color: p.textMuted),
        border: outline(p.border),
        enabledBorder: outline(p.border),
        focusedBorder: outline(p.primary, 1.2),
        disabledBorder: outline(p.border.withValues(alpha: 0.5)),
        errorBorder: outline(p.danger),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: p.primary,
        selectionColor: p.primary.withValues(alpha: 0.28),
        selectionHandleColor: p.primary,
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 450),
        textStyle: TextStyle(color: p.text, fontSize: 11.5),
        decoration: BoxDecoration(
          color: p.surfaceRaised,
          border: Border.all(color: p.primary.withValues(alpha: 0.35)),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.surfaceRaised,
        surfaceTintColor: Colors.transparent,
        elevation: 8,
        shadowColor: Colors.black54,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: p.border),
        ),
        textStyle: TextStyle(color: p.text, fontSize: 13),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: p.surfaceRaised,
        contentTextStyle: TextStyle(color: p.text, fontSize: 13),
        elevation: 6,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: p.primary.withValues(alpha: 0.35)),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thickness: const WidgetStatePropertyAll(6),
        radius: Radius.zero,
        thumbColor: WidgetStateProperty.resolveWith((states) {
          final strong =
              states.contains(WidgetState.hovered) ||
              states.contains(WidgetState.dragged);
          return p.primary.withValues(alpha: strong ? 0.45 : 0.22);
        }),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: p.primary,
        linearTrackColor: p.border,
        circularTrackColor: Colors.transparent,
      ),
    );
  }
}
