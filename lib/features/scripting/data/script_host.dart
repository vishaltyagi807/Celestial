import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart' as crypto;
import 'package:dart_eval/dart_eval.dart';
import 'package:dart_eval/dart_eval_bridge.dart';
import 'package:dart_eval/stdlib/core.dart';
import 'package:celestial/features/scripting/data/script_harness.dart';
import 'package:http/http.dart' as http;

class ScriptSession {
  ScriptSession(Map<String, String> variables) : variables = Map.of(variables);

  final List<Map<String, Object?>> logs = [];
  final List<Map<String, Object?>> tests = [];
  final Map<String, String> environmentSet = {};
  final List<String> environmentUnset = [];
  final Map<String, String> variables;
  Map<String, Object?>? request;
  String? lastFailure;
  int _nextTest = 0;

  static ScriptSession? current;

  String _startTest(String name) {
    final id = '${_nextTest++}';
    tests.add({'id': id, 'name': name, 'open': true});
    return id;
  }

  void _closeTest(String id, {required bool? passed, String? error}) {
    for (final test in tests) {
      if (test['id'] == id) {
        test
          ..remove('open')
          ..['passed'] = passed
          ..['error'] = error;
      }
    }
  }

  bool absorbFailure(String message) {
    var absorbed = false;
    for (final test in tests) {
      if (test['open'] != true) continue;
      test
        ..remove('open')
        ..['passed'] = false
        ..['error'] = absorbed
            ? 'Did not finish: the script stopped after an earlier failure'
            : message;
      absorbed = true;
    }
    return absorbed;
  }

  String handle(String operation, String argument) {
    switch (operation) {
      case 'log':
        final entry = jsonDecode(argument) as Map<String, dynamic>;
        logs.add({'level': entry['level'], 'message': entry['message']});
      case 'testStart':
        return _startTest(argument);
      case 'testPass':
        _closeTest(argument, passed: true);
      case 'testFail':
        final entry = jsonDecode(argument) as Map<String, dynamic>;
        _closeTest('${entry['id']}', passed: false, error: '${entry['error']}');
      case 'testSkip':
        tests.add({'id': '${_nextTest++}', 'name': argument, 'passed': null});
      case 'environment':
        final entry = jsonDecode(argument) as Map<String, dynamic>;
        final key = '${entry['key']}';
        if (entry['op'] == 'set') {
          environmentSet[key] = '${entry['value']}';
          environmentUnset.remove(key);
        } else {
          environmentSet.remove(key);
          if (!environmentUnset.contains(key)) environmentUnset.add(key);
        }
      case 'variables':
        final entry = jsonDecode(argument) as Map<String, dynamic>;
        final key = '${entry['key']}';
        if (entry['op'] == 'set') {
          variables[key] = '${entry['value']}';
        } else {
          variables.remove(key);
        }
      case 'request':
        request = jsonDecode(argument) as Map<String, Object?>;
      case 'failure':
        lastFailure = argument;
      default:
        return ScriptHost.call(operation, argument);
    }
    return '';
  }

  Map<String, Object?> toJson({String? error}) => {
    'envSet': environmentSet,
    'envUnset': environmentUnset,
    'variables': variables,
    'request': ?request,
    'tests': [
      for (final test in tests)
        {
          'name': test['name'],
          'passed': test['passed'],
          'error': ?test['error'],
        },
    ],
    'logs': logs,
    'error': ?error,
  };
}

class ScriptHost {
  ScriptHost._();

  static final _random = Random.secure();

