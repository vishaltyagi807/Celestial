import 'package:celestial/core/theme/celestial_palette.dart';
import 'package:flutter/painting.dart';

final _token = RegExp(
  r'("(?:[^"\\]|\\.)*")(\s*:)?|\b(true|false|null)\b|(-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)',
);

TextSpan highlightJson(
  String source,
  CelestialPalette palette,
  TextStyle base,
) {
  final spans = <TextSpan>[];
  var last = 0;
  for (final match in _token.allMatches(source)) {
    if (match.start > last) {
      spans.add(TextSpan(text: source.substring(last, match.start)));
    }
    final Color color;
    if (match[1] != null) {
      color = match[2] != null ? palette.primary : palette.success;
    } else if (match[3] != null) {
      color = palette.secondary;
    } else {
      color = palette.warning;
    }
    spans.add(
      TextSpan(
        text: match[0],
        style: TextStyle(color: color),
      ),
    );
    last = match.end;
  }
  if (last < source.length) spans.add(TextSpan(text: source.substring(last)));
  return TextSpan(style: base, children: spans);
}
