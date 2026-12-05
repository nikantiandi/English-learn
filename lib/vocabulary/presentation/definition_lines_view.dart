import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme.dart';
import '../domain/definition_lines.dart';

/// 按词性分行渲染释义。
///
/// 单个词性的词与原来的整段文本表现一致；多词性的词会排成
/// 「词性 | 释义」两列，每行一个词性。词性列宽按实际文字宽度算，
/// 不用固定宽度，避免 `n.` 这种短标记与释义之间留出一大片空白。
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

  /// 词性文字与释义之间的间距。
  final double tagGap;

  /// 大字号提示（看义拼写、看义想词）用行内词性，
  /// 避免两列排版把正文挤窄。
  final bool inlineTags;

  static const _defaultBody = TextStyle(
    fontSize: 14,
    height: 1.55,
    color: AppColors.ink,
  );

  static const _defaultTag = TextStyle(
    fontSize: 10.5,
    height: 1.75,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.2,
    color: AppColors.muted,
  );

  @override
  Widget build(BuildContext context) {
    final lines = splitDefinitionByPartOfSpeech(definition);
    if (lines.isEmpty) return const SizedBox.shrink();

    final body = bodyStyle ?? _defaultBody;
    final tag = tagStyle ?? _defaultTag;

    // 没有词性标记（或只有一段）时不必留出词性列，保持原来的排版。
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

/// 量出最长词性标记的宽度，作为词性列宽。
double _measureTagWidth(
  BuildContext context,
  List<DefinitionLine> lines,
  TextStyle style,
) {
  // 和 Text 一样先继承 DefaultTextStyle，否则量出来的宽度会偏窄。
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

/// 词性跟在释义前面的单行排版，供大字号提示使用。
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
