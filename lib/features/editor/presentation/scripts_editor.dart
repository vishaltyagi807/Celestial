import 'dart:async';

import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/features/http/application/response.controller.dart';
import 'package:celestial/features/scripting/domain/script_report.dart';
import 'package:celestial/features/workspace/domain/api_request.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class _Snippet {
  const _Snippet(this.label, this.code, {this.phase});

  final String label;
  final String code;
  final ScriptPhase? phase;
}

const _snippets = [
  _Snippet(
    'Test: status code is 200',
    "cel.test('Status is 200', () {\n  expect(cel.response.code).toBe(200);\n});\n",
    phase: ScriptPhase.post,
  ),
  _Snippet(
    'Test: response time below 500ms',
    "cel.test('Fast response', () {\n  expect(cel.response.time).toBeLessThan(500);\n});\n",
    phase: ScriptPhase.post,
  ),
  _Snippet(
    'Test: JSON body has key',
    "cel.test('Body has id', () {\n  expect(cel.response.json()).toHaveKey('id');\n});\n",
    phase: ScriptPhase.post,
  ),
  _Snippet(
    'Test: JSON value equals',
    "cel.test('Name is correct', () {\n  final data = cel.response.json();\n  expect(data['name']).toBe('Celestial');\n});\n",
    phase: ScriptPhase.post,
  ),
  _Snippet(
    'Save JSON value to environment',
    "final data = cel.response.json();\ncel.environment.set('token', data['token']);\n",
    phase: ScriptPhase.post,
  ),
  _Snippet(
    'Set environment variable',
    "cel.environment.set('name', 'value');\n",
  ),
  _Snippet(
    'Set run variable',
    "cel.variables.set('requestId', cel.crypto.uuid());\n",
  ),
  _Snippet(
    'Add / replace request header',
    "cel.request.headers.upsert('X-Request-Time', DateTime.now().toUtc().toIso8601String());\n",
    phase: ScriptPhase.pre,
  ),
  _Snippet(
    'Add timestamp variable',
    "cel.variables.set('timestamp', DateTime.now().millisecondsSinceEpoch);\n",
    phase: ScriptPhase.pre,
  ),
  _Snippet(
    'HMAC-SHA256 signature header',
    "final secret = cel.environment.get('secret') ?? '';\nfinal signature = cel.crypto.hmacSha256(secret, cel.request.body);\ncel.request.headers.upsert('X-Signature', signature);\n",
    phase: ScriptPhase.pre,
  ),
  _Snippet(
    'Modify JSON body',
    "final body = cel.request.json() as Map;\nbody['sentAt'] = DateTime.now().toIso8601String();\ncel.request.setJson(body);\n",
    phase: ScriptPhase.pre,
  ),
  _Snippet(
    'Send another request',
    "final res = await cel.sendRequest('{{baseUrl}}/get', method: 'GET');\ncel.log('\${res.code} \${res.text()}');\n",
  ),
  _Snippet('Log a value', "print(cel.variables.toMap());\n"),
];

class ScriptsEditor extends ConsumerStatefulWidget {
  const ScriptsEditor({
    super.key,
    required this.scripts,
    required this.onChanged,
  });

  final RequestScripts scripts;
  final ValueChanged<RequestScripts> onChanged;

  @override
  ConsumerState<ScriptsEditor> createState() => _ScriptsEditorState();
}

class _ScriptsEditorState extends ConsumerState<ScriptsEditor> {
  static ScriptPhase _lastPhase = ScriptPhase.pre;

  late final TextEditingController _pre = TextEditingController(
    text: widget.scripts.pre,
  );
  late final TextEditingController _post = TextEditingController(
    text: widget.scripts.post,
  );
  ScriptPhase _phase = _lastPhase;

  TextEditingController get _active => _phase == ScriptPhase.pre ? _pre : _post;

  @override
  void dispose() {
    _warmUp?.cancel();
    _pre.dispose();
    _post.dispose();
    super.dispose();
  }

  Timer? _warmUp;

  void _emit() {
    widget.onChanged(widget.scripts.copyWith(pre: _pre.text, post: _post.text));
    _warmUp?.cancel();
    final script = _active.text;
    _warmUp = Timer(const Duration(milliseconds: 900), () {
      if (mounted) ref.read(scriptRunnerProvider).warmUp(script);
    });
  }

  bool _enabled(ScriptPhase phase) => phase == ScriptPhase.pre
      ? widget.scripts.preEnabled
      : widget.scripts.postEnabled;

  void _toggle(ScriptPhase phase) => widget.onChanged(
    phase == ScriptPhase.pre
        ? widget.scripts.copyWith(
            pre: _pre.text,
            post: _post.text,
            preEnabled: !widget.scripts.preEnabled,
          )
        : widget.scripts.copyWith(
            pre: _pre.text,
            post: _post.text,
            postEnabled: !widget.scripts.postEnabled,
          ),
  );

