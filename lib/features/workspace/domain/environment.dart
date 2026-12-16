import 'dart:convert';

import 'package:celestial/core/models/key_value.dart';

class Environment {
  const Environment({
    required this.name,
    required this.path,
    this.variables = const [],
  });

  final String name;
  final String path;
  final List<KeyValue> variables;

  Map<String, String> get values => {
    for (final variable in variables)
      if (variable.enabled && variable.key.trim().isNotEmpty)
        variable.key.trim(): variable.value,
  };

  Environment copyWith({String? name, List<KeyValue>? variables}) {
    return Environment(
      name: name ?? this.name,
      path: path,
      variables: variables ?? this.variables,
    );
  }

  String encode() {
    final json = {
      'name': name,
      'variables': variables.map((v) => v.toJson()).toList(),
    };
    return '${const JsonEncoder.withIndent('  ').convert(json)}\n';
  }
}
