import 'package:celestial/core/settings/app_settings.dart';
import 'package:celestial/core/storage/app_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final appStorageProvider = Provider<AppStorage>(
  (ref) => AppStorage.platformDefault(),
);

final initialSettingsProvider = Provider<AppSettings>(
  (ref) => const AppSettings(),
);

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(
  SettingsController.new,
);

class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.read(initialSettingsProvider);

  void apply(AppSettings Function(AppSettings current) change) {
    state = change(state);
    ref.read(appStorageProvider).writeSettings(state.toJson());
  }

  void setActiveEnvironment(String workspaceRoot, String? name) {
    apply(
      (s) => s.copyWith(
        activeEnvironments: {
          ...s.activeEnvironments,
          workspaceRoot: name ?? '',
        },
      ),
    );
  }

  void forgetWorkspace(String path) {
    apply(
      (s) => s.copyWith(
        recentWorkspaces: s.recentWorkspaces.where((r) => r != path).toList(),
      ),
    );
  }
}
