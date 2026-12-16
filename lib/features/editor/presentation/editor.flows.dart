import 'package:celestial/core/ui/hud_dialogs.dart';
import 'package:celestial/features/editor/application/editor.controller.dart';
import 'package:celestial/features/http/application/response.controller.dart';
import 'package:celestial/features/layout/layout.controller.dart';
import 'package:celestial/features/workspace/application/workspace.controller.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

Future<bool> saveRequestFlow(
  BuildContext context,
  WidgetRef ref,
  String path,
) async {
  try {
    await ref.read(editorProvider.notifier).save(path);
    return true;
  } catch (error) {
    if (context.mounted) {
      showToast(context, 'Save failed: $error', error: true);
    }
    return false;
  }
}

Future<void> saveAllFlow(BuildContext context, WidgetRef ref) async {
  final editor = ref.read(editorProvider.notifier);
  final workspace = ref.read(workspaceProvider.notifier);
  final dirty = ref.read(editorProvider).dirtyPaths.toList();
  final environments = workspace.hasPendingEnvironments;
  final failures = <String>[];
  for (final path in dirty) {
    try {
      await editor.save(path);
    } catch (error) {
      failures.add('${p.basename(path)}: $error');
    }
  }
  try {
    await workspace.flushEnvironments();
  } catch (error) {
    failures.add('environments: $error');
  }
  if (!context.mounted) return;
  if (failures.isNotEmpty) {
    showToast(context, 'Save failed — ${failures.join('; ')}', error: true);
  } else if (dirty.isEmpty && !environments) {
    showToast(context, 'Everything is already saved');
  } else {
    final parts = [
      if (dirty.isNotEmpty)
        '${dirty.length} request${dirty.length == 1 ? '' : 's'}',
      if (environments) 'environments',
    ];
    showToast(context, 'Saved ${parts.join(' and ')}');
  }
}

Future<void> closeTabFlow(
  BuildContext context,
  WidgetRef ref,
  String path,
) async {
  final tab = ref.read(editorProvider).tab(path);
  if (tab == null) return;
  if (tab.isDirty) {
    final choice = await showUnsavedDialog(context, tab.draft.name);
    if (choice == UnsavedChoice.cancel || !context.mounted) return;
    if (choice == UnsavedChoice.save &&
        !await saveRequestFlow(context, ref, path)) {
      return;
    }
  }
  ref.read(editorProvider.notifier).close(path);
}

void sendRequestFlow(WidgetRef ref, String path) {
  ref.read(layoutProvider.notifier).open(AppPanel.response);
  ref.read(consoleTabProvider.notifier).select(ConsoleTab.response);
  ref.read(responseProvider.notifier).send(path);
}
