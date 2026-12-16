import 'package:flutter/material.dart';

enum PaletteRole {
  background('Background'),
  surface('Surface'),
  surfaceRaised('Raised surface'),
  border('Border'),
  primary('Primary accent'),
  secondary('Secondary accent'),
  text('Text'),
  textMuted('Muted text'),
  success('Success'),
  warning('Warning'),
  danger('Danger');

  const PaletteRole(this.label);

  final String label;
}

class CelestialPalette {
  const CelestialPalette({
    required this.id,
    required this.name,
    required this.brightness,
    required this.colors,
    this.builtIn = false,
  });

  final String id;
  final String name;
  final Brightness brightness;
  final Map<PaletteRole, Color> colors;
  final bool builtIn;

  bool get isDark => brightness == Brightness.dark;

  Color colorOf(PaletteRole role) =>
      colors[role] ?? CelestialPalettes.nebula.colors[role]!;

  Color get background => colorOf(PaletteRole.background);
  Color get surface => colorOf(PaletteRole.surface);
  Color get surfaceRaised => colorOf(PaletteRole.surfaceRaised);
  Color get border => colorOf(PaletteRole.border);
  Color get primary => colorOf(PaletteRole.primary);
  Color get secondary => colorOf(PaletteRole.secondary);
  Color get text => colorOf(PaletteRole.text);
  Color get textMuted => colorOf(PaletteRole.textMuted);
  Color get success => colorOf(PaletteRole.success);
  Color get warning => colorOf(PaletteRole.warning);
  Color get danger => colorOf(PaletteRole.danger);

  CelestialPalette copyWith({
    String? id,
    String? name,
    Brightness? brightness,
    Map<PaletteRole, Color>? colors,
    bool? builtIn,
  }) {
    return CelestialPalette(
      id: id ?? this.id,
      name: name ?? this.name,
      brightness: brightness ?? this.brightness,
      colors: colors ?? this.colors,
      builtIn: builtIn ?? this.builtIn,
    );
  }

