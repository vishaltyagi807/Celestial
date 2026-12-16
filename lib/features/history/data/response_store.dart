import 'dart:convert';
import 'dart:io';

import 'package:celestial/features/history/domain/stored_response.dart';
import 'package:celestial/features/workspace/data/workspace.repository.dart';
import 'package:path/path.dart' as p;

class ResponseStore {
  static const historyLimit = 50;
  static const historyExtension = '.history.json';
  static const _encoder = JsonEncoder.withIndent('  ');

  final Map<String, Future<void>> _writes = {};

  static String savedFileOf(String requestPath) =>
      WorkspaceRepository.responsesFileOf(requestPath);

  static String historyRootOf(String root) =>
      p.join(root, WorkspaceRepository.localFolder, 'history');

  static String historyPathOf(String root, String path) {
    final relative = p.relative(path, from: root);
    return p.join(historyRootOf(root), relative);
  }

  static String historyFileOf(String root, String requestPath) {
    final base = historyPathOf(root, requestPath);
    final stem = WorkspaceRepository.isRequestFile(base)
        ? base.substring(
            0,
            base.length - WorkspaceRepository.requestExtension.length,
          )
        : base;
    return '$stem$historyExtension';
  }

  Future<List<StoredResponse>> read(String file) async {
    await _writes[file];
    try {
      final source = File(file);
      if (!await source.exists()) return const [];
      final json = jsonDecode(await source.readAsString());
      final list = json is Map ? json['responses'] : json;
      if (list is! List) return const [];
      return [for (final item in list) ?StoredResponse.fromJson(item)];
    } catch (_) {
      return const [];
    }
  }

  Future<void> write(String file, List<StoredResponse> entries) {
    final previous = _writes[file] ?? Future<void>.value();
    final next = previous.then((_) => _write(file, entries)).catchError((_) {});
    _writes[file] = next;
    return next.whenComplete(() {
      if (identical(_writes[file], next)) _writes.remove(file);
    });
  }

  Future<void> _write(String file, List<StoredResponse> entries) async {
    final target = File(file);
    if (entries.isEmpty) {
      if (await target.exists()) await target.delete();
      return;
    }
    await target.parent.create(recursive: true);
    final content = _encoder.convert({
      'schema': 1,
      'responses': [for (final entry in entries) entry.toJson()],
    });
    final temp = File('$file.tmp');
    await temp.writeAsString('$content\n');
    if (await target.exists()) await target.delete();
    await temp.rename(file);
  }

  Future<void> relocateHistory(
    String root,
    String from,
    String to, {
    required bool isDirectory,
  }) async {
    try {
      if (isDirectory) {
        final source = Directory(historyPathOf(root, from));
        if (!await source.exists()) return;
        final target = historyPathOf(root, to);
        await Directory(p.dirname(target)).create(recursive: true);
        await source.rename(target);
      } else {
        final source = File(historyFileOf(root, from));
        if (!await source.exists()) return;
        final target = historyFileOf(root, to);
        await Directory(p.dirname(target)).create(recursive: true);
        await source.rename(target);
      }
    } catch (_) {}
  }

  Future<void> removeHistory(String root, String path) async {
    try {
      final directory = Directory(historyPathOf(root, path));
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
      final file = File(historyFileOf(root, path));
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }
}
