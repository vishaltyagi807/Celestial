import 'package:celestial/core/settings/settings.controller.dart';
import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/core/ui/hud_dialogs.dart';
import 'package:celestial/core/ui/hud_panel.dart';
import 'package:celestial/core/ui/key_value_editor.dart';
import 'package:celestial/features/workspace/application/environment.providers.dart';
import 'package:celestial/features/workspace/application/workspace.controller.dart';
import 'package:celestial/features/workspace/domain/environment.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class EnvironmentsView extends ConsumerStatefulWidget {
  const EnvironmentsView({super.key});

  @override
  ConsumerState<EnvironmentsView> createState() => _EnvironmentsViewState();
}

class _EnvironmentsViewState extends ConsumerState<EnvironmentsView> {
  String? _selectedPath;

  Future<void> _create() async {
    final name = await showTextPrompt(
      context,
      title: 'New environment',
      label: 'Environment name',
      initial: 'Staging',
      icon: Icons.layers_outlined,
    );
    if (name == null) return;
    try {
      final environment = await ref
          .read(workspaceProvider.notifier)
          .createEnvironment(name);
      if (mounted) setState(() => _selectedPath = environment.path);
    } catch (error) {
      if (mounted) showToast(context, error.toString(), error: true);
    }
  }

  Future<void> _delete(Environment environment) async {
    final confirmed = await showConfirm(
      context,
      title: 'Delete environment',
      message: 'Delete "${environment.name}" and its variables file?',
      confirmLabel: 'Delete',
      danger: true,
    );
    if (!confirmed) return;
    await ref.read(workspaceProvider.notifier).deleteEnvironment(environment);
    if (mounted) setState(() => _selectedPath = null);
  }

  void _activate(String root, Environment? environment) {
    ref
        .read(settingsProvider.notifier)
        .setActiveEnvironment(root, environment?.name);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final workspace = ref.watch(workspaceProvider).value;
    if (workspace == null) return const SizedBox.shrink();
    final active = ref.watch(activeEnvironmentProvider);
    final environments = workspace.environments;
    Environment? selected;
    for (final environment in environments) {
      if (environment.path == _selectedPath) selected = environment;
    }
    selected ??= active ?? environments.firstOrNull;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final environment in environments)
              HudChip(
                label: environment.name,
                selected: environment.path == selected?.path,
                leading: environment.path == active?.path
                    ? GlowDot(color: palette.success, size: 6)
                    : null,
                onTap: () => setState(() => _selectedPath = environment.path),
              ),
            HudChip(label: 'New', icon: Icons.add, onTap: _create),
          ],
        ),
        const SizedBox(height: 16),
        if (selected == null)
          EmptyHint(
            icon: Icons.layers_outlined,
            title: 'No environments',
            message:
                'Create an environment to define {{variables}} for your requests.',
            action: NeonButton(
              label: 'Create environment',
              icon: Icons.add,
              outlined: true,
              onPressed: _create,
            ),
          )
        else ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  selected.name.toUpperCase(),
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.label(palette, color: palette.primary),
                ),
              ),
              Flexible(
                child: selected.path == active?.path
                    ? HudChip(
                        label: 'Active',
                        selected: true,
                        color: palette.success,
                        leading: GlowDot(color: palette.success, size: 6),
                        onTap: () => _activate(workspace.root, null),
                      )
                    : NeonButton(
                        label: 'Activate',
                        compact: true,
                        outlined: true,
                        onPressed: () => _activate(workspace.root, selected),
                      ),
              ),
              const SizedBox(width: 4),
              HudIconButton(
                icon: Icons.delete_outline,
                tooltip: 'Delete environment',
                color: palette.danger,
                onPressed: () => _delete(selected!),
              ),
            ],
          ),
          const SizedBox(height: 12),
          KeyValueEditor(
            key: ValueKey(selected.path),
            items: selected.variables,
            keyHint: 'Variable',
            onChanged: (variables) => ref
                .read(workspaceProvider.notifier)
                .updateEnvironment(selected!.copyWith(variables: variables)),
          ),
          const SizedBox(height: 12),
          Text(
            'Reference variables as {{name}} in URLs, params, headers and bodies. Saved to environments/${selected.name}.env.json.',
            style: TextStyle(color: palette.textMuted, fontSize: 11.5),
          ),
        ],
      ],
    );
  }
}
