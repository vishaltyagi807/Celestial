import 'package:celestial/features/vcs/data/git.service.dart';
import 'package:celestial/features/vcs/domain/vcs_state.dart';
import 'package:celestial/features/workspace/application/workspace.controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final gitServiceProvider = Provider<GitService>((ref) => GitService());

final vcsBusyProvider = NotifierProvider<VcsBusyController, bool>(
  VcsBusyController.new,
);

class VcsBusyController extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

final vcsProvider = AsyncNotifierProvider<VcsController, VcsState?>(
  VcsController.new,
);

class VcsController extends AsyncNotifier<VcsState?> {
  GitService get _git => ref.read(gitServiceProvider);

  @override
  Future<VcsState?> build() async {
    final root = ref.watch(workspaceRootProvider);
    ref.listen(workspaceChangeTickProvider, (_, _) => refresh());
    if (root == null) return null;
    return _git.status(root);
  }

  Future<void> refresh() async {
    final root = ref.read(workspaceRootProvider);
    if (root == null) return;
    final next = await AsyncValue.guard<VcsState?>(() => _git.status(root));
    if (ref.mounted && ref.read(workspaceRootProvider) == root) state = next;
  }

  Future<String?> init() => _run(_git.init);

  Future<String?> stage(GitChange change) =>
      _run((root) => _git.stage(root, change.path));

  Future<String?> stageAll() => _run(_git.stageAll);

  Future<String?> unstage(GitChange change) {
    final hasCommits = state.value?.hasCommits ?? false;
    return _run(
      (root) => _git.unstage(root, change.path, hasCommits: hasCommits),
    );
  }

  Future<String?> discard(GitChange change) =>
      _run((root) => _git.discard(root, change));

  Future<String?> commit(String message) async {
    final current = state.value;
    if (current == null || !current.isRepository) return 'No repository';
    if (current.staged.isEmpty) {
      final error = await _run(_git.stageAll, refreshAfter: false);
      if (error != null) return error;
    }
    return _run((root) => _git.commit(root, message));
  }

  Future<String?> pull() => _run(_git.pull);

  Future<String?> push() {
    final hasUpstream = state.value?.upstream != null;
    return _run((root) => _git.push(root, hasUpstream: hasUpstream));
  }

  Future<String?> _run(
    Future<GitResult> Function(String root) operation, {
    bool refreshAfter = true,
  }) async {
    final root = ref.read(workspaceRootProvider);
    if (root == null) return 'No workspace is open';
    final busy = ref.read(vcsBusyProvider.notifier)..set(true);
    try {
      final result = await operation(root);
      if (refreshAfter) await refresh();
      return result.ok ? null : result.message;
    } finally {
      if (ref.mounted) busy.set(false);
    }
  }
}
