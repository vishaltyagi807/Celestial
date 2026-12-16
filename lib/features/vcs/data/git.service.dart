import 'dart:convert';
import 'dart:io';

import 'package:celestial/features/vcs/domain/vcs_state.dart';
import 'package:path/path.dart' as p;

class GitResult {
  const GitResult(this.exitCode, this.stdout, this.stderr);

  final int exitCode;
  final String stdout;
  final String stderr;

  bool get ok => exitCode == 0;

  String get message {
    final error = stderr.trim();
    return error.isNotEmpty ? error : stdout.trim();
  }
}

class VcsException implements Exception {
  const VcsException(this.message);

  final String message;

  @override
  String toString() => message;
}

class GitService {
  static const _codec = Utf8Codec(allowMalformed: true);
  static const _environment = {
    'GIT_TERMINAL_PROMPT': '0',
    'GIT_OPTIONAL_LOCKS': '0',
    'LC_ALL': 'C',
  };

  Future<GitResult> run(String root, List<String> args) async {
    try {
      final result = await Process.run(
        'git',
        args,
        workingDirectory: root,
        environment: _environment,
        stdoutEncoding: _codec,
        stderrEncoding: _codec,
      );
      return GitResult(
        result.exitCode,
        result.stdout as String,
        result.stderr as String,
      );
    } on ProcessException catch (e) {
      return GitResult(127, '', 'Git is not available: ${e.message}');
    }
  }

  Future<VcsState> status(String root) async {
    final top = await run(root, ['rev-parse', '--show-toplevel']);
    if (!top.ok) return VcsState.notRepository;

    final status = await run(root, [
      'status',
      '--porcelain=v1',
      '--branch',
      '-z',
      '--untracked-files=all',
      '--',
      '.',
    ]);
    if (!status.ok) throw VcsException(status.message);

    final log = await run(root, [
      'log',
      '-n',
      '30',
      '--pretty=format:%h%x1f%s%x1f%an%x1f%ar',
    ]);

    return _parseStatus(
      status.stdout,
      topLevel: p.normalize(top.stdout.trim()),
      commits: log.ok ? _parseLog(log.stdout) : const [],
    );
  }

  Future<GitResult> init(String root) => run(root, ['init']);

  Future<GitResult> stage(String root, String path) =>
      run(root, ['add', '-A', '--', ':(top)$path']);

  Future<GitResult> stageAll(String root) =>
      run(root, ['add', '-A', '--', '.']);

  Future<GitResult> unstage(
    String root,
    String path, {
    required bool hasCommits,
  }) {
    return hasCommits
        ? run(root, ['restore', '--staged', '--', ':(top)$path'])
        : run(root, ['rm', '--cached', '-r', '-q', '--', ':(top)$path']);
  }

  Future<GitResult> discard(String root, GitChange change) {
    return change.kind == ChangeKind.untracked
        ? run(root, ['clean', '-f', '-q', '--', ':(top)${change.path}'])
        : run(root, ['restore', '--', ':(top)${change.path}']);
  }

  Future<GitResult> commit(String root, String message) =>
      run(root, ['commit', '-m', message]);

  Future<GitResult> pull(String root) => run(root, ['pull', '--ff-only']);

  Future<GitResult> push(String root, {required bool hasUpstream}) {
    return hasUpstream
        ? run(root, ['push'])
        : run(root, ['push', '-u', 'origin', 'HEAD']);
  }

  VcsState _parseStatus(
    String output, {
    required String topLevel,
    required List<GitCommit> commits,
  }) {
    var branch = '';
    String? upstream;
    var ahead = 0;
    var behind = 0;
    final staged = <GitChange>[];
    final changes = <GitChange>[];
    final entries = output.split('\x00');

    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      if (entry.isEmpty) continue;

      if (entry.startsWith('## ')) {
        var header = entry.substring(3);
        const unborn = ['No commits yet on ', 'Initial commit on '];
        final prefix = unborn.where(header.startsWith).firstOrNull;
        if (prefix != null) {
          branch = header.substring(prefix.length);
          continue;
        }
        final bracket = header.indexOf(' [');
        final tracking = bracket >= 0 ? header.substring(bracket) : '';
        if (bracket >= 0) header = header.substring(0, bracket);
        final dots = header.indexOf('...');
        if (dots >= 0) {
          branch = header.substring(0, dots);
          upstream = header.substring(dots + 3);
        } else {
          branch = header;
        }
        ahead = _count(tracking, 'ahead');
        behind = _count(tracking, 'behind');
        continue;
      }

      if (entry.length < 4) continue;
      final x = entry[0];
      final y = entry[1];
      final path = entry.substring(3);
      if (x == 'R' || x == 'C') i++;

      if (x == '?' && y == '?') {
        changes.add(
          GitChange(path: path, kind: ChangeKind.untracked, staged: false),
        );
        continue;
      }
      final conflicted =
          x == 'U' ||
          y == 'U' ||
          (x == 'A' && y == 'A') ||
          (x == 'D' && y == 'D');
      if (conflicted) {
        changes.add(
          GitChange(path: path, kind: ChangeKind.conflicted, staged: false),
        );
        continue;
      }
      if (x != ' ') {
        staged.add(GitChange(path: path, kind: _kind(x), staged: true));
      }
      if (y != ' ') {
        changes.add(GitChange(path: path, kind: _kind(y), staged: false));
      }
    }

    return VcsState(
      isRepository: true,
      topLevel: topLevel,
      branch: branch,
      upstream: upstream,
      ahead: ahead,
      behind: behind,
      staged: staged,
      changes: changes,
      commits: commits,
    );
  }

  int _count(String tracking, String label) {
    final match = RegExp('$label (\\d+)').firstMatch(tracking);
    return int.tryParse(match?.group(1) ?? '') ?? 0;
  }

  ChangeKind _kind(String code) => switch (code) {
    'A' => ChangeKind.added,
    'D' => ChangeKind.deleted,
    'R' || 'C' => ChangeKind.renamed,
    _ => ChangeKind.modified,
  };

  List<GitCommit> _parseLog(String output) {
    return [
      for (final line in const LineSplitter().convert(output))
        if (line.split('\x1f') case [
          final hash,
          final subject,
          final author,
          final date,
        ])
          GitCommit(
            hash: hash,
            subject: subject,
            author: author,
            relativeDate: date,
          ),
    ];
  }
}
