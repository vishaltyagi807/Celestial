import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/features/appearance/theme.controller.dart';
import 'package:celestial/router/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class CelestialApp extends ConsumerWidget {
  const CelestialApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Celestial',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.build(ref.watch(lightPaletteProvider)),
      darkTheme: AppTheme.build(ref.watch(darkPaletteProvider)),
      themeMode: ref.watch(themeModeProvider),
      routerConfig: CelestialRouter.router,
    );
  }
}
