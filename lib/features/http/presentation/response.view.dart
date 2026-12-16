import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/core/ui/hud_dialogs.dart';
import 'package:celestial/core/ui/hud_panel.dart';
import 'package:celestial/core/ui/hud_tab_bar.dart';
import 'package:celestial/features/editor/application/editor.controller.dart';
import 'package:celestial/features/history/application/response_library.controller.dart';
import 'package:celestial/features/history/domain/stored_response.dart';
import 'package:celestial/features/history/presentation/response_history.dart';
import 'package:celestial/features/http/application/response.controller.dart';
import 'package:celestial/features/http/domain/http_result.dart';
import 'package:celestial/features/http/presentation/json_highlighter.dart';
import 'package:celestial/features/scripting/domain/script_report.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ResponseView extends ConsumerWidget {
  const ResponseView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = ref.watch(editorProvider.select((s) => s.activePath));
    if (path == null) {
      return const EmptyHint(
        icon: Icons.satellite_alt_outlined,
        title: 'Standing by',
        message: 'Open a request to see its response here.',
      );
    }
    final response = ref.watch(responseProvider.select((m) => m[path]));
    final library = ref.watch(responseLibraryProvider.select((m) => m[path]));
    final paneOpen = ref.watch(historyPaneOpenProvider);
    if (library == null) {
      Future.microtask(
        () => ref.read(responseLibraryProvider.notifier).ensure(path),
      );
    }
    final current = library ?? const ResponseLibrary();

    final viewed = current.viewed;
    final sending = response is AsyncLoading;
    final StoredResponse? entry;
    final ResponseSource source;
    final HttpResult? shown;
    if (viewed != null && !sending) {
      entry = viewed;
      source = current.saved.any((e) => e.id == viewed.id)
          ? ResponseSource.saved
          : ResponseSource.history;
      shown = viewed.result;
    } else if (response == null && current.history.isNotEmpty) {
      entry = current.history.first;
      source = ResponseSource.history;
      shown = entry.result;
    } else {
      entry = null;
      source = ResponseSource.live;
      shown = response is AsyncData<HttpResult> ? response.value : null;
    }

    final Widget content = shown != null
        ? _ResultView(key: ValueKey(shown), result: shown)
        : _liveState(context, response);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ResponseLibraryBar(
          path: path,
          library: current,
          result: shown,
          source: source,
          entry: entry,
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) {
              if (!paneOpen) return content;
              final pane = ResponseHistoryPane(
                path: path,
                library: current,
                selectedId: entry?.id,
              );
              if (box.maxWidth < 560) return pane;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: content),
                  SizedBox(width: box.maxWidth < 800 ? 240 : 290, child: pane),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _liveState(BuildContext context, AsyncValue<HttpResult>? response) {
    final palette = context.palette;
    return switch (response) {
      null => const EmptyHint(
        icon: Icons.satellite_alt_outlined,
        title: 'Awaiting transmission',
        message: 'Press Send or Ctrl + Enter to fire the request.',
      ),
      AsyncError(:final error) => EmptyHint(
        icon: Icons.portable_wifi_off,
        title: 'Transmission failed',
        message: error.toString(),
      ),
      _ => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 220,
              child: LinearProgressIndicator(minHeight: 2),
            ),
            const SizedBox(height: 14),
            Text(
              'TRANSMITTING',
              style: AppTheme.label(
                palette,
                color: palette.primary,
              ).copyWith(letterSpacing: 5),
            ),
          ],
        ),
      ),
    };
  }
}

class _ResultView extends StatefulWidget {
  const _ResultView({super.key, required this.result});

  final HttpResult result;

  @override
  State<_ResultView> createState() => _ResultViewState();
}

class _ResultViewState extends State<_ResultView> {
  static const _maxRendered = 400000;
  static int _lastSection = 0;
  static _RawPart _lastRawPart = _RawPart.all;

  int _section = _lastSection;
  bool _pretty = true;
  _RawPart _rawPart = _lastRawPart;

  void _selectSection(int index) => setState(() {
    _section = index;
    _lastSection = index;
  });

  void _selectRawPart(_RawPart part) => setState(() {
    _rawPart = part;
    _lastRawPart = part;
  });

