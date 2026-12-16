import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

class AppStorage {
  AppStorage(this.directory);

  factory AppStorage.platformDefault() {
    final env = Platform.environment;
    final fallback = Directory.systemTemp.path;
    final String base;
    if (Platform.isWindows) {
      base = env['APPDATA'] ?? env['USERPROFILE'] ?? fallback;
    } else if (Platform.isMacOS) {
      base = p.join(env['HOME'] ?? fallback, 'Library', 'Application Support');
    } else {
      base =
          env['XDG_CONFIG_HOME'] ?? p.join(env['HOME'] ?? fallback, '.config');
    }
    return AppStorage(Directory(p.join(base, 'celestial')));
  }

  final Directory directory;
  Future<void> _queue = Future.value();

  File get _settingsFile => File(p.join(directory.path, 'settings.json'));

  Map<String, dynamic> readSettings() {
    try {
      final file = _settingsFile;
      if (!file.existsSync()) return {};
      final decoded = jsonDecode(file.readAsStringSync());
      return decoded is Map<String, dynamic> ? decoded : {};
    } catch (_) {
      return {};
    }
  }

  Future<void> writeSettings(Map<String, dynamic> json) {
    final content = const JsonEncoder.withIndent('  ').convert(json);
    _queue = _queue.then((_) => _write(content)).catchError((Object _) {});
    return _queue;
  }

  Future<void> _write(String content) async {
    await directory.create(recursive: true);
    final temp = File('${_settingsFile.path}.tmp');
    await temp.writeAsString(content, flush: true);
    await temp.rename(_settingsFile.path);
  }
}
