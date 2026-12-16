import 'package:celestial/features/history/data/response_store.dart';
import 'package:celestial/features/history/domain/stored_response.dart';
import 'package:celestial/features/http/domain/http_result.dart';
import 'package:celestial/features/workspace/application/workspace.controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

final responseStoreProvider = Provider<ResponseStore>((ref) => ResponseStore());

final responseLibraryProvider =
    NotifierProvider<ResponseLibraryController, Map<String, ResponseLibrary>>(
      ResponseLibraryController.new,
    );

class ResponseLibraryController extends Notifier<Map<String, ResponseLibrary>> {
  final Map<String, Future<ResponseLibrary>> _loading = {};
  int _sequence = 0;

  ResponseStore get _store => ref.read(responseStoreProvider);

  String? get _root => ref.read(workspaceRootProvider);

  @override
  Map<String, ResponseLibrary> build() {
    ref.watch(workspaceRootProvider);
    _loading.clear();
    return const {};
  }

  Future<ResponseLibrary> ensure(String path) {
    final existing = state[path];
    if (existing != null) return Future.value(existing);
    return _loading[path] ??= _load(path);
  }

  Future<ResponseLibrary> _load(String path) async {
    final root = _root;
    try {
      final history = root == null
          ? const <StoredResponse>[]
          : await _store.read(ResponseStore.historyFileOf(root, path));
      final saved = await _store.read(ResponseStore.savedFileOf(path));
      final library = ResponseLibrary(history: history, saved: saved);
      if (!ref.mounted) return library;
      final current = state[path];
      if (current != null) return current;
      state = {...state, path: library};
      return library;
    } finally {
      _loading.remove(path);
    }
  }

  String _nextId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}'
      '${(_sequence++).toRadixString(36)}';

  void _set(String path, ResponseLibrary library) {
    if (!ref.mounted) return;
    state = {...state, path: library};
  }

  Future<void> _persistHistory(String path) async {
    final root = _root;
    final library = state[path];
    if (root == null || library == null) return;
    await _store.write(
      ResponseStore.historyFileOf(root, path),
      library.history,
    );
  }

  Future<void> _persistSaved(String path) async {
    final library = state[path];
    if (library == null) return;
    await _store.write(ResponseStore.savedFileOf(path), library.saved);
  }

  Future<void> record(String path, HttpResult result) async {
    final library = await ensure(path);
    if (!ref.mounted) return;
    final entry = StoredResponse(
      id: _nextId(),
      result: result,
      storedAt: DateTime.now(),
    );
    final history = [
      entry,
      ...(state[path] ?? library).history,
    ].take(ResponseStore.historyLimit).toList();
    _set(path, (state[path] ?? library).copyWith(history: history));
    await _persistHistory(path);
  }

  void showLive(String path) {
    final library = state[path];
    if (library == null || library.viewing == null) return;
    _set(path, library.copyWith(viewing: () => null));
  }

  void view(String path, StoredResponse entry) {
    final library = state[path];
    if (library == null) return;
    _set(path, library.copyWith(viewing: () => entry.id));
  }

  Future<StoredResponse> save(
    String path,
    HttpResult result,
    String name,
  ) async {
    final library = await ensure(path);
    final entry = StoredResponse(
      id: _nextId(),
      name: name.trim().isEmpty ? _defaultName(result) : name.trim(),
      result: result,
      storedAt: DateTime.now(),
    );
    final current = state[path] ?? library;
    _set(path, current.copyWith(saved: [entry, ...current.saved]));
    await _persistSaved(path);
    return entry;
  }

  Future<void> rename(String path, StoredResponse entry, String name) async {
    final library = state[path];
    if (library == null || name.trim().isEmpty) return;
    _set(
      path,
      library.copyWith(
        saved: [
          for (final item in library.saved)
            item.id == entry.id ? item.copyWith(name: name.trim()) : item,
        ],
      ),
    );
    await _persistSaved(path);
  }

  Future<void> delete(String path, StoredResponse entry) async {
    final library = state[path];
    if (library == null) return;
    final inSaved = library.saved.any((e) => e.id == entry.id);
    _set(
      path,
      library.copyWith(
        saved: [
          for (final item in library.saved)
            if (item.id != entry.id) item,
        ],
        history: [
          for (final item in library.history)
            if (item.id != entry.id) item,
        ],
        viewing: library.viewing == entry.id ? () => null : null,
      ),
    );
    if (inSaved) {
      await _persistSaved(path);
    } else {
      await _persistHistory(path);
    }
  }

  Future<void> clearHistory(String path) async {
    final library = state[path];
    if (library == null) return;
    final viewingHistory = library.history.any((e) => e.id == library.viewing);
    _set(
      path,
      library.copyWith(
        history: const [],
        viewing: viewingHistory ? () => null : null,
      ),
    );
    await _persistHistory(path);
  }

  void forget(String path) {
    _loading.removeWhere(
      (key, _) => p.equals(key, path) || p.isWithin(path, key),
    );
    if (!state.keys.any(
      (key) => p.equals(key, path) || p.isWithin(path, key),
    )) {
      return;
    }
    state = {
      for (final entry in state.entries)
        if (!p.equals(entry.key, path) && !p.isWithin(path, entry.key))
          entry.key: entry.value,
    };
  }

  static String _defaultName(HttpResult result) =>
      '${result.statusCode} ${result.reasonPhrase}'.trim();
}
