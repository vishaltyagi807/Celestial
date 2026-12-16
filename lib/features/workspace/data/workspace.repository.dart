import 'dart:convert';
import 'dart:io';

import 'package:celestial/core/models/key_value.dart';
import 'package:celestial/features/workspace/domain/api_request.dart';
import 'package:celestial/features/workspace/domain/environment.dart';
import 'package:celestial/features/workspace/domain/workspace.dart';
import 'package:path/path.dart' as p;

class WorkspaceException implements Exception {
  const WorkspaceException(this.message);

  final String message;

  @override
  String toString() => message;
}

class TransferResult {
  const TransferResult({
    this.moved = const {},
    this.created = const [],
    this.hidden = 0,
    this.skipped = const [],
  });

  final Map<String, String> moved;
  final List<String> created;
  final int hidden;
  final List<String> skipped;
}

class WorkspaceRepository {
  static const manifestFile = 'celestial.workspace.json';
  static const requestExtension = '.request.json';
  static const environmentExtension = '.env.json';
  static const environmentsFolder = 'environments';
  static const localFolder = '.celestial';
  static const _skippedFolders = {
    'node_modules',
    'build',
    'dist',
    'out',
    'target',
  };
  static const _encoder = JsonEncoder.withIndent('  ');

  static const responsesExtension = '.responses.json';

  static String responsesFileOf(String requestPath) =>
      isRequestFile(requestPath)
      ? '${requestPath.substring(0, requestPath.length - requestExtension.length)}$responsesExtension'
      : '$requestPath$responsesExtension';

  Future<void> _carryResponses(
    String source,
    String target, {
    required bool move,
  }) async {
    try {
      final file = File(responsesFileOf(source));
      if (!await file.exists()) return;
      final destination = responsesFileOf(target);
      if (p.equals(file.path, destination)) return;
      if (move) {
        await _moveEntity(file.path, destination, isDirectory: false);
      } else {
        await file.copy(destination);
      }
    } catch (_) {}
  }

  static bool isRequestFile(String path) =>
      path.toLowerCase().endsWith(requestExtension);

  static String requestNameOf(String path) {
    final base = p.basename(path);
    return base.substring(0, base.length - requestExtension.length);
  }

