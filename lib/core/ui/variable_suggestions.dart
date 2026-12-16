import 'dart:math' as math;

import 'package:celestial/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

class VariableScope extends InheritedWidget {
  const VariableScope({
    super.key,
    required this.variables,
    this.source,
    required super.child,
  });

  final Map<String, String> variables;
  final String? source;

  static VariableScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<VariableScope>();

  @override
  bool updateShouldNotify(VariableScope oldWidget) =>
      oldWidget.source != source || oldWidget.variables != variables;
}

class _Token {
  const _Token(this.start, this.query);

  final int start;
  final String query;
}

class VariableSuggestions extends StatefulWidget {
  const VariableSuggestions({
    super.key,
    required this.controller,
    required this.child,
    this.onChanged,
  });

  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final Widget child;

  @override
  State<VariableSuggestions> createState() => _VariableSuggestionsState();
}

class _VariableSuggestionsState extends State<VariableSuggestions> {
  static final _open = RegExp(r'\{\{\s*([\w.\-]*)$');
  static const _maxVisible = 8;
  static const _rowHeight = 34.0;
  static const _width = 320.0;

  final _portal = OverlayPortalController();
  final _link = LayerLink();
  final _scroll = ScrollController();

  bool _focused = false;
  int _highlight = 0;
  int? _dismissedAt;
  _Token? _token;
  List<MapEntry<String, String>> _matches = const [];
  Offset _caret = Offset.zero;
  VariableScope? _scope;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_refresh);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scope = VariableScope.maybeOf(context);
  }

  @override
  void didUpdateWidget(covariant VariableSuggestions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_refresh);
      widget.controller.addListener(_refresh);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_refresh);
    _scroll.dispose();
    super.dispose();
  }

  Map<String, String> get _variables => _scope?.variables ?? const {};

  _Token? _currentToken() {
    final value = widget.controller.value;
    final selection = value.selection;
    if (!selection.isValid || !selection.isCollapsed) return null;
    final before = value.text.substring(0, selection.baseOffset);
    final match = _open.firstMatch(before);
    if (match == null) return null;
    return _Token(match.start, match[1] ?? '');
  }

  void _refresh() {
    if (!mounted) return;
    final token = _focused && _scope != null ? _currentToken() : null;
    if (token == null || token.start == _dismissedAt) {
      if (token == null) _dismissedAt = null;
      _hide();
      return;
    }
    final query = token.query.toLowerCase();
    final entries = _variables.entries.toList();
    final matches =
        entries.where((e) => e.key.toLowerCase().contains(query)).toList()
          ..sort((a, b) {
            final ap = a.key.toLowerCase().startsWith(query) ? 0 : 1;
            final bp = b.key.toLowerCase().startsWith(query) ? 0 : 1;
            return ap != bp
                ? ap - bp
                : a.key.toLowerCase().compareTo(b.key.toLowerCase());
          });
    if (matches.isEmpty && entries.isNotEmpty) {
      _hide();
      return;
    }
    final changed =
        _token?.start != token.start || _token?.query != token.query;
    _token = token;
    _matches = matches;
    if (changed) _highlight = 0;
    _highlight = matches.isEmpty ? 0 : _highlight.clamp(0, matches.length - 1);
    _caret = _caretOffset();
    if (_portal.isShowing) {
      setState(() {});
    } else {
      _portal.show();
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_portal.isShowing) return;
      final caret = _caretOffset();
      if (caret != _caret) setState(() => _caret = caret);
    });
  }

  void _hide() {
    _token = null;
    if (_portal.isShowing) _portal.hide();
  }

  RenderEditable? _findEditable(RenderObject? node) {
    if (node == null) return null;
    if (node is RenderEditable) return node;
    RenderEditable? found;
    node.visitChildren((child) => found ??= _findEditable(child));
    return found;
  }

  Offset _caretOffset() {
    final box = context.findRenderObject() as RenderBox?;
    final editable = _findEditable(box);
    final selection = widget.controller.selection;
    if (box == null || editable == null || !box.hasSize || !selection.isValid) {
      return Offset(0, box?.size.height ?? 0);
    }
    final rect = editable.getLocalRectForCaret(
      TextPosition(offset: selection.baseOffset),
    );
    final global = editable.localToGlobal(rect.bottomLeft);
    final local = box.globalToLocal(global);
    final x = local.dx
        .clamp(0.0, math.max(0.0, box.size.width - 40))
        .toDouble();
    final y = local.dy.clamp(0.0, box.size.height) + 4;
    return Offset(x, y);
  }

  void _complete(String name) {
    final token = _token;
    if (token == null) return;
    final value = widget.controller.value;
    final cursor = value.selection.baseOffset;
    var end = cursor;
    final rest = value.text.substring(cursor);
    final closing = RegExp(r'^[\w.\-]*\s*\}\}').firstMatch(rest);
    if (closing != null) end += closing.end;
    final insert = '{{$name}}';
    final text = value.text.replaceRange(token.start, end, insert);
    final offset = token.start + insert.length;
    _dismissedAt = null;
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: offset),
    );
    _hide();
    widget.onChanged?.call(text);
  }

  void _move(int delta) {
    if (_matches.isEmpty) return;
    setState(() {
      _highlight = (_highlight + delta) % _matches.length;
      if (_highlight < 0) _highlight += _matches.length;
    });
    if (_scroll.hasClients) {
      final top = _highlight * _rowHeight;
      final viewport = _scroll.position.viewportDimension;
      if (top < _scroll.offset) {
        _scroll.jumpTo(top);
      } else if (top + _rowHeight > _scroll.offset + viewport) {
        _scroll.jumpTo(top + _rowHeight - viewport);
      }
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (!_portal.isShowing || _token == null) return KeyEventResult.ignored;
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      _move(1);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _move(-1);
    } else if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.tab) {
      if (_matches.isEmpty) return KeyEventResult.ignored;
      _complete(_matches[_highlight].key);
    } else if (key == LogicalKeyboardKey.escape) {
      _dismissedAt = _token?.start;
      _hide();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onKeyEvent: _onKey,
      onFocusChange: (focused) {
        _focused = focused;
        if (focused) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _refresh());
        } else {
          _dismissedAt = null;
          _hide();
        }
      },
      child: CompositedTransformTarget(
        link: _link,
        child: OverlayPortal(
          controller: _portal,
          overlayChildBuilder: _buildPopup,
          child: widget.child,
        ),
      ),
    );
  }

  Widget _buildPopup(BuildContext context) {
    final palette = context.palette;
    final empty = _matches.isEmpty;
    final height = empty
        ? _rowHeight + 30
        : math.min(_matches.length, _maxVisible) * _rowHeight + 30;
    final screen = MediaQuery.sizeOf(context);
    final box = this.context.findRenderObject() as RenderBox?;
    final origin = box != null && box.attached
        ? box.localToGlobal(_caret)
        : Offset.zero;
    final flipUp = origin.dy + height > screen.height - 8;
    final shiftX = math.min(0.0, screen.width - 8 - (origin.dx + _width));

    return Positioned(
      left: 0,
      top: 0,
      child: CompositedTransformFollower(
        link: _link,
        showWhenUnlinked: false,
        offset: Offset(
          _caret.dx + shiftX,
          flipUp ? _caret.dy - height - 28 : _caret.dy,
        ),
        child: TextFieldTapRegion(
          child: Material(
            type: MaterialType.transparency,
            child: Container(
              width: _width,
              height: height,
              decoration: BoxDecoration(
                color: palette.surfaceRaised.withValues(alpha: 0.98),
                border: Border.all(
                  color: palette.primary.withValues(alpha: 0.6),
                ),
                boxShadow: [
                  BoxShadow(
                    color: palette.primary.withValues(alpha: 0.18),
                    blurRadius: 18,
                  ),
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 12,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.centerLeft,
                    decoration: BoxDecoration(
                      border: Border(bottom: BorderSide(color: palette.border)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.data_object,
                          size: 13,
                          color: palette.secondary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _scope?.source == null
                                ? 'VARIABLES'
                                : 'VARIABLES · ${_scope!.source!.toUpperCase()}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.label(
                              palette,
                              color: palette.textMuted,
                              size: 9.5,
                            ),
                          ),
                        ),
                        Text(
                          '↑↓ · ↵ · esc',
                          style: AppTheme.mono(
                            size: 10,
                            color: palette.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: empty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'No variables — activate an environment first.',
                                style: TextStyle(
                                  color: palette.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          )
                        : ListView.builder(
                            controller: _scroll,
                            padding: EdgeInsets.zero,
                            itemExtent: _rowHeight,
                            itemCount: _matches.length,
                            itemBuilder: (_, index) => _SuggestionRow(
                              entry: _matches[index],
                              query: _token?.query ?? '',
                              highlighted: index == _highlight,
                              onHover: () {
                                if (_highlight != index) {
                                  setState(() => _highlight = index);
                                }
                              },
                              onTap: () => _complete(_matches[index].key),
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SuggestionRow extends StatelessWidget {
  const _SuggestionRow({
    required this.entry,
    required this.query,
    required this.highlighted,
    required this.onHover,
    required this.onTap,
  });

  final MapEntry<String, String> entry;
  final String query;
  final bool highlighted;
  final VoidCallback onHover;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final name = entry.key;
    final base = AppTheme.mono(size: 12.5, color: palette.text);
    final index = query.isEmpty
        ? -1
        : name.toLowerCase().indexOf(query.toLowerCase());

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onHover: (_) => onHover(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: highlighted
                ? palette.primary.withValues(alpha: 0.14)
                : Colors.transparent,
            border: Border(
              left: BorderSide(
                width: 2,
                color: highlighted ? palette.primary : Colors.transparent,
              ),
            ),
          ),
          child: Row(
            children: [
              Flexible(
                flex: 3,
                child: Text.rich(
                  TextSpan(
                    style: base,
                    children: index < 0
                        ? [TextSpan(text: name)]
                        : [
                            TextSpan(text: name.substring(0, index)),
                            TextSpan(
                              text: name.substring(index, index + query.length),
                              style: TextStyle(
                                color: palette.secondary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            TextSpan(
                              text: name.substring(index + query.length),
                            ),
                          ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: Text(
                  entry.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: AppTheme.mono(size: 11, color: palette.textMuted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
