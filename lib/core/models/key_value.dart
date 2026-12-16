class KeyValue {
  const KeyValue({
    this.key = '',
    this.value = '',
    this.enabled = true,
    this.isFile = false,
  });

  final String key;
  final String value;
  final bool enabled;
  final bool isFile;

  bool get isBlank => key.isEmpty && value.isEmpty;

  KeyValue copyWith({String? key, String? value, bool? enabled, bool? isFile}) {
    return KeyValue(
      key: key ?? this.key,
      value: value ?? this.value,
      enabled: enabled ?? this.enabled,
      isFile: isFile ?? this.isFile,
    );
  }

  Map<String, dynamic> toJson() => {
    'key': key,
    'value': value,
    'enabled': enabled,
    if (isFile) 'type': 'file',
  };

  factory KeyValue.fromJson(Object? json) {
    if (json is! Map) return const KeyValue();
    return KeyValue(
      key: json['key']?.toString() ?? '',
      value: json['value']?.toString() ?? '',
      enabled: json['enabled'] != false,
      isFile: json['type'] == 'file',
    );
  }

  static List<KeyValue> listFromJson(Object? json) {
    if (json is! List) return const [];
    return json.map(KeyValue.fromJson).where((kv) => !kv.isBlank).toList();
  }

  static bool listEquals(List<KeyValue> a, List<KeyValue> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].key != b[i].key ||
          a[i].value != b[i].value ||
          a[i].enabled != b[i].enabled ||
          a[i].isFile != b[i].isFile) {
        return false;
      }
    }
    return true;
  }
}
