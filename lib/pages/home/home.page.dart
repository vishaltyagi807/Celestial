import 'package:celestial/core/ui/grid_background.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/core/ui/orbit_logo.dart';
import 'package:celestial/core/window/window_title_bar.dart';
import 'package:celestial/features/appearance/theme.dialog.dart';
import 'package:celestial/features/layout/workspace_shell.dart';
import 'package:celestial/features/workspace/application/workspace.controller.dart';
import 'package:celestial/features/workspace/presentation/welcome.view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(workspaceProvider);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: GridBackground(
        child: workspace.when(
          data: (value) => value == null
              ? const _Standalone(child: WelcomeView())
              : const WorkspaceShell(),
          error: (_, _) => const _Standalone(child: WelcomeView()),
          loading: () => const _Standalone(
            child: Center(child: OrbitLogo(size: 96, animate: true)),
          ),
        ),
      ),
    );
  }
}

class _Standalone extends StatelessWidget {
  const _Standalone({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        WindowTitleBar(
          trailing: [
            HudIconButton(
              icon: Icons.palette_outlined,
              tooltip: 'Appearance',
              dimension: 28,
              onPressed: () => showThemeDialog(context),
            ),
          ],
        ),
        Expanded(child: child),
      ],
    );
  }
}
