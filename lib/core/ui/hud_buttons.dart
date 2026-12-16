import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/ui/chamfer_border.dart';
import 'package:flutter/material.dart';

class HudIconButton extends StatefulWidget {
  const HudIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 16,
    this.dimension = 26,
    this.active = false,
    this.color,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final double dimension;
  final bool active;
  final Color? color;

  @override
  State<HudIconButton> createState() => _HudIconButtonState();
}

class _HudIconButtonState extends State<HudIconButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = widget.onPressed != null;
    final accent = widget.color ?? p.primary;
    final highlighted = enabled && (_hover || widget.active);
    final foreground = !enabled
        ? p.textMuted.withValues(alpha: 0.35)
        : highlighted
        ? accent
        : p.textMuted;

    Widget button = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: widget.dimension,
          height: widget.dimension,
          decoration: BoxDecoration(
            color: highlighted
                ? accent.withValues(alpha: widget.active ? 0.14 : 0.10)
                : Colors.transparent,
            border: Border.all(
              color: widget.active && enabled
                  ? accent.withValues(alpha: 0.5)
                  : Colors.transparent,
            ),
          ),
          child: Icon(widget.icon, size: widget.size, color: foreground),
        ),
      ),
    );

    if (widget.tooltip != null) {
      button = Tooltip(message: widget.tooltip!, child: button);
    }
    return button;
  }
}

class NeonButton extends StatefulWidget {
  const NeonButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.color,
    this.outlined = false,
    this.busy = false,
    this.compact = false,
    this.expand = false,
    this.tooltip,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Color? color;
  final bool outlined;
  final bool busy;
  final bool compact;
  final bool expand;
  final String? tooltip;

  @override
  State<NeonButton> createState() => _NeonButtonState();
}

class _NeonButtonState extends State<NeonButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final accent = widget.color ?? p.primary;
    final enabled = widget.onPressed != null && !widget.busy;
    final onAccent = accent.computeLuminance() > 0.4
        ? const Color(0xFF041018)
        : Colors.white;
    final foreground = widget.outlined ? accent : onAccent;
    final background = widget.outlined
        ? accent.withValues(alpha: _hover && enabled ? 0.16 : 0.06)
        : accent.withValues(alpha: _hover && enabled ? 1 : 0.88);

    Widget button = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: enabled ? widget.onPressed : null,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 150),
          opacity: widget.onPressed == null ? 0.45 : 1,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: widget.compact ? 28 : 36,
            padding: EdgeInsets.symmetric(horizontal: widget.compact ? 12 : 18),
            decoration: ShapeDecoration(
              color: background,
              shape: ChamferBorder(
                cut: widget.compact ? 6 : 9,
                side: BorderSide(
                  color: accent.withValues(alpha: widget.outlined ? 0.7 : 1),
                ),
              ),
              shadows: [
                BoxShadow(
                  color: accent.withValues(alpha: enabled && _hover ? 0.45 : 0),
                  blurRadius: 18,
                  spreadRadius: -2,
                ),
              ],
            ),
            child: Row(
              mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.busy)
                  SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.6,
                      color: foreground,
                    ),
                  )
                else if (widget.icon != null)
                  Icon(widget.icon, size: 15, color: foreground),
                if ((widget.busy || widget.icon != null) &&
                    widget.label.isNotEmpty)
                  const SizedBox(width: 8),
                if (widget.label.isNotEmpty)
                  Flexible(
                    child: Text(
                      widget.label.toUpperCase(),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: foreground,
                        fontSize: widget.compact ? 10.5 : 11.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.6,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    if (widget.tooltip != null) {
      button = Tooltip(message: widget.tooltip!, child: button);
    }
    return button;
  }
}

class HudChip extends StatefulWidget {
  const HudChip({
    super.key,
    required this.label,
    this.onTap,
    this.selected = false,
    this.icon,
    this.leading,
    this.color,
    this.mono = false,
  });

  final String label;
  final VoidCallback? onTap;
  final bool selected;
  final IconData? icon;
  final Widget? leading;
  final Color? color;
  final bool mono;

  @override
  State<HudChip> createState() => _HudChipState();
}

class _HudChipState extends State<HudChip> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final accent = widget.color ?? p.primary;
    final enabled = widget.onTap != null;
    final active = widget.selected || (_hover && enabled);
    final foreground = widget.selected
        ? accent
        : active
        ? p.text
        : p.textMuted;
    final style = widget.mono
        ? AppTheme.mono(size: 11.5, color: foreground, weight: FontWeight.w600)
        : TextStyle(
            fontSize: 12,
            color: foreground,
            fontWeight: FontWeight.w600,
          );

    return MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: ShapeDecoration(
            color: widget.selected
                ? accent.withValues(alpha: 0.12)
                : active
                ? p.text.withValues(alpha: 0.04)
                : Colors.transparent,
            shape: ChamferBorder(
              cut: 5,
              side: BorderSide(
                color: widget.selected
                    ? accent.withValues(alpha: 0.7)
                    : p.border,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.leading != null) ...[
                widget.leading!,
                const SizedBox(width: 6),
              ],
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 13, color: foreground),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  widget.label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: style,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class GlowDot extends StatelessWidget {
  const GlowDot({super.key, required this.color, this.size = 7});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.7), blurRadius: size),
        ],
      ),
    );
  }
}
