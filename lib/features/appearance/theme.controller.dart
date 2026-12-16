import 'package:celestial/core/settings/settings.controller.dart';
import 'package:celestial/core/theme/celestial_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final allPalettesProvider = Provider<List<CelestialPalette>>((ref) {
  final custom = ref.watch(settingsProvider.select((s) => s.customThemes));
  return [...CelestialPalettes.all, ...custom];
});

final themeModeProvider = Provider<ThemeMode>((ref) {
  return switch (ref.watch(settingsProvider.select((s) => s.themeMode))) {
    'light' => ThemeMode.light,
    'system' => ThemeMode.system,
    _ => ThemeMode.dark,
  };
});

final darkPaletteProvider = Provider<CelestialPalette>((ref) {
  final id = ref.watch(settingsProvider.select((s) => s.darkThemeId));
  return _find(ref.watch(allPalettesProvider), id, Brightness.dark) ??
      CelestialPalettes.nebula;
});

final lightPaletteProvider = Provider<CelestialPalette>((ref) {
  final id = ref.watch(settingsProvider.select((s) => s.lightThemeId));
  return _find(ref.watch(allPalettesProvider), id, Brightness.light) ??
      CelestialPalettes.lunar;
});

CelestialPalette? _find(
  List<CelestialPalette> palettes,
  String id,
  Brightness brightness,
) {
  for (final palette in palettes) {
    if (palette.id == id && palette.brightness == brightness) return palette;
  }
  return null;
}

final themeControllerProvider = Provider<ThemeController>(
  (ref) => ThemeController(ref),
);

class ThemeController {
  ThemeController(this._ref);

  final Ref _ref;

  SettingsController get _settings => _ref.read(settingsProvider.notifier);

  void setMode(ThemeMode mode) =>
      _settings.apply((s) => s.copyWith(themeMode: mode.name));

  void select(CelestialPalette palette) {
    _settings.apply(
      (s) => s.copyWith(
        darkThemeId: palette.isDark ? palette.id : null,
        lightThemeId: palette.isDark ? null : palette.id,
        themeMode: s.themeMode == 'system'
            ? null
            : (palette.isDark ? 'dark' : 'light'),
      ),
    );
  }

  void saveCustom(CelestialPalette palette) {
    _settings.apply((s) {
      final exists = s.customThemes.any((t) => t.id == palette.id);
      return s.copyWith(
        customThemes: exists
            ? [for (final t in s.customThemes) t.id == palette.id ? palette : t]
            : [...s.customThemes, palette],
      );
    });
    select(palette);
  }

  void deleteCustom(String id) {
    _settings.apply(
      (s) => s.copyWith(
        customThemes: s.customThemes.where((t) => t.id != id).toList(),
        darkThemeId: s.darkThemeId == id
            ? CelestialPalettes.defaultDarkId
            : null,
        lightThemeId: s.lightThemeId == id
            ? CelestialPalettes.defaultLightId
            : null,
      ),
    );
  }
}
