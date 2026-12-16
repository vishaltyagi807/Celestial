import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

class ShellProcess {
  ShellProcess(this.process, this._cleanup);

  final Process process;
  final Future<void> Function() _cleanup;

  Future<void> cleanup() async {
    try {
      await _cleanup();
    } catch (_) {}
  }

  Future<void> kill() async {
    if (Platform.isWindows) {
      await Process.run('taskkill', ['/pid', '${process.pid}', '/t', '/f']);
    } else {
      process.kill();
    }
  }
}

class ShellRunner {
  static const _environment = {
    'GIT_TERMINAL_PROMPT': '0',
    'GIT_PAGER': 'cat',
    'PAGER': 'cat',
    'TERM': 'dumb',
    'NO_COLOR': '1',
  };

  static const _prelude = r'''
$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'Continue'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8
if ($PSStyle) { $PSStyle.OutputRendering = 'PlainText' }
$global:LASTEXITCODE = 0
''';

  static const _epilogue = r'''
$__celestialOk = $?
if ($LASTEXITCODE) { exit $LASTEXITCODE }
if (-not $__celestialOk) { exit 1 }
exit 0
''';

  String? _windowsShell;

  String get shellName {
    if (!Platform.isWindows) return p.basename(_unixShell);
    final shell = _windowsShell;
    if (shell == null) return 'PowerShell';
    return p.basenameWithoutExtension(shell) == 'pwsh'
        ? 'PowerShell 7'
        : 'Windows PowerShell';
  }

  String get _unixShell {
    final shell = Platform.environment['SHELL'];
    return shell != null && shell.isNotEmpty ? shell : '/bin/sh';
  }

  Future<String> _resolveWindowsShell() async {
    final cached = _windowsShell;
    if (cached != null) return cached;
    var shell = 'powershell.exe';
    try {
      final result = await Process.run('where.exe', ['pwsh.exe']);
      final found = result.exitCode == 0
          ? LineSplitter.split('${result.stdout}')
                .map((l) => l.trim())
                .firstWhere((l) => l.isNotEmpty, orElse: () => '')
          : '';
      if (found.isNotEmpty) shell = found;
    } catch (_) {}
    return _windowsShell = shell;
  }

  Future<ShellProcess> start(String command, String workingDirectory) async {
    if (Platform.isWindows) {
      final shell = await _resolveWindowsShell();
      final directory = await Directory.systemTemp.createTemp('celestial_');
      final script = File(p.join(directory.path, 'run.ps1'));
      await script.writeAsBytes([
        0xEF,
        0xBB,
        0xBF,
        ...utf8.encode('$_prelude$command\r\n$_epilogue'),
      ]);
      final process = await Process.start(
        shell,
        [
          '-NoLogo',
          '-NonInteractive',
          '-ExecutionPolicy',
          'Bypass',
          '-File',
          script.path,
        ],
        workingDirectory: workingDirectory,
        environment: _environment,
      );
      return ShellProcess(process, () => directory.delete(recursive: true));
    }
    final process = await Process.start(
      _unixShell,
      ['-l', '-c', command],
      workingDirectory: workingDirectory,
      environment: _environment,
    );
    return ShellProcess(process, () async {});
  }
}
