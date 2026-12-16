import 'package:celestial/core/models/key_value.dart';
import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/core/ui/variable_suggestions.dart';
import 'package:flutter/material.dart';

class KeyValueEditor extends StatefulWidget {
  const KeyValueEditor({
    super.key,
    required this.items,
    required this.onChanged,
    this.keyHint = 'Key',
    this.valueHint = 'Value',
    this.onPickFile,
  });

  final List<KeyValue> items;
  final ValueChanged<List<KeyValue>> onChanged;
  final String keyHint;
  final String valueHint;
  final Future<String?> Function()? onPickFile;

  @override
  State<KeyValueEditor> createState() => _KeyValueEditorState();
}

class _Row {
  _Row(KeyValue kv)
    : key = TextEditingController(text: kv.key),
      value = TextEditingController(text: kv.value),
      enabled = kv.enabled,
      isFile = kv.isFile;

  final TextEditingController key;
  final TextEditingController value;
  bool enabled;
  bool isFile;

  bool get isBlank => key.text.isEmpty && value.text.isEmpty;

  KeyValue toKeyValue() => KeyValue(
    key: key.text,
    value: value.text,
    enabled: enabled,
    isFile: isFile,
  );

  void dispose() {
    key.dispose();
    value.dispose();
  }
}

class _KeyValueEditorState extends State<KeyValueEditor> {
  final List<_Row> _rows = [];

  @override
  void initState() {
    super.initState();
    _reset(widget.items);
  }

  @override
  void didUpdateWidget(covariant KeyValueEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!KeyValue.listEquals(_current, widget.items)) _reset(widget.items);
  }

  @override
  void dispose() {
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  List<KeyValue> get _current =>
      _rows.where((r) => !r.isBlank).map((r) => r.toKeyValue()).toList();

  void _reset(List<KeyValue> items) {
    final old = [..._rows];
    _rows
      ..clear()
      ..addAll(items.map(_Row.new))
      ..add(_Row(const KeyValue()));
    _disposeLater(old);
  }

  void _disposeLater(List<_Row> rows) {
    if (rows.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final row in rows) {
        row.dispose();
      }
    });
  }

  void _changed() {
    if (_rows.isEmpty || !_rows.last.isBlank) _rows.add(_Row(const KeyValue()));
    setState(() {});
    widget.onChanged(_current);
  }

  void _remove(_Row row) {
    _rows.remove(row);
    _disposeLater([row]);
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 30, bottom: 6, right: 30),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.keyHint.toUpperCase(),
                  style: AppTheme.label(p, color: p.textMuted, size: 9.5),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.valueHint.toUpperCase(),
                  style: AppTheme.label(p, color: p.textMuted, size: 9.5),
                ),
              ),
            ],
          ),
        ),
        for (final row in _rows)
          Padding(
            key: ObjectKey(row),
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                _Toggle(
                  value: row.enabled,
                  visible: !row.isBlank,
                  onChanged: () {
                    row.enabled = !row.enabled;
                    _changed();
                  },
                ),
                const SizedBox(width: 8),
                Expanded(child: _field(row.key, widget.keyHint, row.enabled)),
                if (widget.onPickFile != null) ...[
                  const SizedBox(width: 4),
                  HudIconButton(
                    icon: row.isFile ? Icons.attach_file : Icons.text_fields,
                    size: 15,
                    tooltip: row.isFile
                        ? 'File field — switch to text'
                        : 'Text field — switch to file',
                    active: row.isFile,
                    onPressed: () {
                      row.isFile = !row.isFile;
                      row.value.clear();
                      _changed();
                    },
                  ),
                  const SizedBox(width: 4),
                ] else
                  const SizedBox(width: 8),
                Expanded(
                  child: row.isFile && widget.onPickFile != null
                      ? _FileCell(
                          path: row.value.text,
                          enabled: row.enabled,
                          onPick: () async {
                            final path = await widget.onPickFile!();
                            if (path == null || !mounted) return;
                            row.value.text = path;
                            _changed();
                          },
                        )
                      : _field(row.value, widget.valueHint, row.enabled),
                ),
                const SizedBox(width: 4),
                SizedBox(
                  width: 26,
                  child: row.isBlank
                      ? null
                      : HudIconButton(
                          icon: Icons.close,
                          size: 14,
                          tooltip: 'Remove',
                          color: p.danger,
                          onPressed: () => _remove(row),
                        ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _field(TextEditingController controller, String hint, bool enabled) {
    return VariableSuggestions(
      controller: controller,
      onChanged: (_) => _changed(),
      child: _textField(controller, hint, enabled),
    );
  }

  Widget _textField(
    TextEditingController controller,
    String hint,
    bool enabled,
  ) {
    final p = context.palette;
    return TextField(
      controller: controller,
      onChanged: (_) => _changed(),
      style: AppTheme.mono(
        size: 12.5,
        color: enabled ? p.text : p.textMuted.withValues(alpha: 0.6),
      ),
      decoration: InputDecoration(
        hintText: hint,
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      ),
    );
  }
}

class _FileCell extends StatefulWidget {
  const _FileCell({
    required this.path,
    required this.enabled,
    required this.onPick,
  });

  final String path;
  final bool enabled;
  final VoidCallback onPick;

  @override
  State<_FileCell> createState() => _FileCellState();
}

class _FileCellState extends State<_FileCell> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final empty = widget.path.isEmpty;
    final name = empty
        ? 'Choose file…'
        : widget.path.split(RegExp(r'[\\/]')).last;
    return Tooltip(
      message: empty ? 'Select a file to upload' : widget.path,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onPick,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 100),
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: _hover
                  ? p.primary.withValues(alpha: 0.08)
                  : p.surface.withValues(alpha: 0.5),
              border: Border.all(
                color: _hover ? p.primary.withValues(alpha: 0.6) : p.border,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  empty ? Icons.upload_file : Icons.insert_drive_file_outlined,
                  size: 15,
                  color: empty ? p.textMuted : p.secondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.mono(
                      size: 12.5,
                      color: !widget.enabled || empty ? p.textMuted : p.text,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.value,
    required this.visible,
    required this.onChanged,
  });

  final bool value;
  final bool visible;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Opacity(
      opacity: visible ? 1 : 0.25,
      child: MouseRegion(
        cursor: visible ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          onTap: visible ? onChanged : null,
          child: Tooltip(
            message: value ? 'Enabled' : 'Disabled',
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                color: value
                    ? p.primary.withValues(alpha: 0.2)
                    : Colors.transparent,
                border: Border.all(color: value ? p.primary : p.border),
              ),
              child: value
                  ? Icon(Icons.check, size: 12, color: p.primary)
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}
