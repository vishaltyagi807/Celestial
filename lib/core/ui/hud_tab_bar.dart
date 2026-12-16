import 'package:celestial/core/theme/app_theme.dart';
import 'package:flutter/material.dart';

class HudTab {
  const HudTab(this.label, {this.badge});

  final String label;
  final String? badge;
}

class HudTabBar extends StatelessWidget {
  const HudTabBar({
    super.key,
    required this.tabs,
    required this.index,
    required this.onChanged,
  });

  final List<HudTab> tabs;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < tabs.length; i++)
          _HudTabItem(
            tab: tabs[i],
            selected: i == index,
            onTap: () => onChanged(i),
          ),
      ],
    );
  }
}

class _HudTabItem extends StatefulWidget {
  const _HudTabItem({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final HudTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<_HudTabItem> createState() => _HudTabItemState();
}

class _HudTabItemState extends State<_HudTabItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = widget.selected
        ? p.primary
        : _hover
        ? p.text
        : p.textMuted;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                width: 2,
                color: widget.selected
                    ? p.primary
                    : _hover
                    ? p.border
                    : Colors.transparent,
              ),
            ),
          ),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.tab.label.toUpperCase(),
                style: AppTheme.label(p, color: color, size: 10.5),
              ),
              if (widget.tab.badge != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: p.primary.withValues(
                      alpha: widget.selected ? 0.16 : 0.08,
                    ),
                  ),
                  child: Text(
                    widget.tab.badge!,
                    style: AppTheme.mono(size: 10, color: color),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
