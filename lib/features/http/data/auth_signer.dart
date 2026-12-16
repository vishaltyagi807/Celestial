import 'dart:convert';
import 'dart:math';

import 'package:celestial/features/workspace/domain/request_auth.dart';
import 'package:crypto/crypto.dart';

class AuthSigner {
  AuthSigner({Random? random}) : _random = random ?? Random.secure();

  final Random _random;

  static const _unreserved =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

  Uri applyQuery(RequestAuth auth, Uri uri) {
    final entry = switch (auth.type) {
      AuthType.apiKey when auth.value('addTo') == 'query' => MapEntry(
        auth.value('key'),
        auth.value('value'),
      ),
      AuthType.jwt when auth.value('addTo') == 'query' => MapEntry(
        auth.value('queryKey'),
        createJwt(auth),
      ),
      AuthType.oauth2 when auth.value('addTo') == 'query' => MapEntry(
        'access_token',
        auth.value('accessToken'),
      ),
      _ => null,
    };
    if (entry == null || entry.key.isEmpty) return uri;
    return uri.replace(
      queryParameters: {
        for (final e in uri.queryParametersAll.entries) e.key: [...e.value],
        entry.key: [entry.value],
      },
    );
  }

  Map<String, String> headers(
    RequestAuth auth, {
    required String method,
    required Uri uri,
    required List<int> body,
    required Map<String, String> requestHeaders,
    Map<String, String> formFields = const {},
  }) {
    switch (auth.type) {
      case AuthType.none || AuthType.digest:
        return const {};
      case AuthType.basic:
        final credentials = base64.encode(
          utf8.encode('${auth.value('username')}:${auth.value('password')}'),
        );
        return {'Authorization': 'Basic $credentials'};
      case AuthType.bearer:
        return _prefixed(auth.value('prefix'), auth.value('token'));
      case AuthType.apiKey:
        final key = auth.value('key');
        if (auth.value('addTo') != 'header' || key.isEmpty) return const {};
        return {key: auth.value('value')};
      case AuthType.jwt:
        if (auth.value('addTo') != 'header') return const {};
        return _prefixed(auth.value('prefix'), createJwt(auth));
      case AuthType.oauth2:
        if (auth.value('addTo') != 'header') return const {};
        return _prefixed(auth.value('prefix'), auth.value('accessToken'));
      case AuthType.oauth1:
        return {'Authorization': _oauth1(auth, method, uri, formFields)};
      case AuthType.awsSigV4:
        return _awsSigV4(auth, method, uri, body, requestHeaders);
    }
  }

  Map<String, String> _prefixed(String prefix, String token) {
    if (token.isEmpty) return const {};
    final value = prefix.trim().isEmpty ? token : '${prefix.trim()} $token';
    return {'Authorization': value};
  }

  String createJwt(RequestAuth auth) {
    final algorithm = auth.value('algorithm');
    final hash = switch (algorithm) {
      'HS384' => sha384,
      'HS512' => sha512,
      _ => sha256,
    };
    final payload = _jsonObject(auth.value('payload'), 'JWT payload');
    if (auth.flag('issuedAt')) {
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final lifetime = int.tryParse(auth.value('lifetime').trim()) ?? 3600;
      payload.putIfAbsent('iat', () => now);
      if (lifetime > 0) payload.putIfAbsent('exp', () => now + lifetime);
    }
    final header = <String, dynamic>{
      ..._jsonObject(auth.value('header'), 'JWT header'),
      'alg': algorithm,
      'typ': 'JWT',
    };
    final secret = auth.flag('secretBase64')
        ? base64.decode(base64.normalize(auth.value('secret').trim()))
        : utf8.encode(auth.value('secret'));
    final signingInput =
        '${_base64Url(utf8.encode(jsonEncode(header)))}.${_base64Url(utf8.encode(jsonEncode(payload)))}';
    final signature = Hmac(hash, secret).convert(utf8.encode(signingInput));
    return '$signingInput.${_base64Url(signature.bytes)}';
  }

  Map<String, dynamic> _jsonObject(String source, String label) {
    if (source.trim().isEmpty) return {};
    try {
      final decoded = jsonDecode(source);
      if (decoded is Map<String, dynamic>) return decoded;
    } catch (_) {}
    throw FormatException('$label must be a JSON object');
  }

