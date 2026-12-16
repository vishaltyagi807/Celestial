import 'dart:convert';

import 'package:celestial/core/models/key_value.dart';
import 'package:celestial/features/workspace/domain/request_auth.dart';

enum HttpMethod {
  get,
  post,
  put,
  patch,
  delete,
  head,
  options;

  String get label => name.toUpperCase();

  String get shortLabel => switch (this) {
    HttpMethod.delete => 'DEL',
    HttpMethod.options => 'OPT',
    _ => label,
  };

  static HttpMethod parse(Object? value) {
    final normalized = value?.toString().toLowerCase();
    return HttpMethod.values.firstWhere(
      (m) => m.name == normalized,
      orElse: () => HttpMethod.get,
    );
  }
}

enum BodyType {
  none('none'),
  formData('form-data'),
  urlencoded('x-www-form-urlencoded'),
  raw('raw'),
  binary('binary');

  const BodyType(this.label);

  final String label;

  static BodyType parse(Object? value) => switch (value) {
    'json' || 'text' || 'raw' => BodyType.raw,
    'form' || 'urlencoded' => BodyType.urlencoded,
    'formData' || 'form-data' || 'multipart' => BodyType.formData,
    'binary' || 'file' => BodyType.binary,
    _ => BodyType.none,
  };
}

enum RawLanguage {
  json('JSON', 'application/json'),
  javascript('JavaScript', 'application/javascript'),
  text('Text', 'text/plain'),
  html('HTML', 'text/html'),
  xml('XML', 'application/xml');

  const RawLanguage(this.label, this.mimeType);

  final String label;
  final String mimeType;

  static RawLanguage parse(Object? value) => RawLanguage.values.firstWhere(
    (l) => l.name == value,
    orElse: () => RawLanguage.json,
  );
}

class RequestBody {
  const RequestBody({
    this.type = BodyType.none,
    this.language = RawLanguage.json,
    this.content = '',
    this.form = const [],
    this.multipart = const [],
    this.file = '',
  });

  final BodyType type;
  final RawLanguage language;
  final String content;
  final List<KeyValue> form;
  final List<KeyValue> multipart;
  final String file;

  String get badge => switch (type) {
    BodyType.none => '',
    BodyType.raw => language.label,
    BodyType.formData => 'form-data',
    BodyType.urlencoded => 'urlencoded',
    BodyType.binary => 'binary',
  };

  RequestBody copyWith({
    BodyType? type,
    RawLanguage? language,
    String? content,
    List<KeyValue>? form,
    List<KeyValue>? multipart,
    String? file,
  }) {
    return RequestBody(
      type: type ?? this.type,
      language: language ?? this.language,
      content: content ?? this.content,
      form: form ?? this.form,
      multipart: multipart ?? this.multipart,
      file: file ?? this.file,
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type.name,
    if (type == BodyType.raw) 'language': language.name,
    'content': content,
    'form': form.map((e) => e.toJson()).toList(),
    if (multipart.isNotEmpty)
      'multipart': multipart.map((e) => e.toJson()).toList(),
    if (file.isNotEmpty) 'file': file,
  };

  factory RequestBody.fromJson(Object? json) {
    if (json is! Map) return const RequestBody();
    final rawType = json['type'];
    final language = switch (rawType) {
      'json' => RawLanguage.json,
      'text' => RawLanguage.text,
      _ => RawLanguage.parse(json['language']),
    };
    return RequestBody(
      type: BodyType.parse(rawType),
      language: language,
      content: json['content']?.toString() ?? '',
      form: KeyValue.listFromJson(json['form']),
      multipart: KeyValue.listFromJson(json['multipart']),
      file: json['file']?.toString() ?? '',
    );
  }
}

class RequestScripts {
  const RequestScripts({
    this.pre = '',
    this.post = '',
    this.preEnabled = true,
    this.postEnabled = true,
  });

  final String pre;
  final String post;
  final bool preEnabled;
  final bool postEnabled;

