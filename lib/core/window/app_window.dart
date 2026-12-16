import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class AppWindowService {
  AppWindowService() {
    if (isSupported) _channel.setMethodCallHandler(_handle);
  }

  static const _channel = MethodChannel('celestial/window');

  ValueChanged<bool>? onMaximizedChanged;

  bool get isSupported => !kIsWeb && Platform.isWindows;

  Future<void> startDrag() => _invoke<void>('startDrag');

  Future<void> minimize() => _invoke<void>('minimize');

  Future<void> close() => _invoke<void>('close');

  Future<bool> toggleMaximize() async =>
      await _invoke<bool>('toggleMaximize') ?? false;

  Future<bool> isMaximized() async =>
      await _invoke<bool>('isMaximized') ?? false;

  Future<void> _handle(MethodCall call) async {
    if (call.method == 'maximizedChanged') {
      onMaximizedChanged?.call(call.arguments == true);
    }
  }

  Future<T?> _invoke<T>(String method) async {
    if (!isSupported) return null;
    try {
      return await _channel.invokeMethod<T>(method);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

final appWindowProvider = Provider<AppWindowService>(
  (ref) => AppWindowService(),
);

final windowMaximizedProvider =
    NotifierProvider<WindowMaximizedController, bool>(
      WindowMaximizedController.new,
    );

class WindowMaximizedController extends Notifier<bool> {
  AppWindowService get _window => ref.read(appWindowProvider);

  @override
  bool build() {
    final window = ref.watch(appWindowProvider);
    window.onMaximizedChanged = (value) {
      if (ref.mounted) state = value;
    };
    ref.onDispose(() => window.onMaximizedChanged = null);
    window.isMaximized().then((value) {
      if (ref.mounted) state = value;
    });
    return false;
  }

  Future<void> toggle() async => state = await _window.toggleMaximize();
}
