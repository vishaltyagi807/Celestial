import 'dart:async';
import 'dart:io';

import 'package:celestial/core/settings/settings.controller.dart';
import 'package:celestial/features/workspace/data/workspace.repository.dart';
import 'package:celestial/features/workspace/domain/environment.dart';
import 'package:celestial/features/workspace/domain/workspace.dart';
import 'package:celestial/features/history/application/response_library.controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

final workspaceRepositoryProvider = Provider<WorkspaceRepository>(
  (ref) => WorkspaceRepository(),
);

final workspaceProvider =
    AsyncNotifierProvider<WorkspaceController, Workspace?>(
      WorkspaceController.new,
    );

final workspaceRootProvider = Provider<String?>(
  (ref) => ref.watch(workspaceProvider.select((s) => s.value?.root)),
);

final workspaceChangeTickProvider = NotifierProvider<WorkspaceChangeTick, int>(
  WorkspaceChangeTick.new,
);

class WorkspaceChangeTick extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

class WorkspaceController extends AsyncNotifier<Workspace?> {
  StreamSubscription<FileSystemEvent>? _watcher;
  Timer? _debounce;
  final Map<String, Timer> _environmentTimers = {};
  final Map<String, Environment> _pendingEnvironments = {};

  WorkspaceRepository get _repository => ref.read(workspaceRepositoryProvider);

  Workspace? get _current => state.value;

  @override
  Future<Workspace?> build() async {
    ref.onDispose(_dispose);
    final last = ref.read(settingsProvider).lastWorkspace;
    if (last == null || !await Directory(last).exists()) return null;
    try {
      final workspace = await _repository.open(last);
      _watch(workspace.root);
      return workspace;
    } catch (_) {
      return null;
    }
  }

  Future<String?> open(String path) async {
    try {
      await _flushEnvironments();
      final workspace = await _repository.open(p.normalize(path));
      state = AsyncData(workspace);
      _watch(workspace.root);
      ref
          .read(settingsProvider.notifier)
          .apply((s) => s.withWorkspaceOpened(workspace.root));
      return null;
    } catch (error) {
      return error.toString();
    }
  }

  Future<void> close() async {
    await _flushEnvironments();
    _stopWatching();
    state = const AsyncData(null);
    ref
        .read(settingsProvider.notifier)
        .apply((s) => s.copyWith(lastWorkspace: () => null));
  }

  Future<void> refresh() async {
    final root = _current?.root;
    if (root == null) return;
    try {
      final next = await _repository.load(root);
      if (!ref.mounted || _current?.root != root) return;
      state = AsyncData(
        next.copyWith(
          environments: [
            for (final e in next.environments)
              _pendingEnvironments[e.path] ?? e,
          ],
        ),
      );
    } catch (_) {}
  }

  Future<String> createRequest(String? parent, String name) async {
    final path = await _repository.createRequest(
      parent ?? _requireRoot(),
      name,
    );
    await refresh();
    return path;
  }

  Future<String> createFolder(String? parent, String name) async {
    final path = await _repository.createFolder(parent ?? _requireRoot(), name);
    await refresh();
    return path;
  }

  Future<String> rename(WorkspaceNode node, String name) async {
    final path = switch (node) {
      RequestNode() => await _repository.renameRequest(node.path, name),
      FolderNode() => await _repository.renameFolder(node.path, name),
    };
    if (path != node.path) {
      await _relocateHistory(node.path, path, isDirectory: node is FolderNode);
    }
    await refresh();
    return path;
  }

  Future<void> _relocateHistory(
    String from,
    String to, {
    required bool isDirectory,
  }) async {
    final root = _current?.root;
    if (root == null) return;
    await ref
        .read(responseStoreProvider)
        .relocateHistory(root, from, to, isDirectory: isDirectory);
    ref.read(responseLibraryProvider.notifier)
      ..forget(from)
      ..forget(to);
  }

  Future<String> duplicate(String path) async {
    final target = await _repository.duplicateRequest(path);
    await refresh();
    return target;
  }

  Future<TransferResult> transfer(
    List<String> sources,
    String? targetDirectory, {
    required bool move,
  }) async {
    final result = await _repository.transfer(
      sources,
      targetDirectory ?? _requireRoot(),
      move: move,
    );
    for (final entry in result.moved.entries) {
      await _relocateHistory(
        entry.key,
        entry.value,
        isDirectory: await FileSystemEntity.isDirectory(entry.value),
      );
    }
    return result;
  }

  Future<void> delete(String path) async {
    await _repository.delete(path);
    final root = _current?.root;
    if (root != null) {
      await ref.read(responseStoreProvider).removeHistory(root, path);
    }
    ref.read(responseLibraryProvider.notifier).forget(path);
    await refresh();
  }

  Future<Environment> createEnvironment(String name) async {
    final environment = await _repository.createEnvironment(
      _requireRoot(),
      name,
    );
    await refresh();
    return environment;
  }

  void updateEnvironment(Environment environment) {
    final current = _current;
    if (current == null) return;
    state = AsyncData(
      current.copyWith(
        environments: [
          for (final e in current.environments)
            e.path == environment.path ? environment : e,
        ],
      ),
    );
    _pendingEnvironments[environment.path] = environment;
    _environmentTimers.remove(environment.path)?.cancel();
    _environmentTimers[environment.path] = Timer(
      const Duration(milliseconds: 400),
      () => _writeEnvironment(environment.path),
    );
  }

  Future<void> deleteEnvironment(Environment environment) async {
    _environmentTimers.remove(environment.path)?.cancel();
    _pendingEnvironments.remove(environment.path);
    await _repository.deleteEnvironment(environment);
    await refresh();
  }

  Future<void> _writeEnvironment(String path) async {
    _environmentTimers.remove(path)?.cancel();
    final environment = _pendingEnvironments[path];
    if (environment == null) return;
    try {
      await _repository.saveEnvironment(environment);
    } finally {
      if (identical(_pendingEnvironments[path], environment)) {
        _pendingEnvironments.remove(path);
      }
    }
  }

  Future<void> flushEnvironments() => _flushEnvironments();

  bool get hasPendingEnvironments => _pendingEnvironments.isNotEmpty;

  Future<void> _flushEnvironments() async {
    for (final path in [..._pendingEnvironments.keys]) {
      await _writeEnvironment(path);
    }
  }

  String _requireRoot() {
    final root = _current?.root;
    if (root == null) throw const WorkspaceException('No workspace is open');
    return root;
  }

  void _watch(String root) {
    _stopWatching();
    if (!FileSystemEntity.isWatchSupported) return;
    try {
      _watcher = Directory(root).watch(recursive: true).listen((event) {
        final top = p.split(p.relative(event.path, from: root)).first;
        if (top == '.git' || top == WorkspaceRepository.localFolder) {
          return;
        }
        _debounce?.cancel();
        _debounce = Timer(const Duration(milliseconds: 300), () async {
          if (!ref.mounted) return;
          await refresh();
          if (ref.mounted) {
            ref.read(workspaceChangeTickProvider.notifier).bump();
          }
        });
      }, onError: (Object _) {});
    } catch (_) {}
  }

  void _stopWatching() {
    _watcher?.cancel();
    _watcher = null;
    _debounce?.cancel();
    _debounce = null;
  }

  void _dispose() {
    _stopWatching();
    for (final timer in _environmentTimers.values) {
      timer.cancel();
    }
    for (final environment in _pendingEnvironments.values) {
      _repository.saveEnvironment(environment);
    }
    _environmentTimers.clear();
    _pendingEnvironments.clear();
  }
}
