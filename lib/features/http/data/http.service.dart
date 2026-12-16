import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'dart:typed_data';

import 'package:celestial/core/models/key_value.dart';
import 'package:celestial/features/http/data/auth_signer.dart';
import 'package:celestial/features/http/domain/http_result.dart';
import 'package:celestial/features/workspace/domain/api_request.dart';
import 'package:celestial/features/workspace/domain/request_auth.dart';
import 'package:http/http.dart' as http;

class HttpService {
  HttpService({AuthSigner? signer}) : signer = signer ?? AuthSigner();

  final AuthSigner signer;

  static final _variable = RegExp(r'\{\{\s*([\w.\-]+)\s*\}\}');
  static const timeout = Duration(seconds: 60);

  String resolve(String input, Map<String, String> variables) =>
      input.replaceAllMapped(_variable, (m) => variables[m[1]] ?? m[0]!);

  Uri buildUri(ApiRequest request, Map<String, String> variables) {
    var raw = resolve(request.url.trim(), variables);
    if (raw.isEmpty) throw const FormatException('URL is empty');
    if (!raw.contains('://')) raw = 'http://$raw';
    final uri = Uri.parse(raw);
    final extra = request.params.where((e) => e.enabled && e.key.isNotEmpty);
    if (extra.isEmpty) return uri;
    final query = <String, List<String>>{
      for (final entry in uri.queryParametersAll.entries)
        entry.key: [...entry.value],
    };
    for (final param in extra) {
      query
          .putIfAbsent(resolve(param.key, variables), () => [])
          .add(resolve(param.value, variables));
    }
    return uri.replace(queryParameters: query);
  }

  Future<HttpResult> send(
    ApiRequest request,
    Map<String, String> variables,
    http.Client client,
  ) async {
    final auth = request.auth.resolved((value) => resolve(value, variables));
    final uri = signer.applyQuery(auth, buildUri(request, variables));
    final body = request.body;

    final formFields = body.type == BodyType.urlencoded
        ? {
            for (final field in body.form)
              if (field.enabled && field.key.isNotEmpty)
                resolve(field.key, variables): resolve(field.value, variables),
          }
        : const <String, String>{};
    final prepared = await _prepareBody(body, variables);

    http.Request build(Map<String, String> extraHeaders) {
      final outgoing = http.Request(request.method.label, uri);
      for (final header in request.headers) {
        if (!header.enabled || header.key.trim().isEmpty) continue;
        outgoing.headers[resolve(header.key.trim(), variables)] = resolve(
          header.value,
          variables,
        );
      }
      if (body.type != BodyType.none) {
        final contentType = prepared.contentType;
        if (contentType != null) {
          if (prepared.forceContentType) {
            outgoing.headers.removeWhere(
              (key, _) => key.toLowerCase() == 'content-type',
            );
            outgoing.headers['Content-Type'] = contentType;
          } else {
            outgoing.headers.putIfAbsent('Content-Type', () => contentType);
          }
        }
        outgoing.bodyBytes = prepared.bytes;
      }
      outgoing.headers.addAll(
        signer.headers(
          auth,
          method: outgoing.method,
          uri: uri,
          body: outgoing.bodyBytes,
          requestHeaders: outgoing.headers,
          formFields: formFields,
        ),
      );
      outgoing.headers.addAll(extraHeaders);
      return outgoing;
    }

    final stopwatch = Stopwatch()..start();
    final sentAt = DateTime.now();
    var outgoing = build(const {});
    var response = await client.send(outgoing).timeout(timeout);

    if (auth.type == AuthType.digest && response.statusCode == 401) {
      final authorization = signer.digestAuthorization(
        auth,
        challenge: response.headers['www-authenticate'] ?? '',
        method: outgoing.method,
        uri: uri,
        body: outgoing.bodyBytes,
      );
      if (authorization != null) {
        await response.stream.drain<void>();
        outgoing = build({'Authorization': authorization});
        response = await client.send(outgoing).timeout(timeout);
      }
    }

    final bytes = await response.stream.toBytes().timeout(timeout);
    stopwatch.stop();

    final requestHeaders = <MapEntry<String, String>>[
      MapEntry('Host', AuthSigner.hostHeader(uri)),
      ...outgoing.headers.entries,
      if (body.type != BodyType.none)
        MapEntry('Content-Length', '${outgoing.bodyBytes.length}'),
      if (!outgoing.headers.containsKey('user-agent'))
        MapEntry('User-Agent', _defaultUserAgent),
      if (!outgoing.headers.containsKey('accept-encoding'))
        const MapEntry('Accept-Encoding', 'gzip'),
    ];

    return HttpResult(
      statusCode: response.statusCode,
      reasonPhrase: response.reasonPhrase ?? '',
      headers: response.headers,
      body: utf8.decode(bytes, allowMalformed: true),
      size: bytes.length,
      duration: stopwatch.elapsed,
      url: uri.toString(),
      requestMethod: outgoing.method,
      requestHeaders: requestHeaders,
      requestBody: prepared.display,
      requestSize: outgoing.bodyBytes.length,
      sentAt: sentAt,
    );
  }

