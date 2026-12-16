import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class FileClipboard {
  const FileClipboard({required this.paths, required this.cut});

  final List<String> paths;
  final bool cut;

  bool get isEmpty => paths.isEmpty;
}

class ExternalDropEvent {
  const ExternalDropEvent(this.position, this.paths);

  final Offset position;
  final List<String> paths;
}

class NativeFiles {
  NativeFiles() {
    if (isSupported) _channel.setMethodCallHandler(_handle);
  }

  static const _channel = MethodChannel('celestial/files');

  ValueChanged<Offset>? onDragOver;
  VoidCallback? onDragLeave;
  ValueChanged<ExternalDropEvent>? onDrop;

  bool get isSupported => !kIsWeb && Platform.isWindows;

  Future<FileClipboard?> readClipboard() async {
    final result = await _invoke<Map<Object?, Object?>>('readClipboard');
    if (result == null) return null;
    final paths = (result['paths'] as List<Object?>? ?? const [])
        .whereType<String>()
        .toList();
    return FileClipboard(paths: paths, cut: result['cut'] == true);
  }

  Future<bool> hasClipboardFiles() async =>
      await _invoke<bool>('hasClipboardFiles') ?? false;

  Future<bool> writeClipboard(List<String> paths, {required bool cut}) async =>
      await _invoke<bool>('writeClipboard', {'paths': paths, 'cut': cut}) ??
      false;

  Future<void> clearClipboard() => _invoke<void>('clearClipboard');

  Future<List<String>> pickFiles({
    bool multiple = false,
    String title = 'Select file',
  }) async {
    final result = await _invoke<List<Object?>>('pickFiles', {
      'multiple': multiple,
      'title': title,
    });
    return result?.whereType<String>().toList() ?? const [];
  }

  Offset _toLogical(Object? arguments) {
    final map = arguments is Map ? arguments : const {};
    final ratio =
        PlatformDispatcher.instance.implicitView?.devicePixelRatio ?? 1;
    final x = (map['x'] as num?)?.toDouble() ?? 0;
    final y = (map['y'] as num?)?.toDouble() ?? 0;
    return Offset(x / ratio, y / ratio);
  }

  Future<void> _handle(MethodCall call) async {
    switch (call.method) {
      case 'dragOver':
        onDragOver?.call(_toLogical(call.arguments));
      case 'dragLeave':
        onDragLeave?.call();
      case 'drop':
        final arguments = call.arguments;
        final paths = arguments is Map
            ? (arguments['paths'] as List<Object?>? ?? const [])
                  .whereType<String>()
                  .toList()
            : const <String>[];
        onDrop?.call(ExternalDropEvent(_toLogical(arguments), paths));
    }
  }

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    if (!isSupported) return null;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

final nativeFilesProvider = Provider<NativeFiles>((ref) => NativeFiles());
