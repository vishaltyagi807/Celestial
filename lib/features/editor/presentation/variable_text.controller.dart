import 'package:flutter/material.dart';

class VariableTextController extends TextEditingController {
  VariableTextController({super.text});

  static final _pattern = RegExp(r'\{\{\s*([\w.\-]+)\s*\}\}');

  Set<String> known = const {};
  Color variableColor = Colors.purpleAccent;
  Color missingColor = Colors.redAccent;

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (withComposing && value.composing.isValid) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: withComposing,
      );
    }
    final children = <TextSpan>[];
    var last = 0;
    for (final match in _pattern.allMatches(text)) {
      if (match.start > last) {
        children.add(TextSpan(text: text.substring(last, match.start)));
      }
      final defined = known.contains(match[1]);
      children.add(
        TextSpan(
          text: match[0],
          style: TextStyle(
            color: defined ? variableColor : missingColor,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
      last = match.end;
    }
    if (last < text.length) children.add(TextSpan(text: text.substring(last)));
    return TextSpan(style: style, children: children);
  }
}
