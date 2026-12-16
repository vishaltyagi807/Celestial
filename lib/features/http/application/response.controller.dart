import 'package:celestial/core/models/key_value.dart';
import 'package:celestial/features/editor/application/editor.controller.dart';
import 'package:celestial/features/history/application/response_library.controller.dart';
import 'package:celestial/features/scripting/data/script_runner.dart';
import 'package:celestial/features/scripting/domain/script_report.dart';
import 'package:celestial/features/workspace/domain/api_request.dart';
import 'package:celestial/features/http/data/http.service.dart';
import 'package:celestial/features/http/domain/http_result.dart';
import 'package:celestial/features/workspace/application/environment.providers.dart';
import 'package:celestial/features/workspace/application/workspace.controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

final httpServiceProvider = Provider<HttpService>((ref) => HttpService());

final scriptRunnerProvider = Provider<ScriptRunner>((ref) => ScriptRunner());

final responseProvider =
    NotifierProvider<ResponseController, Map<String, AsyncValue<HttpResult>>>(
      ResponseController.new,
    );

class ResponseController extends Notifier<Map<String, AsyncValue<HttpResult>>> {
  final Map<String, http.Client> _clients = {};

  @override
  Map<String, AsyncValue<HttpResult>> build() {
    ref.watch(workspaceRootProvider);
    ref.onDispose(() {
      for (final client in _clients.values) {
        client.close();
      }
      _clients.clear();
    });
    return const {};
  }

  bool isSending(String path) => _clients.containsKey(path);

  Future<void> send(String path) async {
    final tab = ref.read(editorProvider).tab(path);
    if (tab == null) return;
    _clients.remove(path)?.close();

    final client = http.Client();
    _clients[path] = client;
    state = {...state, path: const AsyncLoading()};
    ref.read(responseLibraryProvider.notifier).showLive(path);

    bool cancelled() => !ref.mounted || _clients[path] != client;

    try {
      final runner = ref.read(scriptRunnerProvider);
      final draft = tab.draft;
      var request = draft;
      var environment = Map<String, String>.of(
        ref.read(environmentVariablesProvider),
      );
      final runtime = <String, String>{};
      var report = ScriptReport.empty;

      if (draft.scripts.runsPre) {
        final outcome = await runner.run(
          phase: ScriptPhase.pre,
          script: draft.scripts.pre,
          environment: environment,
          variables: runtime,
          environmentName: ref.read(activeEnvironmentProvider)?.name,
          request: _requestForScript(draft),
        );
        if (cancelled()) return;
        report = report.add(outcome, extraLogs: _applyEnvironment(outcome));
        environment = _merge(environment, outcome);
        runtime.addAll(outcome.variables);
        if (outcome.error != null) {
          throw ScriptException('Pre-request script failed: ${outcome.error}');
        }
        request = _applyRequest(draft, outcome.request);
      }

      var result = await ref.read(httpServiceProvider).send(request, {
        ...environment,
        ...runtime,
      }, client);
      if (cancelled()) return;

      if (draft.scripts.runsPost) {
        state = {...state, path: AsyncData(result.withReport(report))};
        ScriptOutcome outcome;
        try {
          outcome = await runner.run(
            phase: ScriptPhase.post,
            script: draft.scripts.post,
            environment: environment,
            variables: runtime,
            environmentName: ref.read(activeEnvironmentProvider)?.name,
            request: _requestForScript(request),
            response: {
              'code': result.statusCode,
              'status': result.reasonPhrase,
              'headers': result.headers,
              'body': result.body,
              'time': result.duration.inMilliseconds,
              'size': result.size,
            },
          );
        } on ScriptException catch (error) {
          outcome = ScriptOutcome(
            phase: ScriptPhase.post,
            error: error.message,
          );
        }
        if (cancelled()) return;
        report = report.add(outcome, extraLogs: _applyEnvironment(outcome));
      }
      result = result.withReport(report);
      state = {...state, path: AsyncData(result)};
      ref.read(responseLibraryProvider.notifier).record(path, result).ignore();
    } catch (error, stackTrace) {
      if (cancelled()) return;
      state = {
        ...state,
        path: AsyncError(
          error is ScriptException
              ? error.message
              : HttpService.describeError(error),
          stackTrace,
        ),
      };
    } finally {
      if (_clients[path] == client) _clients.remove(path);
      client.close();
    }
  }

