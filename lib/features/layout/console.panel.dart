import 'package:celestial/core/ui/hud_panel.dart';
import 'package:celestial/core/ui/hud_tab_bar.dart';
import 'package:celestial/features/http/presentation/response.view.dart';
import 'package:celestial/features/layout/layout.controller.dart';
import 'package:celestial/features/terminal/application/terminal.controller.dart';
import 'package:celestial/features/terminal/presentation/terminal.view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ConsolePanel extends ConsumerWidget {
  const ConsolePanel({super.key, required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tab = ref.watch(consoleTabProvider);
    final running = ref.watch(terminalProvider.select((s) => s.running));
    return HudPanel(
      title: 'Console',
      icon: Icons.terminal,
      onClose: onClose,
      minContentHeight: 150,
      header: HudTabBar(
        index: tab.index,
        onChanged: (index) => ref
            .read(consoleTabProvider.notifier)
            .select(ConsoleTab.values[index]),
        tabs: [
          const HudTab('Response'),
          HudTab('Terminal', badge: running ? 'RUN' : null),
        ],
      ),
      child: IndexedStack(
        index: tab.index,
        sizing: StackFit.expand,
        children: const [ResponseView(), TerminalView()],
      ),
    );
  }
}
