import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/mobile_offline_dictionary.dart';
import '../theme/mobile_theme.dart';

class MobileTocEntry {
  const MobileTocEntry({
    required this.paragraphIndex,
    required this.title,
    required this.level,
  });

  final int paragraphIndex;
  final String title;
  final int level;
}

typedef MobileSearchMatch = ({int paragraphIndex, int occurrenceIndex});

/// 从段落列表中提取 Markdown 标题目录（与电脑端 `buildReaderTocEntries` 一致）。
List<MobileTocEntry> buildMobileTocEntries(List<String> paragraphs) {
  final entries = <MobileTocEntry>[];
  final headingPattern = RegExp(r'^\s{0,3}(#{1,4})\s+(.+)$');
  for (var i = 0; i < paragraphs.length; i++) {
    for (final line in paragraphs[i].split('\n')) {
      final match = headingPattern.firstMatch(line);
      if (match == null) continue;
      final title = match.group(2)!.trim();
      if (title.isNotEmpty) {
        entries.add(
          MobileTocEntry(
            paragraphIndex: i,
            title: title,
            level: match.group(1)!.length,
          ),
        );
      }
    }
  }
  return List<MobileTocEntry>.unmodifiable(entries);
}

/// 查找文章内所有搜索匹配项（与电脑端 `findReaderSearchMatches` 一致）。
List<MobileSearchMatch> findMobileSearchMatches(
  List<String> paragraphs,
  String query,
) {
  final matches = <MobileSearchMatch>[];
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return matches;
  for (var pIdx = 0; pIdx < paragraphs.length; pIdx++) {
    final source = paragraphs[pIdx].toLowerCase();
    var offset = 0;
    var occ = 0;
    while (true) {
      final start = source.indexOf(needle, offset);
      if (start < 0) break;
      matches.add((paragraphIndex: pIdx, occurrenceIndex: occ));
      occ++;
      offset = start + needle.length;
    }
  }
  return matches;
}

class _InlineSeg {
  const _InlineSeg(this.text, this.style);

  final String text;
  final TextStyle? style;
}

Color resolveAnnotationHighlightColor(String colorName, bool isDark) {
  return switch (colorName.toLowerCase()) {
    'green' => isDark ? const Color(0xFF2B4630) : const Color(0xFFD9F0D8),
    'blue' => isDark ? const Color(0xFF233B54) : const Color(0xFFD6EAFC),
    'pink' => isDark ? const Color(0xFF512A39) : const Color(0xFFFADBE6),
    _ => isDark ? const Color(0xFF534821) : const Color(0xFFFCF0B5),
  };
}

/// 段落级 Markdown 渲染组件：支持标题、引用、列表、粗体/斜体/代码、批注颜色高亮、搜索高亮、跨文章生词虚线下划线与逐词点击查词。
class MobileReaderMarkdownText extends StatelessWidget {
  const MobileReaderMarkdownText({
    super.key,
    required this.text,
    required this.style,
    required this.colors,
    required this.lookupEnabled,
    this.savedLemmas = const {},
    this.highlightSavedWords = true,
    this.annotations = const [],
    this.highlightQuery,
    this.activeMatchIndex,
    this.activeHighlightWord,
    this.onWordTap,
  });

  final String text;
  final TextStyle style;
  final MobileReaderColors colors;
  final bool lookupEnabled;
  final Set<String> savedLemmas;
  final bool highlightSavedWords;
  final List<MobileReadingAnnotation> annotations;
  final String? highlightQuery;
  final int? activeMatchIndex;
  final String? activeHighlightWord;
  final void Function(String word)? onWordTap;

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n');
    final children = <Widget>[];
    var matchCursor = 0;
    final needle = highlightQuery?.trim().toLowerCase() ?? '';

    int countOccurrences(String s) {
      if (needle.isEmpty) return 0;
      final lower = s.toLowerCase();
      var count = 0;
      var pos = 0;
      while (true) {
        final idx = lower.indexOf(needle, pos);
        if (idx < 0) break;
        count++;
        pos = idx + needle.length;
      }
      return count;
    }

    Widget buildLine(String content, TextStyle lineStyle) {
      final lineMatches = countOccurrences(content);
      final localActive = (activeMatchIndex != null &&
              activeMatchIndex! >= matchCursor &&
              activeMatchIndex! < matchCursor + lineMatches)
          ? activeMatchIndex! - matchCursor
          : null;
      matchCursor += lineMatches;

      return _MobileInteractiveLine(
        text: content,
        style: lineStyle,
        colors: colors,
        lookupEnabled: lookupEnabled,
        savedLemmas: savedLemmas,
        highlightSavedWords: highlightSavedWords,
        annotations: annotations,
        highlightQuery: highlightQuery,
        activeMatchIndex: localActive,
        activeHighlightWord: activeHighlightWord,
        onWordTap: onWordTap,
      );
    }

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.trim().isEmpty) continue;

      final heading = RegExp(r'^(#{1,4})\s+(.*)$').firstMatch(line);
      if (heading != null) {
        final level = heading.group(1)!.length;
        final content = heading.group(2)!;
        final delta = const [6.0, 4.0, 2.0, 1.0][level - 1];
        children.add(
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8, bottom: 4),
            child: buildLine(
              content,
              style.copyWith(
                fontSize: (style.fontSize ?? 17.5) + delta,
                fontWeight: FontWeight.w700,
                height: 1.35,
              ),
            ),
          ),
        );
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
              borderRadius: BorderRadius.circular(8),
              border: Border(left: BorderSide(color: colors.accent, width: 3)),
            ),
            child: buildLine(content, style.copyWith(color: colors.secondary)),
          ),
        );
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
                  width: 24,
                  child: Text(
                    marker == '-' || marker == '*' || marker == '+'
                        ? '•'
                        : marker,
                    style: style.copyWith(
                      color: colors.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Expanded(child: buildLine(content, style)),
              ],
            ),
          ),
        );
        continue;
      }

      children.add(buildLine(line, style));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    );
  }
}

