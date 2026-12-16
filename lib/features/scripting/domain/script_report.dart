enum ScriptPhase {
  pre('Pre-request'),
  post('Post-response');

  const ScriptPhase(this.label);

  final String label;
}

enum ScriptLogLevel {
  log,
  info,
  warn,
  error;

  static ScriptLogLevel parse(Object? value) => ScriptLogLevel.values
      .firstWhere((l) => l.name == value, orElse: () => ScriptLogLevel.log);
}

class ScriptLog {
  const ScriptLog(this.phase, this.level, this.message);

  final ScriptPhase phase;
  final ScriptLogLevel level;
  final String message;
}

class ScriptTest {
  const ScriptTest(this.phase, this.name, {this.passed, this.error});

  final ScriptPhase phase;
  final String name;
  final bool? passed;
  final String? error;

  bool get skipped => passed == null;
}

class ScriptOutcome {
  const ScriptOutcome({
    required this.phase,
    this.environmentSet = const {},
    this.environmentUnset = const [],
    this.variables = const {},
    this.request,
    this.tests = const [],
    this.logs = const [],
    this.error,
    this.duration = Duration.zero,
  });

  final ScriptPhase phase;
  final Map<String, String> environmentSet;
  final List<String> environmentUnset;
  final Map<String, String> variables;
  final Map<String, dynamic>? request;
  final List<ScriptTest> tests;
  final List<ScriptLog> logs;
  final String? error;
  final Duration duration;

  bool get changesEnvironment =>
      environmentSet.isNotEmpty || environmentUnset.isNotEmpty;
}

class ScriptReport {
  const ScriptReport({
    this.logs = const [],
    this.tests = const [],
    this.errors = const {},
    this.ran = const {},
  });

  static const empty = ScriptReport();

  final List<ScriptLog> logs;
  final List<ScriptTest> tests;
  final Map<ScriptPhase, String> errors;
  final Set<ScriptPhase> ran;

  bool get isEmpty => ran.isEmpty;
  int get passed => tests.where((t) => t.passed == true).length;
  int get failed => tests.where((t) => t.passed == false).length;
  int get counted => tests.where((t) => !t.skipped).length;

  Map<String, dynamic> toJson() => {
    'logs': [
      for (final log in logs)
        {
          'phase': log.phase.name,
          'level': log.level.name,
          'message': log.message,
        },
    ],
    'tests': [
      for (final test in tests)
        {
          'phase': test.phase.name,
          'name': test.name,
          'passed': test.passed,
          'error': ?test.error,
        },
    ],
    'errors': {for (final entry in errors.entries) entry.key.name: entry.value},
    'ran': [for (final phase in ran) phase.name],
  };

  static ScriptPhase _phase(Object? value) => ScriptPhase.values.firstWhere(
    (p) => p.name == value,
    orElse: () => ScriptPhase.post,
  );

  factory ScriptReport.fromJson(Object? json) {
    if (json is! Map) return empty;
    return ScriptReport(
      logs: [
        for (final log in json['logs'] as List? ?? const [])
          if (log is Map)
            ScriptLog(
              _phase(log['phase']),
              ScriptLogLevel.parse(log['level']),
              '${log['message'] ?? ''}',
            ),
      ],
      tests: [
        for (final test in json['tests'] as List? ?? const [])
          if (test is Map)
            ScriptTest(
              _phase(test['phase']),
              '${test['name'] ?? ''}',
              passed: test['passed'] as bool?,
              error: test['error'] as String?,
            ),
      ],
      errors: {
        if (json['errors'] case final Map errors)
          for (final entry in errors.entries)
            _phase(entry.key): '${entry.value}',
      },
      ran: {
        for (final phase in json['ran'] as List? ?? const []) _phase(phase),
      },
    );
  }

  ScriptReport add(
    ScriptOutcome outcome, {
    List<ScriptLog> extraLogs = const [],
  }) {
    return ScriptReport(
      logs: [...logs, ...outcome.logs, ...extraLogs],
      tests: [...tests, ...outcome.tests],
      errors: {
        ...errors,
        if (outcome.error != null) outcome.phase: outcome.error!,
      },
      ran: {...ran, outcome.phase},
    );
  }
}
