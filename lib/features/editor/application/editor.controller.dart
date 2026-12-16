import 'dart:io';

import 'package:celestial/features/workspace/application/workspace.controller.dart';
import 'package:celestial/features/workspace/data/workspace.repository.dart';
import 'package:celestial/features/workspace/domain/api_request.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

class EditorTab {
  const EditorTab({
    required this.path,
    required this.saved,
    required this.draft,
    this.revision = 0,
  });

  final String path;
  final ApiRequest saved;
  final ApiRequest draft;
  final int revision;

  bool get isDirty => !saved.sameAs(draft);

  EditorTab copyWith({
    String? path,
    ApiRequest? saved,
    ApiRequest? draft,
    int? revision,
  }) {
    return EditorTab(
      path: path ?? this.path,
      saved: saved ?? this.saved,
      draft: draft ?? this.draft,
      revision: revision ?? this.revision,
    );
  }
}

class EditorState {
  const EditorState({this.tabs = const [], this.activePath});

  final List<EditorTab> tabs;
  final String? activePath;

  EditorTab? get active => activePath == null ? null : tab(activePath!);

  EditorTab? tab(String path) {
    for (final tab in tabs) {
      if (tab.path == path) return tab;
    }
    return null;
  }

  Set<String> get dirtyPaths => {
    for (final tab in tabs)
      if (tab.isDirty) tab.path,
  };
}

final editorProvider = NotifierProvider<EditorController, EditorState>(
  EditorController.new,
);

class EditorController extends Notifier<EditorState> {
  WorkspaceRepository get _repository => ref.read(workspaceRepositoryProvider);

  @override
  EditorState build() {
    ref.watch(workspaceRootProvider);
    ref.listen(workspaceChangeTickProvider, (_, _) => _syncFromDisk());
    return const EditorState();
  }

  Future<void> open(String path) async {
    if (state.tab(path) != null) {
      activate(path);
      return;
    }
    final request = await _repository.readRequest(path);
    if (!ref.mounted) return;
    if (state.tab(path) != null) {
      activate(path);
      return;
    }
    state = EditorState(
      tabs: [
        ...state.tabs,
        EditorTab(path: path, saved: request, draft: request),
      ],
      activePath: path,
    );
  }

  void activate(String path) {
    if (state.tab(path) == null) return;
    state = EditorState(tabs: state.tabs, activePath: path);
  }

  void close(String path) {
    final index = state.tabs.indexWhere((t) => t.path == path);
    if (index < 0) return;
    final tabs = [...state.tabs]..removeAt(index);
    var active = state.activePath;
    if (active == path) {
      active = tabs.isEmpty ? null : tabs[index.clamp(0, tabs.length - 1)].path;
    }
    state = EditorState(tabs: tabs, activePath: active);
  }

  void update(String path, ApiRequest Function(ApiRequest draft) change) {
    _replace(path, (tab) => tab.copyWith(draft: change(tab.draft)));
  }

  Future<void> save(String path) async {
    final tab = state.tab(path);
    if (tab == null) return;
    final draft = tab.draft;
    await _repository.writeRequest(path, draft);
    if (!ref.mounted) return;
    _replace(path, (t) => t.copyWith(saved: draft));
  }

  Future<void> saveAll() async {
    for (final tab in state.tabs.where((t) => t.isDirty).toList()) {
      await save(tab.path);
    }
  }

  void remap(String from, String to, {String? renamedTo}) {
    String move(String path) {
      if (path == from) return to;
      if (p.isWithin(from, path)) {
        return p.join(to, p.relative(path, from: from));
      }
      return path;
    }

    state = EditorState(
      tabs: [
        for (final tab in state.tabs)
          if (tab.path == from && renamedTo != null)
            tab.copyWith(
              path: to,
              saved: tab.saved.copyWith(name: renamedTo),
              draft: tab.draft.copyWith(name: renamedTo),
            )
          else
            tab.copyWith(path: move(tab.path)),
      ],
      activePath: state.activePath == null ? null : move(state.activePath!),
    );
  }

  void drop(String path) {
    bool affected(String tabPath) =>
        tabPath == path || p.isWithin(path, tabPath);
    final tabs = state.tabs.where((t) => !affected(t.path)).toList();
    final active = state.activePath;
    state = EditorState(
      tabs: tabs,
      activePath: active != null && !affected(active)
          ? active
          : tabs.lastOrNull?.path,
    );
  }

  Future<void> _syncFromDisk() async {
    for (final tab in [...state.tabs]) {
      if (tab.isDirty) continue;
      if (!await File(tab.path).exists()) {
        if (ref.mounted) close(tab.path);
        continue;
      }
      try {
        final disk = await _repository.readRequest(tab.path);
        if (!ref.mounted) return;
        final current = state.tab(tab.path);
        if (current == null || current.isDirty || current.saved.sameAs(disk)) {
          continue;
        }
        _replace(
          tab.path,
          (t) => t.copyWith(saved: disk, draft: disk, revision: t.revision + 1),
        );
      } catch (_) {}
    }
  }

  void _replace(String path, EditorTab Function(EditorTab tab) change) {
    state = EditorState(
      tabs: [
        for (final tab in state.tabs) tab.path == path ? change(tab) : tab,
      ],
      activePath: state.activePath,
    );
  }
}
