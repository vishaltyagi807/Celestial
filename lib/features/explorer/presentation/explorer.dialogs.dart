import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/ui/hud_dialogs.dart';
import 'package:celestial/features/editor/application/editor.controller.dart';
import 'package:celestial/features/explorer/application/explorer.actions.dart';
import 'package:celestial/features/workspace/domain/workspace.dart';
import 'package:celestial/features/workspace/application/workspace.controller.dart';
import 'package:celestial/features/workspace/data/workspace.repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

Future<void> _guard(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
  } catch (error) {
    if (context.mounted) showToast(context, error.toString(), error: true);
  }
}

Future<void> promptNewRequest(
  BuildContext context,
  WidgetRef ref,
  String? parent,
) async {
  final name = await showTextPrompt(
    context,
    title: 'New request',
    label: 'Request name',
    initial: 'New request',
    icon: Icons.note_add_outlined,
  );
  if (name == null || !context.mounted) return;
  await _guard(
    context,
    () => ref.read(explorerActionsProvider).createRequest(parent, name),
  );
}

Future<void> promptNewFolder(
  BuildContext context,
  WidgetRef ref,
  String? parent,
) async {
  final name = await showTextPrompt(
    context,
    title: 'New folder',
    label: 'Folder name',
    initial: 'New folder',
    icon: Icons.create_new_folder_outlined,
  );
  if (name == null || !context.mounted) return;
  await _guard(
    context,
    () => ref.read(explorerActionsProvider).createFolder(parent, name),
  );
}

Future<void> promptRename(
  BuildContext context,
  WidgetRef ref,
  WorkspaceNode node,
) async {
  final name = await showTextPrompt(
    context,
    title: node is FolderNode ? 'Rename folder' : 'Rename request',
    label: 'New name',
    initial: node.name,
    confirmLabel: 'Rename',
  );
  if (name == null || !context.mounted) return;
  await _guard(
    context,
    () => ref.read(explorerActionsProvider).rename(node, name),
  );
}

Future<void> confirmDelete(
  BuildContext context,
  WidgetRef ref,
  WorkspaceNode node,
) async {
  final confirmed = await showConfirm(
    context,
    title: node is FolderNode ? 'Delete folder' : 'Delete request',
    message: node is FolderNode
        ? 'Delete "${node.name}" and everything inside it? This removes the files from disk.'
        : 'Delete "${node.name}"? This removes the file from disk.',
    confirmLabel: 'Delete',
    danger: true,
  );
  if (!confirmed || !context.mounted) return;
  await _guard(context, () => ref.read(explorerActionsProvider).delete(node));
}

String? pasteTargetFor(WidgetRef ref, WorkspaceNode? node) {
  return switch (node) {
    null => null,
    FolderNode() => node.path,
    RequestNode() => parentTargetOf(ref, node.path),
  };
}

String? parentTargetOf(WidgetRef ref, String path) {
  final parent = p.dirname(path);
  final root = ref.read(workspaceRootProvider);
  return root != null && p.equals(parent, root) ? null : parent;
}

void reportTransfer(
  BuildContext context,
  TransferResult result, {
  required String verb,
}) {
  if (!context.mounted) return;
  final count = result.created.length;
  final parts = <String>[
    if (count > 0) '$verb $count item${count == 1 ? '' : 's'}',
    if (result.hidden > 0)
      '${result.hidden} non-request file${result.hidden == 1 ? '' : 's'} hidden',
    if (result.skipped.isNotEmpty) '${result.skipped.length} skipped',
  ];
  if (parts.isEmpty) return;
  showToast(context, parts.join(' · '), error: count == 0);
}

Future<void> copyNodes(
  BuildContext context,
  WidgetRef ref,
  List<String> paths, {
  required bool cut,
}) async {
  await _guard(
    context,
    () => ref.read(explorerActionsProvider).copy(paths, cut: cut),
  );
  if (context.mounted) {
    showToast(context, '${cut ? 'Cut' : 'Copied'} ${p.basename(paths.first)}');
  }
}

Future<void> pasteInto(
  BuildContext context,
  WidgetRef ref,
  String? targetDirectory,
) async {
  try {
    final result = await ref
        .read(explorerActionsProvider)
        .paste(targetDirectory);
    if (result != null && context.mounted) {
      reportTransfer(context, result, verb: 'Pasted');
    }
  } catch (error) {
    if (context.mounted) showToast(context, error.toString(), error: true);
  }
}

