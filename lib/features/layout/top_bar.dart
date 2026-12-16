import 'package:celestial/core/settings/settings.controller.dart';
import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/core/window/window_title_bar.dart';
import 'package:celestial/features/appearance/theme.dialog.dart';
import 'package:celestial/features/layout/layout.controller.dart';
import 'package:celestial/features/vcs/application/vcs.controller.dart';
import 'package:celestial/features/vcs/domain/vcs_state.dart';
import 'package:celestial/features/workspace/application/environment.providers.dart';
import 'package:celestial/features/workspace/application/workspace.controller.dart';
import 'package:celestial/features/workspace/presentation/workspace.flows.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

class TopBar extends ConsumerWidget {
  const TopBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final panels = ref.watch(layoutProvider);
    final layout = ref.read(layoutProvider.notifier);

    Widget toggle(AppPanel panel, IconData icon, String tooltip) {
      return HudIconButton(
        icon: icon,
        tooltip: tooltip,
        active: panels.contains(panel),
        dimension: 28,
        onPressed: () => layout.toggle(panel),
      );
    }

    return WindowTitleBar(
      center: const _CenterMenus(),
      trailing: [
        toggle(
          AppPanel.explorer,
          Icons.view_sidebar_outlined,
          'Explorer (Ctrl+B)',
        ),
        toggle(AppPanel.request, Icons.edit_note, 'Request editor'),
        toggle(AppPanel.response, Icons.terminal, 'Console (Ctrl+J)'),
        toggle(AppPanel.inspector, Icons.radar, 'Git & environments'),
        Container(
          width: 1,
          height: 20,
          margin: const EdgeInsets.symmetric(horizontal: 10),
          color: palette.border,
        ),
        HudIconButton(
          icon: Icons.palette_outlined,
          tooltip: 'Appearance',
          dimension: 28,
          onPressed: () => showThemeDialog(context),
        ),
      ],
    );
  }
}

const _menuLabelStyle = TextStyle(
  fontFamily: AppTheme.uiFont,
  fontSize: 12.5,
  fontWeight: FontWeight.w600,
);
const _chipLabelMax = 180.0;
const _chipChrome = 22.0 + 14 + 8 + 4 + 15;
const _chipCompactWidth = 22.0 + 14 + 2 + 15;
const _gap = 8.0;

double _textWidth(String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width.ceilToDouble() + 2;
}

class _CenterMenus extends ConsumerWidget {
  const _CenterMenus();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(workspaceProvider).value;
    final active = ref.watch(activeEnvironmentProvider);
    final vcs = ref.watch(vcsProvider).value;
    final showEnvironment = workspace != null;
    final showBranch = vcs != null && vcs.isRepository;

    double chip(String label) =>
        _chipChrome +
        _textWidth(label, _menuLabelStyle).clamp(0, _chipLabelMax);

    var full = chip(workspace?.name ?? 'No workspace');
    var compact = _chipCompactWidth;
    if (showEnvironment) {
      full += _gap + chip(active?.name ?? 'No environment');
      compact += _gap + _chipCompactWidth;
    }
    if (showBranch) {
      full += _gap + _BranchBadge.naturalWidth(vcs);
      compact += _gap + _BranchBadge.compactWidth;
    }

    return LayoutBuilder(
      builder: (context, box) {
        final available = box.maxWidth - 12;
        if (available < _chipCompactWidth) return const SizedBox.shrink();
        final isCompact = available < full;
        final fitsAll = !isCompact || available >= compact;
        return Padding(
          padding: const EdgeInsets.only(right: 12),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _WorkspaceMenu(compact: isCompact),
              if (showEnvironment && fitsAll) ...[
                const SizedBox(width: _gap),
                _EnvironmentMenu(compact: isCompact),
              ],
              if (showBranch && fitsAll) ...[
                const SizedBox(width: _gap),
                _BranchBadge(compact: isCompact),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _MenuChip extends StatefulWidget {
  const _MenuChip({
    required this.icon,
    required this.label,
    this.color,
    this.compact = false,
  });

  final IconData icon;
  final String label;
  final Color? color;
  final bool compact;

  @override
  State<_MenuChip> createState() => _MenuChipState();
}

class _MenuChipState extends State<_MenuChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = widget.color ?? palette.primary;
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: _hover
              ? color.withValues(alpha: 0.10)
              : palette.surface.withValues(alpha: 0.6),
          border: Border.all(
            color: _hover ? color.withValues(alpha: 0.6) : palette.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(widget.icon, size: 14, color: color),
            if (widget.compact)
              const SizedBox(width: 2)
            else ...[
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: _chipLabelMax),
                child: Text(
                  widget.label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: _menuLabelStyle.copyWith(color: palette.text),
                ),
              ),
              const SizedBox(width: 4),
            ],
            Icon(Icons.expand_more, size: 15, color: palette.textMuted),
          ],
        ),
      ),
    );
  }
}