class _MobileInteractiveLine extends StatefulWidget {
  const _MobileInteractiveLine({
    required this.text,
    required this.style,
    required this.colors,
    required this.lookupEnabled,
    required this.savedLemmas,
    required this.highlightSavedWords,
    this.annotations = const [],
    this.highlightQuery,
    this.activeMatchIndex,
    this.activeHighlightWord,
    this.onWordTap,
  });

  final String text;
  final TextStyle style;
  final MobileReaderColors colors;
  final bool lookupEnabled;
  final Set<String> savedLemmas;
  final bool highlightSavedWords;
  final List<MobileReadingAnnotation> annotations;
  final String? highlightQuery;
  final int? activeMatchIndex;
  final String? activeHighlightWord;
  final void Function(String word)? onWordTap;

  @override
  State<_MobileInteractiveLine> createState() => _MobileInteractiveLineState();
}

class _MobileInteractiveLineState extends State<_MobileInteractiveLine> {
  static final _inlineMdRegex = RegExp(r'\*\*([^*]+)\*\*|\*([^*]+)\*|`([^`]+)`');
  static final _wordTokenRegex =
      RegExp(r"([A-Za-z]+(?:['’-][A-Za-z]+)*)|([^A-Za-z]+)");

  final List<TapGestureRecognizer> _recognizers = [];
  List<InlineSpan> _spans = const [];

  @override
  void initState() {
    super.initState();
    _rebuildSpans();
  }

