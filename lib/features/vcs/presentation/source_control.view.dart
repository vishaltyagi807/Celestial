import 'dart:io';

import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/core/ui/hud_dialogs.dart';
import 'package:celestial/core/ui/hud_frame.dart';
import 'package:celestial/core/ui/hud_panel.dart';
import 'package:celestial/features/editor/application/editor.controller.dart';
import 'package:celestial/features/vcs/application/vcs.controller.dart';
import 'package:celestial/features/vcs/domain/vcs_state.dart';
import 'package:celestial/features/workspace/data/workspace.repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

class SourceControlView extends ConsumerStatefulWidget {
  const SourceControlView({super.key});

  @override
  ConsumerState<SourceControlView> createState() => _SourceControlViewState();
}

class _SourceControlViewState extends ConsumerState<SourceControlView> {
  final _message = TextEditingController();

  @override
  void dispose() {
    _message.dispose();
    super.dispose();
  }

  VcsController get _vcs => ref.read(vcsProvider.notifier);

  Future<void> _perform(
    Future<String?> Function() action, {
    String? success,
  }) async {
    final error = await action();
    if (!mounted) return;
    if (error != null) {
      showToast(context, error, error: true);
    } else if (success != null) {
      showToast(context, success);
    }
  }

  Future<void> _commit() async {
    final message = _message.text.trim();
    if (message.isEmpty) {
      showToast(context, 'Write a commit message first', error: true);
      return;
    }
    final error = await _vcs.commit(message);
    if (!mounted) return;
    if (error != null) {
      showToast(context, error, error: true);
    } else {
      _message.clear();
      showToast(context, 'Committed');
    }
  }

  Future<void> _discard(GitChange change) async {
    final confirmed = await showConfirm(
      context,
      title: 'Discard changes',
      message: change.kind == ChangeKind.untracked
          ? 'Delete the untracked file "${change.path}"?'
          : 'Discard all changes to "${change.path}"? This cannot be undone.',
      confirmLabel: 'Discard',
      danger: true,
    );
    if (confirmed) await _perform(() => _vcs.discard(change));
  }

  Future<void> _open(VcsState state, GitChange change) async {
    final path = p.join(state.topLevel, change.path);
    if (!WorkspaceRepository.isRequestFile(path) || !File(path).existsSync()) {
      return;
    }
    try {
      await ref.read(editorProvider.notifier).open(path);
    } catch (error) {
      if (mounted) showToast(context, error.toString(), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vcs = ref.watch(vcsProvider);
    final busy = ref.watch(vcsBusyProvider);
    return vcs.when(
      loading: () => const Center(
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 1.6),
        ),
      ),
      error: (error, _) => EmptyHint(
        icon: Icons.error_outline,
        title: 'Git error',
        message: error.toString(),
        action: NeonButton(
          label: 'Retry',
          outlined: true,
          compact: true,
          onPressed: _vcs.refresh,
        ),
      ),
      data: (state) {
        if (state == null) return const SizedBox.shrink();
        if (!state.isRepository) {
          return EmptyHint(
            icon: Icons.call_split,
            title: 'Not under version control',
            message:
                'Initialize a git repository to track, diff and share your requests.',
            action: NeonButton(
              label: 'Initialize repository',
              icon: Icons.power_settings_new,
              busy: busy,
              onPressed: () =>
                  _perform(_vcs.init, success: 'Repository initialized'),
            ),
          );
        }
        return _buildRepository(state, busy);
      },
    );
  }