  void _insert(String text) {
    final controller = _active;
    final value = controller.value;
    final selection = value.selection.isValid
        ? value.selection
        : TextSelection.collapsed(offset: value.text.length);
    final before = value.text.substring(0, selection.start);
    final prefix = before.isEmpty || before.endsWith('\n') ? '' : '\n';
    final inserted = '$prefix$text';
    controller.value = TextEditingValue(
      text: value.text.replaceRange(selection.start, selection.end, inserted),
      selection: TextSelection.collapsed(
        offset: selection.start + inserted.length,
      ),
    );
    _emit();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.tab &&
        !HardwareKeyboard.instance.isShiftPressed) {
      final value = _active.value;
      if (!value.selection.isValid) return KeyEventResult.ignored;
      final selection = value.selection;
      _active.value = TextEditingValue(
        text: value.text.replaceRange(selection.start, selection.end, '  '),
        selection: TextSelection.collapsed(offset: selection.start + 2),
      );
      _emit();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final hasScript = {
      ScriptPhase.pre: widget.scripts.hasPre,
      ScriptPhase.post: widget.scripts.hasPost,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final phase in ScriptPhase.values)
                      HudChip(
                        label: phase.label,
                        selected: _phase == phase,
                        leading: hasScript[phase]!
                            ? GlowDot(
                                color: _enabled(phase)
                                    ? palette.success
                                    : palette.textMuted,
                                size: 6,
                              )
                            : null,
                        onTap: () => setState(() {
                          _phase = phase;
                          _lastPhase = phase;
                        }),
                      ),
                  ],
                ),
              ),
              Tooltip(
                message: _enabled(_phase)
                    ? 'Disable ${_phase.label.toLowerCase()} script'
                    : 'Enable ${_phase.label.toLowerCase()} script',
                child: HudChip(
                  label: _enabled(_phase) ? 'Enabled' : 'Disabled',
                  icon: _enabled(_phase)
                      ? Icons.toggle_on
                      : Icons.toggle_off_outlined,
                  selected: _enabled(_phase),
                  color: _enabled(_phase) ? palette.success : palette.textMuted,
                  onTap: () => _toggle(_phase),
                ),
              ),
              const SizedBox(width: 6),
              PopupMenuButton<_Snippet>(
                tooltip: 'Insert snippet',
                position: PopupMenuPosition.under,
                onSelected: (snippet) => _insert(snippet.code),
                itemBuilder: (_) => [
                  for (final snippet in _snippets)
                    if (snippet.phase == null || snippet.phase == _phase)
                      PopupMenuItem(
                        value: snippet,
                        height: 32,
                        child: Text(
                          snippet.label,
                          style: TextStyle(color: palette.text, fontSize: 13),
                        ),
                      ),
                ],
                child: const IgnorePointer(
                  child: HudChip(label: 'Snippets', icon: Icons.code),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _phase == ScriptPhase.pre
                ? 'Runs before the request is sent. Modify cel.request, set variables or environment values.'
                : 'Runs after the response arrives. Use cel.response, cel.test() and cel.expect() to verify it.',
            style: TextStyle(color: palette.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          if (!_enabled(_phase))
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: palette.warning.withValues(alpha: 0.08),
                border: Border.all(
                  color: palette.warning.withValues(alpha: 0.45),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.pause_circle_outline,
                    size: 14,
                    color: palette.warning,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'This script is disabled and will be skipped when the request is sent.',
                      style: TextStyle(color: palette.warning, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: Opacity(
              opacity: _enabled(_phase) ? 1 : 0.55,
              child: Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: _onKey,
                child: TextField(
                  key: ValueKey(_phase),
                  controller: _active,
                  expands: true,
                  maxLines: null,
                  textAlignVertical: TextAlignVertical.top,
                  style: AppTheme.mono(
                    size: 12.5,
                    color: palette.text,
                    height: 1.5,
                  ),
                  decoration: InputDecoration(
                    hintText: _phase == ScriptPhase.pre
                        ? "cel.variables.set('timestamp', DateTime.now().millisecondsSinceEpoch);\ncel.request.headers.upsert('X-Trace', cel.crypto.uuid());"
                        : "cel.test('Status is 200', () {\n  expect(cel.response.code).toBe(200);\n});\ncel.environment.set('token', cel.response.json()['token']);",
                  ),
                  onChanged: (_) => _emit(),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.code, size: 12, color: palette.textMuted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Dart · runs inside Celestial · cel API · expect() · await supported',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.mono(size: 10.5, color: palette.textMuted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
