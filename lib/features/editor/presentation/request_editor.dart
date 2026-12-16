import 'dart:convert';
import 'dart:io';

import 'package:celestial/core/platform/native_files.dart';
import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/core/ui/hud_dialogs.dart';
import 'package:celestial/core/ui/hud_panel.dart';
import 'package:celestial/core/ui/hud_tab_bar.dart';
import 'package:celestial/core/ui/key_value_editor.dart';
import 'package:celestial/core/ui/variable_suggestions.dart';
import 'package:celestial/features/editor/application/editor.controller.dart';
import 'package:celestial/features/editor/presentation/auth_editor.dart';
import 'package:celestial/features/editor/presentation/editor.flows.dart';
import 'package:celestial/features/editor/presentation/scripts_editor.dart';
import 'package:celestial/features/editor/presentation/variable_text.controller.dart';
import 'package:celestial/features/http/application/response.controller.dart';
import 'package:celestial/features/http/data/http.service.dart';
import 'package:celestial/features/workspace/application/environment.providers.dart';
import 'package:celestial/features/workspace/application/workspace.controller.dart';
import 'package:celestial/features/workspace/domain/api_request.dart';
import 'package:celestial/features/workspace/presentation/method_label.dart';
import 'package:celestial/features/explorer/application/explorer.actions.dart';
import 'package:celestial/features/workspace/data/workspace.repository.dart';
import 'package:celestial/features/workspace/domain/workspace.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

class RequestEditor extends ConsumerStatefulWidget {
  const RequestEditor({super.key, required this.path});

  final String path;

  @override
  ConsumerState<RequestEditor> createState() => _RequestEditorState();
}

class _RequestEditorState extends ConsumerState<RequestEditor> {
  late final VariableTextController _url;
  late final TextEditingController _body;
  late final TextEditingController _docs;
  int _section = 0;

  @override
  void initState() {
    super.initState();
    final draft = ref.read(editorProvider).tab(widget.path)!.draft;
    _url = VariableTextController(text: draft.url);
    _body = TextEditingController(text: draft.body.content);
    _docs = TextEditingController(text: draft.description);
    if (draft.body.type != BodyType.none &&
        draft.params.isEmpty &&
        draft.headers.isEmpty) {
      _section = 3;
    }
    final runner = ref.read(scriptRunnerProvider);
    if (draft.scripts.runsPre) runner.warmUp(draft.scripts.pre);
    if (draft.scripts.runsPost) runner.warmUp(draft.scripts.post);
  }

  @override
  void dispose() {
    _url.dispose();
    _body.dispose();
    _docs.dispose();
    super.dispose();
  }

  void _update(ApiRequest Function(ApiRequest draft) change) =>
      ref.read(editorProvider.notifier).update(widget.path, change);

