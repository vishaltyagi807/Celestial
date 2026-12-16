import 'dart:async';
import 'dart:io';

import 'package:celestial/core/platform/native_files.dart';
import 'package:celestial/features/editor/application/editor.controller.dart';
import 'package:celestial/features/workspace/application/workspace.controller.dart';
import 'package:celestial/features/workspace/data/workspace.repository.dart';
import 'package:celestial/features/workspace/domain/workspace.dart';
import 'package:celestial/features/http/application/response.controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

final explorerExpandedProvider =
    NotifierProvider<ExplorerExpandedController, Set<String>>(
      ExplorerExpandedController.new,
    );

class ExplorerExpandedController extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    ref.watch(workspaceRootProvider);
    return const {};
  }

  void toggle(String path) => state = state.contains(path)
      ? ({...state}..remove(path))
      : {...state, path};

  void expand(String path) {
    if (!state.contains(path)) state = {...state, path};
  }

  void collapseAll() => state = const {};

  void remap(String from, String to) {
    state = {
      for (final path in state)
        if (path == from)
          to
        else if (p.isWithin(from, path))
          p.join(to, p.relative(path, from: from))
        else
          path,
    };
  }
}

final explorerSelectionProvider =
    NotifierProvider<ExplorerSelectionController, String?>(
      ExplorerSelectionController.new,
    );

class ExplorerSelectionController extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(workspaceRootProvider);
    return null;
  }

  void select(String? path) => state = path;

  void remap(Map<String, String> moved) {
    final current = state;
    if (current == null) return;
    for (final MapEntry(key: from, value: to) in moved.entries) {
      if (current == from) {
        state = to;
      } else if (p.isWithin(from, current)) {
        state = p.join(to, p.relative(current, from: from));
      }
    }
  }
}

final explorerCutProvider =
    NotifierProvider<ExplorerCutController, Set<String>>(
      ExplorerCutController.new,
    );

class ExplorerCutController extends Notifier<Set<String>> {
  @override
  Set<String> build() {
    ref.watch(workspaceRootProvider);
    return const {};
  }

  void set(Iterable<String> paths) => state = {...paths};

  void clear() => state = const {};
}

const explorerRootTarget = '';

final explorerDropTargetProvider =
    NotifierProvider<ExplorerDropTargetController, String?>(
      ExplorerDropTargetController.new,
    );

class ExplorerDropTargetController extends Notifier<String?> {
  Timer? _expandTimer;

  @override
  String? build() {
    ref.onDispose(() => _expandTimer?.cancel());
    return null;
  }

  void hover(String? target) {
    if (target == state) return;
    state = target;
    _expandTimer?.cancel();
    if (target == null || target == explorerRootTarget) return;
    if (ref.read(explorerExpandedProvider).contains(target)) return;
    _expandTimer = Timer(const Duration(milliseconds: 650), () {
      if (ref.mounted && state == target) {
        ref.read(explorerExpandedProvider.notifier).expand(target);
      }
    });
  }

  void clear() => hover(null);
}

final explorerActionsProvider = Provider<ExplorerActions>(
  (ref) => ExplorerActions(ref),
);

FileClipboard? _internalClipboard;

class ExplorerActions {
  ExplorerActions(this._ref);

  final Ref _ref;

  WorkspaceController get _workspace => _ref.read(workspaceProvider.notifier);
  EditorController get _editor => _ref.read(editorProvider.notifier);
  ExplorerExpandedController get _expanded =>
      _ref.read(explorerExpandedProvider.notifier);

  Future<void> createRequest(String? parent, String name) async {
    final path = await _workspace.createRequest(parent, name);
    if (parent != null) _expanded.expand(parent);
    await _editor.open(path);
  }

  Future<void> createFolder(String? parent, String name) async {
    final path = await _workspace.createFolder(parent, name);
    if (parent != null) _expanded.expand(parent);
    _expanded.expand(path);
  }

  Future<void> rename(WorkspaceNode node, String name) async {
    final target = await _workspace.rename(node, name);
    if (target == node.path) return;
    _editor.remap(
      node.path,
      target,
      renamedTo: node is RequestNode
          ? WorkspaceRepository.requestNameOf(target)
          : null,
    );
    _expanded.remap(node.path, target);
    _ref.read(responseProvider.notifier).remap(node.path, target);
  }

  Future<void> duplicate(RequestNode node) async {
    final path = await _workspace.duplicate(node.path);
    await _editor.open(path);
  }

  Future<void> delete(WorkspaceNode node) async {
    await _workspace.delete(node.path);
    _editor.drop(node.path);
    final selection = _ref.read(explorerSelectionProvider);
    if (selection != null &&
        (selection == node.path || p.isWithin(node.path, selection))) {
      _ref.read(explorerSelectionProvider.notifier).select(null);
    }
  }

  NativeFiles get _native => _ref.read(nativeFilesProvider);

  Future<TransferResult> transfer(
    List<String> sources,
    String? targetDirectory, {
    required bool move,
  }) async {
    final result = await _workspace.transfer(
      sources,
      targetDirectory,
      move: move,
    );
    for (final MapEntry(key: from, value: to) in result.moved.entries) {
      _editor.remap(
        from,
        to,
        renamedTo: WorkspaceRepository.isRequestFile(to)
            ? WorkspaceRepository.requestNameOf(to)
            : null,
      );
      _expanded.remap(from, to);
      _ref.read(responseProvider.notifier).remap(from, to);
    }
    _ref.read(explorerSelectionProvider.notifier).remap(result.moved);
    if (targetDirectory != null) _expanded.expand(targetDirectory);
    if (result.created.length == 1) {
      _ref
          .read(explorerSelectionProvider.notifier)
          .select(result.created.first);
    }
    await _workspace.refresh();
    return result;
  }

  Future<void> copy(List<String> paths, {bool cut = false}) async {
    if (paths.isEmpty) return;
    _internalClipboard = FileClipboard(paths: paths, cut: cut);
    final cutPaths = _ref.read(explorerCutProvider.notifier);
    cut ? cutPaths.set(paths) : cutPaths.clear();
    await _native.writeClipboard(paths, cut: cut);
  }

  Future<bool> canPaste() async =>
      await _native.hasClipboardFiles() ||
      !(_internalClipboard?.isEmpty ?? true);

  Future<TransferResult?> paste(String? targetDirectory) async {
    final clipboard = await _native.readClipboard() ?? _internalClipboard;
    if (clipboard == null || clipboard.isEmpty) return null;
    final result = await transfer(
      clipboard.paths,
      targetDirectory,
      move: clipboard.cut,
    );
    if (clipboard.cut) {
      _internalClipboard = null;
      _ref.read(explorerCutProvider.notifier).clear();
      await _native.clearClipboard();
    }
    return result;
  }

  Future<void> reveal(String path) async {
    if (Platform.isWindows) {
      await Process.run('explorer.exe', ['/select,', path]);
    } else if (Platform.isMacOS) {
      await Process.run('open', ['-R', path]);
    } else {
      await Process.run('xdg-open', [p.dirname(path)]);
    }
  }
}
