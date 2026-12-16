import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/features/editor/application/editor.controller.dart';
import 'package:celestial/features/vcs/application/vcs.controller.dart';
import 'package:celestial/features/workspace/application/environment.providers.dart';
import 'package:celestial/features/workspace/application/workspace.controller.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class StatusBar extends ConsumerWidget {
  const StatusBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final workspace = ref.watch(workspaceProvider).value;
    final vcs = ref.watch(vcsProvider).value;
    final environment = ref.watch(activeEnvironmentProvider);
    final unsaved = ref.watch(
      editorProvider.select((s) => s.dirtyPaths.length),
    );
    final style = AppTheme.mono(size: 10.5, color: palette.textMuted);

    Widget separator() => Container(
      width: 1,
      height: 10,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      color: palette.border,
    );

    return Container(
      height: 24,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(top: BorderSide(color: palette.border)),
      ),
      child: LayoutBuilder(
        builder: (context, box) => Row(
          children: [
            const _Pulse(),
            const SizedBox(width: 6),
            Text('LINK ONLINE', style: style.copyWith(color: palette.success)),
            separator(),
            Expanded(
              child: Text(
                workspace?.root ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: box.maxWidth * 0.62),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (vcs != null && vcs.isRepository) ...[
                      separator(),
                      Icon(
                        Icons.call_split,
                        size: 11,
                        color: palette.secondary,
                      ),
                      const SizedBox(width: 4),
                      Text(vcs.branch, style: style),
                    ],
                    if (unsaved > 0) ...[
                      separator(),
                      Text(
                        '$unsaved UNSAVED',
                        style: style.copyWith(color: palette.warning),
                      ),
                    ],
                    separator(),
                    Text('ENV ${environment?.name ?? '—'}', style: style),
                    separator(),
                    Text(
                      '${workspace?.requestCount ?? 0} REQUESTS',
                      style: style,
                    ),
                    separator(),
                    Text(palette.name.toUpperCase(), style: style),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pulse extends StatefulWidget {
  const _Pulse();

  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = context.palette.success;
    return FadeTransition(
      opacity: Tween(begin: 0.35, end: 1.0).animate(_controller),
      child: Container(
        width: 6,
        height: 6,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          boxShadow: [BoxShadow(color: color, blurRadius: 6)],
        ),
      ),
    );
  }
}
