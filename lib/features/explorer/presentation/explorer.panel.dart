import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/theme/celestial_palette.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/core/ui/hud_dialogs.dart';
import 'package:celestial/core/ui/hud_panel.dart';
import 'package:celestial/features/editor/application/editor.controller.dart';
import 'package:celestial/features/explorer/application/explorer.actions.dart';
import 'package:celestial/features/explorer/presentation/explorer.dialogs.dart';
import 'package:celestial/features/workspace/application/workspace.controller.dart';
import 'package:celestial/features/workspace/domain/workspace.dart';
import 'package:celestial/features/workspace/presentation/method_label.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

class ExplorerDropZone {
  const ExplorerDropZone(this.target);

  final String target;
}

String? explorerDropZoneAt(Offset position) {
  final view = WidgetsBinding.instance.platformDispatcher.implicitView;
  if (view == null) return null;
  final result = HitTestResult();
  WidgetsBinding.instance.hitTestInView(result, position, view.viewId);
  for (final entry in result.path) {
    final target = entry.target;
    if (target is RenderMetaData && target.metaData is ExplorerDropZone) {
      return (target.metaData as ExplorerDropZone).target;
    }
  }
  return null;
}

String? directoryForTarget(String target) =>
    target == explorerRootTarget ? null : target;

bool _isCopyModifierPressed() =>
    HardwareKeyboard.instance.isControlPressed ||
    HardwareKeyboard.instance.isAltPressed;

class _Entry {
  const _Entry(this.node, this.depth);

  final WorkspaceNode node;
  final int depth;
}

