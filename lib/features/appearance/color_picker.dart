import 'package:celestial/core/theme/app_theme.dart';
import 'package:celestial/core/theme/celestial_palette.dart';
import 'package:flutter/material.dart';

class HsvColorPicker extends StatefulWidget {
  const HsvColorPicker({
    super.key,
    required this.color,
    required this.onChanged,
  });

  final Color color;
  final ValueChanged<Color> onChanged;

  @override
  State<HsvColorPicker> createState() => _HsvColorPickerState();
}

class _HsvColorPickerState extends State<HsvColorPicker> {
  late HSVColor _hsv = HSVColor.fromColor(widget.color);
  late final TextEditingController _hex = TextEditingController(
    text: colorToHex(widget.color),
  );

  @override
  void didUpdateWidget(covariant HsvColorPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.color.toARGB32() != _hsv.toColor().toARGB32()) {
      _hsv = HSVColor.fromColor(widget.color);
      _hex.text = colorToHex(widget.color);
    }
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _set(HSVColor hsv) {
    setState(() {
      _hsv = hsv;
      _hex.text = colorToHex(hsv.toColor());
    });
    widget.onChanged(hsv.toColor());
  }

  void _pickSaturationValue(Offset position, Size size) {
    final saturation = (position.dx / size.width).clamp(0.0, 1.0);
    final value = 1 - (position.dy / size.height).clamp(0.0, 1.0);
    _set(_hsv.withSaturation(saturation).withValue(value));
  }

  void _pickHue(Offset position, Size size) {
    final hue = (position.dx / size.width).clamp(0.0, 0.9999) * 360;
    _set(_hsv.withHue(hue));
  }

  void _applyHex(String input) {
    final color = colorFromHex(input);
    if (color == null) return;
    _set(HSVColor.fromColor(color));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 160,
          child: LayoutBuilder(
            builder: (context, box) => GestureDetector(
              onPanDown: (d) =>
                  _pickSaturationValue(d.localPosition, box.biggest),
              onPanUpdate: (d) =>
                  _pickSaturationValue(d.localPosition, box.biggest),
              child: CustomPaint(
                size: box.biggest,
                painter: _SaturationValuePainter(_hsv),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 14,
          child: LayoutBuilder(
            builder: (context, box) => GestureDetector(
              onPanDown: (d) => _pickHue(d.localPosition, box.biggest),
              onPanUpdate: (d) => _pickHue(d.localPosition, box.biggest),
              child: CustomPaint(
                size: box.biggest,
                painter: _HuePainter(_hsv.hue),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: _hsv.toColor(),
                border: Border.all(color: palette.border),
                boxShadow: [
                  BoxShadow(
                    color: _hsv.toColor().withValues(alpha: 0.5),
                    blurRadius: 12,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            SizedBox(
              width: 130,
              child: TextField(
                controller: _hex,
                style: AppTheme.mono(size: 13, color: palette.text),
                decoration: const InputDecoration(hintText: '#RRGGBB'),
                onSubmitted: _applyHex,
                onChanged: (value) {
                  final clean = value.replaceAll('#', '').trim();
                  if (clean.length == 6 || clean.length == 8) _applyHex(value);
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SaturationValuePainter extends CustomPainter {
  _SaturationValuePainter(this.hsv);

  final HSVColor hsv;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()..color = HSVColor.fromAHSV(1, hsv.hue, 1, 1).toColor(),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          colors: [Colors.white, Color(0x00FFFFFF)],
        ).createShader(rect),
    );
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x00000000), Colors.black],
        ).createShader(rect),
    );
    final marker = Offset(
      hsv.saturation * size.width,
      (1 - hsv.value) * size.height,
    );
    canvas.drawCircle(
      marker,
      7,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.black54,
    );
    canvas.drawCircle(
      marker,
      7,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_SaturationValuePainter oldDelegate) =>
      oldDelegate.hsv != hsv;
}

class _HuePainter extends CustomPainter {
  _HuePainter(this.hue);

  final double hue;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          colors: [
            for (var h = 0; h <= 360; h += 60)
              HSVColor.fromAHSV(1, h.toDouble() % 360, 1, 1).toColor(),
          ],
        ).createShader(rect),
    );
    final x = hue / 360 * size.width;
    final marker = Rect.fromCenter(
      center: Offset(x, size.height / 2),
      width: 6,
      height: size.height + 6,
    );
    canvas.drawRect(
      marker,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.black54,
    );
    canvas.drawRect(
      marker,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_HuePainter oldDelegate) => oldDelegate.hue != hue;
}
