import 'package:celestial/core/settings/settings.controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AppPanel { explorer, request, response, inspector }

enum ConsoleTab { response, terminal }

enum InspectorTab { sourceControl, environments }

final layoutProvider = NotifierProvider<LayoutController, Set<AppPanel>>(
  LayoutController.new,
);

class LayoutController extends Notifier<Set<AppPanel>> {
  @override
  Set<AppPanel> build() {
    final names = ref.watch(settingsProvider.select((s) => s.openPanels));
    if (names == null) return AppPanel.values.toSet();
    return AppPanel.values.where((p) => names.contains(p.name)).toSet();
  }

  bool isOpen(AppPanel panel) => state.contains(panel);

  void open(AppPanel panel) {
    if (!isOpen(panel)) _store({...state, panel});
  }

  void close(AppPanel panel) => _store({...state}..remove(panel));

  void toggle(AppPanel panel) => isOpen(panel) ? close(panel) : open(panel);

  void openAll() => _store(AppPanel.values.toSet());

  void closeAll() => _store(const {});

  List<double>? fractions(String layoutId) =>
      ref.read(settingsProvider).panelFractions[layoutId];

  void saveFractions(String layoutId, List<double> fractions) {
    ref
        .read(settingsProvider.notifier)
        .apply(
          (s) => s.copyWith(
            panelFractions: {...s.panelFractions, layoutId: fractions},
          ),
        );
  }

  void _store(Set<AppPanel> panels) {
    ref
        .read(settingsProvider.notifier)
        .apply(
          (s) => s.copyWith(openPanels: panels.map((p) => p.name).toSet()),
        );
  }
}

class SelectionController<T> extends Notifier<T> {
  SelectionController(this.initial);

  final T initial;

  @override
  T build() => initial;

  void select(T value) => state = value;
}

final consoleTabProvider =
    NotifierProvider<SelectionController<ConsoleTab>, ConsoleTab>(
      () => SelectionController(ConsoleTab.response),
    );

final inspectorTabProvider =
    NotifierProvider<SelectionController<InspectorTab>, InspectorTab>(
      () => SelectionController(InspectorTab.sourceControl),
    );
