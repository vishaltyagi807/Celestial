enum AuthType {
  none('No auth', 'None'),
  basic('Basic auth', 'Basic'),
  bearer('Bearer token', 'Bearer'),
  apiKey('API key', 'API key'),
  jwt('JWT bearer', 'JWT'),
  digest('Digest auth', 'Digest'),
  oauth1('OAuth 1.0', 'OAuth 1'),
  oauth2('OAuth 2.0', 'OAuth 2'),
  awsSigV4('AWS Signature v4', 'AWS');

  const AuthType(this.label, this.shortLabel);

  final String label;
  final String shortLabel;

  static AuthType parse(Object? value) => AuthType.values.firstWhere(
    (t) => t.name == value,
    orElse: () => AuthType.none,
  );
}

enum AuthFieldKind { text, secret, multiline, select, toggle }

class AuthField {
  const AuthField(
    this.key,
    this.label, {
    this.kind = AuthFieldKind.text,
    this.hint = '',
    this.defaultValue = '',
    this.options = const [],
    this.visibleWhen,
  });

  final String key;
  final String label;
  final AuthFieldKind kind;
  final String hint;
  final String defaultValue;
  final List<String> options;
  final bool Function(RequestAuth auth)? visibleWhen;
}

class OAuth2Grant {
  static const authorizationCode = 'authorization_code';
  static const clientCredentials = 'client_credentials';
  static const password = 'password';
  static const all = [authorizationCode, clientCredentials, password];
}

class RequestAuth {
  const RequestAuth({this.type = AuthType.none, this.values = const {}});

  final AuthType type;
  final Map<String, String> values;

  bool get isEnabled => type != AuthType.none;

  static const _placement = ['header', 'query'];

