enum LineKind { input, output, stderr, error, info, success }

class TerminalLine {
  const TerminalLine(this.text, this.kind);

  final String text;
  final LineKind kind;
}

class TerminalState {
  const TerminalState({
    this.lines = const [],
    this.running = false,
    this.history = const [],
  });

  final List<TerminalLine> lines;
  final bool running;
  final List<String> history;

  TerminalState copyWith({
    List<TerminalLine>? lines,
    bool? running,
    List<String>? history,
  }) {
    return TerminalState(
      lines: lines ?? this.lines,
      running: running ?? this.running,
      history: history ?? this.history,
    );
  }
}
