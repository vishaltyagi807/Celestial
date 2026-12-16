import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/theme/celestial_palette.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/features/terminal/application/terminal.controller.dart';
import 'package:celestial/features/terminal/domain/terminal_state.dart';
import 'package:celestial/features/vcs/application/vcs.controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class TerminalView extends ConsumerStatefulWidget {
  const TerminalView({super.key});

  @override
  ConsumerState<TerminalView> createState() => _TerminalViewState();
}

class _TerminalViewState extends ConsumerState<TerminalView> {
  static const _quickCommands = [
    ('status', 'git status'),
    ('log', 'git log --oneline --graph -n 25'),
    ('diff', 'git diff --stat'),
    ('branch', 'git branch -a'),
    ('fetch', 'git fetch --all --prune'),
    ('pull', 'git pull'),
    ('push', 'git push'),
  ];

  final _input = TextEditingController();
  final _scroll = ScrollController();
  late final FocusNode _focus = FocusNode(onKeyEvent: _onKey);
  int _historyIndex = -1;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final history = ref.read(terminalProvider).history;
    if (history.isEmpty) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      _historyIndex = _historyIndex < 0
          ? history.length - 1
          : (_historyIndex - 1).clamp(0, history.length - 1);
    } else if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      if (_historyIndex < 0) return KeyEventResult.handled;
      _historyIndex++;
      if (_historyIndex >= history.length) {
        _historyIndex = -1;
        _setInput('');
        return KeyEventResult.handled;
      }
    } else {
      return KeyEventResult.ignored;
    }
    _setInput(history[_historyIndex]);
    return KeyEventResult.handled;
  }

  void _setInput(String value) {
    _input.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  void _run(String command) {
    _historyIndex = -1;
    _input.clear();
    ref.read(terminalProvider.notifier).run(command);
    _focus.requestFocus();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final terminal = ref.watch(terminalProvider);
    final branch = ref.watch(vcsProvider).value?.branch ?? '';
    ref.listen(
      terminalProvider.select((s) => s.lines.length),
      (_, _) => _scrollToEnd(),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final (label, command) in _quickCommands) ...[
                        HudChip(
                          label: 'git $label',
                          mono: true,
                          onTap: terminal.running ? null : () => _run(command),
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              ),
              if (terminal.running)
                HudIconButton(
                  icon: Icons.stop_circle_outlined,
                  tooltip: 'Interrupt',
                  color: palette.danger,
                  active: true,
                  onPressed: ref.read(terminalProvider.notifier).interrupt,
                ),
              HudIconButton(
                icon: Icons.clear_all,
                tooltip: 'Clear',
                onPressed: ref.read(terminalProvider.notifier).clear,
              ),
            ],
          ),
        ),
        Expanded(
          child: GestureDetector(
            onTap: _focus.requestFocus,
            child: Container(
              color: palette.background.withValues(alpha: 0.6),
              child: SelectionArea(
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                  itemCount: terminal.lines.length,
                  itemBuilder: (_, index) =>
                      _TerminalLineView(line: terminal.lines[index]),
                ),
              ),
            ),
          ),
        ),
        Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: palette.background.withValues(alpha: 0.75),
            border: Border(top: BorderSide(color: palette.border)),
          ),
          child: Row(
            children: [
              if (branch.isNotEmpty) ...[
                Icon(Icons.call_split, size: 13, color: palette.secondary),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    branch,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.mono(size: 12, color: palette.secondary),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Text(
                '❯',
                style: AppTheme.mono(
                  size: 14,
                  color: terminal.running ? palette.textMuted : palette.primary,
                  weight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _input,
                  focusNode: _focus,
                  style: AppTheme.mono(size: 13, color: palette.text),
                  cursorColor: palette.primary,
                  decoration: InputDecoration.collapsed(
                    hintText: terminal.running
                        ? 'Running… (interrupt with the stop button)'
                        : 'git status, git commit -m "message", ...',
                    hintStyle: AppTheme.mono(
                      size: 12.5,
                      color: palette.textMuted.withValues(alpha: 0.6),
                    ),
                  ),
                  onSubmitted: _run,
                ),
              ),
              if (terminal.running)
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TerminalLineView extends StatelessWidget {
  const _TerminalLineView({required this.line});

  final TerminalLine line;

  static Color _color(LineKind kind, CelestialPalette palette) {
    return switch (kind) {
      LineKind.input => palette.primary,
      LineKind.output => palette.text,
      LineKind.stderr => palette.warning.withValues(alpha: 0.9),
      LineKind.error => palette.danger,
      LineKind.info => palette.secondary,
      LineKind.success => palette.success,
    };
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isInput = line.kind == LineKind.input;
    return Padding(
      padding: EdgeInsets.only(top: isInput ? 8 : 0, bottom: 1),
      child: Text(
        isInput ? '❯ ${line.text}' : line.text,
        style: AppTheme.mono(
          size: 12.5,
          color: _color(line.kind, palette),
          weight: isInput ? FontWeight.w700 : FontWeight.w400,
          height: 1.4,
        ),
      ),
    );
  }
}
