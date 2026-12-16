import 'package:celestial/core/settings/settings.controller.dart';
import 'package:celestial/features/workspace/application/workspace.controller.dart';
import 'package:celestial/features/workspace/domain/environment.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final activeEnvironmentProvider = Provider<Environment?>((ref) {
  final workspace = ref.watch(workspaceProvider).value;
  if (workspace == null) return null;
  final selected = ref.watch(
    settingsProvider.select((s) => s.activeEnvironments[workspace.root]),
  );
  if (selected == '') return null;
  final match = workspace.environments.where((e) => e.name == selected);
  if (match.isNotEmpty) return match.first;
  return selected == null ? workspace.environments.firstOrNull : null;
});

final environmentVariablesProvider = Provider<Map<String, String>>(
  (ref) => ref.watch(activeEnvironmentProvider)?.values ?? const {},
);
