import 'package:celestial/core/settings/settings.controller.dart';
import 'package:celestial/core/ui/hud_dialogs.dart';
import 'package:celestial/features/workspace/application/workspace.controller.dart';
import 'package:celestial/features/workspace/presentation/folder_browser.dialog.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

Future<void> openWorkspaceFlow(BuildContext context, WidgetRef ref) async {
  final settings = ref.read(settingsProvider);
  final reference =
      ref.read(workspaceRootProvider) ??
      settings.lastWorkspace ??
      settings.recentWorkspaces.firstOrNull;
  final path = await showFolderBrowser(
    context,
    initialPath: reference == null ? null : p.dirname(reference),
  );
  if (path == null || !context.mounted) return;
  await openWorkspacePath(context, ref, path);
}

Future<void> openWorkspacePath(
  BuildContext context,
  WidgetRef ref,
  String path,
) async {
  final error = await ref.read(workspaceProvider.notifier).open(path);
  if (error != null && context.mounted) showToast(context, error, error: true);
}
