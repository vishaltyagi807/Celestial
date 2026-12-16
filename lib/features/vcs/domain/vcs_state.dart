enum ChangeKind {
  modified('M'),
  added('A'),
  deleted('D'),
  renamed('R'),
  untracked('U'),
  conflicted('!');

  const ChangeKind(this.letter);

  final String letter;
}

class GitChange {
  const GitChange({
    required this.path,
    required this.kind,
    required this.staged,
  });

  final String path;
  final ChangeKind kind;
  final bool staged;

  String get fileName => path.split('/').last;

  String get directory {
    final index = path.lastIndexOf('/');
    return index < 0 ? '' : path.substring(0, index);
  }
}

class GitCommit {
  const GitCommit({
    required this.hash,
    required this.subject,
    required this.author,
    required this.relativeDate,
  });

  final String hash;
  final String subject;
  final String author;
  final String relativeDate;
}

class VcsState {
  const VcsState({
    required this.isRepository,
    this.topLevel = '',
    this.branch = '',
    this.upstream,
    this.ahead = 0,
    this.behind = 0,
    this.staged = const [],
    this.changes = const [],
    this.commits = const [],
  });

  static const notRepository = VcsState(isRepository: false);

  final bool isRepository;
  final String topLevel;
  final String branch;
  final String? upstream;
  final int ahead;
  final int behind;
  final List<GitChange> staged;
  final List<GitChange> changes;
  final List<GitCommit> commits;

  bool get hasCommits => commits.isNotEmpty;
  bool get isClean => staged.isEmpty && changes.isEmpty;
  int get changeCount => staged.length + changes.length;
}