class ExplorerPanel extends ConsumerStatefulWidget {
  const ExplorerPanel({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  ConsumerState<ExplorerPanel> createState() => _ExplorerPanelState();
}

class _ExplorerPanelState extends ConsumerState<ExplorerPanel> {
  final _focusNode = FocusNode(debugLabel: 'explorer');
  List<_Entry> _entries = const [];

  static void _flatten(
    List<WorkspaceNode> nodes,
    int depth,
    Set<String> expanded,
    List<_Entry> out,
  ) {
    for (final node in nodes) {
      out.add(_Entry(node, depth));
      if (node is FolderNode && expanded.contains(node.path)) {
        _flatten(node.children, depth + 1, expanded, out);
      }
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  WorkspaceNode? get _selectedNode {
    final selected = ref.read(explorerSelectionProvider);
    for (final entry in _entries) {
      if (entry.node.path == selected) return entry.node;
    }
    return null;
  }

  void _focus() {
    if (!_focusNode.hasFocus) _focusNode.requestFocus();
  }

  void _moveSelection(int delta) {
    if (_entries.isEmpty) return;
    final selected = ref.read(explorerSelectionProvider);
    final index = _entries.indexWhere((e) => e.node.path == selected);
    final next = index < 0
        ? (delta > 0 ? 0 : _entries.length - 1)
        : (index + delta).clamp(0, _entries.length - 1);
    ref
        .read(explorerSelectionProvider.notifier)
        .select(_entries[next].node.path);
  }

  Future<void> _activate(WorkspaceNode node) async {
    switch (node) {
      case FolderNode():
        ref.read(explorerExpandedProvider.notifier).toggle(node.path);
      case RequestNode():
        try {
          await ref.read(editorProvider.notifier).open(node.path);
        } catch (error) {
          if (mounted) showToast(context, error.toString(), error: true);
        }
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final control = HardwareKeyboard.instance.isControlPressed;
    final key = event.logicalKey;
    final selected = _selectedNode;
    final expanded = ref.read(explorerExpandedProvider.notifier);

    if (control && key == LogicalKeyboardKey.keyC && selected != null) {
      copyNodes(context, ref, [selected.path], cut: false);
    } else if (control && key == LogicalKeyboardKey.keyX && selected != null) {
      copyNodes(context, ref, [selected.path], cut: true);
    } else if (control && key == LogicalKeyboardKey.keyV) {
      pasteInto(context, ref, pasteTargetFor(ref, selected));
    } else if (key == LogicalKeyboardKey.delete && selected != null) {
      confirmDelete(context, ref, selected);
    } else if (key == LogicalKeyboardKey.f2 && selected != null) {
      promptRename(context, ref, selected);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _moveSelection(1);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _moveSelection(-1);
    } else if (key == LogicalKeyboardKey.arrowRight && selected is FolderNode) {
      expanded.expand(selected.path);
    } else if (key == LogicalKeyboardKey.arrowLeft && selected != null) {
      if (selected is FolderNode &&
          ref.read(explorerExpandedProvider).contains(selected.path)) {
        expanded.toggle(selected.path);
      } else {
        final parent = parentTargetOf(ref, selected.path);
        if (parent != null) {
          ref.read(explorerSelectionProvider.notifier).select(parent);
        }
      }
    } else if (key == LogicalKeyboardKey.enter && selected != null) {
      _activate(selected);
    } else if (key == LogicalKeyboardKey.escape) {
      ref.read(explorerSelectionProvider.notifier).select(null);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _onSelect(WorkspaceNode node) {
    _focus();
    ref.read(explorerSelectionProvider.notifier).select(node.path);
    _activate(node);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final workspace = ref.watch(workspaceProvider).value;
    final expanded = ref.watch(explorerExpandedProvider);
    final activePath = ref.watch(editorProvider.select((s) => s.activePath));
    final dirty = ref.watch(editorProvider.select((s) => s.dirtyPaths));
    final selected = ref.watch(explorerSelectionProvider);
    final cut = ref.watch(explorerCutProvider);
    final dropTarget = ref.watch(explorerDropTargetProvider);

    final entries = <_Entry>[];
    if (workspace != null) _flatten(workspace.tree, 0, expanded, entries);
    _entries = entries;

    return HudPanel(
      title: 'Explorer',
      icon: Icons.hub_outlined,
      onClose: widget.onClose,
      minContentHeight: 120,
      actions: [
        HudIconButton(
          icon: Icons.note_add_outlined,
          tooltip: 'New request (Ctrl+N)',
          onPressed: () => promptNewRequest(
            context,
            ref,
            pasteTargetFor(ref, _selectedNode),
          ),
        ),
        HudIconButton(
          icon: Icons.create_new_folder_outlined,
          tooltip: 'New folder',
          onPressed: () =>
              promptNewFolder(context, ref, pasteTargetFor(ref, _selectedNode)),
        ),
        HudIconButton(
          icon: Icons.unfold_less,
          tooltip: 'Collapse all',
          onPressed: ref.read(explorerExpandedProvider.notifier).collapseAll,
        ),
        HudIconButton(
          icon: Icons.refresh,
          tooltip: 'Reload from disk',
          onPressed: ref.read(workspaceProvider.notifier).refresh,
        ),
      ],
      child: workspace == null
          ? const SizedBox.shrink()
          : Focus(
              focusNode: _focusNode,
              onKeyEvent: _onKey,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  _focus();
                  ref.read(explorerSelectionProvider.notifier).select(null);
                },
                onSecondaryTapUp: (details) {
                  _focus();
                  ref.read(explorerSelectionProvider.notifier).select(null);
                  showNodeMenu(context, ref, null, details.globalPosition);
                },
                child: MetaData(
                  metaData: const ExplorerDropZone(explorerRootTarget),
                  behavior: HitTestBehavior.translucent,
                  child: _NodeDropTarget(
                    target: explorerRootTarget,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 120),
                      decoration: BoxDecoration(
                        color: dropTarget == explorerRootTarget
                            ? palette.primary.withValues(alpha: 0.06)
                            : Colors.transparent,
                        border: Border.all(
                          color: dropTarget == explorerRootTarget
                              ? palette.primary.withValues(alpha: 0.55)
                              : Colors.transparent,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _WorkspaceHeader(workspace: workspace),
                          Expanded(
                            child: entries.isEmpty
                                ? EmptyHint(
                                    icon: Icons.inventory_2_outlined,
                                    title: 'Empty workspace',
                                    message:
                                        'Create a request or drop files here.',
                                    action: NeonButton(
                                      label: 'New request',
                                      icon: Icons.add,
                                      outlined: true,
                                      compact: true,
                                      onPressed: () =>
                                          promptNewRequest(context, ref, null),
                                    ),
                                  )
                                : ListView.builder(
                                    padding: const EdgeInsets.only(bottom: 24),
                                    itemCount: entries.length,
                                    itemBuilder: (_, index) {
                                      final entry = entries[index];
                                      final path = entry.node.path;
                                      return _TreeItem(
                                        key: ValueKey(path),
                                        node: entry.node,
                                        depth: entry.depth,
                                        isExpanded: expanded.contains(path),
                                        active: path == activePath,
                                        selected: path == selected,
                                        dirty: dirty.contains(path),
                                        isCut: cut.contains(path),
                                        isDropTarget: path == dropTarget,
                                        onTap: () => _onSelect(entry.node),
                                        onSecondaryTap: (position) {
                                          _focus();
                                          showNodeMenu(
                                            context,
                                            ref,
                                            entry.node,
                                            position,
                                          );
                                        },
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

class _WorkspaceHeader extends StatelessWidget {
  const _WorkspaceHeader({required this.workspace});

  final Workspace workspace;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 12, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              workspace.name.toUpperCase(),
              overflow: TextOverflow.ellipsis,
              style: AppTheme.label(
                palette,
                color: palette.textMuted,
                size: 10,
              ),
            ),
          ),
          Text(
            '${workspace.requestCount} REQ',
            style: AppTheme.mono(size: 10, color: palette.primary),
          ),
        ],
      ),
    );
  }
}

class _NodeDropTarget extends ConsumerWidget {
  const _NodeDropTarget({required this.target, required this.child});

  final String target;
  final Widget child;

  bool _accepts(WidgetRef ref, WorkspaceNode node) {
    final root = ref.read(workspaceRootProvider);
    if (root == null) return false;
    final directory = target == explorerRootTarget ? root : target;
    if (node is FolderNode &&
        (p.equals(node.path, directory) || p.isWithin(node.path, directory))) {
      return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dropTarget = ref.read(explorerDropTargetProvider.notifier);
    return DragTarget<WorkspaceNode>(
      onWillAcceptWithDetails: (details) => _accepts(ref, details.data),
      onMove: (_) => dropTarget.hover(target),
      onLeave: (_) {
        if (ref.read(explorerDropTargetProvider) == target) dropTarget.clear();
      },
      onAcceptWithDetails: (details) {
        dropTarget.clear();
        final node = details.data;
        final copy = _isCopyModifierPressed();
        final directory = directoryForTarget(target);
        final root = ref.read(workspaceRootProvider);
        final destination = directory ?? root;
        if (!copy &&
            destination != null &&
            p.equals(p.dirname(node.path), destination)) {
          return;
        }
        transferNodes(context, ref, [node.path], directory, move: !copy);
      },
      builder: (_, _, _) => child,
    );
  }
}

class _TreeItem extends ConsumerStatefulWidget {
  const _TreeItem({
    super.key,
    required this.node,
    required this.depth,
    required this.isExpanded,
    required this.active,
    required this.selected,
    required this.dirty,
    required this.isCut,
    required this.isDropTarget,
    required this.onTap,
    required this.onSecondaryTap,
  });

  final WorkspaceNode node;
  final int depth;
  final bool isExpanded;
  final bool active;
  final bool selected;
  final bool dirty;
  final bool isCut;
  final bool isDropTarget;
  final VoidCallback onTap;
  final ValueChanged<Offset> onSecondaryTap;

  @override
  ConsumerState<_TreeItem> createState() => _TreeItemState();
}

class _TreeItemState extends ConsumerState<_TreeItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final node = widget.node;
    final depthIndent = 10.0 + widget.depth * 14;
    final target = switch (node) {
      FolderNode() => node.path,
      RequestNode() => parentTargetOf(ref, node.path) ?? explorerRootTarget,
    };

    final row = LayoutBuilder(
      builder: (context, box) => _buildRow(
        palette,
        node,
        depthIndent.clamp(0.0, (box.maxWidth - 96).clamp(0.0, double.infinity)),
      ),
    );

    return MetaData(
      metaData: ExplorerDropZone(target),
      behavior: HitTestBehavior.translucent,
      child: _NodeDropTarget(
        target: target,
        child: Draggable<WorkspaceNode>(
          data: node,
          dragAnchorStrategy: pointerDragAnchorStrategy,
          feedback: _DragFeedback(node: node),
          childWhenDragging: Opacity(opacity: 0.35, child: row),
          onDragEnd: (_) =>
              ref.read(explorerDropTargetProvider.notifier).clear(),
          onDraggableCanceled: (_, _) =>
              ref.read(explorerDropTargetProvider.notifier).clear(),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            onEnter: (_) => setState(() => _hover = true),
            onExit: (_) => setState(() => _hover = false),
            child: GestureDetector(
              onTap: widget.onTap,
              onSecondaryTapUp: (details) =>
                  widget.onSecondaryTap(details.globalPosition),
              child: Opacity(opacity: widget.isCut ? 0.45 : 1, child: row),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRow(
    CelestialPalette palette,
    WorkspaceNode node,
    double indent,
  ) {
    final highlight = widget.isDropTarget;
    final Color background;
    if (highlight) {
      background = palette.primary.withValues(alpha: 0.16);
    } else if (widget.active) {
      background = palette.primary.withValues(alpha: 0.11);
    } else if (widget.selected) {
      background = palette.text.withValues(alpha: 0.07);
    } else if (_hover) {
      background = palette.text.withValues(alpha: 0.045);
    } else {
      background = Colors.transparent;
    }

    return AnimatedContainer(
      duration: const Duration(milliseconds: 100),
      height: 28,
      margin: const EdgeInsets.symmetric(horizontal: 6),
      padding: EdgeInsets.only(left: indent, right: 8),
      decoration: BoxDecoration(
        color: background,
        border: Border(
          left: BorderSide(
            width: 2,
            color: widget.active || highlight
                ? palette.primary
                : Colors.transparent,
          ),
          top: BorderSide(
            color: highlight
                ? palette.primary.withValues(alpha: 0.5)
                : widget.selected && !widget.active
                ? palette.border
                : Colors.transparent,
          ),
          bottom: BorderSide(
            color: highlight
                ? palette.primary.withValues(alpha: 0.5)
                : widget.selected && !widget.active
                ? palette.border
                : Colors.transparent,
          ),
        ),
      ),
      child: Row(
        children: switch (node) {
          FolderNode() => [
            AnimatedRotation(
              turns: widget.isExpanded ? 0.25 : 0,
              duration: const Duration(milliseconds: 120),
              child: Icon(
                Icons.chevron_right,
                size: 16,
                color: palette.textMuted,
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              widget.isExpanded || highlight ? Icons.folder_open : Icons.folder,
              size: 15,
              color: highlight
                  ? palette.primary
                  : palette.secondary.withValues(alpha: 0.85),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                node.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: palette.text, fontSize: 13),
              ),
            ),
          ],
          RequestNode() => [
            const SizedBox(width: 18),
            MethodLabel(node.method),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                node.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: widget.active
                      ? palette.text
                      : palette.text.withValues(alpha: 0.85),
                  fontSize: 13,
                ),
              ),
            ),
            if (widget.dirty) GlowDot(color: palette.warning, size: 6),
          ],
        },
      ),
    );
  }
}

class _DragFeedback extends StatefulWidget {
  const _DragFeedback({required this.node});

  final WorkspaceNode node;

  @override
  State<_DragFeedback> createState() => _DragFeedbackState();
}

class _DragFeedbackState extends State<_DragFeedback> {
  bool _copy = _isCopyModifierPressed();

  bool _onKey(KeyEvent event) {
    final copy = _isCopyModifierPressed();
    if (copy != _copy && mounted) setState(() => _copy = copy);
    return false;
  }

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final node = widget.node;
    return Transform.translate(
      offset: const Offset(14, 10),
      child: Material(
        type: MaterialType.transparency,
        child: Container(
          constraints: const BoxConstraints(maxWidth: 260),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: palette.surfaceRaised.withValues(alpha: 0.95),
            border: Border.all(color: palette.primary.withValues(alpha: 0.7)),
            boxShadow: [
              BoxShadow(
                color: palette.primary.withValues(alpha: 0.25),
                blurRadius: 16,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (node is RequestNode)
                MethodLabel(node.method)
              else
                Icon(Icons.folder, size: 14, color: palette.secondary),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  node.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: palette.text, fontSize: 12.5),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                _copy ? '+ COPY' : 'MOVE',
                style: AppTheme.mono(
                  size: 10,
                  color: _copy ? palette.success : palette.primary,
                  weight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