  static String sanitize(String name) {
    final cleaned = name
        .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), '-')
        .trim()
        .replaceAll(RegExp(r'[. ]+$'), '');
    return cleaned.isEmpty ? 'Untitled' : cleaned;
  }

  Future<Workspace> open(String root) async {
    if (!await Directory(root).exists()) {
      throw WorkspaceException('Folder not found: $root');
    }
    final empty = await _isEffectivelyEmpty(root);
    final created = await _ensureManifest(root);
    await _ensureGitignore(root);
    if (created && empty) await _seed(root);
    return load(root);
  }

  Future<Workspace> load(String root) async {
    return Workspace(
      root: root,
      name: await _readName(root),
      tree: await _scan(Directory(root), root),
      environments: await _loadEnvironments(root),
    );
  }

  Future<ApiRequest> readRequest(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw WorkspaceException('Request file not found: ${p.basename(path)}');
    }
    try {
      final json = jsonDecode(await file.readAsString());
      if (json is! Map<String, dynamic>) throw const FormatException();
      return ApiRequest.fromJson(json, fallbackName: requestNameOf(path));
    } on FormatException {
      throw WorkspaceException('Invalid request file: ${p.basename(path)}');
    }
  }

  Future<void> writeRequest(String path, ApiRequest request) async {
    await File(path).parent.create(recursive: true);
    await File(path).writeAsString(request.encode());
  }

  Future<String> createRequest(String directory, String name) async {
    final path = await _uniquePath(directory, sanitize(name), requestExtension);
    await writeRequest(path, ApiRequest(name: requestNameOf(path)));
    return path;
  }

  Future<String> createFolder(String directory, String name) async {
    final path = await _uniquePath(directory, sanitize(name), '');
    await Directory(path).create(recursive: true);
    return path;
  }

  Future<String> renameRequest(String path, String newName) async {
    final clean = sanitize(newName);
    final current = requestNameOf(path);
    if (clean == current) return path;
    final directory = p.dirname(path);
    final target = clean.toLowerCase() == current.toLowerCase()
        ? p.join(directory, '$clean$requestExtension')
        : await _uniquePath(directory, clean, requestExtension);
    final request = await readRequest(path);
    await File(path).rename(target);
    await writeRequest(target, request.copyWith(name: requestNameOf(target)));
    await _carryResponses(path, target, move: true);
    return target;
  }

  Future<String> renameFolder(String path, String newName) async {
    final clean = sanitize(newName);
    final current = p.basename(path);
    if (clean == current) return path;
    final parent = p.dirname(path);
    final target = clean.toLowerCase() == current.toLowerCase()
        ? p.join(parent, clean)
        : await _uniquePath(parent, clean, '');
    await Directory(path).rename(target);
    return target;
  }

  Future<String> duplicateRequest(String path) async {
    final request = await readRequest(path);
    final target = await _uniquePath(
      p.dirname(path),
      '${requestNameOf(path)} copy',
      requestExtension,
    );
    await writeRequest(target, request.copyWith(name: requestNameOf(target)));
    await _carryResponses(path, target, move: false);
    return target;
  }

  Future<TransferResult> transfer(
    List<String> sources,
    String targetDirectory, {
    required bool move,
  }) async {
    final moved = <String, String>{};
    final created = <String>[];
    final skipped = <String>[];
    var hidden = 0;
    await Directory(targetDirectory).create(recursive: true);

    for (final source in sources) {
      final type = await FileSystemEntity.type(source, followLinks: false);
      if (type == FileSystemEntityType.notFound ||
          type == FileSystemEntityType.link) {
        skipped.add(source);
        continue;
      }
      if (type == FileSystemEntityType.directory &&
          (p.equals(source, targetDirectory) ||
              p.isWithin(source, targetDirectory))) {
        skipped.add(source);
        continue;
      }
      if (move && p.equals(p.dirname(source), targetDirectory)) continue;

      final base = p.basename(source);
      final String target;
      if (type == FileSystemEntityType.directory) {
        target = await _uniquePath(targetDirectory, base, '');
        if (move) {
          await _moveEntity(source, target, isDirectory: true);
        } else {
          await _copyDirectory(Directory(source), target);
        }
      } else if (isRequestFile(base)) {
        target = await _uniquePath(
          targetDirectory,
          requestNameOf(base),
          requestExtension,
        );
        if (move) {
          await _moveEntity(source, target, isDirectory: false);
        } else {
          await File(source).copy(target);
        }
        await _carryResponses(source, target, move: move);
        await _syncRequestName(target);
      } else if (await _importableRequest(source) case final request?) {
        final name = sanitize(
          request.name.trim().isEmpty
              ? p.basenameWithoutExtension(base)
              : request.name,
        );
        target = await _uniquePath(targetDirectory, name, requestExtension);
        await writeRequest(
          target,
          request.copyWith(name: requestNameOf(target)),
        );
        if (move) await File(source).delete();
      } else {
        target = await _uniquePath(
          targetDirectory,
          p.basenameWithoutExtension(base),
          p.extension(base),
        );
        if (move) {
          await _moveEntity(source, target, isDirectory: false);
        } else {
          await File(source).copy(target);
        }
        hidden++;
      }
      created.add(target);
      if (move) moved[source] = target;
    }
    return TransferResult(
      moved: moved,
      created: created,
      hidden: hidden,
      skipped: skipped,
    );
  }

  Future<void> _moveEntity(
    String source,
    String target, {
    required bool isDirectory,
  }) async {
    try {
      if (isDirectory) {
        await Directory(source).rename(target);
      } else {
        await File(source).rename(target);
      }
    } on FileSystemException {
      if (isDirectory) {
        await _copyDirectory(Directory(source), target);
        await Directory(source).delete(recursive: true);
      } else {
        await File(source).copy(target);
        await File(source).delete();
      }
    }
  }

  Future<void> _copyDirectory(Directory source, String target) async {
    await Directory(target).create(recursive: true);
    await for (final entity in source.list(followLinks: false)) {
      final destination = p.join(target, p.basename(entity.path));
      if (entity is Directory) {
        await _copyDirectory(entity, destination);
      } else if (entity is File) {
        await entity.copy(destination);
      }
    }
  }

  Future<void> _syncRequestName(String path) async {
    try {
      final request = await readRequest(path);
      final name = requestNameOf(path);
      if (request.name != name) {
        await writeRequest(path, request.copyWith(name: name));
      }
    } catch (_) {}
  }

  Future<ApiRequest?> _importableRequest(String path) async {
    if (p.extension(path).toLowerCase() != '.json') return null;
    try {
      final file = File(path);
      if (await file.length() > 5 * 1024 * 1024) return null;
      final json = jsonDecode(await file.readAsString());
      if (json is! Map<String, dynamic> || json['url'] is! String) return null;
      return ApiRequest.fromJson(
        json,
        fallbackName: p.basenameWithoutExtension(path),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> delete(String path) async {
    switch (await FileSystemEntity.type(path, followLinks: false)) {
      case FileSystemEntityType.directory:
        await Directory(path).delete(recursive: true);
      case FileSystemEntityType.notFound:
        return;
      default:
        await File(path).delete();
        if (isRequestFile(path)) {
          final responses = File(responsesFileOf(path));
          if (await responses.exists()) await responses.delete();
        }
    }
  }

  Future<Environment> createEnvironment(String root, String name) async {
    final path = await _uniquePath(
      p.join(root, environmentsFolder),
      sanitize(name),
      environmentExtension,
    );
    final base = p.basename(path);
    final environment = Environment(
      name: base.substring(0, base.length - environmentExtension.length),
      path: path,
    );
    await saveEnvironment(environment);
    return environment;
  }

  Future<void> saveEnvironment(Environment environment) async {
    final file = File(environment.path);
    await file.parent.create(recursive: true);
    await file.writeAsString(environment.encode());
  }

  Future<void> deleteEnvironment(Environment environment) async {
    final file = File(environment.path);
    if (await file.exists()) await file.delete();
  }

  Future<bool> _isEffectivelyEmpty(String root) async {
    final hasContent = await Directory(root).list(followLinks: false).any((e) {
      final base = p.basename(e.path);
      return base != manifestFile && base != '.gitignore' && base != '.git';
    });
    return !hasContent;
  }

  Future<bool> _ensureManifest(String root) async {
    final file = File(p.join(root, manifestFile));
    if (await file.exists()) return false;
    final manifest = {'schema': 1, 'name': p.basename(root)};
    await file.writeAsString('${_encoder.convert(manifest)}\n');
    return true;
  }

  Future<void> _ensureGitignore(String root) async {
    final file = File(p.join(root, '.gitignore'));
    const entry = '$localFolder/';
    if (!await file.exists()) {
      await file.writeAsString('$entry\n');
      return;
    }
    final content = await file.readAsString();
    if (content.split(RegExp(r'\r?\n')).any((l) => l.trim() == entry)) return;
    final prefix = content.isEmpty || content.endsWith('\n') ? '' : '\n';
    await file.writeAsString('$prefix$entry\n', mode: FileMode.append);
  }

  Future<void> _seed(String root) async {
    await saveEnvironment(
      Environment(
        name: 'Local',
        path: p.join(root, environmentsFolder, 'Local$environmentExtension'),
        variables: const [
          KeyValue(key: 'baseUrl', value: 'https://httpbin.org'),
        ],
      ),
    );
    final folder = p.join(root, 'Getting Started');
    await writeRequest(
      p.join(folder, 'Get example$requestExtension'),
      const ApiRequest(
        name: 'Get example',
        url: '{{baseUrl}}/get',
        params: [KeyValue(key: 'source', value: 'celestial')],
        headers: [KeyValue(key: 'Accept', value: 'application/json')],
        description: 'A simple GET request against httpbin.',
      ),
    );
    await writeRequest(
      p.join(folder, 'Post JSON$requestExtension'),
      const ApiRequest(
        name: 'Post JSON',
        method: HttpMethod.post,
        url: '{{baseUrl}}/post',
        headers: [KeyValue(key: 'Accept', value: 'application/json')],
        body: RequestBody(
          type: BodyType.raw,
          content: '{\n  "mission": "Apollo",\n  "crew": 3\n}',
        ),
      ),
    );
  }

  Future<String> _readName(String root) async {
    try {
      final json = jsonDecode(
        await File(p.join(root, manifestFile)).readAsString(),
      );
      final name = json is Map ? json['name'] : null;
      if (name is String && name.trim().isNotEmpty) return name;
    } catch (_) {}
    return p.basename(root);
  }

  Future<List<WorkspaceNode>> _scan(Directory directory, String root) async {
    final List<FileSystemEntity> entities;
    try {
      entities = await directory.list(followLinks: false).toList();
    } on FileSystemException {
      return const [];
    }
    final isRoot = p.equals(directory.path, root);
    final folders = <FolderNode>[];
    final requests = <RequestNode>[];

    for (final entity in entities) {
      final base = p.basename(entity.path);
      if (entity is Directory) {
        if (base.startsWith('.') ||
            _skippedFolders.contains(base) ||
            (isRoot && base == environmentsFolder)) {
          continue;
        }
        final children = await _scan(entity, root);
        if (children.isEmpty && !await _isEmptyDirectory(entity)) continue;
        folders.add(
          FolderNode(name: base, path: entity.path, children: children),
        );
      } else if (entity is File && isRequestFile(base)) {
        requests.add(
          RequestNode(
            name: requestNameOf(base),
            path: entity.path,
            method: await _peekMethod(entity),
          ),
        );
      }
    }

    int byName(WorkspaceNode a, WorkspaceNode b) =>
        a.name.toLowerCase().compareTo(b.name.toLowerCase());
    folders.sort(byName);
    requests.sort(byName);
    return [...folders, ...requests];
  }

  Future<bool> _isEmptyDirectory(Directory directory) async {
    try {
      return await directory.list(followLinks: false).isEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<HttpMethod> _peekMethod(File file) async {
    try {
      final json = jsonDecode(await file.readAsString());
      return json is Map ? HttpMethod.parse(json['method']) : HttpMethod.get;
    } catch (_) {
      return HttpMethod.get;
    }
  }

  Future<List<Environment>> _loadEnvironments(String root) async {
    final directory = Directory(p.join(root, environmentsFolder));
    if (!await directory.exists()) return const [];
    final environments = <Environment>[];
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File ||
          !entity.path.toLowerCase().endsWith(environmentExtension)) {
        continue;
      }
      final base = p.basename(entity.path);
      final fallback = base.substring(
        0,
        base.length - environmentExtension.length,
      );
      try {
        final json = jsonDecode(await entity.readAsString());
        final name = json is Map ? json['name'] : null;
        environments.add(
          Environment(
            name: name is String && name.isNotEmpty ? name : fallback,
            path: entity.path,
            variables: json is Map
                ? KeyValue.listFromJson(json['variables'])
                : const [],
          ),
        );
      } catch (_) {
        environments.add(Environment(name: fallback, path: entity.path));
      }
    }
    environments.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    return environments;
  }

  Future<String> _uniquePath(
    String directory,
    String base,
    String extension,
  ) async {
    var candidate = p.join(directory, '$base$extension');
    var index = 2;
    while (await FileSystemEntity.type(candidate, followLinks: false) !=
        FileSystemEntityType.notFound) {
      candidate = p.join(directory, '$base ($index)$extension');
      index++;
    }
    return candidate;
  }
}
