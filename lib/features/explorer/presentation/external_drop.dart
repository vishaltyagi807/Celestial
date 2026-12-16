import 'package:celestial/core/platform/native_files.dart';
import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/features/explorer/application/explorer.actions.dart';
import 'package:celestial/features/explorer/presentation/explorer.dialogs.dart';
import 'package:celestial/features/explorer/presentation/explorer.panel.dart';
import 'package:celestial/features/workspace/application/workspace.controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

class ExternalDropListener extends ConsumerStatefulWidget {
  const ExternalDropListener({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ExternalDropListener> createState() =>
      _ExternalDropListenerState();
}

class _ExternalDropListenerState extends ConsumerState<ExternalDropListener> {
  late final NativeFiles _native = ref.read(nativeFilesProvider);
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _native
      ..onDragOver = _onDragOver
      ..onDragLeave = _onDragLeave
      ..onDrop = _onDrop;
  }

  @override
  void dispose() {
    if (_native.onDrop == _onDrop) {
      _native
        ..onDragOver = null
        ..onDragLeave = null
        ..onDrop = null;
    }
    super.dispose();
  }

  String _targetAt(Offset position) =>
      explorerDropZoneAt(position) ?? explorerRootTarget;

  void _onDragOver(Offset position) {
    if (!mounted) return;
    if (!_dragging) setState(() => _dragging = true);
    ref.read(explorerDropTargetProvider.notifier).hover(_targetAt(position));
  }

  void _onDragLeave() {
    if (!mounted) return;
    setState(() => _dragging = false);
    ref.read(explorerDropTargetProvider.notifier).clear();
  }

  Future<void> _onDrop(ExternalDropEvent event) async {
    if (!mounted) return;
    final target = _targetAt(event.position);
    setState(() => _dragging = false);
    ref.read(explorerDropTargetProvider.notifier).clear();
    if (event.paths.isEmpty) return;
    await transferNodes(
      context,
      ref,
      event.paths,
      directoryForTarget(target),
      move: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final target = ref.watch(explorerDropTargetProvider);
    final root = ref.watch(workspaceRootProvider);
    final label = target == null || target == explorerRootTarget
        ? (root == null ? 'workspace' : p.basename(root))
        : p.basename(target);

    return Stack(
      fit: StackFit.passthrough,
      children: [
        widget.child,
        if (_dragging)
          Positioned.fill(
            child: IgnorePointer(
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: palette.primary.withValues(alpha: 0.6),
                    width: 2,
                  ),
                ),
                alignment: Alignment.bottomCenter,
                padding: const EdgeInsets.only(bottom: 40),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: palette.surfaceRaised.withValues(alpha: 0.95),
                    border: Border.all(color: palette.primary),
                    boxShadow: [
                      BoxShadow(
                        color: palette.primary.withValues(alpha: 0.3),
                        blurRadius: 24,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.download_for_offline_outlined,
                        size: 18,
                        color: palette.primary,
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          'Drop to copy into $label',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.mono(
                            size: 12,
                            color: palette.text,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
