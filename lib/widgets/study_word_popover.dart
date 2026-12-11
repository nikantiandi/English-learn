import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../services/word_lookup_service.dart';
import '../theme.dart';
import '../reading/domain/models.dart';
import '../reading/domain/text_utils.dart';
import '../reading/presentation/reader_colors.dart';
import 'definition_lines_view.dart';

class _InlineSegment {
  const _InlineSegment(this.text, this.style);

  final String text;
  final TextStyle? style;
}

class _StyledToken {
  const _StyledToken(
    this.text,
    this.isWord, {
    this.style,
    this.tokenIndex,
    this.annotation,
    this.isSaved = false,
  });

  final String text;
  final bool isWord;
  final TextStyle? style;
  final int? tokenIndex;
  final ReadingAnnotation? annotation;
  final bool isSaved;
}

class _AnnotationRange {
  const _AnnotationRange(this.annotation, this.start, this.end);

  final ReadingAnnotation annotation;
  final int start;
  final int end;
}

/// 支持英文单词悬停高亮与点击查词的句子文本。
///
/// 当 [enabled] 为 `false` 时退化为普通 [Text]，保持盲听或关闭查词时零额外开销；
/// 当 [enabled] 为 `true` 时，保留原句全部字符（空白与标点不注册手势，点击仍归属整句播放）。
class InteractiveSentenceText extends StatefulWidget {
  const InteractiveSentenceText({
    super.key,
    required this.text,
    required this.style,
    required this.enabled,
    this.activeTokenIndex,
    this.activeTokenStyle,
    this.hoveredTokenStyle,
    this.inlineMarkdown = false,
    this.tokenIndexOffset = 0,
    this.highlightQuery,
    this.highlightMatchIndex,
    this.highlightColor,
    this.highlightTextColor,
    this.speechHighlightQuery,
    this.speechHighlightColor,
    this.codeBackground,
    this.codeColor,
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
  final bool enabled;
  final int? activeTokenIndex;
  final TextStyle? activeTokenStyle;
  final TextStyle? hoveredTokenStyle;
  final bool inlineMarkdown;
  final int tokenIndexOffset;
  final String? highlightQuery;
  final int? highlightMatchIndex;
  final Color? highlightColor;
  final Color? highlightTextColor;
  final String? speechHighlightQuery;
  final Color? speechHighlightColor;
  final Color? codeBackground;
  final Color? codeColor;
  final List<ReadingAnnotation> annotations;
  final Set<String> savedLemmas;
  final bool highlightSavedWords;
  final ValueChanged<ReadingAnnotation>? onAnnotationTap;
  final void Function(int tokenIndex, String word, Offset globalPosition)?
  onWordHoverEnter;
  final void Function(int tokenIndex)? onWordHoverExit;
  final void Function(int tokenIndex, String word, Offset globalPosition)?
  onWordTap;

  @override
  State<InteractiveSentenceText> createState() =>
      _InteractiveSentenceTextState();
}

class _InteractiveSentenceTextState extends State<InteractiveSentenceText> {
  List<_StyledToken> _tokens = const [];
  final Map<int, TapGestureRecognizer> _recognizers = {};
  int? _hoveredTokenIndex;
  Offset _lastTapGlobal = Offset.zero;
  AppThemeStyle _appliedThemeStyle = AppColors.currentStyle;

  @override
  void initState() {
    super.initState();
    _appliedThemeStyle = AppColors.currentStyle;
    _rebuildTokens();
  }

  @override
  void didUpdateWidget(covariant InteractiveSentenceText oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 手势回调在点击时动态读取 widget.onWordTap，闭包引用变化无需重建全部手势识别器与分词。
    if (oldWidget.text != widget.text ||
        oldWidget.style != widget.style ||
        _appliedThemeStyle != AppColors.currentStyle ||
        oldWidget.enabled != widget.enabled ||
        oldWidget.inlineMarkdown != widget.inlineMarkdown ||
        oldWidget.highlightQuery != widget.highlightQuery ||
        oldWidget.highlightMatchIndex != widget.highlightMatchIndex ||
        oldWidget.highlightColor != widget.highlightColor ||
        oldWidget.highlightTextColor != widget.highlightTextColor ||
        oldWidget.speechHighlightQuery != widget.speechHighlightQuery ||
        oldWidget.speechHighlightColor != widget.speechHighlightColor ||
        oldWidget.codeBackground != widget.codeBackground ||
        oldWidget.codeColor != widget.codeColor ||
        !listEquals(oldWidget.annotations, widget.annotations) ||
        !setEquals(oldWidget.savedLemmas, widget.savedLemmas) ||
        oldWidget.highlightSavedWords != widget.highlightSavedWords) {
      _hoveredTokenIndex = null;
      _appliedThemeStyle = AppColors.currentStyle;
      _rebuildTokens();
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final recognizer in _recognizers.values) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  void _rebuildTokens() {
    _disposeRecognizers();
    final segments = _buildInlineSegments();
    final segmentSpans = <({int start, int end, TextStyle? style})>[];
    final combinedBuffer = StringBuffer();
    var segOffset = 0;
    for (final segment in segments) {
      if (segment.text.isEmpty) continue;
      final start = segOffset;
      final end = start + segment.text.length;
      segmentSpans.add((start: start, end: end, style: segment.style));
      combinedBuffer.write(segment.text);
      segOffset = end;
    }
    final combined = combinedBuffer.toString();
    final ranges = _resolveAnnotationRanges(combined);
    final tokens = <_StyledToken>[];
    var tokenIndex = 0;
    var offset = 0;
    for (final token in tokenizeEnglishSentence(combined)) {
      final index = tokenIndex++;
      final start = offset;
      final end = start + token.text.length;
      offset = end;
      final cuts = <int>{start, end};
      for (final seg in segmentSpans) {
        if (seg.start > start && seg.start < end) cuts.add(seg.start);
        if (seg.end > start && seg.end < end) cuts.add(seg.end);
      }
      for (final range in ranges) {
        if (range.start > start && range.start < end) cuts.add(range.start);
        if (range.end > start && range.end < end) cuts.add(range.end);
      }
      final orderedCuts = cuts.toList()..sort();
      final isSaved =
          widget.highlightSavedWords &&
          token.isWord &&
          buildWordLookupCandidates(token.text).any(
            (candidate) =>
                widget.savedLemmas.contains(normalizeReadingLemma(candidate)),
          );
      ReadingAnnotation? tokenAnnotation;
      for (var i = 0; i < orderedCuts.length - 1; i++) {
        final pieceStart = orderedCuts[i];
        final pieceEnd = orderedCuts[i + 1];
        TextStyle? style;
        for (final seg in segmentSpans) {
          if (pieceStart >= seg.start && pieceEnd <= seg.end) {
            style = seg.style;
            break;
          }
        }
        final annotation = ranges
            .where(
              (range) => pieceStart >= range.start && pieceEnd <= range.end,
            )
            .map((range) => range.annotation)
            .firstOrNull;
        tokenAnnotation ??= annotation;
        if (annotation != null) {
          final highlight = TextStyle(
            backgroundColor: _annotationColor(annotation.color),
          );
          style = style?.merge(highlight) ?? highlight;
        }
        if (isSaved) {
          final isDarkTextContext =
              ThemeData.estimateBrightnessForColor(
                widget.style.color ?? AppColors.ink,
              ) ==
              Brightness.light;
          final savedStyle = TextStyle(
            decoration: TextDecoration.underline,
            decorationColor: isDarkTextContext
                ? (AppColors.isDark
                      ? AppColors.greenDeep
                      : AppColors.greenBorder)
                : AppColors.green,
            decorationStyle: TextDecorationStyle.dotted,
          );
          style = style?.merge(savedStyle) ?? savedStyle;
        }
        tokens.add(
          _StyledToken(
            token.text.substring(pieceStart - start, pieceEnd - start),
            token.isWord,
            style: style,
            tokenIndex: index,
            annotation: annotation,
            isSaved: isSaved,
          ),
        );
      }
      if (!token.isWord) continue;
      final word = token.text;
      final annotation = tokenAnnotation;
      if (!widget.enabled && annotation == null) continue;
      _recognizers[index] = TapGestureRecognizer()
        ..onTapDown = (details) {
          _lastTapGlobal = details.globalPosition;
        }
        ..onTap = () {
          if (annotation != null && widget.onAnnotationTap != null) {
            widget.onAnnotationTap!(annotation);
          } else {
            widget.onWordTap?.call(
              index + widget.tokenIndexOffset,
              word,
              _lastTapGlobal,
            );
          }
        };
    }
    _tokens = List<_StyledToken>.unmodifiable(tokens);
  }

  List<_AnnotationRange> _resolveAnnotationRanges(String combined) {
    final ranges = <_AnnotationRange>[];
    for (final annotation in widget.annotations) {
      if (annotation.kind != ReadingAnnotationKind.phrase) continue;
      final selected = annotation.selectedText?.trim() ?? '';
      if (selected.isEmpty) continue;
      int? start;
      int? end;
      if (annotation.startOffset != null && annotation.endOffset != null) {
        final rawStart = annotation.startOffset!;
        final rawEnd = annotation.endOffset!;
        if (rawStart >= 0 &&
            rawEnd > rawStart &&
            rawEnd <= widget.text.length &&
            widget.text.substring(rawStart, rawEnd).trim() == selected &&
            combined == widget.text) {
          start = rawStart;
          end = rawEnd;
        }
      }
      if (start == null) {
        final index = combined.indexOf(selected);
        if (index >= 0) {
          start = index;
          end = index + selected.length;
        } else if (RegExp(r'\s').hasMatch(selected)) {
          final parts = selected
              .split(RegExp(r'\s+'))
              .where((part) => part.isNotEmpty)
              .map(RegExp.escape)
              .join(r'\s+');
          if (parts.isNotEmpty) {
            final match = RegExp(parts).firstMatch(combined);
            if (match != null) {
              start = match.start;
              end = match.end;
            }
          }
        }
      }
      final resolvedEnd = end;
      if (start == null || resolvedEnd == null) continue;
      ranges.add(_AnnotationRange(annotation, start, resolvedEnd));
    }
    return ranges;
  }

  Color _annotationColor(String? value) {
    final isDarkTheme =
        ThemeData.estimateBrightnessForColor(
          widget.style.color ?? AppColors.ink,
        ) ==
        Brightness.light;
    final alpha = isDarkTheme ? 0.28 : 0.55;
    if (value != null && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)) {
      return Color(
        int.parse(value.substring(1), radix: 16),
      ).withValues(alpha: alpha);
    }
    return (isDarkTheme ? const Color(0xFFF7E6A6) : AppColors.highlight)
        .withValues(alpha: isDarkTheme ? 0.28 : 0.75);
  }

  List<_InlineSegment> _buildInlineSegments() {
    final segments = <_InlineSegment>[];
    if (!widget.inlineMarkdown) {
      segments.add(_InlineSegment(widget.text, null));
    } else {
      final pattern = RegExp(r'\*\*([^*]+)\*\*|\*([^*]+)\*|`([^`]+)`');
      var cursor = 0;
      for (final match in pattern.allMatches(widget.text)) {
        if (match.start > cursor) {
          segments.add(
            _InlineSegment(widget.text.substring(cursor, match.start), null),
          );
        }
        final bold = match.group(1);
        final italic = match.group(2);
        final code = match.group(3);
        final TextStyle? style;
        if (bold != null) {
          style = TextStyle(fontWeight: FontWeight.w700);
        } else if (italic != null) {
          style = const TextStyle(fontStyle: FontStyle.italic);
        } else {
          style = TextStyle(
            fontFamily: 'Consolas',
            fontSize: (widget.style.fontSize ?? 14) * 0.92,
            backgroundColor: widget.codeBackground ?? AppColors.panelTint,
            color: widget.codeColor ?? widget.style.color,
          );
        }
        segments.add(_InlineSegment(code ?? italic ?? bold ?? '', style));
        cursor = match.end;
      }
      if (cursor < widget.text.length) {
        segments.add(_InlineSegment(widget.text.substring(cursor), null));
      }
    }

    final searchQuery = widget.highlightQuery?.trim() ?? '';
    final searchBg = widget.highlightColor ?? const Color(0xFFFFE08A);
    final searchFg =
        widget.highlightTextColor ??
        (ThemeData.estimateBrightnessForColor(searchBg) == Brightness.dark
            ? const Color(0xFFFFF8DF)
            : const Color(0xFF3A2E00));
    var highlighted = _applyHighlight(
      segments,
      searchQuery,
      TextStyle(backgroundColor: searchBg, color: searchFg),
      matchIndex: widget.highlightMatchIndex,
    );
    final speechQuery = widget.speechHighlightQuery?.trim() ?? '';
    if (speechQuery.isNotEmpty) {
      highlighted = _applyHighlight(
        highlighted,
        speechQuery,
        TextStyle(
          backgroundColor: widget.speechHighlightColor ?? AppColors.greenSoft,
          color: widget.style.color,
          fontWeight: FontWeight.w600,
        ),
      );
    }
    return highlighted;
  }

  List<_InlineSegment> _applyHighlight(
    List<_InlineSegment> segments,
    String query,
    TextStyle highlightStyle, {
    int? matchIndex,
  }) {
    if (query.isEmpty) return segments;
    final combined = segments.map((segment) => segment.text).join();
    var matches = RegExp(
      RegExp.escape(query),
      caseSensitive: false,
    ).allMatches(combined).toList();
    if (matches.isEmpty && RegExp(r'\s').hasMatch(query)) {
      final parts = query
          .split(RegExp(r'\s+'))
          .where((part) => part.isNotEmpty)
          .map(RegExp.escape)
          .join(r'\s+');
      if (parts.isNotEmpty) {
        matches = RegExp(parts, caseSensitive: false)
            .allMatches(combined)
            .toList();
      }
    }
    if (matches.isEmpty) return segments;

    final result = <_InlineSegment>[];
    var cursor = 0;
    void appendRange(int start, int end, {required bool highlighted}) {
      var offset = 0;
      for (final segment in segments) {
        final segmentStart = offset;
        offset += segment.text.length;
        final from = start > segmentStart ? start : segmentStart;
        final to = end < offset ? end : offset;
        if (from >= to) continue;
        final style = highlighted
            ? (segment.style?.merge(highlightStyle) ?? highlightStyle)
            : segment.style;
        result.add(
          _InlineSegment(
            segment.text.substring(from - segmentStart, to - segmentStart),
            style,
          ),
        );
      }
    }

    for (var i = 0; i < matches.length; i++) {
      final match = matches[i];
      if (match.start > cursor) {
        appendRange(cursor, match.start, highlighted: false);
      }
      appendRange(
        match.start,
        match.end,
        highlighted: matchIndex == null || matchIndex == i,
      );
      cursor = match.end;
    }
    if (cursor < combined.length) {
      appendRange(cursor, combined.length, highlighted: false);
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    if (_appliedThemeStyle != AppColors.currentStyle) {
      _appliedThemeStyle = AppColors.currentStyle;
      _rebuildTokens();
    }
    return Text.rich(
      TextSpan(
        style: widget.style,
        children: [for (final token in _tokens) _buildTokenSpan(token)],
      ),
    );
  }

  InlineSpan _buildTokenSpan(_StyledToken token) {
    final globalIndex = (token.tokenIndex ?? 0) + widget.tokenIndexOffset;
    if (!token.isWord) {
      return TextSpan(text: token.text, style: token.style);
    }
    final isActive = widget.activeTokenIndex == globalIndex;
    final isHovered = _hoveredTokenIndex == globalIndex;

    TextStyle? tokenStyle = token.style;
    if (isActive) {
      final activeStyle =
          widget.activeTokenStyle ??
          TextStyle(
            backgroundColor: AppColors.greenSoft,
            color: AppColors.greenDeep,
            decoration: TextDecoration.underline,
            decorationColor: AppColors.green,
            decorationStyle: TextDecorationStyle.dotted,
          );
      tokenStyle = tokenStyle?.merge(activeStyle) ?? activeStyle;
    } else if (isHovered) {
      var hoveredStyle =
          widget.hoveredTokenStyle ??
          TextStyle(
            backgroundColor: AppColors.hover,
            decoration: TextDecoration.underline,
            decorationColor: AppColors.muted,
            decorationStyle: TextDecorationStyle.dotted,
          );
      if (token.annotation != null) {
        hoveredStyle = hoveredStyle.copyWith(backgroundColor: null);
      }
      tokenStyle = tokenStyle?.merge(hoveredStyle) ?? hoveredStyle;
    }

    return TextSpan(
      text: token.text,
      style: tokenStyle,
      mouseCursor: widget.enabled ? SystemMouseCursors.click : null,
      recognizer: _recognizers[token.tokenIndex],
      onEnter: widget.enabled
          ? (event) {
              if (!mounted) return;
              if (_hoveredTokenIndex != globalIndex) {
                setState(() => _hoveredTokenIndex = globalIndex);
              }
              widget.onWordHoverEnter?.call(
                globalIndex,
                token.text,
                event.position,
              );
            }
          : null,
      onExit: widget.enabled
          ? (_) {
              if (!mounted) return;
              if (_hoveredTokenIndex == globalIndex) {
                setState(() => _hoveredTokenIndex = null);
              }
              widget.onWordHoverExit?.call(globalIndex);
            }
          : null,
    );
  }
}

/// 精听页实时查词浮层卡片。
class StudyWordPopover extends StatelessWidget {
  const StudyWordPopover({
    super.key,
    required this.query,
    required this.loading,
    required this.result,
    required this.error,
    required this.saved,
    required this.saving,
    required this.onSpeak,
    required this.onSave,
    this.onRetry,
    this.allowSaveWhenLocal = false,
    this.readingMode = false,
    this.readerColors,
    this.contextMeaning,
    this.contextMeaningLoading = false,
    this.contextMeaningError,
    this.contextMeaningSaved = false,
    this.onExplainContext,
    this.onSaveContextMeaning,
    required this.onClose,
    required this.onPointerEnter,
    required this.onPointerExit,
  });

  final String query;
  final bool loading;
  final WordLookupResult? result;
  final String? error;
  final bool saved;
  final bool saving;
  final VoidCallback onSpeak;
  final VoidCallback onSave;
  final VoidCallback? onRetry;
  final bool allowSaveWhenLocal;
  final bool readingMode;
  final ReaderColors? readerColors;
  final String? contextMeaning;
  final bool contextMeaningLoading;
  final String? contextMeaningError;
  final bool contextMeaningSaved;
  final VoidCallback? onExplainContext;
  final VoidCallback? onSaveContextMeaning;
  final VoidCallback onClose;
  final VoidCallback onPointerEnter;
  final VoidCallback onPointerExit;

  ReaderColors get _colors =>
      readerColors ?? ReaderColors.fromTheme(ReadingPageTheme.paper);

  @override
  Widget build(BuildContext context) {
    final current = result;
    final colors = _colors;
    final title = current?.lemma ?? query;
    final showRootTag =
        current != null &&
        current.lemma.trim().toLowerCase() != query.trim().toLowerCase();

    return MouseRegion(
      onEnter: (_) => onPointerEnter(),
      onExit: (_) => onPointerExit(),
      child: Container(
        width: 320,
        constraints: const BoxConstraints(maxHeight: 280),
        decoration: BoxDecoration(
          color: colors.panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.border),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1A000000),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(13, 10, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: colors.text,
                            ),
                          ),
                        ),
                        if (current?.pronunciation != null &&
                            current!.pronunciation!.isNotEmpty) ...[
                          const SizedBox(width: 7),
                          Flexible(
                            child: Text(
                              current.pronunciation!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: colors.muted,
                                fontFamily: 'Consolas',
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(width: 4),
                        _PopoverIconButton(
                          key: const ValueKey('study-word-speak'),
                          icon: Icons.volume_up_rounded,
                          tooltip: '朗读单词',
                          colors: colors,
                          onTap: onSpeak,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  _PopoverIconButton(
                    key: const ValueKey('study-word-close'),
                    icon: Icons.close_rounded,
                    tooltip: '关闭 (Esc)',
                    colors: colors,
                    onTap: onClose,
                  ),
                ],
              ),
            ),
            if (current != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 0, 13, 6),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (showRootTag)
                      _MetaPill(
                        label: '原形 ${current.lemma}',
                        background: colors.panelTint,
                        foreground: colors.secondary,
                        borderColor: colors.cardBorder,
                      ),
                    if (readingMode)
                      _MetaPill(
                        label: current.source == WordLookupSource.localWordbook
                            ? '离线词典'
                            : '在线词典',
                        background: colors.panelTint,
                        foreground: colors.muted,
                        borderColor: colors.cardBorder,
                      )
                    else if (current.source == WordLookupSource.localWordbook)
                      _MetaPill(
                        label: '积累本',
                        background: colors.accentSoft,
                        foreground: colors.accent,
                        borderColor: colors.accentBorder,
                      )
                    else
                      _MetaPill(
                        label: '在线词典',
                        background: colors.panelTint,
                        foreground: colors.muted,
                        borderColor: colors.cardBorder,
                      ),
                  ],
                ),
              ),
            Divider(height: 1, color: colors.cardBorder),
            Flexible(
              child: Semantics(
                liveRegion: true,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(13, 10, 13, 10),
                  child: _buildBody(current),
                ),
              ),
            ),
            if (current != null) ...[
              Divider(height: 1, color: colors.cardBorder),
              Padding(
                padding: const EdgeInsets.fromLTRB(13, 7, 11, 7),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '悬停/点词查义 · Esc 关闭',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 10, color: colors.muted),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _SaveAction(
                      key: const ValueKey('study-word-save'),
                      isLocal: current.source == WordLookupSource.localWordbook,
                      saved: saved,
                      saving: saving,
                      allowSaveWhenLocal: allowSaveWhenLocal,
                      readingMode: readingMode,
                      colors: colors,
                      onSave: onSave,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBody(WordLookupResult? current) {
    final colors = _colors;
    if (loading) {
      return Row(
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: colors.accent,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '正在查询释义…',
            style: TextStyle(fontSize: 12, color: colors.secondary),
          ),
        ],
      );
    }

    if (error != null || current == null) {
      return Row(
        children: [
          Expanded(
            child: Text(
              error ?? '暂未查到 “$query” 的释义',
              style: TextStyle(fontSize: 12, color: colors.secondary),
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(
                foregroundColor: colors.accent,
                minimumSize: const Size(0, 26),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                textStyle: const TextStyle(fontSize: 11.5),
              ),
              child: const Text('重试'),
            ),
          ],
        ],
      );
    }

    final hasExample =
        current.example != null && current.example!.trim().isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        DefinitionLinesView(
          definition: current.definition,
          bodyStyle: TextStyle(fontSize: 13, height: 1.5, color: colors.text),
          tagStyle: TextStyle(
            fontSize: 10.5,
            height: 1.7,
            fontWeight: FontWeight.w600,
            color: colors.accent,
          ),
          lineSpacing: 3,
        ),
        if (hasExample) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            decoration: BoxDecoration(
              color: colors.panelTint,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  current.example!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.4,
                    color: colors.secondary,
                  ),
                ),
                if (current.exampleTranslation != null &&
                    current.exampleTranslation!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    current.exampleTranslation!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.4,
                      color: colors.muted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (readingMode && onExplainContext != null) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('study-word-explain-context'),
              onPressed: contextMeaningLoading ? null : onExplainContext,
              icon: contextMeaningLoading
                  ? SizedBox(
                      width: 13,
                      height: 13,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.6,
                        color: colors.accent,
                      ),
                    )
                  : const Icon(Icons.auto_awesome_outlined, size: 14),
              label: Text(
                contextMeaningLoading ? '分析语境中…' : '本句语境义（AI）',
                style: const TextStyle(fontSize: 11.5),
              ),
            ),
          ),
          if (contextMeaningError != null) ...[
            const SizedBox(height: 4),
            Text(
              contextMeaningError!,
              style: TextStyle(fontSize: 11, color: colors.danger),
            ),
          ],
          if (contextMeaning?.isNotEmpty == true) ...[
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: colors.accentSoft,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '本句语境义',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: colors.accent,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    contextMeaning!,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: colors.text,
                    ),
                  ),
                  if (onSaveContextMeaning != null) ...[
                    const SizedBox(height: 4),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        key: const ValueKey('study-word-save-context'),
                        onPressed: contextMeaningSaved
                            ? null
                            : onSaveContextMeaning,
                        child: Text(
                          contextMeaningSaved ? '语境义已保存' : '保存为语境义',
                          style: const TextStyle(fontSize: 11),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _PopoverIconButton extends StatelessWidget {
  const _PopoverIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.colors,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final ReaderColors colors;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            hoverColor: colors.hover,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(6),
              child: Icon(icon, size: 15, color: colors.secondary),
            ),
          ),
        ),
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.label,
    required this.background,
    required this.foreground,
    required this.borderColor,
  });

  final String label;
  final Color background;
  final Color foreground;
  final Color borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Text(label, style: TextStyle(fontSize: 10, color: foreground)),
    );
  }
}

class _SaveAction extends StatelessWidget {
  const _SaveAction({
    super.key,
    required this.isLocal,
    required this.saved,
    required this.saving,
    required this.onSave,
    this.allowSaveWhenLocal = false,
    this.readingMode = false,
    required this.colors,
  });

  final bool isLocal;
  final bool saved;
  final bool saving;
  final VoidCallback onSave;
  final bool allowSaveWhenLocal;
  final bool readingMode;
  final ReaderColors colors;

  @override
  Widget build(BuildContext context) {
    if (saved || (isLocal && !allowSaveWhenLocal && !readingMode)) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: colors.accentSoft,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: colors.accentBorder),
        ),
        child: Text(
          '✓ 已收藏',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: colors.accent,
          ),
        ),
      );
    }

    return Semantics(
      button: true,
      enabled: !saving,
      label: saving ? '正在保存到积累本' : '收藏到积累本',
      child: Material(
        color: colors.action,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          onTap: saving ? null : onSave,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            child: Text(
              saving ? '保存中…' : '+ 收藏到积累本',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: colors.onAction,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