  @override
  void didUpdateWidget(covariant _MobileInteractiveLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text ||
        oldWidget.style != widget.style ||
        oldWidget.colors != widget.colors ||
        oldWidget.lookupEnabled != widget.lookupEnabled ||
        oldWidget.highlightSavedWords != widget.highlightSavedWords ||
        oldWidget.highlightQuery != widget.highlightQuery ||
        oldWidget.activeMatchIndex != widget.activeMatchIndex ||
        oldWidget.activeHighlightWord != widget.activeHighlightWord ||
        !listEquals(oldWidget.annotations, widget.annotations) ||
        !setEquals(oldWidget.savedLemmas, widget.savedLemmas)) {
      _rebuildSpans();
    }
  }

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  List<_InlineSeg> _parseInlineSegments(String raw) {
    final segments = <_InlineSeg>[];
    var cursor = 0;
    for (final match in _inlineMdRegex.allMatches(raw)) {
      if (match.start > cursor) {
        segments.add(_InlineSeg(raw.substring(cursor, match.start), null));
      }
      final bold = match.group(1);
      final italic = match.group(2);
      final code = match.group(3);
      if (bold != null) {
        segments.add(_InlineSeg(bold, const TextStyle(fontWeight: FontWeight.w700)));
      } else if (italic != null) {
        segments.add(_InlineSeg(italic, const TextStyle(fontStyle: FontStyle.italic)));
      } else if (code != null) {
        segments.add(
          _InlineSeg(
            code,
            TextStyle(
              fontFamily: 'monospace',
              fontSize: (widget.style.fontSize ?? 17) * 0.88,
              backgroundColor: widget.colors.panelTint,
              color: widget.colors.accent,
            ),
          ),
        );
      }
      cursor = match.end;
    }
    if (cursor < raw.length) {
      segments.add(_InlineSeg(raw.substring(cursor), null));
    }
    return segments;
  }

  String _stripInlineMarkdown(String raw) {
    return raw.replaceAllMapped(_inlineMdRegex, (m) {
      return m.group(1) ?? m.group(2) ?? m.group(3) ?? m.group(0)!;
    });
  }

  List<_InlineSeg> _applyRangeStyle(
    List<_InlineSeg> input,
    int start,
    int end,
    TextStyle overlay,
  ) {
    if (start >= end) return input;
    final out = <_InlineSeg>[];
    var cursor = 0;
    for (final seg in input) {
      final segStart = cursor;
      final segEnd = cursor + seg.text.length;
      cursor = segEnd;
      if (segEnd <= start || segStart >= end) {
        out.add(seg);
        continue;
      }
      final overlapStart = start > segStart ? start - segStart : 0;
      final overlapEnd = end < segEnd ? end - segStart : seg.text.length;
      if (overlapStart > 0) {
        out.add(_InlineSeg(seg.text.substring(0, overlapStart), seg.style));
      }
      out.add(
        _InlineSeg(
          seg.text.substring(overlapStart, overlapEnd),
          seg.style?.merge(overlay) ?? overlay,
        ),
      );
      if (overlapEnd < seg.text.length) {
        out.add(_InlineSeg(seg.text.substring(overlapEnd), seg.style));
      }
    }
    return out;
  }

  List<_InlineSeg> _applySearchHighlight(List<_InlineSeg> input) {
    final needle = widget.highlightQuery?.trim().toLowerCase() ?? '';
    if (needle.isEmpty) return input;
    final plainLower = input.map((s) => s.text).join().toLowerCase();
    var current = input;
    var cursor = 0;
    var matchCount = 0;
    while (cursor < plainLower.length) {
      final idx = plainLower.indexOf(needle, cursor);
      if (idx < 0) break;
      final isActive = widget.activeMatchIndex == matchCount;
      matchCount++;
      final hlStyle = TextStyle(
        backgroundColor: isActive
            ? widget.colors.accent
            : widget.colors.searchHighlight,
        color: isActive
            ? widget.colors.onAction
            : widget.colors.onSearchHighlight,
        fontWeight: isActive ? FontWeight.w700 : null,
      );
      current = _applyRangeStyle(current, idx, idx + needle.length, hlStyle);
      cursor = idx + needle.length;
    }
    return current;
  }

  bool _isSavedWord(String word) {
    if (!widget.highlightSavedWords || widget.savedLemmas.isEmpty) return false;
    final candidates = buildMobileWordCandidates(word);
    for (final c in candidates) {
      if (widget.savedLemmas.contains(c)) return true;
    }
    return false;
  }

  List<_InlineSeg> _applyAnnotationHighlights(List<_InlineSeg> input) {
    final activeAnns = widget.annotations
        .where((a) => a.kind != 'bookmark' && a.selectedText.trim().isNotEmpty)
        .toList();
    if (activeAnns.isEmpty) return input;

    final plainLower = input.map((s) => s.text).join().toLowerCase();
    var current = input;
    for (final ann in activeAnns) {
      final rawNeedle = ann.selectedText.trim();
      final cleanNeedle = _stripInlineMarkdown(rawNeedle).trim();
      if (rawNeedle.isEmpty && cleanNeedle.isEmpty) continue;

      var matchLen = 0;
      var idx = -1;
      if (cleanNeedle.isNotEmpty) {
        idx = plainLower.indexOf(cleanNeedle.toLowerCase());
        matchLen = cleanNeedle.length;
      }
      if (idx < 0 && rawNeedle != cleanNeedle && rawNeedle.isNotEmpty) {
        idx = plainLower.indexOf(rawNeedle.toLowerCase());
        matchLen = rawNeedle.length;
      }
      if (idx < 0 || matchLen <= 0) continue;

      final bg = resolveAnnotationHighlightColor(ann.color, widget.colors.isDark);
      current = _applyRangeStyle(
        current,
        idx,
        idx + matchLen,
        TextStyle(backgroundColor: bg),
      );
    }
    return current;
  }

  void _rebuildSpans() {
    _disposeRecognizers();
    final segments = _applySearchHighlight(
      _applyAnnotationHighlights(_parseInlineSegments(widget.text)),
    );
    final spans = <InlineSpan>[];

    for (final seg in segments) {
      for (final m in _wordTokenRegex.allMatches(seg.text)) {
        final word = m.group(1);
        final other = m.group(2);
        if (word != null) {
          var style = seg.style;
          final activeWord = widget.activeHighlightWord?.trim().toLowerCase();
          if (activeWord != null &&
              activeWord.isNotEmpty &&
              word.toLowerCase() == activeWord) {
            final tappedDecor = TextStyle(
              backgroundColor: widget.colors.accent.withValues(alpha: 0.24),
              color: widget.colors.text,
              fontWeight: FontWeight.w600,
            );
            style = style?.merge(tappedDecor) ?? tappedDecor;
          }
          if (_isSavedWord(word)) {
            final savedDecor = TextStyle(
              decoration: TextDecoration.underline,
              decorationColor: widget.colors.accent,
              decorationStyle: TextDecorationStyle.dotted,
              decorationThickness: 1.8,
            );
            style = style?.merge(savedDecor) ?? savedDecor;
          }
          TapGestureRecognizer? recognizer;
          if (widget.lookupEnabled && widget.onWordTap != null) {
            recognizer = TapGestureRecognizer()
              ..onTap = () => widget.onWordTap?.call(word);
            _recognizers.add(recognizer);
          }
          spans.add(
            TextSpan(text: word, style: style, recognizer: recognizer),
          );
        } else if (other != null) {
          spans.add(TextSpan(text: other, style: seg.style));
        }
      }
    }
    _spans = spans;
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Text.rich(TextSpan(style: widget.style, children: _spans));
  }
}
