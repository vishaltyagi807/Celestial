import 'package:celestial/features/editor/application/editor.controller.dart';
import 'package:celestial/features/editor/presentation/editor.flows.dart';
import 'package:celestial/features/explorer/presentation/explorer.dialogs.dart';
import 'package:celestial/features/http/application/response.controller.dart';
import 'package:celestial/features/layout/layout.controller.dart';
import 'package:celestial/features/workspace/presentation/workspace.flows.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class GlobalShortcuts extends ConsumerStatefulWidget {
  const GlobalShortcuts({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<GlobalShortcuts> createState() => _GlobalShortcutsState();
}

class _GlobalShortcutsState extends ConsumerState<GlobalShortcuts> {
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handle);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handle);
    super.dispose();
  }

  bool get _topMost => ModalRoute.of(context)?.isCurrent ?? true;

  String? get _activePath => ref.read(editorProvider).activePath;

  bool _handle(KeyEvent event) {
    if (!mounted || event is KeyUpEvent) return false;
    final keyboard = HardwareKeyboard.instance;
    if (!keyboard.isControlPressed || keyboard.isAltPressed) return false;
    final key = event.logicalKey;
    final shift = keyboard.isShiftPressed;
    final repeat = event is KeyRepeatEvent;

    if (key == LogicalKeyboardKey.keyS) {
      if (!repeat) _saveAll();
      return true;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      if (!_topMost) return false;
      if (!repeat) _send();
      return true;
    }
    if (shift || repeat || !_topMost) return false;

    final layout = ref.read(layoutProvider.notifier);
    switch (key) {
      case LogicalKeyboardKey.keyW:
        final path = _activePath;
        if (path != null) closeTabFlow(context, ref, path);
      case LogicalKeyboardKey.keyN:
        promptNewRequest(context, ref, null);
      case LogicalKeyboardKey.keyO:
        openWorkspaceFlow(context, ref);
      case LogicalKeyboardKey.keyB:
        layout.toggle(AppPanel.explorer);
      case LogicalKeyboardKey.keyJ:
        layout.toggle(AppPanel.response);
      case LogicalKeyboardKey.backquote:
        layout.open(AppPanel.response);
        ref.read(consoleTabProvider.notifier).select(ConsoleTab.terminal);
      default:
        return false;
    }
    return true;
  }

  Future<void> _saveAll() async {
    if (_saving) return;
    _saving = true;
    try {
      await saveAllFlow(context, ref);
    } finally {
      _saving = false;
    }
  }

  void _send() {
    final path = _activePath;
    if (path == null) return;
    final responses = ref.read(responseProvider.notifier);
    if (responses.isSending(path)) {
      responses.cancel(path);
      return;
    }
    sendRequestFlow(ref, path);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