  void _beautify() {
    try {
      final pretty = const JsonEncoder.withIndent(
        '  ',
      ).convert(jsonDecode(_body.text));
      _body.text = pretty;
      _update((r) => r.copyWith(body: r.body.copyWith(content: pretty)));
    } on FormatException catch (error) {
      showToast(context, 'Invalid JSON: ${error.message}', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final tab = ref.watch(editorProvider.select((s) => s.tab(widget.path)));
    if (tab == null) return const SizedBox.shrink();
    final request = tab.draft;
    final root = ref.watch(workspaceRootProvider);
    final variables = ref.watch(environmentVariablesProvider);
    final sending =
        ref.watch(responseProvider.select((m) => m[widget.path]))
            is AsyncLoading;

    _url
      ..known = variables.keys.toSet()
      ..variableColor = palette.secondary
      ..missingColor = palette.danger;

    String count(int n) => n == 0 ? '' : '$n';

    final environment = ref.watch(activeEnvironmentProvider);

    return VariableScope(
      variables: variables,
      source: environment?.name,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Breadcrumb(
              path: widget.path,
              root: root,
              dirty: tab.isDirty,
              onSave: () => saveRequestFlow(context, ref, widget.path),
              onRename: (name) => _rename(name),
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, box) =>
                  _buildRequestLine(request, sending, box.maxWidth),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: HudTabBar(
                  index: _section,
                  onChanged: (index) => setState(() => _section = index),
                  tabs: [
                    HudTab(
                      'Params',
                      badge: _badge(count(request.params.length)),
                    ),
                    HudTab(
                      'Headers',
                      badge: _badge(count(request.headers.length)),
                    ),
                    HudTab(
                      'Auth',
                      badge: request.auth.isEnabled
                          ? request.auth.type.shortLabel
                          : null,
                    ),
                    HudTab(
                      'Body',
                      badge: request.body.type == BodyType.none
                          ? null
                          : request.body.badge,
                    ),
                    HudTab(
                      'Scripts',
                      badge: request.scripts.isEmpty
                          ? null
                          : request.scripts.activeCount == 0
                          ? 'off'
                          : '${request.scripts.activeCount}',
                    ),
                    const HudTab('Docs'),
                  ],
                ),
              ),
            ),
            Divider(height: 1, color: palette.border),
            Expanded(child: _buildSection(request)),
          ],
        ),
      ),
    );
  }

  String? _badge(String value) => value.isEmpty ? null : value;

  Widget _buildRequestLine(ApiRequest request, bool sending, double width) {
    final palette = context.palette;
    final stacked = width < 320;
    final compact = width < 480;

    final method = _MethodPicker(
      method: request.method,
      width: stacked ? null : (compact ? 84 : 104),
      compact: compact,
      onSelected: (method) => _update((r) => r.copyWith(method: method)),
    );
    final url = VariableSuggestions(
      controller: _url,
      onChanged: (value) => _update((r) => r.copyWith(url: value)),
      child: TextField(
        controller: _url,
        style: AppTheme.mono(size: 13, color: palette.text),
        decoration: const InputDecoration(
          hintText: 'https://api.example.com/v1/{{resource}}',
        ),
        onChanged: (value) => _update((r) => r.copyWith(url: value)),
        onSubmitted: (_) => sendRequestFlow(ref, widget.path),
      ),
    );
    final showLabel = stacked || !compact;
    final action = sending
        ? NeonButton(
            label: showLabel ? 'Abort' : '',
            icon: Icons.stop_rounded,
            color: palette.danger,
            outlined: true,
            expand: stacked,
            tooltip: 'Abort',
            onPressed: () =>
                ref.read(responseProvider.notifier).cancel(widget.path),
          )
        : NeonButton(
            label: showLabel ? 'Send' : '',
            icon: Icons.send_rounded,
            expand: stacked,
            tooltip: 'Send (Ctrl + Enter)',
            onPressed: () => sendRequestFlow(ref, widget.path),
          );

    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          method,
          const SizedBox(height: 6),
          url,
          const SizedBox(height: 6),
          action,
        ],
      );
    }
    return Row(
      children: [
        method,
        const SizedBox(width: 8),
        Expanded(child: url),
        const SizedBox(width: 8),
        action,
      ],
    );
  }

  Widget _buildSection(ApiRequest request) {
    final palette = context.palette;
    switch (_section) {
      case 0:
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: KeyValueEditor(
            key: const ValueKey('params'),
            items: request.params,
            keyHint: 'Parameter',
            onChanged: (items) => _update((r) => r.copyWith(params: items)),
          ),
        );
      case 1:
        return SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: KeyValueEditor(
            key: const ValueKey('headers'),
            items: request.headers,
            keyHint: 'Header',
            onChanged: (items) => _update((r) => r.copyWith(headers: items)),
          ),
        );
      case 2:
        return AuthEditor(
          key: const ValueKey('auth'),
          auth: request.auth,
          onChanged: (auth) => _update((r) => r.copyWith(auth: auth)),
        );
      case 3:
        return _buildBody(request);
      case 4:
        return ScriptsEditor(
          key: const ValueKey('scripts'),
          scripts: request.scripts,
          onChanged: (scripts) => _update((r) => r.copyWith(scripts: scripts)),
        );
      default:
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: TextField(
            controller: _docs,
            expands: true,
            maxLines: null,
            textAlignVertical: TextAlignVertical.top,
            style: TextStyle(color: palette.text, fontSize: 13.5, height: 1.5),
            decoration: const InputDecoration(
              hintText:
                  'Describe what this request does. Stored inside the request file.',
            ),
            onChanged: (value) =>
                _update((r) => r.copyWith(description: value)),
          ),
        );
    }
  }

  Future<bool> _rename(String name) async {
    final clean = name.trim();
    if (clean.isEmpty) return false;
    final current = WorkspaceRepository.requestNameOf(widget.path);
    if (clean == current) return true;
    try {
      await ref
          .read(explorerActionsProvider)
          .rename(
            RequestNode(
              name: current,
              path: widget.path,
              method:
                  ref.read(editorProvider).tab(widget.path)?.draft.method ??
                  HttpMethod.get,
            ),
            clean,
          );
      return true;
    } catch (error) {
      if (mounted) showToast(context, 'Rename failed: $error', error: true);
      return false;
    }
  }

  Future<String?> _pickFile(String title) async {
    final files = await ref.read(nativeFilesProvider).pickFiles(title: title);
    return files.firstOrNull;
  }

  Widget _buildBody(ApiRequest request) {
    final palette = context.palette;
    final body = request.body;
    void setBody(RequestBody Function(RequestBody body) change) =>
        _update((r) => r.copyWith(body: change(r.body)));

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final type in BodyType.values)
                HudChip(
                  label: type.label,
                  selected: body.type == type,
                  onTap: () => setBody((b) => b.copyWith(type: type)),
                ),
            ],
          ),
          if (body.type == BodyType.raw) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final language in RawLanguage.values)
                        HudChip(
                          label: language.label,
                          mono: true,
                          selected: body.language == language,
                          onTap: () =>
                              setBody((b) => b.copyWith(language: language)),
                        ),
                    ],
                  ),
                ),
                if (body.language == RawLanguage.json)
                  HudChip(
                    label: 'Beautify',
                    icon: Icons.auto_fix_high,
                    onTap: _beautify,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Expanded(
            child: switch (body.type) {
              BodyType.none => const EmptyHint(
                icon: Icons.block,
                title: 'No body',
                message: 'This request is sent without a body.',
              ),
              BodyType.formData => SingleChildScrollView(
                child: KeyValueEditor(
                  key: const ValueKey('multipart'),
                  items: body.multipart,
                  keyHint: 'Field',
                  onPickFile: () => _pickFile('Select file to upload'),
                  onChanged: (items) =>
                      setBody((b) => b.copyWith(multipart: items)),
                ),
              ),
              BodyType.urlencoded => SingleChildScrollView(
                child: KeyValueEditor(
                  key: const ValueKey('form'),
                  items: body.form,
                  keyHint: 'Field',
                  onChanged: (items) => setBody((b) => b.copyWith(form: items)),
                ),
              ),
              BodyType.binary => _BinaryBody(
                path: body.file,
                onPick: () async {
                  final path = await _pickFile('Select binary body file');
                  if (path != null) setBody((b) => b.copyWith(file: path));
                },
                onClear: () => setBody((b) => b.copyWith(file: '')),
              ),
              BodyType.raw => VariableSuggestions(
                controller: _body,
                onChanged: (value) =>
                    setBody((b) => b.copyWith(content: value)),
                child: TextField(
                  controller: _body,
                  expands: true,
                  maxLines: null,
                  textAlignVertical: TextAlignVertical.top,
                  style: AppTheme.mono(
                    size: 12.5,
                    color: palette.text,
                    height: 1.45,
                  ),
                  decoration: InputDecoration(
                    hintText: switch (body.language) {
                      RawLanguage.json => '{\n  "key": "{{variable}}"\n}',
                      RawLanguage.javascript =>
                        'const payload = { id: "{{id}}" };',
                      RawLanguage.text => 'Raw text body',
                      RawLanguage.html =>
                        '<!doctype html>\n<html>\n  <body>{{name}}</body>\n</html>',
                      RawLanguage.xml =>
                        '<?xml version="1.0"?>\n<root>\n  <id>{{id}}</id>\n</root>',
                    },
                  ),
                  onChanged: (value) =>
                      setBody((b) => b.copyWith(content: value)),
                ),
              ),
            },
          ),
        ],
      ),
    );
  }
}

