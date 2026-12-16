import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/window/app_window.dart';
import 'package:celestial/core/theme/celestial_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class WindowTitleBar extends ConsumerWidget {
  const WindowTitleBar({super.key, this.center, this.trailing = const []});

  static const height = 44.0;

  final Widget? center;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.palette;
    final window = ref.read(appWindowProvider);

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: palette.background.withValues(alpha: 0.9),
        border: Border(
          bottom: BorderSide(color: palette.primary.withValues(alpha: 0.25)),
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => window.startDrag(),
              onDoubleTap: ref.read(windowMaximizedProvider.notifier).toggle,
            ),
          ),
          LayoutBuilder(
            builder: (context, box) => Row(
              children: [
                IgnorePointer(child: _Brand(showName: box.maxWidth >= 760)),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: center ?? const SizedBox.shrink(),
                  ),
                ),
                ...trailing,
                const SizedBox(width: 8),
                const WindowButtons(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand({required this.showName});

  final bool showName;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(left: 14, right: 18),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            'assets/branding/logo.png',
            width: 22,
            height: 22,
            filterQuality: FilterQuality.medium,
          ),
          if (showName) ...[
            const SizedBox(width: 10),
            _Wordmark(palette: palette),
            const SizedBox(width: 16),
            Container(
              width: 1,
              height: 16,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    palette.border.withValues(alpha: 0),
                    palette.border,
                    palette.border.withValues(alpha: 0),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Wordmark extends StatelessWidget {
  const _Wordmark({required this.palette});

  final CelestialPalette palette;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: 'Celestial',
            style: TextStyle(
              color: palette.text,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.2,
            ),
          ),
          TextSpan(
            text: '.',
            style: TextStyle(
              color: palette.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
      maxLines: 1,
      softWrap: false,
      textHeightBehavior: const TextHeightBehavior(
        applyHeightToFirstAscent: false,
        applyHeightToLastDescent: false,
      ),
      style: const TextStyle(
        fontFamily: AppTheme.uiFont,
        fontSize: 14.5,
        height: 1,
      ),
    );
  }
}

enum _CaptionKind { minimize, maximize, restore, close }

class WindowButtons extends ConsumerWidget {
  const WindowButtons({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final window = ref.read(appWindowProvider);
    if (!window.isSupported) return const SizedBox.shrink();
    final maximized = ref.watch(windowMaximizedProvider);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _CaptionButton(
          kind: _CaptionKind.minimize,
          tooltip: 'Minimize',
          onPressed: window.minimize,
        ),
        _CaptionButton(
          kind: maximized ? _CaptionKind.restore : _CaptionKind.maximize,
          tooltip: maximized ? 'Restore' : 'Maximize',
          onPressed: ref.read(windowMaximizedProvider.notifier).toggle,
        ),
        _CaptionButton(
          kind: _CaptionKind.close,
          tooltip: 'Close',
          onPressed: window.close,
        ),
      ],
    );
  }
}

class _CaptionButton extends StatefulWidget {
  const _CaptionButton({
    required this.kind,
    required this.tooltip,
    required this.onPressed,
  });

  final _CaptionKind kind;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  State<_CaptionButton> createState() => _CaptionButtonState();
}

class _CaptionButtonState extends State<_CaptionButton> {
  bool _hover = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isClose = widget.kind == _CaptionKind.close;
    final accent = isClose ? palette.danger : palette.primary;
    final background = !_hover
        ? Colors.transparent
        : isClose
        ? palette.danger.withValues(alpha: _pressed ? 0.75 : 0.9)
        : accent.withValues(alpha: _pressed ? 0.2 : 0.12);
    final foreground = _hover
        ? (isClose ? Colors.white : accent)
        : palette.textMuted;

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 800),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() {
          _hover = false;
          _pressed = false;
        }),
        child: GestureDetector(
          onTapDown: (_) => setState(() => _pressed = true),
          onTapCancel: () => setState(() => _pressed = false),
          onTapUp: (_) => setState(() => _pressed = false),
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 110),
            width: 46,
            height: WindowTitleBar.height,
            decoration: BoxDecoration(
              color: background,
              border: Border(
                bottom: BorderSide(
                  width: 2,
                  color: _hover && !isClose ? accent : Colors.transparent,
                ),
              ),
            ),
            child: CustomPaint(
              painter: _CaptionGlyphPainter(widget.kind, foreground),
            ),
          ),
        ),
      ),
    );
  }
}

class _CaptionGlyphPainter extends CustomPainter {
  _CaptionGlyphPainter(this.kind, this.color);

  final _CaptionKind kind;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;
    final c = size.center(Offset.zero);
    const r = 5.0;

    switch (kind) {
      case _CaptionKind.minimize:
        canvas.drawLine(c + const Offset(-r, 0), c + const Offset(r, 0), paint);
      case _CaptionKind.maximize:
        canvas.drawPath(_chamferedSquare(c, r), paint);
      case _CaptionKind.restore:
        canvas.drawPath(
          _chamferedSquare(c + const Offset(-1.5, 1.5), r - 1),
          paint,
        );
        canvas.drawPath(
          Path()
            ..moveTo(c.dx - r + 1.5, c.dy - r + 1.5)
            ..lineTo(c.dx - r + 1.5, c.dy - r)
            ..lineTo(c.dx + r, c.dy - r)
            ..lineTo(c.dx + r, c.dy + r - 1.5)
            ..lineTo(c.dx + r - 1.5, c.dy + r - 1.5),
          paint,
        );
      case _CaptionKind.close:
        canvas.drawLine(
          c + const Offset(-r, -r),
          c + const Offset(r, r),
          paint,
        );
        canvas.drawLine(
          c + const Offset(r, -r),
          c + const Offset(-r, r),
          paint,
        );
    }
  }

  Path _chamferedSquare(Offset center, double r) {
    const cut = 2.5;
    return Path()
      ..moveTo(center.dx - r + cut, center.dy - r)
      ..lineTo(center.dx + r, center.dy - r)
      ..lineTo(center.dx + r, center.dy + r - cut)
      ..lineTo(center.dx + r - cut, center.dy + r)
      ..lineTo(center.dx - r, center.dy + r)
      ..lineTo(center.dx - r, center.dy - r + cut)
      ..close();
  }

  @override
  bool shouldRepaint(_CaptionGlyphPainter oldDelegate) =>
      oldDelegate.kind != kind || oldDelegate.color != color;
}
