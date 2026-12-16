import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:celestial/features/http/data/auth_signer.dart';
import 'package:celestial/features/workspace/domain/request_auth.dart';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

class OAuth2Exception implements Exception {
  const OAuth2Exception(this.message);

  final String message;

  @override
  String toString() => message;
}

class OAuth2Token {
  const OAuth2Token({
    required this.accessToken,
    this.refreshToken,
    this.tokenType,
    this.expiresAt,
    this.scope,
  });

  final String accessToken;
  final String? refreshToken;
  final String? tokenType;
  final DateTime? expiresAt;
  final String? scope;

  Map<String, String> toValues() => {
    'accessToken': accessToken,
    'refreshToken': ?refreshToken,
    'expiresAt': expiresAt?.toUtc().toIso8601String() ?? '',
    if (tokenType != null && tokenType!.toLowerCase() == 'bearer')
      'prefix': 'Bearer',
  };
}

class OAuth2Service {
  OAuth2Service({AuthSigner? signer}) : _signer = signer ?? AuthSigner();

  final AuthSigner _signer;

  static const callbackTimeout = Duration(minutes: 3);

  Future<OAuth2Token> fetchToken(RequestAuth auth) {
    return switch (auth.grant) {
      OAuth2Grant.clientCredentials => _tokenRequest(auth, {
        'grant_type': OAuth2Grant.clientCredentials,
      }),
      OAuth2Grant.password => _tokenRequest(auth, {
        'grant_type': OAuth2Grant.password,
        'username': auth.value('username'),
        'password': auth.value('password'),
      }),
      _ => _authorizationCode(auth),
    };
  }

  Future<OAuth2Token> refresh(RequestAuth auth) {
    final refreshToken = auth.value('refreshToken');
    if (refreshToken.isEmpty) {
      throw const OAuth2Exception('No refresh token available');
    }
    return _tokenRequest(auth, {
      'grant_type': 'refresh_token',
      'refresh_token': refreshToken,
    }, includeScope: false);
  }