  String _copyText(HttpResult result) => switch (_section) {
    0 => _pretty ? result.prettyBody : result.body,
    1 => result.headers.entries.map((e) => '${e.key}: ${e.value}').join('\n'),
    3 => _testsText(result),
    _ => switch (_rawPart) {
      _RawPart.request => result.rawRequest,
      _RawPart.response => result.rawResponse,
      _RawPart.all => '${result.rawRequest}\n\n${result.rawResponse}',
    },
  };

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final result = widget.result;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 12, 6),
          child: LayoutBuilder(
            builder: (context, box) {
              final metrics = [
                _Metric(label: 'Time', value: _formatDuration(result.duration)),
                _Metric(label: 'Size', value: _formatBytes(result.size)),
              ];
              final pinned = box.maxWidth >= 300;
              final controls = Wrap(
                spacing: 12,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _StatusPill(
                    code: result.statusCode,
                    reason: result.reasonPhrase,
                  ),
                  if (!pinned) ...metrics,
                  HudTabBar(
                    index: _section,
                    onChanged: _selectSection,
                    tabs: [
                      const HudTab('Body'),
                      HudTab('Headers', badge: '${result.headers.length}'),
                      const HudTab('Raw'),
                      HudTab(
                        'Tests',
                        badge: result.report.counted > 0
                            ? '${result.report.passed}/${result.report.counted}'
                            : result.report.errors.isNotEmpty
                            ? '!'
                            : null,
                      ),
                    ],
                  ),
                  if (_section == 2)
                    for (final part in _RawPart.values)
                      HudChip(
                        label: part.label,
                        selected: _rawPart == part,
                        onTap: () => _selectRawPart(part),
                      ),
                  if (_section == 0 && result.isJson)
                    HudChip(
                      label: 'Pretty',
                      icon: Icons.auto_awesome,
                      selected: _pretty,
                      onTap: () => setState(() => _pretty = !_pretty),
                    ),
                  HudIconButton(
                    icon: Icons.copy_all_outlined,
                    tooltip: 'Copy',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: _copyText(result)));
                      showToast(context, 'Copied to clipboard');
                    },
                  ),
                ],
              );
              if (!pinned) return controls;
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: controls),
                  const SizedBox(width: 12),
                  SizedBox(
                    height: 32,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        metrics[0],
                        const SizedBox(width: 14),
                        metrics[1],
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        Divider(height: 1, color: palette.border),
        Expanded(
          child: switch (_section) {
            0 => _buildBody(result),
            1 => _buildHeaders(result),
            3 => _TestsView(report: result.report),
            _ => _RawView(
              result: result,
              part: _rawPart,
              maxBody: _maxRendered,
            ),
          },
        ),
      ],
    );
  }

  String _testsText(HttpResult result) {
    final report = result.report;
    return [
      for (final test in report.tests)
        '${test.skipped
            ? 'SKIP'
            : test.passed!
            ? 'PASS'
            : 'FAIL'}  ${test.name}${test.error == null ? '' : '  —  ${test.error}'}',
      for (final entry in report.errors.entries)
        'ERROR (${entry.key.label}): ${entry.value}',
      for (final log in report.logs)
        '[${log.phase.name}] ${log.level.name}: ${log.message}',
    ].join('\n');
  }

  Widget _buildBody(HttpResult result) {
    final palette = context.palette;
    var text = _pretty ? result.prettyBody : result.body;
    if (text.isEmpty) {
      return const EmptyHint(
        icon: Icons.inbox_outlined,
        title: 'Empty body',
        message: 'The server returned no content.',
      );
    }
    final truncated = text.length > _maxRendered;
    if (truncated) text = text.substring(0, _maxRendered);
    final style = AppTheme.mono(size: 12.5, color: palette.text, height: 1.45);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText.rich(
            result.isJson && _pretty
                ? highlightJson(text, palette, style)
                : TextSpan(text: text, style: style),
          ),
          if (result.bodyTruncated)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'Stored copy keeps only the first 2 MB of this body.',
                style: TextStyle(color: palette.warning, fontSize: 12),
              ),
            ),
          if (truncated)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'Response truncated for display — use Copy to get the full body.',
                style: TextStyle(color: palette.warning, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildHeaders(HttpResult result) {
    final palette = context.palette;
    final entries = result.headers.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    return SelectionArea(
      child: ListView.separated(
        padding: const EdgeInsets.all(14),
        itemCount: entries.length,
        separatorBuilder: (_, _) =>
            Divider(height: 12, color: palette.border.withValues(alpha: 0.5)),
        itemBuilder: (_, index) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 2,
              child: Text(
                entries[index].key,
                style: AppTheme.mono(size: 12, color: palette.primary),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 3,
              child: Text(
                entries[index].value,
                style: AppTheme.mono(size: 12, color: palette.text),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _formatDuration(Duration duration) {
    final ms = duration.inMicroseconds / 1000;
    return ms < 1000
        ? '${ms.toStringAsFixed(0)} ms'
        : '${(ms / 1000).toStringAsFixed(2)} s';
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
}

enum _RawPart {
  all('All'),
  request('Request'),
  response('Response');

  const _RawPart(this.label);

  final String label;
}

class _RawView extends StatelessWidget {
  const _RawView({
    required this.result,
    required this.part,
    required this.maxBody,
  });

  final HttpResult result;
  final _RawPart part;
  final int maxBody;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final base = AppTheme.mono(size: 12.5, color: palette.text, height: 1.5);
    final muted = base.copyWith(color: palette.textMuted);
    final key = base.copyWith(color: palette.primary);
    final strong = base.copyWith(
      color: palette.secondary,
      fontWeight: FontWeight.w700,
    );
    final spans = <InlineSpan>[];
    var truncated = false;

    void section(String title, String meta) {
      if (spans.isNotEmpty) spans.add(TextSpan(text: '\n\n', style: base));
      spans.add(
        TextSpan(
          text: '── $title ',
          style: AppTheme.label(palette, color: palette.primary, size: 10.5),
        ),
      );
      spans.add(TextSpan(text: '· $meta\n\n', style: muted));
    }

    void headers(List<MapEntry<String, String>> entries) {
      for (final header in entries) {
        spans
          ..add(TextSpan(text: '\n${header.key}', style: key))
          ..add(TextSpan(text: ': ', style: muted))
          ..add(TextSpan(text: header.value, style: base));
      }
      spans.add(TextSpan(text: '\n\n', style: base));
    }

    void body(String text) {
      if (text.isEmpty) {
        spans.add(TextSpan(text: '(no body)', style: muted));
        return;
      }
      if (text.length > maxBody) {
        truncated = true;
        text = text.substring(0, maxBody);
      }
      spans.add(TextSpan(text: text, style: base));
    }

    if (part != _RawPart.response) {
      section(
        'REQUEST',
        '${_time(result.sentAt)} · ${_ResultViewState._formatBytes(result.requestSize)}',
      );
      spans
        ..add(TextSpan(text: result.requestMethod, style: strong))
        ..add(TextSpan(text: ' ${result.requestTarget} ', style: base))
        ..add(TextSpan(text: HttpResult.protocol, style: muted));
      headers(result.requestHeaders);
      body(result.requestBody);
    }

    if (part != _RawPart.request) {
      final statusColor = switch (result.statusCode) {
        >= 500 => palette.danger,
        >= 400 => palette.warning,
        >= 300 => palette.secondary,
        _ => palette.success,
      };
      section(
        'RESPONSE',
        '${_ResultViewState._formatDuration(result.duration)} · ${_ResultViewState._formatBytes(result.size)}',
      );
      spans
        ..add(TextSpan(text: '${HttpResult.protocol} ', style: muted))
        ..add(
          TextSpan(
            text: [
              '${result.statusCode}',
              if (result.reasonPhrase.isNotEmpty) result.reasonPhrase,
            ].join(' '),
            style: base.copyWith(
              color: statusColor,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
      headers(result.headers.entries.toList());
      body(result.body);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SelectableText.rich(TextSpan(children: spans)),
          if (truncated)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'Body truncated for display — use Copy to get the full message.',
                style: TextStyle(color: palette.warning, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  static String _time(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(time.hour)}:${two(time.minute)}:${two(time.second)}';
  }
}

class _TestsView extends StatelessWidget {
  const _TestsView({required this.report});

  final ScriptReport report;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    if (report.isEmpty) {
      return const EmptyHint(
        icon: Icons.science_outlined,
        title: 'No scripts ran',
        message:
            'Add a pre-request or post-response script in the Scripts tab of the request.',
      );
    }
    final mono = AppTheme.mono(size: 12, color: palette.text, height: 1.45);

    Widget section(String title, Widget? trailing) => Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Row(
        children: [
          Text(
            title,
            style: AppTheme.label(palette, color: palette.primary, size: 10.5),
          ),
          const SizedBox(width: 10),
          Expanded(child: Divider(height: 1, color: palette.border)),
          ?trailing,
        ],
      ),
    );

    return SelectionArea(
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          for (final entry in report.errors.entries)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: palette.danger.withValues(alpha: 0.08),
                border: Border.all(
                  color: palette.danger.withValues(alpha: 0.5),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.error_outline, size: 16, color: palette.danger),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${entry.key.label} script error: ${entry.value}',
                      style: mono.copyWith(color: palette.danger),
                    ),
                  ),
                ],
              ),
            ),
          section(
            'TESTS',
            report.counted == 0
                ? null
                : Padding(
                    padding: const EdgeInsets.only(left: 10),
                    child: Text(
                      '${report.passed} passed · ${report.failed} failed',
                      style: AppTheme.mono(
                        size: 11,
                        color: report.failed > 0
                            ? palette.danger
                            : palette.success,
                      ),
                    ),
                  ),
          ),
          if (report.tests.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'No tests defined. Use cel.test(name, fn) in a script.',
                style: TextStyle(color: palette.textMuted, fontSize: 12.5),
              ),
            ),
          for (final test in report.tests)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _TestBadge(test: test),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          test.name,
                          style: TextStyle(color: palette.text, fontSize: 13),
                        ),
                        if (test.error != null)
                          Text(
                            test.error!,
                            style: mono.copyWith(
                              color: palette.danger,
                              fontSize: 11.5,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    test.phase == ScriptPhase.pre ? 'PRE' : 'POST',
                    style: AppTheme.mono(size: 10, color: palette.textMuted),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          section('CONSOLE', null),
          if (report.logs.isEmpty)
            Text(
              'Nothing logged.',
              style: TextStyle(color: palette.textMuted, fontSize: 12.5),
            ),
          for (final log in report.logs)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 44,
                    child: Text(
                      log.phase == ScriptPhase.pre ? 'pre' : 'post',
                      style: AppTheme.mono(size: 11, color: palette.textMuted),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      log.message,
                      style: mono.copyWith(
                        color: switch (log.level) {
                          ScriptLogLevel.error => palette.danger,
                          ScriptLogLevel.warn => palette.warning,
                          ScriptLogLevel.info => palette.secondary,
                          ScriptLogLevel.log => palette.text,
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _TestBadge extends StatelessWidget {
  const _TestBadge({required this.test});

  final ScriptTest test;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final (label, color) = test.skipped
        ? ('SKIP', palette.textMuted)
        : test.passed!
        ? ('PASS', palette.success)
        : ('FAIL', palette.danger);
    return Container(
      width: 44,
      padding: const EdgeInsets.symmetric(vertical: 2),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Text(
        label,
        style: AppTheme.mono(size: 10, color: color, weight: FontWeight.w700),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.code, required this.reason});

  final int code;
  final String reason;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = switch (code) {
      >= 200 && < 300 => palette.success,
      >= 300 && < 400 => palette.secondary,
      >= 400 && < 500 => palette.warning,
      _ => palette.danger,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        border: Border.all(color: color.withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.25), blurRadius: 12),
        ],
      ),
      child: Text(
        '$code ${reason.toUpperCase()}'.trim(),
        style: AppTheme.mono(size: 12, color: color, weight: FontWeight.w700),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label.toUpperCase(),
          style: AppTheme.label(palette, color: palette.textMuted, size: 9.5),
        ),
        const SizedBox(width: 6),
        Text(value, style: AppTheme.mono(size: 12, color: palette.text)),
      ],
    );
  }
}