Future<void> transferNodes(
  BuildContext context,
  WidgetRef ref,
  List<String> sources,
  String? targetDirectory, {
  required bool move,
}) async {
  try {
    final result = await ref
        .read(explorerActionsProvider)
        .transfer(sources, targetDirectory, move: move);
    if (context.mounted) {
      reportTransfer(context, result, verb: move ? 'Moved' : 'Copied');
    }
  } catch (error) {
    if (context.mounted) showToast(context, error.toString(), error: true);
  }
}

Future<void> showNodeMenu(
  BuildContext context,
  WidgetRef ref,
  WorkspaceNode? node,
  Offset position,
) async {
  final palette = context.palette;
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox;

  final actions = ref.read(explorerActionsProvider);
  final canPaste = await actions.canPaste();
  if (!context.mounted) return;
  if (node != null) {
    ref.read(explorerSelectionProvider.notifier).select(node.path);
  }

  PopupMenuEntry<String> item(
    String value,
    IconData icon,
    String label, {
    bool danger = false,
    bool enabled = true,
    String? shortcut,
  }) {
    final color = danger ? palette.danger : palette.text;
    return PopupMenuItem<String>(
      value: value,
      height: 34,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.4,
        child: Row(
          children: [
            Icon(
              icon,
              size: 16,
              color: danger ? palette.danger : palette.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label, style: TextStyle(color: color, fontSize: 13)),
            ),
            if (shortcut != null) ...[
              const SizedBox(width: 24),
              Text(
                shortcut,
                style: AppTheme.mono(size: 10.5, color: palette.textMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }

  final selected = await showMenu<String>(
    context: context,
    position: RelativeRect.fromRect(
      position & const Size(1, 1),
      Offset.zero & overlay.size,
    ),
    items: [
      if (node == null || node is FolderNode) ...[
        item('new-request', Icons.note_add_outlined, 'New request'),
        item('new-folder', Icons.create_new_folder_outlined, 'New folder'),
      ],
      if (node is RequestNode) ...[
        item('open', Icons.open_in_new, 'Open'),
        item('duplicate', Icons.copy_all_outlined, 'Duplicate'),
      ],
      const PopupMenuDivider(height: 8),
      if (node != null) ...[
        item('cut', Icons.content_cut, 'Cut', shortcut: 'Ctrl+X'),
        item('copy', Icons.content_copy, 'Copy', shortcut: 'Ctrl+C'),
      ],
      item(
        'paste',
        Icons.content_paste,
        'Paste',
        enabled: canPaste,
        shortcut: 'Ctrl+V',
      ),
      if (node != null) ...[
        item('copy-path', Icons.link, 'Copy path'),
        const PopupMenuDivider(height: 8),
        item(
          'rename',
          Icons.drive_file_rename_outline,
          'Rename',
          shortcut: 'F2',
        ),
        item('reveal', Icons.folder_open_outlined, 'Reveal in file explorer'),
        const PopupMenuDivider(height: 8),
        item(
          'delete',
          Icons.delete_outline,
          'Delete',
          danger: true,
          shortcut: 'Del',
        ),
      ],
    ],
  );
  if (selected == null || !context.mounted) return;

  final parent = node is FolderNode ? node.path : null;
  switch (selected) {
    case 'cut':
      await copyNodes(context, ref, [node!.path], cut: true);
    case 'copy':
      await copyNodes(context, ref, [node!.path], cut: false);
    case 'paste':
      await pasteInto(context, ref, pasteTargetFor(ref, node));
    case 'copy-path':
      await Clipboard.setData(ClipboardData(text: node!.path));
    case 'new-request':
      await promptNewRequest(context, ref, parent);
    case 'new-folder':
      await promptNewFolder(context, ref, parent);
    case 'open':
      await _guard(
        context,
        () => ref.read(editorProvider.notifier).open(node!.path),
      );
    case 'duplicate':
      await _guard(context, () => actions.duplicate(node! as RequestNode));
    case 'rename':
      await promptRename(context, ref, node!);
    case 'reveal':
      await _guard(context, () => actions.reveal(node!.path));
    case 'delete':
      await confirmDelete(context, ref, node!);
  }
}