class _BinaryBody extends StatelessWidget {
  const _BinaryBody({
    required this.path,
    required this.onPick,
    required this.onClear,
  });

  final String path;
  final VoidCallback onPick;
  final VoidCallback onClear;

  static String _size(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final file = path.isEmpty ? null : File(path);
    final exists = file != null && file.existsSync();
    final size = exists ? _size(file.lengthSync()) : null;

    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: palette.surface.withValues(alpha: 0.4),
          border: Border.all(
            color: path.isEmpty
                ? palette.border
                : exists
                ? palette.primary.withValues(alpha: 0.5)
                : palette.danger.withValues(alpha: 0.6),
          ),
        ),
        child: path.isEmpty
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.upload_file, size: 30, color: palette.textMuted),
                  const SizedBox(height: 8),
                  Text(
                    'Send a file as the raw request body.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: palette.textMuted, fontSize: 12.5),
                  ),
                  const SizedBox(height: 12),
                  NeonButton(
                    label: 'Select file',
                    icon: Icons.folder_open_outlined,
                    outlined: true,
                    compact: true,
                    onPressed: onPick,
                  ),
                ],
              )
            : Row(
                children: [
                  Icon(
                    exists
                        ? Icons.insert_drive_file_outlined
                        : Icons.error_outline,
                    size: 26,
                    color: exists ? palette.secondary : palette.danger,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          path.split(RegExp(r'[\\/]')).last,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.text,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          exists
                              ? '$size · ${HttpService.mimeTypeFor(path)}'
                              : 'File not found',
                          style: AppTheme.mono(
                            size: 11,
                            color: exists ? palette.textMuted : palette.danger,
                          ),
                        ),
                        Text(
                          path,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.mono(
                            size: 10.5,
                            color: palette.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  HudIconButton(
                    icon: Icons.swap_horiz,
                    tooltip: 'Change file',
                    onPressed: onPick,
                  ),
                  HudIconButton(
                    icon: Icons.close,
                    tooltip: 'Remove file',
                    color: palette.danger,
                    onPressed: onClear,
                  ),
                ],
              ),
      ),
    );
  }
}