  Widget _buildRepository(VcsState state, bool busy) {
    final palette = context.palette;
    final total = state.changeCount;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.enter, control: true): _commit,
      },
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          _BranchCard(
            state: state,
            busy: busy,
            onRefresh: _vcs.refresh,
            onPull: () => _perform(_vcs.pull, success: 'Pulled latest changes'),
            onPush: () => _perform(_vcs.push, success: 'Pushed to remote'),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _message,
            minLines: 2,
            maxLines: 5,
            style: TextStyle(color: palette.text, fontSize: 13),
            decoration: const InputDecoration(
              hintText: 'Commit message  (Ctrl + Enter to commit)',
            ),
          ),
          const SizedBox(height: 8),
          NeonButton(
            label: state.staged.isNotEmpty
                ? 'Commit staged · ${state.staged.length}'
                : 'Commit all · $total',
            icon: Icons.check,
            expand: true,
            busy: busy,
            onPressed: total == 0 ? null : _commit,
          ),
          const SizedBox(height: 18),
          if (state.staged.isNotEmpty) ...[
            SectionLabel('Staged', count: state.staged.length),
            for (final change in state.staged)
              _ChangeTile(
                change: change,
                actions: [
                  HudIconButton(
                    icon: Icons.remove,
                    tooltip: 'Unstage',
                    size: 15,
                    onPressed: () => _perform(() => _vcs.unstage(change)),
                  ),
                ],
                onOpen: () => _open(state, change),
              ),
            const SizedBox(height: 12),
          ],
          SectionLabel(
            'Changes',
            count: state.changes.length,
            trailing: state.changes.isEmpty
                ? null
                : HudIconButton(
                    icon: Icons.add,
                    tooltip: 'Stage all',
                    size: 15,
                    onPressed: () => _perform(_vcs.stageAll),
                  ),
          ),
          if (state.isClean)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.verified_outlined,
                    size: 15,
                    color: palette.success,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Working tree clean',
                    style: TextStyle(color: palette.textMuted, fontSize: 12.5),
                  ),
                ],
              ),
            ),
          for (final change in state.changes)
            _ChangeTile(
              change: change,
              actions: [
                HudIconButton(
                  icon: Icons.undo,
                  tooltip: 'Discard changes',
                  size: 15,
                  color: palette.danger,
                  onPressed: () => _discard(change),
                ),
                HudIconButton(
                  icon: Icons.add,
                  tooltip: 'Stage',
                  size: 15,
                  onPressed: () => _perform(() => _vcs.stage(change)),
                ),
              ],
              onOpen: () => _open(state, change),
            ),
          const SizedBox(height: 18),
          SectionLabel('History', count: state.commits.length),
          if (state.commits.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No commits yet.',
                style: TextStyle(color: palette.textMuted, fontSize: 12.5),
              ),
            ),
          for (final commit in state.commits) _CommitTile(commit: commit),
        ],
      ),
    );
  }
}

class _BranchCard extends StatelessWidget {
  const _BranchCard({
    required this.state,
    required this.busy,
    required this.onRefresh,
    required this.onPull,
    required this.onPush,
  });

  final VcsState state;
  final bool busy;
  final VoidCallback onRefresh;
  final VoidCallback onPull;
  final VoidCallback onPush;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return HudFrame(
      cut: 10,
      color: palette.surfaceRaised,
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      child: Row(
        children: [
          Icon(Icons.call_split, size: 18, color: palette.primary),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  state.branch.isEmpty ? 'detached' : state.branch,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.mono(
                    size: 13,
                    color: palette.text,
                    weight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    state.upstream ?? 'no upstream',
                    if (state.ahead > 0) '↑${state.ahead}',
                    if (state.behind > 0) '↓${state.behind}',
                  ].join('  '),
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.mono(size: 11, color: palette.textMuted),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              reverse: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  HudIconButton(
                    icon: Icons.refresh,
                    tooltip: 'Refresh',
                    onPressed: busy ? null : onRefresh,
                  ),
                  HudIconButton(
                    icon: Icons.download_outlined,
                    tooltip: 'Pull',
                    onPressed: busy ? null : onPull,
                  ),
                  HudIconButton(
                    icon: Icons.upload_outlined,
                    tooltip: 'Push',
                    onPressed: busy ? null : onPush,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChangeTile extends StatefulWidget {
  const _ChangeTile({
    required this.change,
    required this.actions,
    required this.onOpen,
  });

  final GitChange change;
  final List<Widget> actions;
  final VoidCallback onOpen;

  @override
  State<_ChangeTile> createState() => _ChangeTileState();
}

class _ChangeTileState extends State<_ChangeTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final change = widget.change;
    final color = switch (change.kind) {
      ChangeKind.modified => palette.warning,
      ChangeKind.added || ChangeKind.untracked => palette.success,
      ChangeKind.deleted || ChangeKind.conflicted => palette.danger,
      ChangeKind.renamed => palette.secondary,
    };
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onOpen,
        child: Container(
          height: 30,
          padding: const EdgeInsets.only(left: 6),
          color: _hover ? palette.text.withValues(alpha: 0.04) : null,
          child: Row(
            children: [
              SizedBox(
                width: 18,
                child: Text(
                  change.kind.letter,
                  style: AppTheme.mono(
                    size: 12,
                    color: color,
                    weight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: change.fileName,
                        style: TextStyle(
                          color: change.kind == ChangeKind.deleted
                              ? palette.textMuted
                              : palette.text,
                          fontSize: 12.5,
                          decoration: change.kind == ChangeKind.deleted
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                      if (change.directory.isNotEmpty)
                        TextSpan(
                          text: '  ${change.directory}',
                          style: TextStyle(
                            color: palette.textMuted,
                            fontSize: 11,
                          ),
                        ),
                    ],
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (_hover) ...widget.actions,
            ],
          ),
        ),
      ),
    );
  }
}

class _CommitTile extends StatelessWidget {
  const _CommitTile({required this.commit});

  final GitCommit commit;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 4, right: 10, left: 4),
            child: GlowDot(color: palette.primary, size: 6),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  commit.subject,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: palette.text, fontSize: 12.5),
                ),
                const SizedBox(height: 2),
                Text(
                  '${commit.hash} · ${commit.author} · ${commit.relativeDate}',
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.mono(size: 10.5, color: palette.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