  String _base64Url(List<int> bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  String nonce([int length = 32]) => String.fromCharCodes(
    List.generate(
      length,
      (_) => _unreserved.codeUnitAt(_random.nextInt(_unreserved.length)),
    ),
  );

  static String percentEncode(String value) => Uri.encodeComponent(value)
      .replaceAll('!', '%21')
      .replaceAll("'", '%27')
      .replaceAll('(', '%28')
      .replaceAll(')', '%29')
      .replaceAll('*', '%2A');

  static String _origin(Uri uri) {
    final defaultPort = switch (uri.scheme) {
      'https' => 443,
      'http' => 80,
      _ => -1,
    };
    final port = uri.hasPort && uri.port != defaultPort ? ':${uri.port}' : '';
    return '${uri.scheme.toLowerCase()}://${uri.host.toLowerCase()}$port';
  }

  static String hostHeader(Uri uri) {
    final defaultPort = switch (uri.scheme) {
      'https' => 443,
      'http' => 80,
      _ => -1,
    };
    final host = uri.host.contains(':') ? '[${uri.host}]' : uri.host;
    return uri.hasPort && uri.port != defaultPort ? '$host:${uri.port}' : host;
  }

  String _oauth1(
    RequestAuth auth,
    String method,
    Uri uri,
    Map<String, String> formFields,
  ) {
    final signatureMethod = auth.value('signatureMethod');
    final oauth = <String, String>{
      'oauth_consumer_key': auth.value('consumerKey'),
      'oauth_nonce': nonce(),
      'oauth_signature_method': signatureMethod,
      'oauth_timestamp': '${DateTime.now().millisecondsSinceEpoch ~/ 1000}',
      'oauth_version': '1.0',
      if (auth.value('token').isNotEmpty) 'oauth_token': auth.value('token'),
    };
    final key =
        '${percentEncode(auth.value('consumerSecret'))}&${percentEncode(auth.value('tokenSecret'))}';

    final String signature;
    if (signatureMethod == 'PLAINTEXT') {
      signature = key;
    } else {
      final pairs =
          <MapEntry<String, String>>[
            for (final entry in uri.queryParametersAll.entries)
              for (final value in entry.value)
                MapEntry(percentEncode(entry.key), percentEncode(value)),
            for (final entry in oauth.entries)
              MapEntry(percentEncode(entry.key), percentEncode(entry.value)),
            for (final entry in formFields.entries)
              MapEntry(percentEncode(entry.key), percentEncode(entry.value)),
          ]..sort((a, b) {
            final byKey = a.key.compareTo(b.key);
            return byKey != 0 ? byKey : a.value.compareTo(b.value);
          });
      final parameters = pairs.map((e) => '${e.key}=${e.value}').join('&');
      final base = [
        method.toUpperCase(),
        percentEncode('${_origin(uri)}${uri.path.isEmpty ? '/' : uri.path}'),
        percentEncode(parameters),
      ].join('&');
      final hash = signatureMethod == 'HMAC-SHA256' ? sha256 : sha1;
      signature = base64.encode(
        Hmac(hash, utf8.encode(key)).convert(utf8.encode(base)).bytes,
      );
    }

    final realm = auth.value('realm');
    final parts = [
      if (realm.isNotEmpty) 'realm="${percentEncode(realm)}"',
      for (final entry in oauth.entries)
        '${entry.key}="${percentEncode(entry.value)}"',
      'oauth_signature="${percentEncode(signature)}"',
    ];
    return 'OAuth ${parts.join(', ')}';
  }

  Map<String, String> _awsSigV4(
    RequestAuth auth,
    String method,
    Uri uri,
    List<int> body,
    Map<String, String> requestHeaders,
  ) {
    final now = DateTime.now().toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    final dateStamp = '${now.year}${two(now.month)}${two(now.day)}';
    final amzDate =
        '${dateStamp}T${two(now.hour)}${two(now.minute)}${two(now.second)}Z';
    final region = auth.value('region').trim();
    final service = auth.value('service').trim();
    final payloadHash = sha256.convert(body).toString();
    final sessionToken = auth.value('sessionToken');

    final signed = <String, String>{
      'host': hostHeader(uri),
      'x-amz-content-sha256': payloadHash,
      'x-amz-date': amzDate,
      if (sessionToken.isNotEmpty) 'x-amz-security-token': sessionToken,
      for (final entry in requestHeaders.entries)
        if (entry.key.toLowerCase() == 'content-type')
          'content-type': entry.value.trim(),
    };
    final names = signed.keys.toList()..sort();
    final canonicalHeaders = names
        .map((name) => '$name:${signed[name]!.trim()}\n')
        .join();
    final signedHeaders = names.join(';');

    final query =
        <MapEntry<String, String>>[
          for (final entry in uri.queryParametersAll.entries)
            for (final value in entry.value)
              MapEntry(percentEncode(entry.key), percentEncode(value)),
        ]..sort((a, b) {
          final byKey = a.key.compareTo(b.key);
          return byKey != 0 ? byKey : a.value.compareTo(b.value);
        });

    final canonicalRequest = [
      method.toUpperCase(),
      uri.path.isEmpty ? '/' : uri.path,
      query.map((e) => '${e.key}=${e.value}').join('&'),
      canonicalHeaders,
      signedHeaders,
      payloadHash,
    ].join('\n');

    final scope = '$dateStamp/$region/$service/aws4_request';
    final stringToSign = [
      'AWS4-HMAC-SHA256',
      amzDate,
      scope,
      sha256.convert(utf8.encode(canonicalRequest)).toString(),
    ].join('\n');

    List<int> hmac(List<int> key, String data) =>
        Hmac(sha256, key).convert(utf8.encode(data)).bytes;
    final kDate = hmac(
      utf8.encode('AWS4${auth.value('secretKey')}'),
      dateStamp,
    );
    final kSigning = hmac(hmac(hmac(kDate, region), service), 'aws4_request');
    final signature = Hmac(
      sha256,
      kSigning,
    ).convert(utf8.encode(stringToSign)).toString();

    return {
      'X-Amz-Date': amzDate,
      'X-Amz-Content-Sha256': payloadHash,
      if (sessionToken.isNotEmpty) 'X-Amz-Security-Token': sessionToken,
      'Authorization':
          'AWS4-HMAC-SHA256 Credential=${auth.value('accessKey')}/$scope, '
          'SignedHeaders=$signedHeaders, Signature=$signature',
    };
  }

  String? digestAuthorization(
    RequestAuth auth, {
    required String challenge,
    required String method,
    required Uri uri,
    required List<int> body,
  }) {
    if (!challenge.trimLeft().toLowerCase().startsWith('digest')) return null;
    final params = <String, String>{
      for (final match in RegExp(
        r'(\w+)\s*=\s*(?:"((?:[^"\\]|\\.)*)"|([^\s,]+))',
      ).allMatches(challenge.trimLeft().substring(6)))
        match[1]!.toLowerCase(): match[2] ?? match[3] ?? '',
    };
    final realm = params['realm'] ?? '';
    final nonceValue = params['nonce'] ?? '';
    final algorithm = (params['algorithm'] ?? 'MD5').toUpperCase();
    final qops = (params['qop'] ?? '')
        .split(',')
        .map((q) => q.trim())
        .where((q) => q.isNotEmpty)
        .toList();
    final qop = qops.contains('auth')
        ? 'auth'
        : qops.contains('auth-int')
        ? 'auth-int'
        : null;

    final Hash hash = algorithm.startsWith('SHA-512-256')
        ? sha512256
        : algorithm.startsWith('SHA-256')
        ? sha256
        : md5;
    String h(String value) => hash.convert(utf8.encode(value)).toString();

    final username = auth.value('username');
    final cnonce = nonce(16);
    const nc = '00000001';
    final target = uri.path.isEmpty
        ? '/${uri.hasQuery ? '?${uri.query}' : ''}'
        : '${uri.path}${uri.hasQuery ? '?${uri.query}' : ''}';

    var ha1 = h('$username:$realm:${auth.value('password')}');
    if (algorithm.endsWith('-SESS')) ha1 = h('$ha1:$nonceValue:$cnonce');
    final ha2 = qop == 'auth-int'
        ? h('${method.toUpperCase()}:$target:${hash.convert(body)}')
        : h('${method.toUpperCase()}:$target');
    final response = qop == null
        ? h('$ha1:$nonceValue:$ha2')
        : h('$ha1:$nonceValue:$nc:$cnonce:$qop:$ha2');

    final parts = [
      'username="$username"',
      'realm="$realm"',
      'nonce="$nonceValue"',
      'uri="$target"',
      'algorithm=${params['algorithm'] ?? 'MD5'}',
      if (qop != null) ...['qop=$qop', 'nc=$nc', 'cnonce="$cnonce"'],
      'response="$response"',
      if (params['opaque'] != null) 'opaque="${params['opaque']}"',
    ];
    return 'Digest ${parts.join(', ')}';
  }
}