  bool get hasPre => pre.trim().isNotEmpty;
  bool get hasPost => post.trim().isNotEmpty;
  bool get runsPre => hasPre && preEnabled;
  bool get runsPost => hasPost && postEnabled;
  bool get isEmpty => !hasPre && !hasPost;
  int get count => (hasPre ? 1 : 0) + (hasPost ? 1 : 0);
  int get activeCount => (runsPre ? 1 : 0) + (runsPost ? 1 : 0);

  RequestScripts copyWith({
    String? pre,
    String? post,
    bool? preEnabled,
    bool? postEnabled,
  }) => RequestScripts(
    pre: pre ?? this.pre,
    post: post ?? this.post,
    preEnabled: preEnabled ?? this.preEnabled,
    postEnabled: postEnabled ?? this.postEnabled,
  );

  Map<String, dynamic> toJson() => {
    if (pre.isNotEmpty) 'pre': pre,
    if (post.isNotEmpty) 'post': post,
    if (!preEnabled) 'preEnabled': false,
    if (!postEnabled) 'postEnabled': false,
  };

  factory RequestScripts.fromJson(Object? json) {
    if (json is! Map) return const RequestScripts();
    return RequestScripts(
      pre: json['pre']?.toString() ?? '',
      post: json['post']?.toString() ?? '',
      preEnabled: json['preEnabled'] != false,
      postEnabled: json['postEnabled'] != false,
    );
  }
}

class ApiRequest {
  const ApiRequest({
    required this.name,
    this.method = HttpMethod.get,
    this.url = '',
    this.params = const [],
    this.headers = const [],
    this.body = const RequestBody(),
    this.auth = const RequestAuth(),
    this.scripts = const RequestScripts(),
    this.description = '',
  });

  static const schemaVersion = 1;
  static const _encoder = JsonEncoder.withIndent('  ');

  final String name;
  final HttpMethod method;
  final String url;
  final List<KeyValue> params;
  final List<KeyValue> headers;
  final RequestBody body;
  final RequestAuth auth;
  final RequestScripts scripts;
  final String description;

  ApiRequest copyWith({
    String? name,
    HttpMethod? method,
    String? url,
    List<KeyValue>? params,
    List<KeyValue>? headers,
    RequestBody? body,
    RequestAuth? auth,
    RequestScripts? scripts,
    String? description,
  }) {
    return ApiRequest(
      name: name ?? this.name,
      method: method ?? this.method,
      url: url ?? this.url,
      params: params ?? this.params,
      headers: headers ?? this.headers,
      body: body ?? this.body,
      auth: auth ?? this.auth,
      scripts: scripts ?? this.scripts,
      description: description ?? this.description,
    );
  }

  Map<String, dynamic> toJson() => {
    'schema': schemaVersion,
    'name': name,
    'method': method.label,
    'url': url,
    'params': params.map((e) => e.toJson()).toList(),
    'headers': headers.map((e) => e.toJson()).toList(),
    'body': body.toJson(),
    if (auth.isEnabled) 'auth': auth.toJson(),
    if (scripts.toJson().isNotEmpty) 'scripts': scripts.toJson(),
    'description': description,
  };

  factory ApiRequest.fromJson(
    Map<String, dynamic> json, {
    required String fallbackName,
  }) {
    final name = json['name'];
    return ApiRequest(
      name: name is String && name.trim().isNotEmpty ? name : fallbackName,
      method: HttpMethod.parse(json['method']),
      url: json['url']?.toString() ?? '',
      params: KeyValue.listFromJson(json['params']),
      headers: KeyValue.listFromJson(json['headers']),
      body: RequestBody.fromJson(json['body']),
      auth: RequestAuth.fromJson(json['auth']),
      scripts: RequestScripts.fromJson(json['scripts']),
      description: json['description']?.toString() ?? '',
    );
  }

  String encode() => '${_encoder.convert(toJson())}\n';

  bool sameAs(ApiRequest other) =>
      identical(this, other) || encode() == other.encode();
}