  Map<String, dynamic> _requestForScript(ApiRequest request) => {
    'name': request.name,
    'method': request.method.label,
    'url': request.url,
    'headers': [
      for (final header in request.headers)
        {'key': header.key, 'value': header.value, 'enabled': header.enabled},
    ],
    'body': {'type': request.body.type.name, 'raw': request.body.content},
  };

  ApiRequest _applyRequest(ApiRequest request, Map<String, dynamic>? changed) {
    if (changed == null) return request;
    final headers = [
      for (final header in changed['headers'] as List? ?? const [])
        if (header is Map && '${header['key']}'.trim().isNotEmpty)
          KeyValue(
            key: '${header['key']}',
            value: '${header['value'] ?? ''}',
            enabled: header['enabled'] != false,
          ),
    ];
    final raw = (changed['body'] as Map?)?['raw']?.toString();
    var body = request.body;
    if (raw != null && raw != body.content) {
      final trimmed = raw.trimLeft();
      body = body.type == BodyType.raw
          ? body.copyWith(content: raw)
          : body.copyWith(
              content: raw,
              type: BodyType.raw,
              language: trimmed.startsWith('{') || trimmed.startsWith('[')
                  ? RawLanguage.json
                  : RawLanguage.text,
            );
    }
    final url = changed['url']?.toString();
    return request.copyWith(
      method: HttpMethod.parse(changed['method'] ?? request.method.label),
      url: url == null || url.isEmpty ? request.url : url,
      headers: headers,
      body: body,
    );
  }

  Map<String, String> _merge(
    Map<String, String> environment,
    ScriptOutcome outcome,
  ) => {
    for (final entry in environment.entries)
      if (!outcome.environmentUnset.contains(entry.key)) entry.key: entry.value,
    ...outcome.environmentSet,
  };

  List<ScriptLog> _applyEnvironment(ScriptOutcome outcome) {
    if (!outcome.changesEnvironment) return const [];
    final active = ref.read(activeEnvironmentProvider);
    if (active == null) {
      return [
        ScriptLog(
          outcome.phase,
          ScriptLogLevel.warn,
          'No active environment — environment changes were kept for this run only.',
        ),
      ];
    }
    final variables = <KeyValue>[
      for (final variable in active.variables)
        if (!outcome.environmentUnset.contains(variable.key.trim()))
          outcome.environmentSet.containsKey(variable.key.trim())
              ? variable.copyWith(
                  value: outcome.environmentSet[variable.key.trim()],
                  enabled: true,
                )
              : variable,
    ];
    final existing = {for (final v in active.variables) v.key.trim()};
    for (final entry in outcome.environmentSet.entries) {
      if (!existing.contains(entry.key)) {
        variables.add(KeyValue(key: entry.key, value: entry.value));
      }
    }
    ref
        .read(workspaceProvider.notifier)
        .updateEnvironment(active.copyWith(variables: variables));
    final changes = [
      for (final key in outcome.environmentSet.keys) 'set $key',
      for (final key in outcome.environmentUnset) 'unset $key',
    ];
    return [
      ScriptLog(
        outcome.phase,
        ScriptLogLevel.info,
        'Environment “${active.name}” updated: ${changes.join(', ')}',
      ),
    ];
  }

  void remap(String from, String to) {
    String move(String path) {
      if (p.equals(path, from)) return to;
      if (p.isWithin(from, path)) {
        return p.join(to, p.relative(path, from: from));
      }
      return path;
    }

    for (final key in [..._clients.keys]) {
      if (move(key) != key) cancel(key);
    }
    if (!state.keys.any((k) => move(k) != k)) return;
    state = {for (final entry in state.entries) move(entry.key): entry.value};
  }

  void cancel(String path) {
    final client = _clients.remove(path);
    if (client == null) return;
    client.close();
    state = {
      ...state,
      path: AsyncError('Request cancelled', StackTrace.current),
    };
  }
}
