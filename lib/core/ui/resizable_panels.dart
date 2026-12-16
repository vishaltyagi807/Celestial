import 'package:celestial/core/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class ResizablePanels extends StatefulWidget {
  const ResizablePanels({
    super.key,
    required this.children,
    this.initialFractions,
    this.axis = Axis.horizontal,
    this.minPanelSize = 120,
    this.dividerThickness = 6,
    this.onFractionsChanged,
  });

  final List<Widget> children;
  final List<double>? initialFractions;
  final Axis axis;
  final double minPanelSize;
  final double dividerThickness;
  final ValueChanged<List<double>>? onFractionsChanged;

  @override
  State<ResizablePanels> createState() => _ResizablePanelsState();
}

class _ResizablePanelsState extends State<ResizablePanels> {
  late List<double> _fractions;

  @override
  void initState() {
    super.initState();
    _fractions = _normalizedInitialFractions();
  }

  @override
  void didUpdateWidget(covariant ResizablePanels oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldKeys = oldWidget.children.map((c) => c.key).toList();
    final newKeys = widget.children.map((c) => c.key).toList();
    if (listEquals(oldKeys, newKeys)) return;

    if (newKeys.every((k) => k != null) &&
        oldKeys.length == _fractions.length) {
      final count = newKeys.length;
      final carried = newKeys.map((k) {
        final index = oldKeys.indexOf(k);
        return index >= 0 ? _fractions[index] : 1.0 / count;
      }).toList();
      final sum = carried.fold<double>(0, (a, b) => a + b);
      _fractions = sum > 0
          ? carried.map((f) => f / sum).toList()
          : List.filled(count, 1.0 / count);
    } else if (oldWidget.children.length != widget.children.length) {
      _fractions = _normalizedInitialFractions();
    }
  }

  List<double> _normalizedInitialFractions() {
    final count = widget.children.length;
    final provided = widget.initialFractions;
    final initial = provided != null && provided.length == count
        ? provided
        : List.filled(count, 1.0 / count);
    final sum = initial.fold<double>(0, (a, b) => a + b);
    return initial.map((f) => f / sum).toList();
  }

  void _onDrag(int index, double delta, double available) {
    if (available <= 0) return;
    final pairTotal = _fractions[index] + _fractions[index + 1];
    final minFraction = (widget.minPanelSize / available).clamp(
      0.0,
      pairTotal / 2,
    );
    final next = (_fractions[index] + delta / available).clamp(
      minFraction,
      pairTotal - minFraction,
    );
    setState(() {
      _fractions[index] = next;
      _fractions[index + 1] = pairTotal - next;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isHorizontal = widget.axis == Axis.horizontal;
    if (widget.children.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final total = isHorizontal
            ? constraints.maxWidth
            : constraints.maxHeight;
        final available =
            total - widget.dividerThickness * (widget.children.length - 1);
        if (!available.isFinite || available <= 0) {
          return const SizedBox.shrink();
        }

        final items = <Widget>[];
        for (var i = 0; i < widget.children.length; i++) {
          final size = _fractions[i] * available;
          items.add(
            KeyedSubtree(
              key: ValueKey(widget.children[i].key ?? i),
              child: SizedBox(
                width: isHorizontal ? size : null,
                height: isHorizontal ? null : size,
                child: ClipRect(child: widget.children[i]),
              ),
            ),
          );
          if (i < widget.children.length - 1) {
            items.add(
              _PanelDivider(
                axis: widget.axis,
                thickness: widget.dividerThickness,
                onDrag: (delta) => _onDrag(i, delta, available),
                onDragEnd: () =>
                    widget.onFractionsChanged?.call(List.of(_fractions)),
              ),
            );
          }
        }

        return Flex(
          direction: widget.axis,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: items,
        );
      },
    );
  }
}

class _PanelDivider extends StatefulWidget {
  const _PanelDivider({
    required this.axis,
    required this.thickness,
    required this.onDrag,
    required this.onDragEnd,
  });

  final Axis axis;
  final double thickness;
  final ValueChanged<double> onDrag;
  final VoidCallback onDragEnd;

  @override
  State<_PanelDivider> createState() => _PanelDividerState();
}

class _PanelDividerState extends State<_PanelDivider> {
  bool _hovered = false;
  bool _dragging = false;

  void _endDrag() {
    setState(() => _dragging = false);
    widget.onDragEnd();
  }

  @override
  Widget build(BuildContext context) {
    final isHorizontal = widget.axis == Axis.horizontal;
    final palette = context.palette;
    final active = _hovered || _dragging;

    return MouseRegion(
      cursor: isHorizontal
          ? SystemMouseCursors.resizeColumn
          : SystemMouseCursors.resizeRow,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: isHorizontal
            ? (_) => setState(() => _dragging = true)
            : null,
        onHorizontalDragUpdate: isHorizontal
            ? (d) => widget.onDrag(d.delta.dx)
            : null,
        onHorizontalDragEnd: isHorizontal ? (_) => _endDrag() : null,
        onVerticalDragStart: isHorizontal
            ? null
            : (_) => setState(() => _dragging = true),
        onVerticalDragUpdate: isHorizontal
            ? null
            : (d) => widget.onDrag(d.delta.dy),
        onVerticalDragEnd: isHorizontal ? null : (_) => _endDrag(),
        child: SizedBox(
          width: isHorizontal ? widget.thickness : null,
          height: isHorizontal ? null : widget.thickness,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: isHorizontal ? (active ? 2 : 1) : null,
              height: isHorizontal ? null : (active ? 2 : 1),
              decoration: BoxDecoration(
                color: active ? palette.primary : Colors.transparent,
                boxShadow: active
                    ? [
                        BoxShadow(
                          color: palette.primary.withValues(alpha: 0.6),
                          blurRadius: 8,
                        ),
                      ]
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
