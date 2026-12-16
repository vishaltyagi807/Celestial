import 'package:celestial/core/settings/settings.controller.dart';
import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/core/ui/hud_frame.dart';
import 'package:celestial/core/ui/hud_panel.dart';
import 'package:celestial/core/ui/orbit_logo.dart';
import 'package:celestial/features/appearance/theme.dialog.dart';
import 'package:celestial/features/workspace/presentation/workspace.flows.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

class WelcomeView extends ConsumerWidget {
  const WelcomeView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final recent = ref.watch(
      settingsProvider.select((s) => s.recentWorkspaces),
    );

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyO, control: true): () =>
            openWorkspaceFlow(context, ref),
      },
      child: Focus(
        autofocus: true,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const OrbitLogo(size: 120, animate: true),
                  const SizedBox(height: 24),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: ShaderMask(
                      shaderCallback: (rect) => LinearGradient(
                        colors: [palette.primary, palette.secondary],
                      ).createShader(rect),
                      child: const Text(
                        'CELESTIAL',
                        style: TextStyle(
                          fontSize: 44,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'FILE-NATIVE API CONSOLE  ·  VERSION CONTROLLED  ·  OFFLINE FIRST',
                    textAlign: TextAlign.center,
                    style: AppTheme.mono(size: 11.5, color: palette.textMuted),
                  ),
                  const SizedBox(height: 32),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    alignment: WrapAlignment.center,
                    children: [
                      NeonButton(
                        label: 'Open workspace',
                        icon: Icons.folder_open_outlined,
                        tooltip: 'Ctrl + O',
                        onPressed: () => openWorkspaceFlow(context, ref),
                      ),
                      NeonButton(
                        label: 'Appearance',
                        icon: Icons.palette_outlined,
                        outlined: true,
                        onPressed: () => showThemeDialog(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 36),
                  if (recent.isNotEmpty) _RecentWorkspaces(recent: recent),
                  const SizedBox(height: 24),
                  const Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    alignment: WrapAlignment.center,
                    children: [
                      _FeatureCard(
                        icon: Icons.data_object,
                        title: 'Plain files',
                        text:
                            'Every request is a readable JSON file in your folder.',
                      ),
                      _FeatureCard(
                        icon: Icons.call_split,
                        title: 'Git native',
                        text:
                            'Stage, commit, pull and push without leaving the console.',
                      ),
                      _FeatureCard(
                        icon: Icons.layers_outlined,
                        title: 'Environments',
                        text:
                            'Swap {{variables}} per environment in one click.',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentWorkspaces extends ConsumerWidget {
  const _RecentWorkspaces({required this.recent});

  final List<String> recent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return HudFrame(
      cut: 14,
      padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionLabel('Recent workspaces', count: recent.length),
          const SizedBox(height: 4),
          for (final path in recent)
            _RecentTile(
              path: path,
              onOpen: () => openWorkspacePath(context, ref, path),
              onForget: () =>
                  ref.read(settingsProvider.notifier).forgetWorkspace(path),
            ),
        ],
      ),
    );
  }
}

class _RecentTile extends StatefulWidget {
  const _RecentTile({
    required this.path,
    required this.onOpen,
    required this.onForget,
  });

  final String path;
  final VoidCallback onOpen;
  final VoidCallback onForget;

  @override
  State<_RecentTile> createState() => _RecentTileState();
}

class _RecentTileState extends State<_RecentTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onOpen,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _hover ? palette.primary.withValues(alpha: 0.07) : null,
            border: Border(
              left: BorderSide(
                width: 2,
                color: _hover ? palette.primary : Colors.transparent,
              ),
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.hub_outlined, size: 16, color: palette.primary),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  p.basename(widget.path),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.text,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.path,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.mono(size: 11.5, color: palette.textMuted),
                ),
              ),
              if (_hover)
                HudIconButton(
                  icon: Icons.close,
                  size: 14,
                  tooltip: 'Remove from recent',
                  color: palette.danger,
                  onPressed: widget.onForget,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeatureCard extends StatelessWidget {
  const _FeatureCard({
    required this.icon,
    required this.title,
    required this.text,
  });

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SizedBox(
      width: 240,
      child: HudFrame(
        cut: 10,
        brackets: false,
        color: palette.surface.withValues(alpha: 0.7),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 18, color: palette.secondary),
            const SizedBox(height: 10),
            Text(
              title.toUpperCase(),
              style: AppTheme.label(palette, size: 10.5),
            ),
            const SizedBox(height: 4),
            Text(
              text,
              style: TextStyle(color: palette.textMuted, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
