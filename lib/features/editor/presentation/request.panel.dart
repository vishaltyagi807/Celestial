import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/core/ui/hud_panel.dart';
import 'package:celestial/core/ui/orbit_logo.dart';
import 'package:celestial/features/editor/application/editor.controller.dart';
import 'package:celestial/features/editor/presentation/editor.flows.dart';
import 'package:celestial/features/editor/presentation/request_editor.dart';
import 'package:celestial/features/explorer/presentation/explorer.dialogs.dart';
import 'package:celestial/features/workspace/presentation/method_label.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class RequestPanel extends ConsumerWidget {
  const RequestPanel({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final editor = ref.watch(editorProvider);
    final active = editor.active;

    return HudPanel(
      title: 'Request',
      icon: Icons.bolt,
      onClose: onClose,
      minContentHeight: 300,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (editor.tabs.isNotEmpty) _EditorTabs(editor: editor),
          Expanded(
            child: active == null
                ? const _NoRequest()
                : RequestEditor(
                    key: ValueKey('${active.path}#${active.revision}'),
                    path: active.path,
                  ),
          ),
        ],
      ),
    );
  }
}

class _EditorTabs extends ConsumerWidget {
  const _EditorTabs({required this.editor});

  final EditorState editor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    return Container(
      height: 34,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: palette.border)),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final tab in editor.tabs)
            _EditorTabChip(
              key: ValueKey(tab.path),
              tab: tab,
              active: tab.path == editor.activePath,
            ),
        ],
      ),
    );
  }
}

class _EditorTabChip extends ConsumerStatefulWidget {
  const _EditorTabChip({super.key, required this.tab, required this.active});

  final EditorTab tab;
  final bool active;

  @override
  ConsumerState<_EditorTabChip> createState() => _EditorTabChipState();
}

class _EditorTabChipState extends ConsumerState<_EditorTabChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tab = widget.tab;
    final showClose = _hover || (widget.active && !tab.isDirty);

    return Listener(
      onPointerDown: (event) {
        if (event.buttons == kMiddleMouseButton) {
          closeTabFlow(context, ref, tab.path);
        }
      },
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: () => ref.read(editorProvider.notifier).activate(tab.path),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: const EdgeInsets.only(left: 12, right: 6),
            decoration: BoxDecoration(
              color: widget.active
                  ? palette.surfaceRaised
                  : _hover
                  ? palette.text.withValues(alpha: 0.03)
                  : Colors.transparent,
              border: Border(
                top: BorderSide(
                  width: 2,
                  color: widget.active ? palette.primary : Colors.transparent,
                ),
                right: BorderSide(color: palette.border),
              ),
            ),
            child: Row(
              children: [
                MethodLabel(tab.draft.method, width: null),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 170),
                  child: Text(
                    tab.draft.name,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: widget.active ? palette.text : palette.textMuted,
                      fontStyle: tab.isDirty
                          ? FontStyle.italic
                          : FontStyle.normal,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 20,
                  child: showClose
                      ? HudIconButton(
                          icon: Icons.close,
                          size: 13,
                          dimension: 20,
                          tooltip: 'Close (Ctrl+W)',
                          onPressed: () => closeTabFlow(context, ref, tab.path),
                        )
                      : tab.isDirty
                      ? Center(child: GlowDot(color: palette.warning, size: 6))
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NoRequest extends ConsumerWidget {
  const _NoRequest();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    const shortcuts = [
      ('Ctrl + N', 'New request'),
      ('Ctrl + S', 'Save request'),
      ('Ctrl + Enter', 'Send request'),
      ('Ctrl + O', 'Open workspace'),
      ('Ctrl + `', 'Terminal'),
    ];
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Opacity(opacity: 0.8, child: const OrbitLogo(size: 64)),
            const SizedBox(height: 16),
            Text(
              'NO REQUEST SELECTED',
              style: AppTheme.label(palette, size: 12),
            ),
            const SizedBox(height: 6),
            Text(
              'Pick a request in the explorer or create a new one.',
              style: TextStyle(color: palette.textMuted, fontSize: 13),
            ),
            const SizedBox(height: 18),
            NeonButton(
              label: 'New request',
              icon: Icons.add,
              outlined: true,
              onPressed: () => promptNewRequest(context, ref, null),
            ),
            const SizedBox(height: 24),
            for (final (keys, label) in shortcuts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  children: [
                    Text(
                      label,
                      style: TextStyle(color: palette.textMuted, fontSize: 12),
                    ),
                    Text(
                      keys,
                      style: AppTheme.mono(size: 11.5, color: palette.primary),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