  CelestialPalette withColor(PaletteRole role, Color color) =>
      copyWith(colors: {...colors, role: color});

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'brightness': isDark ? 'dark' : 'light',
    'colors': {
      for (final role in PaletteRole.values)
        role.name: colorToHex(colorOf(role)),
    },
  };

  factory CelestialPalette.fromJson(Map<String, dynamic> json) {
    final raw = json['colors'];
    final colors = <PaletteRole, Color>{};
    for (final role in PaletteRole.values) {
      final value = raw is Map ? raw[role.name] : null;
      colors[role] =
          (value is String ? colorFromHex(value) : null) ??
          CelestialPalettes.nebula.colors[role]!;
    }
    return CelestialPalette(
      id:
          json['id']?.toString() ??
          'custom-${DateTime.now().microsecondsSinceEpoch}',
      name: json['name']?.toString() ?? 'Custom',
      brightness: json['brightness'] == 'light'
          ? Brightness.light
          : Brightness.dark,
      colors: colors,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is CelestialPalette &&
      other.id == id &&
      other.name == name &&
      other.brightness == brightness &&
      PaletteRole.values.every((r) => other.colorOf(r) == colorOf(r));

  @override
  int get hashCode => Object.hash(
    id,
    name,
    brightness,
    Object.hashAll(PaletteRole.values.map(colorOf)),
  );
}

String colorToHex(Color color) {
  final value = color.toARGB32();
  final hex = value.toRadixString(16).padLeft(8, '0').toUpperCase();
  return (value >> 24) & 0xFF == 0xFF ? '#${hex.substring(2)}' : '#$hex';
}

Color? colorFromHex(String input) {
  var hex = input.replaceAll('#', '').trim();
  if (hex.length == 6) hex = 'FF$hex';
  if (hex.length != 8) return null;
  final value = int.tryParse(hex, radix: 16);
  return value == null ? null : Color(value);
}

class CelestialPalettes {
  CelestialPalettes._();

  static const defaultDarkId = 'nebula';
  static const defaultLightId = 'lunar';

  static final nebula = _palette(
    'nebula',
    'Nebula',
    Brightness.dark,
    background: 0xFF05070D,
    surface: 0xFF0A101D,
    surfaceRaised: 0xFF111B2E,
    border: 0xFF1B2A44,
    primary: 0xFF22D3EE,
    secondary: 0xFFA78BFA,
    text: 0xFFE2F1FF,
    textMuted: 0xFF6E83A3,
    success: 0xFF34D399,
    warning: 0xFFFBBF24,
    danger: 0xFFF87171,
  );

  static final solarFlare = _palette(
    'solar-flare',
    'Solar Flare',
    Brightness.dark,
    background: 0xFF0B0705,
    surface: 0xFF150E0A,
    surfaceRaised: 0xFF211610,
    border: 0xFF3A2618,
    primary: 0xFFFF9F1C,
    secondary: 0xFFFF4D6D,
    text: 0xFFFFF1E2,
    textMuted: 0xFFA48A74,
    success: 0xFF7BE495,
    warning: 0xFFFFD166,
    danger: 0xFFFF5C5C,
  );

  static final matrix = _palette(
    'matrix',
    'Matrix',
    Brightness.dark,
    background: 0xFF020805,
    surface: 0xFF06120B,
    surfaceRaised: 0xFF0C1E13,
    border: 0xFF143A22,
    primary: 0xFF39FF88,
    secondary: 0xFF00E5FF,
    text: 0xFFD5FFE4,
    textMuted: 0xFF5F9375,
    success: 0xFF39FF88,
    warning: 0xFFE8FF59,
    danger: 0xFFFF5370,
  );

  static final voidPulse = _palette(
    'void-pulse',
    'Void Pulse',
    Brightness.dark,
    background: 0xFF07040E,
    surface: 0xFF0F0A1C,
    surfaceRaised: 0xFF18112C,
    border: 0xFF2B1D4A,
    primary: 0xFFFF4FD8,
    secondary: 0xFF7C5CFF,
    text: 0xFFF3E8FF,
    textMuted: 0xFF8B7AAE,
    success: 0xFF5EEAD4,
    warning: 0xFFFDBA74,
    danger: 0xFFFF6B8B,
  );

  static final lunar = _palette(
    'lunar',
    'Lunar',
    Brightness.light,
    background: 0xFFE9EEF5,
    surface: 0xFFF8FAFD,
    surfaceRaised: 0xFFFFFFFF,
    border: 0xFFC9D3E1,
    primary: 0xFF0891B2,
    secondary: 0xFF7C3AED,
    text: 0xFF0B1324,
    textMuted: 0xFF5B6B85,
    success: 0xFF059669,
    warning: 0xFFB45309,
    danger: 0xFFDC2626,
  );

  static final daybreak = _palette(
    'daybreak',
    'Daybreak',
    Brightness.light,
    background: 0xFFF2EEE8,
    surface: 0xFFFBFAF7,
    surfaceRaised: 0xFFFFFFFF,
    border: 0xFFDCD3C5,
    primary: 0xFFD9480F,
    secondary: 0xFF0F766E,
    text: 0xFF1C1917,
    textMuted: 0xFF78716C,
    success: 0xFF15803D,
    warning: 0xFFB45309,
    danger: 0xFFB91C1C,
  );

  static final all = [nebula, solarFlare, matrix, voidPulse, lunar, daybreak];

  static CelestialPalette _palette(
    String id,
    String name,
    Brightness brightness, {
    required int background,
    required int surface,
    required int surfaceRaised,
    required int border,
    required int primary,
    required int secondary,
    required int text,
    required int textMuted,
    required int success,
    required int warning,
    required int danger,
  }) {
    return CelestialPalette(
      id: id,
      name: name,
      brightness: brightness,
      builtIn: true,
      colors: {
        PaletteRole.background: Color(background),
        PaletteRole.surface: Color(surface),
        PaletteRole.surfaceRaised: Color(surfaceRaised),
        PaletteRole.border: Color(border),
        PaletteRole.primary: Color(primary),
        PaletteRole.secondary: Color(secondary),
        PaletteRole.text: Color(text),
        PaletteRole.textMuted: Color(textMuted),
        PaletteRole.success: Color(success),
        PaletteRole.warning: Color(warning),
        PaletteRole.danger: Color(danger),
      },
    );
  }
}
