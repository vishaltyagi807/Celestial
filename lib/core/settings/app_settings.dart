import 'package:celestial/core/theme/celestial_palette.dart';

class AppSettings {
  const AppSettings({
    this.themeMode = 'dark',
    this.darkThemeId = CelestialPalettes.defaultDarkId,
    this.lightThemeId = CelestialPalettes.defaultLightId,
    this.customThemes = const [],
    this.recentWorkspaces = const [],
    this.lastWorkspace,
    this.openPanels,
    this.panelFractions = const {},
    this.activeEnvironments = const {},
  });

  final String themeMode;
  final String darkThemeId;
  final String lightThemeId;
  final List<CelestialPalette> customThemes;
  final List<String> recentWorkspaces;
  final String? lastWorkspace;
  final Set<String>? openPanels;
  final Map<String, List<double>> panelFractions;
  final Map<String, String> activeEnvironments;

  AppSettings copyWith({
    String? themeMode,
    String? darkThemeId,
    String? lightThemeId,
    List<CelestialPalette>? customThemes,
    List<String>? recentWorkspaces,
    String? Function()? lastWorkspace,
    Set<String>? openPanels,
    Map<String, List<double>>? panelFractions,
    Map<String, String>? activeEnvironments,
  }) {
    return AppSettings(
      themeMode: themeMode ?? this.themeMode,
      darkThemeId: darkThemeId ?? this.darkThemeId,
      lightThemeId: lightThemeId ?? this.lightThemeId,
      customThemes: customThemes ?? this.customThemes,
      recentWorkspaces: recentWorkspaces ?? this.recentWorkspaces,
      lastWorkspace: lastWorkspace != null
          ? lastWorkspace()
          : this.lastWorkspace,
      openPanels: openPanels ?? this.openPanels,
      panelFractions: panelFractions ?? this.panelFractions,
      activeEnvironments: activeEnvironments ?? this.activeEnvironments,
    );
  }

  AppSettings withWorkspaceOpened(String path) {
    final recent = [
      path,
      ...recentWorkspaces.where((r) => r != path),
    ].take(8).toList();
    return copyWith(recentWorkspaces: recent, lastWorkspace: () => path);
  }

  Map<String, dynamic> toJson() => {
    'themeMode': themeMode,
    'darkThemeId': darkThemeId,
    'lightThemeId': lightThemeId,
    'customThemes': customThemes.map((t) => t.toJson()).toList(),
    'recentWorkspaces': recentWorkspaces,
    'lastWorkspace': lastWorkspace,
    'openPanels': openPanels?.toList(),
    'panelFractions': panelFractions,
    'activeEnvironments': activeEnvironments,
  };

  factory AppSettings.fromJson(Map<String, dynamic> json) {
    String text(String key, String fallback) =>
        json[key] is String ? json[key] as String : fallback;

    final themes = json['customThemes'];
    final recent = json['recentWorkspaces'];
    final panels = json['openPanels'];
    final fractions = json['panelFractions'];
    final environments = json['activeEnvironments'];

    return AppSettings(
      themeMode: text('themeMode', 'dark'),
      darkThemeId: text('darkThemeId', CelestialPalettes.defaultDarkId),
      lightThemeId: text('lightThemeId', CelestialPalettes.defaultLightId),
      customThemes: themes is List
          ? themes
                .whereType<Map>()
                .map(
                  (t) =>
                      CelestialPalette.fromJson(Map<String, dynamic>.from(t)),
                )
                .toList()
          : const [],
      recentWorkspaces: recent is List
          ? recent.whereType<String>().toList()
          : const [],
      lastWorkspace: json['lastWorkspace'] is String
          ? json['lastWorkspace'] as String
          : null,
      openPanels: panels is List ? panels.whereType<String>().toSet() : null,
      panelFractions: fractions is Map
          ? {
              for (final entry in fractions.entries)
                if (entry.key is String && entry.value is List)
                  entry.key as String: (entry.value as List)
                      .whereType<num>()
                      .map((n) => n.toDouble())
                      .toList(),
            }
          : const {},
      activeEnvironments: environments is Map
          ? {
              for (final entry in environments.entries)
                if (entry.key is String && entry.value is String)
                  entry.key as String: entry.value as String,
            }
          : const {},
    );
  }
}
