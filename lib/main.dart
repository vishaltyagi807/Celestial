import 'package:celestial/app/celestial.app.dart';
import 'package:celestial/core/settings/app_settings.dart';
import 'package:celestial/core/settings/settings.controller.dart';
import 'package:celestial/core/storage/app_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = AppStorage.platformDefault();
  final settings = AppSettings.fromJson(storage.readSettings());
  runApp(
    ProviderScope(
      overrides: [
        appStorageProvider.overrideWithValue(storage),
        initialSettingsProvider.overrideWithValue(settings),
      ],
      child: const CelestialApp(),
    ),
  );
}