  static final Map<AuthType, List<AuthField>> schema = {
    AuthType.none: const [],
    AuthType.basic: const [
      AuthField('username', 'Username', hint: '{{username}}'),
      AuthField('password', 'Password', kind: AuthFieldKind.secret),
    ],
    AuthType.bearer: const [
      AuthField(
        'token',
        'Token',
        kind: AuthFieldKind.secret,
        hint: '{{token}}',
      ),
      AuthField('prefix', 'Prefix', defaultValue: 'Bearer'),
    ],
    AuthType.apiKey: const [
      AuthField('key', 'Key', hint: 'X-API-Key'),
      AuthField(
        'value',
        'Value',
        kind: AuthFieldKind.secret,
        hint: '{{apiKey}}',
      ),
      AuthField(
        'addTo',
        'Add to',
        kind: AuthFieldKind.select,
        options: _placement,
        defaultValue: 'header',
      ),
    ],
    AuthType.jwt: [
      const AuthField(
        'algorithm',
        'Algorithm',
        kind: AuthFieldKind.select,
        options: ['HS256', 'HS384', 'HS512'],
        defaultValue: 'HS256',
      ),
      const AuthField('secret', 'Secret', kind: AuthFieldKind.secret),
      const AuthField(
        'secretBase64',
        'Secret is base64',
        kind: AuthFieldKind.toggle,
        defaultValue: 'false',
      ),
      const AuthField(
        'payload',
        'Payload',
        kind: AuthFieldKind.multiline,
        defaultValue: '{\n  "sub": "1234567890",\n  "name": "Celestial"\n}',
      ),
      const AuthField(
        'header',
        'Extra header',
        kind: AuthFieldKind.multiline,
        hint: '{ "kid": "key-1" }',
      ),
      const AuthField(
        'issuedAt',
        'Add iat / exp',
        kind: AuthFieldKind.toggle,
        defaultValue: 'true',
      ),
      const AuthField('lifetime', 'Lifetime (s)', defaultValue: '3600'),
      const AuthField(
        'addTo',
        'Add to',
        kind: AuthFieldKind.select,
        options: _placement,
        defaultValue: 'header',
      ),
      AuthField(
        'prefix',
        'Header prefix',
        defaultValue: 'Bearer',
        visibleWhen: (a) => a.value('addTo') == 'header',
      ),
      AuthField(
        'queryKey',
        'Query key',
        defaultValue: 'token',
        visibleWhen: (a) => a.value('addTo') == 'query',
      ),
    ],
    AuthType.digest: const [
      AuthField('username', 'Username'),
      AuthField('password', 'Password', kind: AuthFieldKind.secret),
    ],
    AuthType.oauth1: const [
      AuthField('consumerKey', 'Consumer key'),
      AuthField(
        'consumerSecret',
        'Consumer secret',
        kind: AuthFieldKind.secret,
      ),
      AuthField('token', 'Access token'),
      AuthField('tokenSecret', 'Token secret', kind: AuthFieldKind.secret),
      AuthField(
        'signatureMethod',
        'Signature',
        kind: AuthFieldKind.select,
        options: ['HMAC-SHA1', 'HMAC-SHA256', 'PLAINTEXT'],
        defaultValue: 'HMAC-SHA1',
      ),
      AuthField('realm', 'Realm'),
    ],
    AuthType.oauth2: [
      const AuthField(
        'accessToken',
        'Access token',
        kind: AuthFieldKind.secret,
        hint: 'Paste a token or use “Get new access token”',
      ),
      const AuthField('prefix', 'Header prefix', defaultValue: 'Bearer'),
      const AuthField(
        'addTo',
        'Add to',
        kind: AuthFieldKind.select,
        options: _placement,
        defaultValue: 'header',
      ),
      const AuthField(
        'grantType',
        'Grant type',
        kind: AuthFieldKind.select,
        options: OAuth2Grant.all,
        defaultValue: OAuth2Grant.authorizationCode,
      ),
      AuthField(
        'authUrl',
        'Auth URL',
        hint: 'https://auth.example.com/authorize',
        visibleWhen: (a) => a.grant == OAuth2Grant.authorizationCode,
      ),
      const AuthField(
        'tokenUrl',
        'Token URL',
        hint: 'https://auth.example.com/token',
      ),
      const AuthField('clientId', 'Client ID'),
      const AuthField(
        'clientSecret',
        'Client secret',
        kind: AuthFieldKind.secret,
      ),
      const AuthField('scope', 'Scope', hint: 'read write'),
      const AuthField('audience', 'Audience'),
      AuthField(
        'username',
        'Username',
        visibleWhen: (a) => a.grant == OAuth2Grant.password,
      ),
      AuthField(
        'password',
        'Password',
        kind: AuthFieldKind.secret,
        visibleWhen: (a) => a.grant == OAuth2Grant.password,
      ),
      AuthField(
        'redirectUri',
        'Callback URL',
        defaultValue: 'http://127.0.0.1:53682/callback',
        visibleWhen: (a) => a.grant == OAuth2Grant.authorizationCode,
      ),
      AuthField(
        'pkce',
        'Use PKCE',
        kind: AuthFieldKind.toggle,
        defaultValue: 'true',
        visibleWhen: (a) => a.grant == OAuth2Grant.authorizationCode,
      ),
      const AuthField(
        'clientAuth',
        'Client auth',
        kind: AuthFieldKind.select,
        options: ['basic header', 'request body'],
        defaultValue: 'basic header',
      ),
      const AuthField(
        'refreshToken',
        'Refresh token',
        kind: AuthFieldKind.secret,
      ),
    ],
    AuthType.awsSigV4: const [
      AuthField('accessKey', 'Access key', hint: '{{awsAccessKey}}'),
      AuthField('secretKey', 'Secret key', kind: AuthFieldKind.secret),
      AuthField('sessionToken', 'Session token', kind: AuthFieldKind.secret),
      AuthField('region', 'Region', defaultValue: 'us-east-1'),
      AuthField('service', 'Service', hint: 'execute-api'),
    ],
  };

  List<AuthField> get fields => schema[type] ?? const [];

  AuthField? field(String key) {
    for (final field in fields) {
      if (field.key == key) return field;
    }
    return null;
  }

  String value(String key) => values[key] ?? field(key)?.defaultValue ?? '';

  bool flag(String key) => value(key) == 'true';

  String get grant => value('grantType');

  RequestAuth copyWith({AuthType? type, Map<String, String>? values}) =>
      RequestAuth(type: type ?? this.type, values: values ?? this.values);

  RequestAuth withValue(String key, String value) =>
      copyWith(values: {...values, key: value});

  RequestAuth withValues(Map<String, String> changes) =>
      copyWith(values: {...values, ...changes});

  RequestAuth resolved(String Function(String) resolve) => RequestAuth(
    type: type,
    values: {
      for (final field in fields) field.key: resolve(value(field.key)),
      for (final entry in values.entries)
        if (field(entry.key) == null) entry.key: entry.value,
    },
  );

  Map<String, dynamic> toJson() => {
    'type': type.name,
    for (final entry in values.entries)
      if (entry.value.isNotEmpty) entry.key: entry.value,
  };

  factory RequestAuth.fromJson(Object? json) {
    if (json is! Map) return const RequestAuth();
    return RequestAuth(
      type: AuthType.parse(json['type']),
      values: {
        for (final entry in json.entries)
          if (entry.key != 'type' && entry.value != null)
            '${entry.key}': '${entry.value}',
      },
    );
  }
}
