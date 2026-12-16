import 'package:celestial/features/http/domain/http_result.dart';

class StoredResponse {
  const StoredResponse({
    required this.id,
    required this.result,
    required this.storedAt,
    this.name = '',
  });

  final String id;
  final String name;
  final DateTime storedAt;
  final HttpResult result;

  StoredResponse copyWith({String? name}) => StoredResponse(
    id: id,
    name: name ?? this.name,
    storedAt: storedAt,
    result: result,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    if (name.isNotEmpty) 'name': name,
    'storedAt': storedAt.toUtc().toIso8601String(),
    'response': result.toJson(),
  };

  static StoredResponse? fromJson(Object? json) {
    if (json is! Map) return null;
    final response = json['response'];
    if (response is! Map) return null;
    return StoredResponse(
      id: '${json['id'] ?? DateTime.now().microsecondsSinceEpoch}',
      name: '${json['name'] ?? ''}',
      storedAt:
          DateTime.tryParse('${json['storedAt']}')?.toLocal() ?? DateTime.now(),
      result: HttpResult.fromJson(Map<String, dynamic>.from(response)),
    );
  }
}

class ResponseLibrary {
  const ResponseLibrary({
    this.history = const [],
    this.saved = const [],
    this.viewing,
  });

  final List<StoredResponse> history;
  final List<StoredResponse> saved;
  final String? viewing;

  StoredResponse? get viewed {
    final id = viewing;
    if (id == null) return null;
    for (final entry in [...saved, ...history]) {
      if (entry.id == id) return entry;
    }
    return null;
  }

  ResponseLibrary copyWith({
    List<StoredResponse>? history,
    List<StoredResponse>? saved,
    String? Function()? viewing,
  }) => ResponseLibrary(
    history: history ?? this.history,
    saved: saved ?? this.saved,
    viewing: viewing == null ? this.viewing : viewing(),
  );
}