  static final _string = BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.string));

  static BridgeFunctionDef _signature(BridgeTypeAnnotation returns) =>
      BridgeFunctionDef(
        returns: returns,
        params: [
          BridgeParameter('operation', _string, false),
          BridgeParameter('argument', _string, false),
        ],
        namedParams: [],
      );

  static void declare(Compiler compiler) {
    compiler
      ..defineBridgeTopLevelFunction(
        BridgeFunctionDeclaration(
          scriptHostLibrary,
          'hostCall',
          _signature(_string),
        ),
      )
      ..defineBridgeTopLevelFunction(
        BridgeFunctionDeclaration(
          scriptHostLibrary,
          'hostCallAsync',
          _signature(
            BridgeTypeAnnotation(BridgeTypeRef(CoreTypes.future, [_string])),
          ),
        ),
      );
  }

  static String _text(Object? value) =>
      value is $Value ? '${value.$value}' : '$value';

  static void register(Runtime runtime) {
    runtime
      ..registerBridgeFuncRegisters(scriptHostLibrary, 'hostCall', (
        rt,
        r,
        s,
        c,
      ) {
        final operation = _text(r);
        final argument = _text(s);
        final session = ScriptSession.current;
        return $String(
          session == null
              ? call(operation, argument)
              : session.handle(operation, argument),
        );
      })
      ..registerBridgeFuncRegisters(scriptHostLibrary, 'hostCallAsync', (
        rt,
        r,
        s,
        c,
      ) {
        return $Future.wrap(
          callAsync(_text(r), _text(s)).then((value) => $String(value)),
        );
      });
  }

  static crypto.Hash _algorithm(String name) =>
      switch (name.toLowerCase().replaceAll('-', '')) {
        'md5' => crypto.md5,
        'sha1' => crypto.sha1,
        'sha224' => crypto.sha224,
        'sha256' => crypto.sha256,
        'sha384' => crypto.sha384,
        'sha512' => crypto.sha512,
        _ => throw ArgumentError('Unsupported algorithm "$name"'),
      };

  static String _encode(List<int> bytes, String encoding) => switch (encoding) {
    'base64' => base64Encode(bytes),
    'base64url' => base64UrlEncode(bytes),
    _ => bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
  };

  static String call(String operation, String argument) {
    switch (operation) {
      case 'hmac':
        final args = jsonDecode(argument) as Map<String, dynamic>;
        final digest = crypto.Hmac(
          _algorithm('${args['algorithm']}'),
          utf8.encode('${args['key']}'),
        ).convert(utf8.encode('${args['message']}'));
        return _encode(digest.bytes, '${args['encoding']}');
      case 'hash':
        final args = jsonDecode(argument) as Map<String, dynamic>;
        final digest = _algorithm(
          '${args['algorithm']}',
        ).convert(utf8.encode('${args['message']}'));
        return _encode(digest.bytes, '${args['encoding']}');
      case 'deepEquals':
        final pair = jsonDecode(argument) as List;
        return '${_deepEquals(pair[0], pair[1])}';
      case 'base64Encode':
        return base64Encode(utf8.encode(argument));
      case 'base64UrlEncode':
        return base64UrlEncode(utf8.encode(argument));
      case 'base64Decode':
        return utf8.decode(base64.decode(base64.normalize(argument)));
      case 'randomHex':
        final count = int.tryParse(argument) ?? 16;
        return _encode(
          List.generate(count.clamp(1, 1024), (_) => _random.nextInt(256)),
          'hex',
        );
      case 'uuid':
        final bytes = List.generate(16, (_) => _random.nextInt(256));
        bytes[6] = (bytes[6] & 0x0f) | 0x40;
        bytes[8] = (bytes[8] & 0x3f) | 0x80;
        final hex = _encode(bytes, 'hex');
        return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
            '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
            '${hex.substring(20)}';
    }
    throw ArgumentError('Unknown host operation "$operation"');
  }

  static bool _deepEquals(Object? a, Object? b) {
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_deepEquals(a[i], b[i])) return false;
      }
      return true;
    }
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final key in a.keys) {
        if (!b.containsKey(key) || !_deepEquals(a[key], b[key])) return false;
      }
      return true;
    }
    if (a is num && b is num) return a == b;
    return a == b;
  }

  static Future<String> callAsync(String operation, String argument) async {
    if (operation != 'sendRequest') {
      throw ArgumentError('Unknown host operation "$operation"');
    }
    final args = jsonDecode(argument) as Map<String, dynamic>;
    final client = http.Client();
    final stopwatch = Stopwatch()..start();
    try {
      final request = http.Request(
        '${args['method'] ?? 'GET'}',
        Uri.parse('${args['url']}'),
      );
      final headers = args['headers'];
      if (headers is Map) {
        for (final entry in headers.entries) {
          request.headers['${entry.key}'] = '${entry.value}';
        }
      }
      final body = args['body'];
      if (body != null) request.body = '$body';
      final response = await http.Response.fromStream(
        await client.send(request).timeout(const Duration(seconds: 30)),
      );
      return jsonEncode({
        'code': response.statusCode,
        'status': response.reasonPhrase ?? '',
        'headers': response.headers,
        'body': response.body,
        'time': stopwatch.elapsedMilliseconds,
        'size': response.bodyBytes.length,
      });
    } catch (error) {
      return jsonEncode({'error': 'sendRequest failed: $error'});
    } finally {
      client.close();
    }
  }
}
