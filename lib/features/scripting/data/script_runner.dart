import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:celestial/features/scripting/data/script_harness.dart';
import 'package:celestial/features/scripting/data/script_host.dart';
import 'package:dart_eval/dart_eval.dart';
import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:celestial/features/scripting/domain/script_report.dart';

class ScriptException implements Exception {
  const ScriptException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ScriptRunner {
  static const timeout = Duration(seconds: 15);
  static const _cacheSize = 32;

  final Map<String, Uint8List> _compiled = {};

  void _remember(String script, Uint8List program) {
    _compiled.remove(script);
    _compiled[script] = program;
    while (_compiled.length > _cacheSize) {
      _compiled.remove(_compiled.keys.first);
    }
  }

  Future<void> warmUp(String script) async {
    if (script.trim().isEmpty || _compiled.containsKey(script)) return;
    try {
      final program = await Isolate.run(() => _compile(script));
      if (program != null) _remember(script, program);
    } catch (_) {}
  }

  static Uint8List? _compile(String script) {
    try {
      final compiler = Compiler();
      ScriptHost.declare(compiler);
      return compiler.compile({
        'celestial_script': {'main.dart': buildScriptSource(script)},
      }).write();
    } catch (_) {
      return null;
    }
  }

  Future<ScriptOutcome> run({
    required ScriptPhase phase,
    required String script,
    required Map<String, String> environment,
    required Map<String, String> variables,
    String? environmentName,
    Map<String, dynamic>? request,
    Map<String, dynamic>? response,
  }) async {
    final stopwatch = Stopwatch()..start();
    final input = jsonEncode({
      'phase': phase.name,
      'environment': environment,
      'environmentName': environmentName,
      'variables': variables,
      'request': request,
      'response': response,
    });

    final port = ReceivePort();
    final Isolate isolate;
    try {
      isolate = await Isolate.spawn(
        _execute,
        [port.sendPort, script, input, _compiled[script]],
        errorsAreFatal: true,
        onExit: port.sendPort,
        onError: port.sendPort,
      );
    } catch (error) {
      port.close();
      throw ScriptException('Could not start the script engine: $error');
    }

    final Object? message;
    try {
      message = await port.first.timeout(timeout);
    } on TimeoutException {
      isolate.kill(priority: Isolate.immediate);
      throw ScriptException(
        '${phase.label} script timed out after ${timeout.inSeconds}s',
      );
    } finally {
      port.close();
    }
    stopwatch.stop();

    final Map<String, dynamic> json;
    switch (message) {
      case {'result': final String text, 'program': final Object? program}:
        if (program is Uint8List) _remember(script, program);
        json = jsonDecode(text) as Map<String, dynamic>;
      case [final error, _]:
        throw ScriptException('${phase.label} script crashed: $error');
      default:
        throw ScriptException('${phase.label} script stopped unexpectedly');
    }

    Map<String, String> strings(Object? value) => value is Map
        ? {for (final e in value.entries) '${e.key}': '${e.value}'}
        : const {};

    return ScriptOutcome(
      phase: phase,
      environmentSet: strings(json['envSet']),
      environmentUnset: [
        for (final key in json['envUnset'] as List? ?? const []) '$key',
      ],
      variables: strings(json['variables']),
      request: json['request'] as Map<String, dynamic>?,
      tests: [
        for (final test in json['tests'] as List? ?? const [])
          if (test is Map)
            ScriptTest(
              phase,
              '${test['name']}',
              passed: test['passed'] as bool?,
              error: test['error'] as String?,
            ),
      ],
      logs: [
        for (final log in json['logs'] as List? ?? const [])
          if (log is Map)
            ScriptLog(
              phase,
              ScriptLogLevel.parse(log['level']),
              '${log['message']}',
            ),
      ],
      error: json['error'] as String?,
      duration: stopwatch.elapsed,
    );
  }

  static Future<void> _execute(List<Object?> args) async {
    final reply = args[0] as SendPort;
    final script = args[1] as String;
    final input = args[2] as String;
    final cached = args[3] as Uint8List?;
    final data = jsonDecode(input) as Map<String, dynamic>;
    final session = ScriptSession({
      for (final entry in (data['variables'] as Map? ?? const {}).entries)
        '${entry.key}': '${entry.value}',
    });
    ScriptSession.current = session;

    void send(Map<String, Object?> result, [Uint8List? program]) =>
        reply.send({'result': jsonEncode(result), 'program': program});

    final source = buildScriptSource(script);
    Uint8List? fresh;
    final Runtime runtime;
    try {
      if (cached != null) {
        runtime = Runtime(Uint8List.fromList(cached).buffer);
      } else {
        final compiler = Compiler();
        ScriptHost.declare(compiler);
        fresh = compiler.compile({
          'celestial_script': {'main.dart': source},
        }).write();
        runtime = Runtime(Uint8List.fromList(fresh).buffer);
      }
    } catch (error) {
      send(session.toJson(error: describeCompileError(error, source)));
      return;
    }

    try {
      await runZoned(
        () async {
          ScriptHost.register(runtime);
          final result = runtime.executeLib(
            scriptEntryLibrary,
            'main',
            arguments: {'input': input},
          );
          if (result is Future) await result;
        },
        zoneSpecification: ZoneSpecification(
          print: (self, parent, zone, line) =>
              session.logs.add({'level': 'log', 'message': line}),
        ),
      );
      send(session.toJson(), fresh);
    } catch (error) {
      final message = describeRuntimeError(error, session.lastFailure);
      final absorbed = session.absorbFailure(message);
      send(session.toJson(error: absorbed ? null : message), fresh);
    }
  }

  static String describeCompileError(Object error, String source) {
    var message = '$error';
    int? offset;
    if (error.runtimeType.toString() == 'CompileError') {
      final dynamic compileError = error;
      try {
        message = '${compileError.message}';
        final Object? node = compileError.node;
        if (node != null) offset = (node as dynamic).offset as int;
      } catch (_) {}
    }
    if (offset != null) {
      offset = offset.clamp(0, source.length);
      final line =
          '\n'.allMatches(source.substring(0, offset)).length +
          1 -
          scriptLineOffset;
      if (line >= 1) message = '$message (line $line)';
    }
    return 'Compile error: $message';
  }

  static String describeRuntimeError(Object error, String? failure) {
    Object caught = error;
    for (var depth = 0; depth < 3; depth++) {
      final dynamic wrapper = caught;
      final type = caught.runtimeType.toString();
      try {
        if (type == 'RuntimeException') {
          caught = wrapper.caughtException as Object;
        } else if (type == 'WrappedException') {
          caught = wrapper.exception as Object;
        } else {
          break;
        }
      } catch (_) {
        break;
      }
    }
    var text = '$caught';
    if (caught is $Value) {
      try {
        text = '${caught.$reified}';
      } catch (_) {
        text = failure ?? 'Script failed';
      }
    }
    if (text.startsWith('Instance of') && failure != null) text = failure;
    final firstLine = text.split('\n').first.trim();
    return firstLine.replaceFirst(RegExp(r'^Exception: '), '');
  }
}