PopupMenuItem<String> _menuItem(
  BuildContext context,
  String value,
  IconData icon,
  String label, {
  String? detail,
  bool selected = false,
}) {
  final palette = context.palette;
  return PopupMenuItem<String>(
    value: value,
    height: detail == null ? 34 : 44,
    child: Row(
      children: [
        Icon(
          icon,
          size: 16,
          color: selected ? palette.success : palette.primary,
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: TextStyle(color: palette.text, fontSize: 13)),
              if (detail != null)
                Text(
                  detail,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.mono(size: 10.5, color: palette.textMuted),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _WorkspaceMenu extends ConsumerWidget {
  const _WorkspaceMenu({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(workspaceProvider).value;
    final recent = ref.watch(
      settingsProvider.select((s) => s.recentWorkspaces),
    );
    return PopupMenuButton<String>(
      tooltip: compact
          ? 'Workspace: ${workspace?.name ?? 'none'}'
          : 'Workspace',
      position: PopupMenuPosition.under,
      onSelected: (value) {
        switch (value) {
          case '__open':
            openWorkspaceFlow(context, ref);
          case '__close':
            ref.read(workspaceProvider.notifier).close();
          default:
            openWorkspacePath(context, ref, value);
        }
      },
      itemBuilder: (menuContext) => [
        _menuItem(
          menuContext,
          '__open',
          Icons.folder_open_outlined,
          'Open folder…  (Ctrl+O)',
        ),
        if (recent.where((r) => r != workspace?.root).isNotEmpty)
          const PopupMenuDivider(height: 8),
        for (final path in recent.where((r) => r != workspace?.root).take(6))
          _menuItem(
            menuContext,
            path,
            Icons.history,
            p.basename(path),
            detail: path,
          ),
        const PopupMenuDivider(height: 8),
        _menuItem(menuContext, '__close', Icons.logout, 'Close workspace'),
      ],
      child: _MenuChip(
        icon: Icons.hub_outlined,
        label: workspace?.name ?? 'No workspace',
        compact: compact,
      ),
    );
  }
}

class _EnvironmentMenu extends ConsumerWidget {
  const _EnvironmentMenu({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final workspace = ref.watch(workspaceProvider).value;
    final active = ref.watch(activeEnvironmentProvider);
    if (workspace == null) return const SizedBox.shrink();
    return PopupMenuButton<String>(
      tooltip: compact
          ? 'Environment: ${active?.name ?? 'none'}'
          : 'Environment',
      position: PopupMenuPosition.under,
      onSelected: (value) {
        if (value == '__manage') {
          ref.read(layoutProvider.notifier).open(AppPanel.inspector);
          ref
              .read(inspectorTabProvider.notifier)
              .select(InspectorTab.environments);
          return;
        }
        ref
            .read(settingsProvider.notifier)
            .setActiveEnvironment(workspace.root, value.isEmpty ? null : value);
      },
      itemBuilder: (menuContext) => [
        _menuItem(
          menuContext,
          '',
          Icons.block,
          'No environment',
          selected: active == null,
        ),
        for (final environment in workspace.environments)
          _menuItem(
            menuContext,
            environment.name,
            environment.path == active?.path
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
            environment.name,
            detail: '${environment.values.length} variables',
            selected: environment.path == active?.path,
          ),
        const PopupMenuDivider(height: 8),
        _menuItem(menuContext, '__manage', Icons.tune, 'Manage environments'),
      ],
      child: _MenuChip(
        icon: Icons.layers_outlined,
        label: active?.name ?? 'No environment',
        color: active == null ? palette.textMuted : palette.secondary,
        compact: compact,
      ),
    );
  }
}

class _BranchBadge extends ConsumerWidget {
  const _BranchBadge({required this.compact});

  final bool compact;

  static final _branchStyle = AppTheme.mono(size: 12);
  static final _countStyle = AppTheme.mono(size: 11);

  static const compactWidth = 22.0 + 14;

  static double naturalWidth(VcsState state) {
    var width = 22.0 + 14 + 6 + _textWidth(state.branch, _branchStyle);
    if (state.changeCount > 0) {
      width += 8 + 6 + 4 + _textWidth('${state.changeCount}', _countStyle);
    }
    return width;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final state = ref.watch(vcsProvider).value;
    if (state == null || !state.isRepository) return const SizedBox.shrink();
    return Tooltip(
      message: compact
          ? '${state.branch} · ${state.changeCount} changes'
          : 'Open source control',
      child: GestureDetector(
        onTap: () {
          ref.read(layoutProvider.notifier).open(AppPanel.inspector);
          ref
              .read(inspectorTabProvider.notifier)
              .select(InspectorTab.sourceControl);
        },
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              border: Border.all(color: palette.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.call_split,
                  size: 14,
                  color: compact && state.changeCount > 0
                      ? palette.warning
                      : palette.secondary,
                ),
                if (!compact) ...[
                  const SizedBox(width: 6),
                  Text(
                    state.branch,
                    maxLines: 1,
                    softWrap: false,
                    style: _branchStyle.copyWith(color: palette.text),
                  ),
                ],
                if (!compact && state.changeCount > 0) ...[
                  const SizedBox(width: 8),
                  GlowDot(color: palette.warning, size: 6),
                  const SizedBox(width: 4),
                  Text(
                    '${state.changeCount}',
                    style: _countStyle.copyWith(color: palette.warning),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
