import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../services/offline_dictionary_service.dart';
import '../services/word_lookup_service.dart';
import '../theme.dart';
import '../reading/domain/context_meaning.dart';
import '../reading/domain/models.dart';
import '../reading/domain/text_utils.dart';
import '../reading/presentation/reader_colors.dart';
import '../reading/presentation/widgets/context_meaning_view.dart';
import 'definition_lines_view.dart';
import 'ui_primitives.dart';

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
    this.isSaved = false,
  });

  final String text;
  final bool isWord;
  final TextStyle? style;
  final int? tokenIndex;
  final bool isSaved;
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
    this.savedLemmas = const {},
    this.highlightSavedWords = true,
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
  final Set<String> savedLemmas;
  final bool highlightSavedWords;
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
  AppPalette? _appliedPalette;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final palette = context.palette;
    if (_appliedPalette != palette) {
      _appliedPalette = palette;
      _rebuildTokens(palette);
    }
  }

  @override
  void didUpdateWidget(covariant InteractiveSentenceText oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 手势回调在点击时动态读取 widget.onWordTap，闭包引用变化无需重建全部手势识别器与分词。
    final palette = context.palette;
    if (oldWidget.text != widget.text ||
        oldWidget.style != widget.style ||
        _appliedPalette != palette ||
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
        !setEquals(oldWidget.savedLemmas, widget.savedLemmas) ||
        oldWidget.highlightSavedWords != widget.highlightSavedWords) {
      _hoveredTokenIndex = null;
      _appliedPalette = palette;
      _rebuildTokens(palette);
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

  void _rebuildTokens(AppPalette palette) {
    _disposeRecognizers();
    final segments = _buildInlineSegments(palette);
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
      final orderedCuts = cuts.toList()..sort();
      final isSaved =
          widget.highlightSavedWords &&
          token.isWord &&
          buildWordLookupCandidates(token.text).any(
            (candidate) =>
                widget.savedLemmas.contains(normalizeReadingLemma(candidate)),
          );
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
        if (isSaved) {
          final isDarkTextContext =
              ThemeData.estimateBrightnessForColor(
                widget.style.color ?? palette.ink,
              ) ==
              Brightness.light;
          final savedStyle = TextStyle(
            decoration: TextDecoration.underline,
            decorationColor: isDarkTextContext
                ? (palette.isDark ? palette.greenDeep : palette.greenBorder)
                : palette.green,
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
            isSaved: isSaved,
          ),
        );
      }
      if (!token.isWord) continue;
      final word = token.text;
      if (!widget.enabled) continue;
      _recognizers[index] = TapGestureRecognizer()
        ..onTapDown = (details) {
          _lastTapGlobal = details.globalPosition;
        }
        ..onTap = () {
          widget.onWordTap?.call(
            index + widget.tokenIndexOffset,
            word,
            _lastTapGlobal,
          );
        };
    }
    _tokens = List<_StyledToken>.unmodifiable(tokens);
  }

  List<_InlineSegment> _buildInlineSegments(AppPalette palette) {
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
            backgroundColor: widget.codeBackground ?? palette.panelTint,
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
          backgroundColor: widget.speechHighlightColor ?? palette.greenSoft,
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
    final palette = context.palette;
    return Text.rich(
      TextSpan(
        style: widget.style,
        children: [for (final token in _tokens) _buildTokenSpan(token, palette)],
      ),
    );
  }

  InlineSpan _buildTokenSpan(_StyledToken token, AppPalette palette) {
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
            backgroundColor: palette.greenSoft,
            color: palette.greenDeep,
            decoration: TextDecoration.underline,
            decorationColor: palette.green,
            decorationStyle: TextDecorationStyle.dotted,
          );
      tokenStyle = tokenStyle?.merge(activeStyle) ?? activeStyle;
    } else if (isHovered) {
      var hoveredStyle =
          widget.hoveredTokenStyle ??
          TextStyle(
            backgroundColor: palette.hover,
            decoration: TextDecoration.underline,
            decorationColor: palette.muted,
            decorationStyle: TextDecorationStyle.dotted,
          );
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
    this.onUnsave,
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
    this.onDragUpdate,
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
  final VoidCallback? onUnsave;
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
  final GestureDragUpdateCallback? onDragUpdate;
  final VoidCallback onClose;
  final VoidCallback onPointerEnter;
  final VoidCallback onPointerExit;

  ReaderColors _resolveColors(BuildContext context) =>
      readerColors ??
      ReaderColors.fromTheme(ReadingPageTheme.paper, context.palette);

  @override
  Widget build(BuildContext context) {
    final current = result;
    final colors = _resolveColors(context);
    final title = current?.lemma ?? query;
    final showRootTag =
        current != null &&
        current.lemma.trim().toLowerCase() != query.trim().toLowerCase();

    final header = Column(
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
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: colors.text,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (current != null &&
                        !current.hasDualPronunciation &&
                        current.pronunciation != null &&
                        current.pronunciation!.isNotEmpty) ...[
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          current.pronunciation!,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.muted,
                            fontFamily: 'Consolas',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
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
        if (current != null && current.hasDualPronunciation)
          Padding(
            padding: const EdgeInsets.fromLTRB(13, 0, 13, 6),
            child: Wrap(
              spacing: 10,
              runSpacing: 3,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _PhoneticChip(
                  label: '英',
                  ipa: current.pronunciationUk!,
                  colors: colors,
                ),
                _PhoneticChip(
                  label: '美',
                  ipa: current.pronunciationUs!,
                  colors: colors,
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
                    label:
                        current.source == WordLookupSource.localWordbook ||
                            current.source == WordLookupSource.offlineDictionary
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
                else if (current.source == WordLookupSource.offlineDictionary)
                  _MetaPill(
                    label: '离线词典',
                    background: colors.panelTint,
                    foreground: colors.muted,
                    borderColor: colors.cardBorder,
                  )
                else
                  _MetaPill(
                    label: '在线词典',
                    background: colors.panelTint,
                    foreground: colors.muted,
                    borderColor: colors.cardBorder,
                  ),
                if (current.examTags.isNotEmpty)
                  _MetaPill(
                    label: current.examTags.join(' · '),
                    background: colors.panelTint,
                    foreground: colors.secondary,
                    borderColor: colors.cardBorder,
                  ),
                if (current.collinsStars > 0)
                  _MetaPill(
                    label: '柯林斯 ★${current.collinsStars}',
                    background: colors.accentSoft,
                    foreground: colors.accent,
                    borderColor: colors.accentBorder,
                  ),
                if (current.isOxford3000)
                  _MetaPill(
                    label: '牛津3000',
                    background: colors.panelTint,
                    foreground: colors.secondary,
                    borderColor: colors.cardBorder,
                  ),
              ],
            ),
          ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final popoverWidth = math.max(
          0.0,
          math.min(320.0, availableWidth - 24.0),
        );
        return MouseRegion(
          onEnter: (_) => onPointerEnter(),
          onExit: (_) => onPointerExit(),
          child: Container(
            width: popoverWidth,
            constraints: BoxConstraints(maxHeight: readingMode ? 390 : 310),
            decoration: BoxDecoration(
              color: colors.panel,
              borderRadius: BorderRadius.circular(AppRadii.lg),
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
                if (onDragUpdate != null)
                  _PopoverDragRegion(
                    onDragUpdate: onDragUpdate!,
                    child: header,
                  )
                else
                  header,
                Divider(height: 1, color: colors.cardBorder),
                Flexible(
                  child: Semantics(
                    liveRegion: true,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(13, 10, 13, 10),
                      child: _buildBody(current, colors),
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
                            style: TextStyle(fontSize: 11.5, color: colors.muted),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _SaveAction(
                          key: const ValueKey('study-word-save'),
                          isLocal:
                              current.source == WordLookupSource.localWordbook,
                          saved: saved,
                          saving: saving,
                          allowSaveWhenLocal: allowSaveWhenLocal,
                          readingMode: readingMode,
                          colors: colors,
                          onSave: onSave,
                          onUnsave: onUnsave,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody(WordLookupResult? current, ReaderColors colors) {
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
            style: TextStyle(fontSize: 12.5, color: colors.secondary),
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
              style: TextStyle(fontSize: 12.5, color: colors.secondary),
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(width: 8),
            AppButton(
              label: '重试',
              variant: AppButtonVariant.ghost,
              size: AppButtonSize.compact,
              foregroundColor: colors.accent,
              focusRingColor: colors.focusRing,
              onPressed: onRetry,
            ),
          ],
        ],
      );
    }

    final examples = current.examples;
    final hasExamples = examples.isNotEmpty;
    final hasExample =
        hasExamples ||
        (current.example != null && current.example!.trim().isNotEmpty);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        DefinitionLinesView(
          definition: current.definition,
          bodyStyle: TextStyle(fontSize: 13, height: 1.5, color: colors.text),
          tagStyle: TextStyle(
            fontSize: 11.5,
            height: 1.6,
            fontWeight: FontWeight.w600,
            color: colors.accent,
          ),
          lineSpacing: 3,
        ),
        if (current.wordForms.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '词形  ',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                    color: colors.secondary,
                  ),
                ),
                TextSpan(
                  text: current.wordForms.join(' · '),
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.45,
                    color: colors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
        if (hasExample) ...[
          const SizedBox(height: 8),
          _ExamplesSection(
            examples: hasExamples
                ? examples
                : [
                    DictionaryExample(
                      en: current.example!,
                      zh: current.exampleTranslation,
                    ),
                  ],
            colors: colors,
          ),
        ],
        if (current.englishDefinition != null &&
            current.englishDefinition!.trim().isNotEmpty) ...[
          const SizedBox(height: 8),
          _EnglishDefinitionSection(
            definition: current.englishDefinition!.trim(),
            colors: colors,
          ),
        ],
        if (readingMode && onExplainContext != null) ...[
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: AppButton(
              key: const ValueKey('study-word-explain-context'),
              label: contextMeaningLoading ? '分析语境中…' : '本句语境义（AI）',
              icon: Icons.auto_awesome_outlined,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.compact,
              loading: contextMeaningLoading,
              foregroundColor: colors.accent,
              backgroundColor: colors.panelTint,
              borderColor: colors.cardBorder,
              focusRingColor: colors.focusRing,
              onPressed: contextMeaningLoading ? null : onExplainContext,
            ),
          ),
          if (contextMeaningError != null) ...[
            const SizedBox(height: 4),
            Text(
              contextMeaningError!,
              style: TextStyle(fontSize: 12, color: colors.danger),
            ),
          ],
          if (contextMeaning?.isNotEmpty == true &&
              (!contextMeaningLoading ||
                  ContextMeaningResult.parsePartial(contextMeaning!).hasItems)) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.panelTint,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '本句语境义',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: colors.accent,
                        ),
                      ),
                      if (contextMeaningLoading) ...[
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 11,
                          height: 11,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.5,
                            color: colors.accent,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  ContextMeaningView(
                    rawText: contextMeaning!,
                    colors: colors,
                    compact: true,
                    selectable: false,
                    streaming: contextMeaningLoading,
                  ),
                  if (!contextMeaningLoading &&
                      onSaveContextMeaning != null) ...[
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerRight,
                      child: AppButton(
                        key: const ValueKey('study-word-save-context'),
                        label: contextMeaningSaved
                            ? '语境义已保存'
                            : (saving ? '保存中…' : '保存为语境义'),
                        variant: AppButtonVariant.ghost,
                        size: AppButtonSize.compact,
                        loading: saving && !contextMeaningSaved,
                        foregroundColor: colors.accent,
                        focusRingColor: colors.focusRing,
                        onPressed: (contextMeaningSaved || saving)
                            ? null
                            : onSaveContextMeaning,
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

class _PhoneticChip extends StatelessWidget {
  const _PhoneticChip({
    required this.label,
    required this.ipa,
    required this.colors,
  });

  final String label;
  final String ipa;
  final ReaderColors colors;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: colors.accent,
          ),
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            ipa,
            style: TextStyle(
              fontSize: 11.5,
              color: colors.muted,
              fontFamily: 'Consolas',
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _ExamplesSection extends StatefulWidget {
  const _ExamplesSection({
    required this.examples,
    required this.colors,
  });

  final List<DictionaryExample> examples;
  final ReaderColors colors;

  @override
  State<_ExamplesSection> createState() => _ExamplesSectionState();
}

class _ExamplesSectionState extends State<_ExamplesSection> {
  var _expanded = false;

  @override
  void didUpdateWidget(covariant _ExamplesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.examples != widget.examples) {
      _expanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final primary = widget.examples.first;
    final extras = widget.examples.length > 1
        ? widget.examples.sublist(1)
        : const <DictionaryExample>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _ExampleCard(example: primary, colors: colors),
        if (extras.isNotEmpty) ...[
          const SizedBox(height: 4),
          InkWell(
            key: const ValueKey('study-word-toggle-more-examples'),
            onTap: () => setState(() => _expanded = !_expanded),
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
              child: Text(
                _expanded ? '收起例句 ▴' : '更多例句 (${extras.length}) ▾',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: colors.accent,
                ),
              ),
            ),
          ),
          if (_expanded) ...[
            for (final item in extras) ...[
              const SizedBox(height: 5),
              _ExampleCard(example: item, colors: colors),
            ],
          ],
        ],
      ],
    );
  }
}

class _ExampleCard extends StatelessWidget {
  const _ExampleCard({
    required this.example,
    required this.colors,
  });

  final DictionaryExample example;
  final ReaderColors colors;

  @override
  Widget build(BuildContext context) {
    final senseLabel = example.senseLabel;
    return Container(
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
          if (senseLabel.isNotEmpty) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 3),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: colors.accentSoft,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                senseLabel,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: colors.accent,
                ),
              ),
            ),
          ],
          Text(
            example.en,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.45,
              color: colors.secondary,
            ),
          ),
          if (example.zh != null && example.zh!.trim().isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              example.zh!,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: colors.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _PopoverDragRegion extends StatefulWidget {
  const _PopoverDragRegion({
    required this.onDragUpdate,
    required this.child,
  });

  final GestureDragUpdateCallback onDragUpdate;
  final Widget child;

  @override
  State<_PopoverDragRegion> createState() => _PopoverDragRegionState();
}

class _PopoverDragRegionState extends State<_PopoverDragRegion> {
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: _dragging
          ? SystemMouseCursors.grabbing
          : SystemMouseCursors.grab,
      child: GestureDetector(
        key: const ValueKey('study-word-drag-handle'),
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) => setState(() => _dragging = true),
        onPanUpdate: widget.onDragUpdate,
        onPanEnd: (_) => setState(() => _dragging = false),
        onPanCancel: () => setState(() => _dragging = false),
        child: widget.child,
      ),
    );
  }
}

class _EnglishDefinitionSection extends StatefulWidget {
  const _EnglishDefinitionSection({
    required this.definition,
    required this.colors,
  });

  final String definition;
  final ReaderColors colors;

  @override
  State<_EnglishDefinitionSection> createState() =>
      _EnglishDefinitionSectionState();
}

class _EnglishDefinitionSectionState extends State<_EnglishDefinitionSection> {
  var _expanded = false;

  @override
  void didUpdateWidget(covariant _EnglishDefinitionSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.definition != widget.definition) {
      _expanded = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        InkWell(
          key: const ValueKey('study-word-toggle-en-def'),
          onTap: () => setState(() => _expanded = !_expanded),
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
            child: Text(
              _expanded ? '收起英英释义 ▴' : '英英释义 ▾',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: colors.accent,
              ),
            ),
          ),
        ),
        if (_expanded) ...[
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
            decoration: BoxDecoration(
              color: colors.panelTint,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.cardBorder),
            ),
            child: DefinitionLinesView(
              definition: widget.definition,
              bodyStyle: TextStyle(
                fontSize: 12,
                height: 1.45,
                color: colors.secondary,
              ),
              tagStyle: TextStyle(
                fontSize: 11,
                height: 1.55,
                fontWeight: FontWeight.w600,
                color: colors.accent,
              ),
              lineSpacing: 2,
            ),
          ),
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
    return AppIconButton(
      icon: icon,
      tooltip: tooltip,
      semanticLabel: tooltip,
      size: 32,
      iconSize: 16,
      iconColor: colors.secondary,
      focusRingColor: colors.focusRing,
      onPressed: onTap,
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Text(label, style: TextStyle(fontSize: 11.5, color: foreground)),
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
    this.onUnsave,
    this.allowSaveWhenLocal = false,
    this.readingMode = false,
    required this.colors,
  });

  final bool isLocal;
  final bool saved;
  final bool saving;
  final VoidCallback onSave;
  final VoidCallback? onUnsave;
  final bool allowSaveWhenLocal;
  final bool readingMode;
  final ReaderColors colors;

  @override
  Widget build(BuildContext context) {
    if (saved && onUnsave != null) {
      final unsaveButton = AppButton(
        label: saving ? '取消中…' : '取消收藏',
        variant: AppButtonVariant.ghost,
        size: AppButtonSize.compact,
        loading: saving,
        foregroundColor: colors.secondary,
        focusRingColor: colors.focusRing,
        onPressed: saving ? null : onUnsave,
      );
      if (readingMode) return unsaveButton;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            constraints: const BoxConstraints(minHeight: 30),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: colors.accentSoft,
              borderRadius: BorderRadius.circular(AppRadii.pill),
              border: Border.all(color: colors.accentBorder),
            ),
            alignment: Alignment.center,
            child: Text(
              '✓ 已收藏',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colors.accent,
              ),
            ),
          ),
          const SizedBox(width: 4),
          unsaveButton,
        ],
      );
    }
    if (saved || (isLocal && !allowSaveWhenLocal && !readingMode)) {
      return Container(
        constraints: const BoxConstraints(minHeight: 32),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: colors.accentSoft,
          borderRadius: BorderRadius.circular(AppRadii.pill),
          border: Border.all(color: colors.accentBorder),
        ),
        alignment: Alignment.center,
        child: Text(
          '✓ 已收藏',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: colors.accent,
          ),
        ),
      );
    }

    return AppButton(
      label: saving ? '保存中…' : '+ 收藏到积累本',
      variant: AppButtonVariant.primary,
      size: AppButtonSize.compact,
      loading: saving,
      semanticLabel: saving ? '正在保存到积累本' : '收藏到积累本',
      backgroundColor: colors.action,
      foregroundColor: colors.onAction,
      focusRingColor: colors.focusRing,
      onPressed: saving ? null : onSave,
    );
  }
}
