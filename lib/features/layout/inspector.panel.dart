import 'package:celestial/core/ui/hud_panel.dart';
import 'package:celestial/core/ui/hud_tab_bar.dart';
import 'package:celestial/features/layout/layout.controller.dart';
import 'package:celestial/features/vcs/application/vcs.controller.dart';
import 'package:celestial/features/vcs/presentation/source_control.view.dart';
import 'package:celestial/features/workspace/presentation/environments.view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class InspectorPanel extends ConsumerWidget {
  const InspectorPanel({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(inspectorTabProvider);
    final changes = ref.watch(
      vcsProvider.select((s) => s.value?.changeCount ?? 0),
    );
    return HudPanel(
      title: 'Ops',
      icon: Icons.radar,
      onClose: onClose,
      minContentHeight: 160,
      header: HudTabBar(
        index: tab.index,
        onChanged: (index) => ref
            .read(inspectorTabProvider.notifier)
            .select(InspectorTab.values[index]),
        tabs: [
          HudTab('Git', badge: changes == 0 ? null : '$changes'),
          const HudTab('Env'),
        ],
      ),
      child: switch (tab) {
        InspectorTab.sourceControl => const SourceControlView(),
        InspectorTab.environments => const EnvironmentsView(),
      },
    );
  }
}