class _Breadcrumb extends StatelessWidget {
  const _Breadcrumb({
    required this.path,
    required this.root,
    required this.dirty,
    required this.onSave,
    required this.onRename,
  });

  final String path;
  final String? root;
  final bool dirty;
  final VoidCallback onSave;
  final Future<bool> Function(String name) onRename;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final relative = root == null ? path : p.relative(path, from: root);
    final parts = p.split(relative);
    final name = WorkspaceRepository.requestNameOf(path);
    final folders = parts.length > 1 ? parts.sublist(0, parts.length - 1) : [];
    final style = AppTheme.mono(size: 11.5, color: palette.textMuted);
    return LayoutBuilder(
      builder: (context, box) => Row(
        children: [
          Icon(Icons.description_outlined, size: 13, color: palette.textMuted),
          const SizedBox(width: 6),
          Expanded(
            child: Row(
              children: [
                if (folders.isNotEmpty)
                  Flexible(
                    child: Text(
                      '${folders.join('  ›  ')}  ›  ',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: style,
                    ),
                  ),
                Flexible(
                  flex: 2,
                  child: _InlineName(
                    key: ValueKey(path),
                    name: name,
                    style: style.copyWith(color: palette.text),
                    onRename: onRename,
                  ),
                ),
              ],
            ),
          ),
          if (dirty) ...[
            const SizedBox(width: 8),
            GlowDot(color: palette.warning, size: 6),
            if (box.maxWidth >= 260) ...[
              const SizedBox(width: 6),
              Text(
                'UNSAVED',
                maxLines: 1,
                softWrap: false,
                style: AppTheme.label(
                  palette,
                  color: palette.warning,
                  size: 9.5,
                ),
              ),
            ],
            const SizedBox(width: 6),
          ],
          HudIconButton(
            icon: Icons.save_outlined,
            tooltip: 'Save (Ctrl+S)',
            active: dirty,
            onPressed: dirty ? onSave : null,
          ),
        ],
      ),
    );
  }
}

