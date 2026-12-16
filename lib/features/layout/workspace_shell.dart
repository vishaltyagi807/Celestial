import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/core/ui/hud_panel.dart';
import 'package:celestial/core/ui/resizable_panels.dart';
import 'package:celestial/features/editor/presentation/request.panel.dart';
import 'package:celestial/features/explorer/presentation/explorer.panel.dart';
import 'package:celestial/features/layout/console.panel.dart';
import 'package:celestial/features/layout/global_shortcuts.dart';
import 'package:celestial/features/layout/inspector.panel.dart';
import 'package:celestial/features/layout/layout.controller.dart';
import 'package:celestial/features/layout/status_bar.dart';
import 'package:celestial/features/layout/top_bar.dart';
import 'package:celestial/features/explorer/presentation/external_drop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class WorkspaceShell extends ConsumerWidget {
  const WorkspaceShell({super.key});

  static const _weights = {
    AppPanel.explorer: 0.2,
    AppPanel.inspector: 0.24,
    AppPanel.request: 0.6,
    AppPanel.response: 0.4,
  };
  static const _centerWeight = 0.56;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final panels = ref.watch(layoutProvider);
    final layout = ref.read(layoutProvider.notifier);

    Widget panel(AppPanel id) {
      final key = ValueKey(id.name);
      void close() => layout.close(id);
      return switch (id) {
        AppPanel.explorer => ExplorerPanel(key: key, onClose: close),
        AppPanel.request => RequestPanel(key: key, onClose: close),
        AppPanel.response => ConsolePanel(key: key, onClose: close),
        AppPanel.inspector => InspectorPanel(key: key, onClose: close),
      };
    }

    final centerIds = [
      AppPanel.request,
      AppPanel.response,
    ].where(panels.contains).toList();
    final columnIds = <Object>[
      if (panels.contains(AppPanel.explorer)) AppPanel.explorer,
      if (centerIds.isNotEmpty) 'center',
      if (panels.contains(AppPanel.inspector)) AppPanel.inspector,
    ];

    String idOf(List<Object> ids) =>
        ids.map((e) => e is AppPanel ? e.name : e.toString()).join(',');

    List<double> fractionsFor(String layoutId, List<double> defaults) {
      final saved = layout.fractions(layoutId);
      return saved != null && saved.length == defaults.length
          ? saved
          : defaults;
    }

    Widget? center;
    if (centerIds.length == 1) {
      center = KeyedSubtree(
        key: const ValueKey('center'),
        child: panel(centerIds.single),
      );
    } else if (centerIds.length == 2) {
      final layoutId = 'center:${idOf(centerIds)}';
      center = ResizablePanels(
        key: const ValueKey('center'),
        axis: Axis.vertical,
        minPanelSize: 90,
        initialFractions: fractionsFor(
          layoutId,
          centerIds.map((id) => _weights[id]!).toList(),
        ),
        onFractionsChanged: (f) => layout.saveFractions(layoutId, f),
        children: centerIds.map(panel).toList(),
      );
    }

    final columnsId = 'columns:${idOf(columnIds)}';
    final columns = [
      for (final id in columnIds)
        if (id == 'center') center! else panel(id as AppPanel),
    ];

    final body = columns.isEmpty
        ? EmptyHint(
            icon: Icons.dashboard_customize_outlined,
            title: 'All panels closed',
            message: 'Bring the console back online.',
            action: NeonButton(
              label: 'Restore panels',
              icon: Icons.restore,
              onPressed: layout.openAll,
            ),
          )
        : ResizablePanels(
            key: ValueKey(columnsId),
            minPanelSize: 180,
            initialFractions: fractionsFor(
              columnsId,
              columnIds
                  .map((id) => id is AppPanel ? _weights[id]! : _centerWeight)
                  .toList(),
            ),
            onFractionsChanged: (f) => layout.saveFractions(columnsId, f),
            children: columns,
          );

    return GlobalShortcuts(
      child: Focus(
        autofocus: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const TopBar(),
            Expanded(
              child: ExternalDropListener(
                child: Padding(padding: const EdgeInsets.all(4), child: body),
              ),
            ),
            const StatusBar(),
          ],
        ),
      ),
    );
  }
}
