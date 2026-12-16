import 'dart:async';
import 'dart:convert';

import 'package:celestial/features/terminal/data/shell_runner.dart';
import 'package:celestial/features/terminal/domain/terminal_state.dart';
import 'package:celestial/features/workspace/application/workspace.controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final shellRunnerProvider = Provider<ShellRunner>((ref) => ShellRunner());

final terminalProvider = NotifierProvider<TerminalController, TerminalState>(
  TerminalController.new,
);

class TerminalController extends Notifier<TerminalState> {
  static const _maxLines = 4000;

  ShellProcess? _active;
  final List<TerminalLine> _buffer = [];
  Timer? _flushTimer;

  @override
  TerminalState build() {
    final root = ref.watch(workspaceRootProvider);
    ref.onDispose(() {
      _flushTimer?.cancel();
      _active?.kill();
    });
    return TerminalState(
      lines: [
        TerminalLine(
          root == null
              ? 'No workspace open.'
              : 'Session attached to $root · ${ref.read(shellRunnerProvider).shellName}',
          LineKind.info,
        ),
        const TerminalLine(
          'Run git or any shell command. ↑/↓ browse history, "clear" resets the screen.',
          LineKind.info,
        ),
      ],
    );
  }

  Future<void> run(String input) async {
    final command = input.trim();
    if (command.isEmpty || state.running) return;
    final history = [...state.history.where((h) => h != command), command];

    if (command == 'clear' || command == 'cls') {
      _buffer.clear();
      state = state.copyWith(lines: const [], history: history);
      return;
    }

    final root = ref.read(workspaceRootProvider);
    state = state.copyWith(history: history);
    if (root == null) {
      _emit(const TerminalLine('Open a workspace first.', LineKind.error));
      return;
    }

    state = state.copyWith(running: true);
    _emit(TerminalLine(command, LineKind.input));
    final stopwatch = Stopwatch()..start();
    ShellProcess? shell;

    try {
      shell = await ref.read(shellRunnerProvider).start(command, root);
      _active = shell;
      await shell.process.stdin.close();
      final stdout = _pipe(shell.process.stdout, LineKind.output);
      final stderr = _pipe(shell.process.stderr, LineKind.stderr);
      final code = await shell.process.exitCode;
      await Future.wait([stdout, stderr]);
      _emit(
        code == 0
            ? TerminalLine(
                '✓ done in ${stopwatch.elapsedMilliseconds} ms',
                LineKind.success,
              )
            : TerminalLine('✗ exited with code $code', LineKind.error),
      );
    } catch (error) {
      _emit(TerminalLine('Failed to run command: $error', LineKind.error));
    } finally {
      _active = null;
      await shell?.cleanup();
      if (ref.mounted) {
        _flush();
        state = state.copyWith(running: false);
        await ref.read(workspaceProvider.notifier).refresh();
        if (ref.mounted) ref.read(workspaceChangeTickProvider.notifier).bump();
      }
    }
  }

  Future<void> interrupt() async {
    final shell = _active;
    if (shell == null) return;
    await shell.kill();
    _emit(const TerminalLine('■ interrupted', LineKind.error));
  }

  void clear() {
    _buffer.clear();
    state = state.copyWith(lines: const []);
  }

  Future<void> _pipe(Stream<List<int>> stream, LineKind kind) {
    return stream
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .forEach((line) => _emit(TerminalLine(line, kind)));
  }

  void _emit(TerminalLine line) {
    _buffer.add(line);
    _flushTimer ??= Timer(const Duration(milliseconds: 40), _flush);
  }

  void _flush() {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (_buffer.isEmpty || !ref.mounted) return;
    var lines = [...state.lines, ..._buffer];
    _buffer.clear();
    if (lines.length > _maxLines) {
      lines = lines.sublist(lines.length - _maxLines);
    }
    state = state.copyWith(lines: lines);
  }
}
