import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../domain/definition_lines.dart';
import '../theme.dart';

/// 按词性分行渲染释义。
class DefinitionLinesView extends StatelessWidget {
  const DefinitionLinesView({
    super.key,
    required this.definition,
    this.bodyStyle,
    this.tagStyle,
    this.lineSpacing = 4,
    this.tagGap = 9,
    this.inlineTags = false,
  });

  final String definition;
  final TextStyle? bodyStyle;
  final TextStyle? tagStyle;
  final double lineSpacing;
  final double tagGap;
  final bool inlineTags;

  static TextStyle _defaultBody(AppPalette palette) => TextStyle(
    fontSize: 14,
    height: 1.55,
    color: palette.ink,
  );

  static TextStyle _defaultTag(AppPalette palette) => TextStyle(
    fontSize: 10.5,
    height: 1.75,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.2,
    color: palette.muted,
  );

  @override
  Widget build(BuildContext context) {
    final lines = splitDefinitionByPartOfSpeech(definition);
    if (lines.isEmpty) return const SizedBox.shrink();

    final palette = context.palette;
    final body = bodyStyle ?? _defaultBody(palette);
    final tag = tagStyle ?? _defaultTag(palette);

    if (lines.length == 1 && !lines.first.hasPartOfSpeech) {
      return Text(lines.first.text, style: body);
    }

    final tagColumnWidth = inlineTags
        ? 0.0
        : _measureTagWidth(context, lines, tag) + tagGap;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < lines.length; i++) ...[
          if (i > 0) SizedBox(height: lineSpacing),
          if (inlineTags)
            _InlineDefinitionLine(
              line: lines[i],
              bodyStyle: body,
              tagStyle: tag,
            )
          else
            _DefinitionLineRow(
              line: lines[i],
              bodyStyle: body,
              tagStyle: tag,
              tagColumnWidth: tagColumnWidth,
            ),
        ],
      ],
    );
  }
}

double _measureTagWidth(
  BuildContext context,
  List<DefinitionLine> lines,
  TextStyle style,
) {
  final effective = DefaultTextStyle.of(context).style.merge(style);
  final scaler = MediaQuery.textScalerOf(context);
  var widest = 0.0;
  for (final line in lines) {
    if (!line.hasPartOfSpeech) continue;
    final painter = TextPainter(
      text: TextSpan(text: line.partOfSpeech, style: effective),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    )..layout();
    widest = math.max(widest, painter.width);
    painter.dispose();
  }
  return widest;
}

class _DefinitionLineRow extends StatelessWidget {
  const _DefinitionLineRow({
    required this.line,
    required this.bodyStyle,
    required this.tagStyle,
    required this.tagColumnWidth,
  });

  final DefinitionLine line;
  final TextStyle bodyStyle;
  final TextStyle tagStyle;
  final double tagColumnWidth;

  @override
  Widget build(BuildContext context) {
    if (!line.hasPartOfSpeech) {
      return Text(line.text, style: bodyStyle);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: tagColumnWidth,
          child: Text(line.partOfSpeech, style: tagStyle),
        ),
        Expanded(child: Text(line.text, style: bodyStyle)),
      ],
    );
  }
}

class _InlineDefinitionLine extends StatelessWidget {
  const _InlineDefinitionLine({
    required this.line,
    required this.bodyStyle,
    required this.tagStyle,
  });

  final DefinitionLine line;
  final TextStyle bodyStyle;
  final TextStyle tagStyle;

  @override
  Widget build(BuildContext context) {
    if (!line.hasPartOfSpeech) {
      return Text(line.text, style: bodyStyle);
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '${line.partOfSpeech} ', style: tagStyle),
          TextSpan(text: line.text, style: bodyStyle),
        ],
      ),
    );
  }
}
