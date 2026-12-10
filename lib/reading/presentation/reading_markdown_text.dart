import 'package:material_ui/material_ui.dart';

import '../../services/word_lookup_service.dart';
import '../../widgets/study_word_popover.dart';
import '../domain/models.dart';
import 'reader_colors.dart';

/// 将段落级 Markdown 块与行内样式渲染为仍可逐词点击的文本。
class ReadingMarkdownText extends StatelessWidget {
  const ReadingMarkdownText({
    super.key,
    required this.text,
    required this.style,
    required this.lookupEnabled,
    required this.colors,
    this.activeTokenIndex,
    this.highlightQuery,
    this.highlightMatchIndex,
    this.speechHighlightQuery,
    this.annotations = const [],
    this.savedLemmas = const {},
    this.highlightSavedWords = true,
    this.onAnnotationTap,
    this.onWordHoverEnter,
    this.onWordHoverExit,
    this.onWordTap,
  });

  final String text;
  final TextStyle style;
  final bool lookupEnabled;
  final ReaderColors colors;
  final int? activeTokenIndex;
  final String? highlightQuery;
  final int? highlightMatchIndex;
  final String? speechHighlightQuery;
  final List<ReadingAnnotation> annotations;
  final Set<String> savedLemmas;
  final bool highlightSavedWords;
  final ValueChanged<ReadingAnnotation>? onAnnotationTap;
  final void Function(int tokenIndex, String word, Offset position)?
  onWordHoverEnter;
  final void Function(int tokenIndex)? onWordHoverExit;
  final void Function(int tokenIndex, String word, Offset position)? onWordTap;

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n');
    final children = <Widget>[];
    var tokenOffset = 0;
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.trim().isEmpty) continue;
      final heading = RegExp(r'^(#{1,4})\s+(.*)$').firstMatch(line);
      if (heading != null) {
        final level = heading.group(1)!.length;
        final content = heading.group(2)!;
        final headingStyle = style.copyWith(
          fontSize: (style.fontSize ?? 17) + [7, 5, 3, 1][level - 1],
          fontWeight: FontWeight.w600,
        );
        children.add(
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 6, bottom: 4),
            child: _line(content, headingStyle, tokenOffset),
          ),
        );
        tokenOffset += tokenizeEnglishSentence(content).length;
        continue;
      }

      if (RegExp(r'^>\s?').hasMatch(line)) {
        final quoteLines = <String>[line.replaceFirst(RegExp(r'^>\s?'), '')];
        while (i + 1 < lines.length &&
            RegExp(r'^>\s?').hasMatch(lines[i + 1])) {
          i++;
          quoteLines.add(lines[i].replaceFirst(RegExp(r'^>\s?'), ''));
        }
        final content = quoteLines.join('\n');
        children.add(
          Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
            decoration: BoxDecoration(
              color: colors.panelTint,
              borderRadius: BorderRadius.circular(6),
              border: Border(left: BorderSide(color: colors.accent, width: 3)),
            ),
            child: _line(
              content,
              style.copyWith(color: colors.secondary),
              tokenOffset,
            ),
          ),
        );
        tokenOffset += tokenizeEnglishSentence(content).length;
        continue;
      }

      final listItem = RegExp(r'^\s*([-*+]|\d+\.)\s+(.*)$').firstMatch(line);
      if (listItem != null) {
        final marker = listItem.group(1)!;
        final content = listItem.group(2)!;
        children.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 26,
                  child: Text(
                    marker,
                    style: style.copyWith(
                      color: colors.accent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Expanded(child: _line(content, style, tokenOffset)),
              ],
            ),
          ),
        );
        tokenOffset += tokenizeEnglishSentence(content).length;
        continue;
      }

      children.add(_line(line, style, tokenOffset));
      tokenOffset += tokenizeEnglishSentence(line).length;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }

  Widget _line(String content, TextStyle lineStyle, int tokenOffset) {
    return InteractiveSentenceText(
      text: content,
      style: lineStyle,
      enabled: lookupEnabled,
      inlineMarkdown: true,
      tokenIndexOffset: tokenOffset,
      activeTokenIndex: activeTokenIndex,
      highlightQuery: highlightQuery,
      highlightMatchIndex: highlightMatchIndex,
      highlightColor: colors.searchHighlight,
      highlightTextColor: colors.onSearchHighlight,
      speechHighlightQuery: speechHighlightQuery,
      speechHighlightColor: colors.accentSoft,
      annotations: annotations,
      savedLemmas: savedLemmas,
      highlightSavedWords: highlightSavedWords,
      onAnnotationTap: onAnnotationTap,
      onWordHoverEnter: onWordHoverEnter,
      onWordHoverExit: onWordHoverExit,
      codeBackground: colors.panelTint,
      codeColor: colors.accent,
      activeTokenStyle: TextStyle(
        backgroundColor: colors.accentSoft,
        color: colors.accent,
        decoration: TextDecoration.underline,
        decorationColor: colors.accent,
        decorationStyle: TextDecorationStyle.dotted,
      ),
      hoveredTokenStyle: TextStyle(
        backgroundColor: colors.hover,
        decoration: TextDecoration.underline,
        decorationColor: colors.muted,
        decorationStyle: TextDecorationStyle.dotted,
      ),
      onWordTap: onWordTap,
    );
  }
}
