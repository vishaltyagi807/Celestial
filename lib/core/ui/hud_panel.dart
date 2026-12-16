import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/theme/celestial_palette.dart';
import 'package:celestial/core/ui/hud_buttons.dart';
import 'package:celestial/core/ui/hud_frame.dart';
import 'package:flutter/material.dart';

class HudPanel extends StatelessWidget {
  const HudPanel({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.actions = const [],
    this.onClose,
    this.header,
    this.minContentHeight = 0,
  });

  static const _headerHeight = 36.0;
  static const _minWidth = 120.0;

  final String title;
  final IconData icon;
  final Widget child;
  final List<Widget> actions;
  final VoidCallback? onClose;
  final Widget? header;
  final double minContentHeight;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.all(3),
      child: HudFrame(
        cut: 12,
        color: p.surface.withValues(alpha: p.isDark ? 0.92 : 0.96),
        child: LayoutBuilder(
          builder: (context, box) {
            if (box.maxHeight < _headerHeight + 8 || box.maxWidth < _minWidth) {
              return const SizedBox.expand();
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(height: _headerHeight, child: _buildHeader(p)),
                const HudRule(),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, body) {
                      final fits = body.maxHeight >= minContentHeight;
                      return SingleChildScrollView(
                        physics: fits
                            ? const NeverScrollableScrollPhysics()
                            : const ClampingScrollPhysics(),
                        child: SizedBox(
                          height: fits ? body.maxHeight : minContentHeight,
                          child: child,
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildHeader(CelestialPalette p) {
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 6),
      child: LayoutBuilder(
        builder: (context, box) {
          final width = box.maxWidth;
          return Row(
            children: [
              Icon(icon, size: 14, color: p.primary),
              const SizedBox(width: 8),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: width * 0.35),
                child: Text(
                  title.toUpperCase(),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.label(p),
                ),
              ),
              Expanded(
                child: header == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(left: 14, right: 8),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: header,
                          ),
                        ),
                      ),
              ),
              if (actions.isNotEmpty)
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: width * 0.4),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: actions,
                    ),
                  ),
                ),
              if (onClose != null) ...[
                const SizedBox(width: 2),
                HudIconButton(
                  icon: Icons.close,
                  tooltip: 'Close panel',
                  size: 14,
                  color: p.danger,
                  onPressed: onClose,
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class HudRule extends StatelessWidget {
  const HudRule({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      height: 1,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            p.primary.withValues(alpha: 0.7),
            p.border,
            p.border.withValues(alpha: 0.2),
          ],
          stops: const [0, 0.35, 1],
        ),
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key, this.trailing, this.count});

  final String text;
  final int? count;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return SizedBox(
      height: 28,
      child: Row(
        children: [
          Container(width: 3, height: 10, color: p.primary),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.label(p, color: p.textMuted, size: 10.5),
            ),
          ),
          if (count != null) ...[
            const SizedBox(width: 6),
            Text('$count', style: AppTheme.mono(size: 11, color: p.primary)),
          ],
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

class EmptyHint extends StatelessWidget {
  const EmptyHint({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 30, color: p.primary.withValues(alpha: 0.6)),
            const SizedBox(height: 12),
            Text(
              title.toUpperCase(),
              textAlign: TextAlign.center,
              style: AppTheme.label(p, color: p.text, size: 11.5),
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: TextStyle(color: p.textMuted, fontSize: 12.5),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}