  Future<OAuth2Token> _authorizationCode(RequestAuth auth) async {
    final authUrl = auth.value('authUrl').trim();
    if (authUrl.isEmpty) throw const OAuth2Exception('Auth URL is required');
    final redirect = Uri.tryParse(auth.value('redirectUri').trim());
    if (redirect == null ||
        redirect.scheme != 'http' ||
        !(redirect.host == '127.0.0.1' ||
            redirect.host == 'localhost' ||
            redirect.host == '[::1]' ||
            redirect.host == '::1')) {
      throw const OAuth2Exception(
        'Callback URL must be a local http address, e.g. http://127.0.0.1:53682/callback',
      );
    }

    final state = _signer.nonce(24);
    final verifier = _signer.nonce(64);
    final usePkce = auth.flag('pkce');
    final challenge = base64Url
        .encode(sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');

    final authorize = Uri.parse(authUrl);
    final url = authorize.replace(
      queryParameters: {
        ...authorize.queryParameters,
        'response_type': 'code',
        'client_id': auth.value('clientId'),
        'redirect_uri': redirect.toString(),
        'state': state,
        if (auth.value('scope').isNotEmpty) 'scope': auth.value('scope'),
        if (auth.value('audience').isNotEmpty)
          'audience': auth.value('audience'),
        if (usePkce) ...{
          'code_challenge': challenge,
          'code_challenge_method': 'S256',
        },
      },
    );

    final server = await HttpServer.bind(
      redirect.host == 'localhost'
          ? InternetAddress.loopbackIPv4
          : InternetAddress(redirect.host.replaceAll(RegExp(r'[\[\]]'), '')),
      redirect.hasPort ? redirect.port : 80,
    );
    try {
      await _openBrowser(url);
      final code = await _awaitCode(server, redirect, state).timeout(
        callbackTimeout,
        onTimeout: () => throw const OAuth2Exception(
          'Timed out waiting for the browser sign-in',
        ),
      );
      return _tokenRequest(auth, {
        'grant_type': OAuth2Grant.authorizationCode,
        'code': code,
        'redirect_uri': redirect.toString(),
        if (usePkce) 'code_verifier': verifier,
      }, includeScope: false);
    } finally {
      await server.close(force: true);
    }
  }

  Future<String> _awaitCode(
    HttpServer server,
    Uri redirect,
    String state,
  ) async {
    await for (final request in server) {
      final path = redirect.path.isEmpty ? '/' : redirect.path;
      if (request.uri.path != path) {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        continue;
      }
      final params = request.uri.queryParameters;
      final error = params['error'];
      final ok =
          error == null && params['state'] == state && params['code'] != null;
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.html
        ..write(_callbackPage(ok, error ?? 'State mismatch or missing code'));
      await request.response.close();
      if (error != null) {
        throw OAuth2Exception(
          'Authorization failed: ${params['error_description'] ?? error}',
        );
      }
      if (!ok) throw const OAuth2Exception('Invalid authorization callback');
      return params['code']!;
    }
    throw const OAuth2Exception('Callback server closed');
  }

  String _callbackPage(bool ok, String error) {
    final message = ok
        ? 'Signed in. You can close this tab and return to Celestial.'
        : 'Sign-in failed: ${const HtmlEscape().convert(error)}';
    return '<!doctype html><html><head><meta charset="utf-8"><title>Celestial</title></head>'
        '<body style="background:#05070f;color:#d7e3ff;font-family:Segoe UI,sans-serif;'
        'display:flex;align-items:center;justify-content:center;height:100vh;margin:0">'
        '<div style="border:1px solid ${ok ? '#00f0ff' : '#ff4d6d'};padding:32px 40px;'
        'letter-spacing:.5px">$message</div></body></html>';
  }

  Future<void> _openBrowser(Uri url) async {
    final target = url.toString();
    if (Platform.isWindows) {
      await Process.start('rundll32', ['url.dll,FileProtocolHandler', target]);
    } else if (Platform.isMacOS) {
      await Process.start('open', [target]);
    } else {
      await Process.start('xdg-open', [target]);
    }
  }

  Future<OAuth2Token> _tokenRequest(
    RequestAuth auth,
    Map<String, String> fields, {
    bool includeScope = true,
  }) async {
    final tokenUrl = auth.value('tokenUrl').trim();
    if (tokenUrl.isEmpty) throw const OAuth2Exception('Token URL is required');
    final clientId = auth.value('clientId');
    final clientSecret = auth.value('clientSecret');
    final inBody = auth.value('clientAuth') == 'request body';

    final body = <String, String>{
      ...fields,
      if (includeScope && auth.value('scope').isNotEmpty)
        'scope': auth.value('scope'),
      if (auth.value('audience').isNotEmpty) 'audience': auth.value('audience'),
      if (inBody || clientSecret.isEmpty) 'client_id': clientId,
      if (inBody && clientSecret.isNotEmpty) 'client_secret': clientSecret,
    };
    final headers = <String, String>{
      'Accept': 'application/json',
      if (!inBody && clientSecret.isNotEmpty)
        'Authorization':
            'Basic ${base64.encode(utf8.encode('${Uri.encodeQueryComponent(clientId)}:${Uri.encodeQueryComponent(clientSecret)}'))}',
    };

    final http.Response response;
    try {
      response = await http
          .post(Uri.parse(tokenUrl), headers: headers, body: body)
          .timeout(const Duration(seconds: 30));
    } on TimeoutException {
      throw const OAuth2Exception('Token request timed out');
    } on SocketException catch (error) {
      throw OAuth2Exception('Could not reach token URL: ${error.message}');
    }

    Map<String, dynamic> json;
    try {
      final decoded = jsonDecode(response.body);
      json = decoded is Map<String, dynamic> ? decoded : {};
    } catch (_) {
      json = Uri.splitQueryString(response.body);
    }

    if (response.statusCode >= 400 || json['access_token'] == null) {
      final reason =
          json['error_description'] ?? json['error'] ?? response.body;
      throw OAuth2Exception(
        'Token request failed (${response.statusCode}): $reason',
      );
    }

    final expiresIn = int.tryParse('${json['expires_in'] ?? ''}');
    return OAuth2Token(
      accessToken: '${json['access_token']}',
      refreshToken: json['refresh_token']?.toString(),
      tokenType: json['token_type']?.toString(),
      scope: json['scope']?.toString(),
      expiresAt: expiresIn == null
          ? null
          : DateTime.now().add(Duration(seconds: expiresIn)),
    );
  }
}
