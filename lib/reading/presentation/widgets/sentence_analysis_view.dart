import 'package:material_ui/material_ui.dart';

import '../../domain/context_meaning.dart';
import '../../domain/sentence_analysis.dart';
import '../reader_colors.dart';

/// 结构化展示长难句分析分块，自动清除 Markdown 星号等残留符号。
class SentenceAnalysisView extends StatelessWidget {
  const SentenceAnalysisView({
    super.key,
    required this.rawText,
    required this.colors,
    this.compact = false,
    this.selectable = true,
  });

  final String rawText;
  final ReaderColors colors;
  final bool compact;
  final bool selectable;

  @override
  Widget build(BuildContext context) {
    final sections = parseSentenceAnalysis(rawText);
    final bodyStyle = TextStyle(
      fontSize: compact ? 12.5 : 13,
      height: 1.6,
      color: colors.text,
    );

    if (sections.isEmpty) {
      final fallback = stripContextMeaningMarkdown(rawText);
      return selectable
          ? SelectableText(fallback, style: bodyStyle)
          : Text(fallback, style: bodyStyle);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < sections.length; i++) ...[
          if (i > 0)
            Padding(
              padding: EdgeInsets.symmetric(vertical: compact ? 8 : 10),
              child: Divider(height: 1, thickness: 1, color: colors.cardBorder),
            ),
          _SentenceAnalysisBlock(
            key: ValueKey('sentence-analysis-section-$i'),
            section: sections[i],
            colors: colors,
            compact: compact,
            selectable: selectable,
            bodyStyle: bodyStyle,
          ),
        ],
      ],
    );
  }
}

class _SentenceAnalysisBlock extends StatelessWidget {
  const _SentenceAnalysisBlock({
    super.key,
    required this.section,
    required this.colors,
    required this.compact,
    required this.selectable,
    required this.bodyStyle,
  });

  final SentenceAnalysisSection section;
  final ReaderColors colors;
  final bool compact;
  final bool selectable;
  final TextStyle bodyStyle;

  @override
  Widget build(BuildContext context) {
    final hasHeader =
        (section.index != null && section.index!.isNotEmpty) ||
        section.title.isNotEmpty;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (hasHeader)
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (section.index != null && section.index!.isNotEmpty)
                Text(
                  '${section.index}.',
                  style: TextStyle(
                    fontSize: compact ? 12.5 : 13,
                    fontWeight: FontWeight.w700,
                    color: colors.text,
                    height: 1.35,
                  ),
                ),
              if (section.title.isNotEmpty)
                Container(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 7 : 8,
                    vertical: compact ? 2 : 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: colors.accentSoft,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: colors.accentBorder),
                  ),
                  child: Text(
                    section.title,
                    style: TextStyle(
                      fontSize: compact ? 11.5 : 12,
                      fontWeight: FontWeight.w600,
                      color: colors.accent,
                      height: 1.3,
                    ),
                  ),
                ),
            ],
          ),
        if (section.body.isNotEmpty) ...[
          if (hasHeader) const SizedBox(height: 5),
          selectable
              ? SelectableText(section.body, style: bodyStyle)
              : Text(section.body, style: bodyStyle),
        ],
      ],
    );
  }
}
