import 'dart:convert';

import 'package:celestial/features/scripting/domain/script_report.dart';

class HttpResult {
  HttpResult({
    required this.statusCode,
    required this.reasonPhrase,
    required this.headers,
    required this.body,
    required this.size,
    required this.duration,
    required this.url,
    required this.requestMethod,
    required this.requestHeaders,
    required this.requestBody,
    required this.requestSize,
    required this.sentAt,
    this.report = ScriptReport.empty,
    this.bodyTruncated = false,
  });

  static const maxStoredBody = 2 * 1024 * 1024;

  final bool bodyTruncated;

  Map<String, dynamic> toJson() {
    final truncate = body.length > maxStoredBody;
    return {
      'statusCode': statusCode,
      'reasonPhrase': reasonPhrase,
      'headers': headers,
      'body': truncate ? body.substring(0, maxStoredBody) : body,
      'bodyTruncated': truncate || bodyTruncated,
      'size': size,
      'durationUs': duration.inMicroseconds,
      'url': url,
      'requestMethod': requestMethod,
      'requestHeaders': [
        for (final header in requestHeaders) [header.key, header.value],
      ],
      'requestBody': requestBody.length > maxStoredBody
          ? requestBody.substring(0, maxStoredBody)
          : requestBody,
      'requestSize': requestSize,
      'sentAt': sentAt.toUtc().toIso8601String(),
      if (!report.isEmpty) 'report': report.toJson(),
    };
  }

  factory HttpResult.fromJson(Map<String, dynamic> json) {
    return HttpResult(
      statusCode: (json['statusCode'] as num?)?.toInt() ?? 0,
      reasonPhrase: '${json['reasonPhrase'] ?? ''}',
      headers: {
        if (json['headers'] case final Map headers)
          for (final entry in headers.entries) '${entry.key}': '${entry.value}',
      },
      body: '${json['body'] ?? ''}',
      bodyTruncated: json['bodyTruncated'] == true,
      size: (json['size'] as num?)?.toInt() ?? 0,
      duration: Duration(
        microseconds: (json['durationUs'] as num?)?.toInt() ?? 0,
      ),
      url: '${json['url'] ?? ''}',
      requestMethod: '${json['requestMethod'] ?? 'GET'}',
      requestHeaders: [
        for (final header in json['requestHeaders'] as List? ?? const [])
          if (header is List && header.length == 2)
            MapEntry('${header[0]}', '${header[1]}'),
      ],
      requestBody: '${json['requestBody'] ?? ''}',
      requestSize: (json['requestSize'] as num?)?.toInt() ?? 0,
      sentAt:
          DateTime.tryParse('${json['sentAt']}')?.toLocal() ?? DateTime.now(),
      report: ScriptReport.fromJson(json['report']),
    );
  }

  HttpResult withReport(ScriptReport report) => HttpResult(
    statusCode: statusCode,
    reasonPhrase: reasonPhrase,
    headers: headers,
    body: body,
    size: size,
    duration: duration,
    url: url,
    requestMethod: requestMethod,
    requestHeaders: requestHeaders,
    requestBody: requestBody,
    requestSize: requestSize,
    sentAt: sentAt,
    report: report,
    bodyTruncated: bodyTruncated,
  );

  static const protocol = 'HTTP/1.1';

  final int statusCode;
  final String reasonPhrase;
  final Map<String, String> headers;
  final String body;
  final int size;
  final Duration duration;
  final String url;
  final ScriptReport report;
  final String requestMethod;
  final List<MapEntry<String, String>> requestHeaders;
  final String requestBody;
  final int requestSize;
  final DateTime sentAt;

  Uri get uri => Uri.parse(url);

  String get requestTarget {
    final uri = this.uri;
    final path = uri.path.isEmpty ? '/' : uri.path;
    return uri.hasQuery ? '$path?${uri.query}' : path;
  }

  String get requestLine => '$requestMethod $requestTarget $protocol';

  String get statusLine =>
      '$protocol $statusCode${reasonPhrase.isEmpty ? '' : ' $reasonPhrase'}';

  String get rawRequest => _message(requestLine, requestHeaders, requestBody);

  String get rawResponse =>
      _message(statusLine, headers.entries.toList(), body);

  static String _message(
    String startLine,
    List<MapEntry<String, String>> headers,
    String body,
  ) {
    final buffer = StringBuffer(startLine);
    for (final header in headers) {
      buffer.write('\n${header.key}: ${header.value}');
    }
    buffer.write('\n\n$body');
    return buffer.toString();
  }

  String get contentType => headers['content-type'] ?? '';

  late final bool isJson = () {
    if (contentType.contains('json')) return true;
    final trimmed = body.trimLeft();
    return trimmed.startsWith('{') || trimmed.startsWith('[');
  }();

  late final String prettyBody = () {
    if (!isJson) return body;
    try {
      return const JsonEncoder.withIndent('  ').convert(jsonDecode(body));
    } catch (_) {
      return body;
    }
  }();
}