  Future<_PreparedBody> _prepareBody(
    RequestBody body,
    Map<String, String> variables,
  ) async {
    switch (body.type) {
      case BodyType.none:
        return const _PreparedBody(bytes: [], display: '');
      case BodyType.raw:
        final text = resolve(body.content, variables);
        return _PreparedBody(
          bytes: utf8.encode(text),
          contentType: body.language.mimeType,
          display: text,
        );
      case BodyType.urlencoded:
        final text = [
          for (final field in body.form)
            if (field.enabled && field.key.isNotEmpty)
              '${Uri.encodeQueryComponent(resolve(field.key, variables))}='
                  '${Uri.encodeQueryComponent(resolve(field.value, variables))}',
        ].join('&');
        return _PreparedBody(
          bytes: utf8.encode(text),
          contentType: 'application/x-www-form-urlencoded',
          display: text,
        );
      case BodyType.binary:
        final path = resolve(body.file, variables).trim();
        if (path.isEmpty) {
          throw const FormatException('Select a file for the binary body');
        }
        final file = File(path);
        if (!await file.exists()) {
          throw FormatException('File not found: $path');
        }
        final bytes = await file.readAsBytes();
        return _PreparedBody(
          bytes: bytes,
          contentType: mimeTypeFor(path),
          display: '<binary file: ${_basename(path)} · ${bytes.length} bytes>',
        );
      case BodyType.formData:
        return _multipart(body.multipart, variables);
    }
  }

  Future<_PreparedBody> _multipart(
    List<KeyValue> fields,
    Map<String, String> variables,
  ) async {
    final boundary = '----CelestialBoundary${signer.nonce(24)}';
    final bytes = BytesBuilder(copy: false);
    final display = StringBuffer();
    String quote(String value) => value
        .replaceAll('"', '%22')
        .replaceAll('\r', ' ')
        .replaceAll('\n', ' ');

    void write(String text) {
      bytes.add(utf8.encode(text));
      display.write(text);
    }

    for (final field in fields) {
      if (!field.enabled || field.key.trim().isEmpty) continue;
      final name = quote(resolve(field.key, variables));
      if (field.isFile) {
        final path = resolve(field.value, variables).trim();
        if (path.isEmpty) {
          throw FormatException('Select a file for form field "$name"');
        }
        final file = File(path);
        if (!await file.exists()) {
          throw FormatException('File not found for "$name": $path');
        }
        final content = await file.readAsBytes();
        write(
          '--$boundary\r\n'
          'Content-Disposition: form-data; name="$name"; '
          'filename="${quote(_basename(path))}"\r\n'
          'Content-Type: ${mimeTypeFor(path)}\r\n\r\n',
        );
        bytes.add(content);
        display.write('<file: ${_basename(path)} · ${content.length} bytes>');
        write('\r\n');
      } else {
        write(
          '--$boundary\r\n'
          'Content-Disposition: form-data; name="$name"\r\n\r\n'
          '${resolve(field.value, variables)}\r\n',
        );
      }
    }
    write('--$boundary--\r\n');
    return _PreparedBody(
      bytes: bytes.takeBytes(),
      contentType: 'multipart/form-data; boundary=$boundary',
      forceContentType: true,
      display: display.toString(),
    );
  }

  static String _basename(String path) =>
      path.split(RegExp(r'[\\/]')).where((s) => s.isNotEmpty).lastOrNull ??
      path;

  static const _mimeTypes = {
    'json': 'application/json',
    'xml': 'application/xml',
    'html': 'text/html',
    'htm': 'text/html',
    'txt': 'text/plain',
    'csv': 'text/csv',
    'md': 'text/markdown',
    'js': 'application/javascript',
    'mjs': 'application/javascript',
    'css': 'text/css',
    'yaml': 'application/yaml',
    'yml': 'application/yaml',
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'gif': 'image/gif',
    'webp': 'image/webp',
    'svg': 'image/svg+xml',
    'ico': 'image/x-icon',
    'bmp': 'image/bmp',
    'pdf': 'application/pdf',
    'zip': 'application/zip',
    'gz': 'application/gzip',
    'tar': 'application/x-tar',
    '7z': 'application/x-7z-compressed',
    'mp3': 'audio/mpeg',
    'wav': 'audio/wav',
    'ogg': 'audio/ogg',
    'mp4': 'video/mp4',
    'webm': 'video/webm',
    'mov': 'video/quicktime',
    'doc': 'application/msword',
    'docx':
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'ppt': 'application/vnd.ms-powerpoint',
    'pptx':
        'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'wasm': 'application/wasm',
  };

  static String mimeTypeFor(String path) {
    final name = _basename(path);
    final dot = name.lastIndexOf('.');
    if (dot < 0) return 'application/octet-stream';
    return _mimeTypes[name.substring(dot + 1).toLowerCase()] ??
        'application/octet-stream';
  }

  static final _defaultUserAgent =
      'Dart/${Platform.version.split(' ').first.split('.').take(2).join('.')} (dart:io)';

  static String describeError(Object error) => switch (error) {
    SocketException(:final message, :final osError) =>
      'Could not connect: ${osError?.message ?? message}',
    TimeoutException() =>
      'Request timed out after ${timeout.inSeconds} seconds',
    HandshakeException(:final message) => 'TLS handshake failed: $message',
    FormatException(:final message) => 'Invalid request: $message',
    http.ClientException(:final message) => message,
    _ => error.toString(),
  };
}

class _PreparedBody {
  const _PreparedBody({
    required this.bytes,
    required this.display,
    this.contentType,
    this.forceContentType = false,
  });

  final List<int> bytes;
  final String display;
  final String? contentType;
  final bool forceContentType;
}
