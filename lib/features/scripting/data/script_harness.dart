const scriptHostLibrary = 'package:celestial/host.dart';

const scriptEntryLibrary = 'package:celestial_script/main.dart';

const scriptPrelude = r"""
import 'dart:convert';
import 'package:celestial/host.dart';

class ScriptFailure {
  ScriptFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

ScriptFailure raise(String message) {
  hostCall('failure', message);
  return ScriptFailure(message);
}

String describeValue(dynamic value) {
  if (value is String) return '"' + value + '"';
  if (value is Map || value is List) return jsonEncode(value);
  return '$value';
}

bool deepEquals(dynamic a, dynamic b) {
  if (a == b) return true;
  final verdict = hostCall('deepEquals', jsonEncode(<dynamic>[a, b]));
  return verdict == 'true';
}

int sizeOf(dynamic value) {
  if (value is String) return value.length;
  if (value is List) return value.length;
  if (value is Map) return value.length;
  return -1;
}

class Expectation {
  Expectation(this.actual, this.negate);
  final dynamic actual;
  final bool negate;

  Expectation get not => Expectation(actual, !negate);

  void check(bool ok, String message) {
    if (ok == negate) {
      throw raise(negate ? 'Expected not: ' + message : message);
    }
  }

  void toBe(dynamic expected) {
    check(actual == expected, 'expected ' + describeValue(expected) + ' but got ' + describeValue(actual));
  }

  void toEqual(dynamic expected) {
    check(deepEquals(actual, expected), 'expected ' + describeValue(expected) + ' but got ' + describeValue(actual));
  }

  void toBeTrue() {
    check(actual == true, 'expected true but got ' + describeValue(actual));
  }

  void toBeFalse() {
    check(actual == false, 'expected false but got ' + describeValue(actual));
  }

  void toBeNull() {
    check(actual == null, 'expected null but got ' + describeValue(actual));
  }

  void toBeEmpty() {
    check(sizeOf(actual) == 0, 'expected empty but got ' + describeValue(actual));
  }

  void toHaveLength(int expected) {
    final length = sizeOf(actual);
    check(length == expected, 'expected length $expected but got $length');
  }

  void toContain(dynamic expected) {
    var found = false;
    if (actual is String) {
      found = '$actual'.contains('$expected');
    } else if (actual is List) {
      for (final item in actual) {
        if (deepEquals(item, expected)) found = true;
      }
    } else if (actual is Map) {
      found = actual.containsKey(expected);
    }
    check(found, describeValue(actual) + ' does not contain ' + describeValue(expected));
  }

  void toHaveKey(String key) {
    var ok = false;
    if (actual is Map) ok = actual.containsKey(key);
    check(ok, 'expected key "' + key + '" in ' + describeValue(actual));
  }

  void toBeGreaterThan(num expected) {
    var ok = false;
    if (actual is num) ok = actual > expected;
    check(ok, 'expected ' + describeValue(actual) + ' to be greater than $expected');
  }

  void toBeLessThan(num expected) {
    var ok = false;
    if (actual is num) ok = actual < expected;
    check(ok, 'expected ' + describeValue(actual) + ' to be less than $expected');
  }

  void toBeBetween(num min, num max) {
    var ok = false;
    if (actual is num) ok = actual >= min && actual <= max;
    check(ok, 'expected ' + describeValue(actual) + ' to be between $min and $max');
  }

  void toMatch(String pattern) {
    check(RegExp(pattern).hasMatch('$actual'), 'expected ' + describeValue(actual) + ' to match ' + pattern);
  }

  void toBeA(String type) {
    var ok = false;
    if (type == 'String') ok = actual is String;
    if (type == 'int') ok = actual is int;
    if (type == 'double') ok = actual is double;
    if (type == 'num') ok = actual is num;
    if (type == 'bool') ok = actual is bool;
    if (type == 'List') ok = actual is List;
    if (type == 'Map') ok = actual is Map;
    check(ok, 'expected a ' + type + ' but got ' + describeValue(actual));
  }
}

Expectation expect(dynamic actual) => Expectation(actual, false);

void fail(String message) {
  throw raise(message);
}

class CelHeaders {
  CelHeaders(this.items);
  List<Map<String, dynamic>> items;

  String? get(String key) {
    final wanted = key.toLowerCase();
    for (final header in items) {
      if ('${header['key']}'.toLowerCase() == wanted && header['enabled'] != false) {
        return '${header['value']}';
      }
    }
    return null;
  }

  bool has(String key) => get(key) != null;

  void add(String key, Object? value) {
    items.add(<String, dynamic>{'key': key, 'value': '$value', 'enabled': true});
  }

  void remove(String key) {
    final wanted = key.toLowerCase();
    final kept = <Map<String, dynamic>>[];
    for (final header in items) {
      if ('${header['key']}'.toLowerCase() != wanted) kept.add(header);
    }
    items = kept;
  }

  void set(String key, Object? value) {
    remove(key);
    add(key, value);
  }

  void upsert(String key, Object? value) {
    set(key, value);
  }

  Map<String, String> toMap() {
    final result = <String, String>{};
    for (final header in items) {
      if (header['enabled'] != false) {
        result['${header['key']}'] = '${header['value']}';
      }
    }
    return result;
  }
}

class CelStore {
  CelStore(this.name, this.values);
  final String name;
  final Map<String, String> values;

  String? get(String key) => values[key];

  bool has(String key) => values.containsKey(key);

  void set(String key, Object? value) {
    final text = '$value';
    values[key] = text;
    hostCall(name, jsonEncode(<String, dynamic>{'op': 'set', 'key': key, 'value': text}));
  }

  void unset(String key) {
    values.remove(key);
    hostCall(name, jsonEncode(<String, dynamic>{'op': 'unset', 'key': key}));
  }

  Map<String, String> toMap() => Map<String, String>.from(values);
}

class CelRequest {
  CelRequest(this.name, this.method, this.url, this.headers, this.body);
  final String name;
  String method;
  String url;
  CelHeaders headers;
  String body;

  dynamic json() => jsonDecode(body);

  void setJson(Object? value) {
    body = jsonEncode(value);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'method': method,
    'url': url,
    'headers': headers.items,
    'body': <String, dynamic>{'raw': body},
  };
}

class CelResponse {
  CelResponse(this.code, this.status, this.headers, this.body, this.time, this.size);
  final int code;
  final String status;
  final Map<String, String> headers;
  final String body;
  final int time;
  final int size;

  String text() => body;

  dynamic json() => jsonDecode(body);

  String? header(String key) {
    final wanted = key.toLowerCase();
    for (final name in headers.keys) {
      if (name.toLowerCase() == wanted) return headers[name];
    }
    return null;
  }

  bool get ok => code >= 200 && code < 300;
}

class CelCrypto {
  String hmac(String algorithm, String key, String message, {String encoding = 'hex'}) {
    return hostCall('hmac', jsonEncode(<String, dynamic>{
      'algorithm': algorithm,
      'key': key,
      'message': message,
      'encoding': encoding,
    }));
  }

  String hmacSha256(String key, String message) => hmac('sha256', key, message);

  String hash(String algorithm, String message, {String encoding = 'hex'}) {
    return hostCall('hash', jsonEncode(<String, dynamic>{
      'algorithm': algorithm,
      'message': message,
      'encoding': encoding,
    }));
  }

  String sha256(String message) => hash('sha256', message);

  String md5(String message) => hash('md5', message);

  String base64Encode(String text) => hostCall('base64Encode', text);

  String base64Decode(String text) => hostCall('base64Decode', text);

  String base64UrlEncode(String text) => hostCall('base64UrlEncode', text);

  String uuid() => hostCall('uuid', '');

  String randomHex(int bytes) => hostCall('randomHex', '$bytes');
}

class Cel {
  Cel(this.input, this.environment, this.variables);

  final Map<String, dynamic> input;
  final CelStore environment;
  final CelStore variables;
  final CelCrypto crypto = CelCrypto();
  final List<Future<void>> pending = <Future<void>>[];
  final List<CelRequest> requestCache = <CelRequest>[];
  final List<CelResponse> responseCache = <CelResponse>[];

  String get phase => '${input['phase']}';

  CelRequest get request {
    if (requestCache.isNotEmpty) return requestCache[0];
    final source = input['request'] as Map;
    final headers = <Map<String, dynamic>>[];
    for (final header in source['headers'] as List) {
      headers.add(Map<String, dynamic>.from(header as Map));
    }
    final body = source['body'] as Map;
    final created = CelRequest(
      '${source['name']}',
      '${source['method']}',
      '${source['url']}',
      CelHeaders(headers),
      '${body['raw'] ?? ''}',
    );
    requestCache.add(created);
    return created;
  }

  CelResponse get response {
    if (responseCache.isNotEmpty) return responseCache[0];
    if (input['response'] == null) {
      throw raise('cel.response is only available in post-response scripts');
    }
    final source = input['response'] as Map;
    final created = CelResponse(
      source['code'] as int,
      '${source['status']}',
      Map<String, String>.from(source['headers'] as Map),
      '${source['body']}',
      source['time'] as int,
      source['size'] as int,
    );
    responseCache.add(created);
    return created;
  }

  String? get(String key) {
    if (variables.has(key)) return variables.get(key);
    return environment.get(key);
  }

  String replaceIn(String template) {
    final buffer = StringBuffer();
    var index = 0;
    for (final match in RegExp(r'\{\{\s*([^{}]+?)\s*\}\}').allMatches(template)) {
      buffer.write(template.substring(index, match.start));
      final key = match.group(1)!;
      if (variables.has(key) || environment.has(key)) {
        buffer.write(get(key));
      } else {
        buffer.write(match.group(0)!);
      }
      index = match.end;
    }
    buffer.write(template.substring(index));
    return buffer.toString();
  }

  void write(String level, Object? message) {
    hostCall('log', jsonEncode(<String, dynamic>{'level': level, 'message': '$message'}));
  }

  void log(Object? message) {
    write('log', message);
  }

  void info(Object? message) {
    write('info', message);
  }

  void warn(Object? message) {
    write('warn', message);
  }

  void error(Object? message) {
    write('error', message);
  }

  void test(String name, dynamic Function() body) {
    final id = hostCall('testStart', name);
    try {
      final result = body();
      if (result is Future) {
        pending.add(finishTest(id, result));
        return;
      }
      hostCall('testPass', id);
    } catch (e) {
      hostCall('testFail', jsonEncode(<String, dynamic>{'id': id, 'error': '$e'}));
    }
  }

  void testAsync(String name, Future<dynamic> Function() body) {
    test(name, body);
  }

  Future<void> finishTest(String id, Future<dynamic> running) async {
    try {
      await running;
      hostCall('testPass', id);
    } catch (e) {
      hostCall('testFail', jsonEncode(<String, dynamic>{'id': id, 'error': '$e'}));
    }
  }

  void skip(String name) {
    hostCall('testSkip', name);
  }

  Future<CelResponse> sendRequest(String url, {String method = 'GET', Map<String, String>? headers, String? body}) async {
    final resolved = <String, String>{};
    if (headers != null) {
      for (final key in headers.keys) {
        resolved[replaceIn(key)] = replaceIn('${headers[key]}');
      }
    }
    final payload = <String, dynamic>{
      'url': replaceIn(url),
      'method': method.toUpperCase(),
      'headers': resolved,
    };
    if (body != null) payload['body'] = replaceIn(body);
    final raw = await hostCallAsync('sendRequest', jsonEncode(payload));
    final map = jsonDecode(raw) as Map;
    if (map.containsKey('error')) throw raise('${map['error']}');
    return CelResponse(
      map['code'] as int,
      '${map['status']}',
      Map<String, String>.from(map['headers'] as Map),
      '${map['body']}',
      map['time'] as int,
      map['size'] as int,
    );
  }

  void finish() {
    if (requestCache.isNotEmpty) {
      hostCall('request', jsonEncode(requestCache[0].toJson()));
    }
  }
}

Cel createCel(String input) {
  final data = jsonDecode(input) as Map<String, dynamic>;
  final environment = CelStore('environment', Map<String, String>.from(data['environment'] as Map));
  final variables = CelStore('variables', Map<String, String>.from(data['variables'] as Map));
  return Cel(data, environment, variables);
}

void print(Object? message) {
  hostCall('log', jsonEncode(<String, dynamic>{'level': 'log', 'message': '$message'}));
}
""";

const scriptBodyStart = '\nFuture<void> userScript(Cel cel) async {\n';

const scriptBodyEnd = '\n  return;\n}\n';

const scriptEntry = r"""

Future<String> main(String input) async {
  final cel = createCel(input);
  await userScript(cel);
  for (var i = 0; i < cel.pending.length; i++) {
    await cel.pending[i];
  }
  cel.finish();
  return 'done';
}
""";

String buildScriptSource(String script) =>
    '$scriptPrelude$scriptBodyStart$script$scriptBodyEnd$scriptEntry';

final int scriptLineOffset =
    '$scriptPrelude$scriptBodyStart'.split('\n').length - 1;