class _InlineName extends StatefulWidget {
  const _InlineName({
    super.key,
    required this.name,
    required this.style,
    required this.onRename,
  });

  final String name;
  final TextStyle style;
  final Future<bool> Function(String name) onRename;

  @override
  State<_InlineName> createState() => _InlineNameState();
}

class _InlineNameState extends State<_InlineName> {
  final _controller = TextEditingController();
  final _focus = FocusNode();
  bool _editing = false;
  bool _hover = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _editing) _commit();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _start() {
    _controller.text = widget.name;
    _controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.name.length,
    );
    setState(() => _editing = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  void _cancel() {
    if (!_editing) return;
    setState(() => _editing = false);
  }

  Future<void> _commit() async {
    if (_busy || !_editing) return;
    final value = _controller.text.trim();
    if (value.isEmpty || value == widget.name) {
      _cancel();
      return;
    }
    _busy = true;
    final ok = await widget.onRename(value);
    _busy = false;
    if (!mounted) return;
    if (ok) {
      setState(() => _editing = false);
    } else {
      _focus.requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    if (_editing) {
      return IntrinsicWidth(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 80),
          child: CallbackShortcuts(
            bindings: {
              const SingleActivator(LogicalKeyboardKey.escape): _cancel,
            },
            child: TextField(
              controller: _controller,
              focusNode: _focus,
              style: widget.style,
              cursorHeight: 14,
              onSubmitted: (_) => _commit(),
              inputFormatters: [
                FilteringTextInputFormatter.deny(RegExp(r'[<>:"/\\|?*]')),
              ],
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 5,
                ),
                filled: true,
                fillColor: palette.primary.withValues(alpha: 0.06),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: palette.primary),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.zero,
                  borderSide: BorderSide(color: palette.primary),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Tooltip(
      message: 'Click to rename',
      waitDuration: const Duration(milliseconds: 600),
      child: MouseRegion(
        cursor: SystemMouseCursors.text,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: _start,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            decoration: BoxDecoration(
              color: _hover ? palette.primary.withValues(alpha: 0.08) : null,
              border: Border(
                bottom: BorderSide(
                  color: _hover
                      ? palette.primary.withValues(alpha: 0.7)
                      : Colors.transparent,
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    widget.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: widget.style,
                  ),
                ),
                if (_hover) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.edit_outlined, size: 11, color: palette.primary),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MethodPicker extends StatelessWidget {
  const _MethodPicker({
    required this.method,
    required this.onSelected,
    this.width = 104,
    this.compact = false,
  });

  final HttpMethod method;
  final ValueChanged<HttpMethod> onSelected;
  final double? width;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final color = methodColor(method, palette);
    return PopupMenuButton<HttpMethod>(
      tooltip: 'HTTP method',
      onSelected: onSelected,
      position: PopupMenuPosition.under,
      itemBuilder: (_) => [
        for (final m in HttpMethod.values)
          PopupMenuItem(
            value: m,
            height: 32,
            child: MethodLabel(m, width: 70, fontSize: 12, short: false),
          ),
      ],
      child: Container(
        height: 38,
        width: width,
        padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          border: Border.all(color: color.withValues(alpha: 0.55)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                compact ? method.shortLabel : method.label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
                style: AppTheme.mono(
                  size: 12.5,
                  color: color,
                  weight: FontWeight.w700,
                ),
              ),
            ),
            Icon(Icons.expand_more, size: 16, color: color),
          ],
        ),
      ),
    );
  }
}
