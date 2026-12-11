import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show SelectedContent;

import '../../domain/models.dart';
import '../reader_colors.dart';
import '../reading_markdown_text.dart';

class ReaderParagraphLocator extends StatelessWidget {
  const ReaderParagraphLocator({
    super.key,
    required this.progress,
    required this.colors,
    required this.onJump,
  });

  final ValueNotifier<double> progress;
  final ReaderColors colors;
  final ValueChanged<double> onJump;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: LayoutBuilder(
        builder: (context, constraints) {
          void jump(double localY) {
            if (constraints.maxHeight <= 0) return;
            onJump(localY / constraints.maxHeight);
          }

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) => jump(details.localPosition.dy),
            onVerticalDragStart: (details) => jump(details.localPosition.dy),
            onVerticalDragUpdate: (details) => jump(details.localPosition.dy),
            child: ValueListenableBuilder<double>(
              valueListenable: progress,
              builder: (context, value, _) {
                final trackHeight = constraints.maxHeight;
                final thumbTop = ((trackHeight - 24) * value.clamp(0.0, 1.0))
                    .toDouble();
                return Stack(
                  children: [
                    Positioned(
                      top: 0,
                      bottom: 0,
                      left: 7,
                      width: 4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.border,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    Positioned(
                      top: thumbTop,
                      left: 2,
                      right: 2,
                      height: 24,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.accent,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x33000000),
                              blurRadius: 4,
                              offset: Offset(0, 1),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class ReaderColumnLayout {
  const ReaderColumnLayout({
    required this.contentLeft,
    required this.contentWidth,
    required this.actionsLeft,
  });

  static const double actionsWidth = 128.0;
  static const double actionsGap = 8.0;
  static const double actionsTrack = actionsWidth + actionsGap;
  static const double minContentWidth = 240.0;

  final double contentLeft;
  final double contentWidth;
  final double? actionsLeft;

  static ReaderColumnLayout resolve({
    required double availableWidth,
    required double preferredContentWidth,
    required bool focusMode,
  }) {
    if (availableWidth <= 0) {
      return const ReaderColumnLayout(
        contentLeft: 0,
        contentWidth: 0,
        actionsLeft: null,
      );
    }
    if (focusMode) {
      final contentWidth = math.min(preferredContentWidth, availableWidth);
      return ReaderColumnLayout(
        contentLeft: (availableWidth - contentWidth) / 2,
        contentWidth: contentWidth,
        actionsLeft: null,
      );
    }
    final maxContentWidth = math.max(0.0, availableWidth - actionsTrack);
    if (maxContentWidth >= minContentWidth) {
      final contentWidth = math.min(preferredContentWidth, maxContentWidth);
      final centeredLeft = (availableWidth - contentWidth) / 2;
      final maxLeft = availableWidth - contentWidth - actionsTrack;
      final contentLeft = centeredLeft.clamp(0.0, maxLeft).toDouble();
      return ReaderColumnLayout(
        contentLeft: contentLeft,
        contentWidth: contentWidth,
        actionsLeft: contentLeft + contentWidth + actionsGap,
      );
    }
    final contentWidth = math.min(preferredContentWidth, availableWidth);
    return ReaderColumnLayout(
      contentLeft: (availableWidth - contentWidth) / 2,
      contentWidth: contentWidth,
      actionsLeft: null,
    );
  }
}

class ReaderParagraphBlock extends StatefulWidget {
  const ReaderParagraphBlock({
    super.key,
    required this.index,
    required this.text,
    required this.fontSize,
    required this.lineHeight,
    required this.fontFamily,
    required this.colors,
    required this.focusMode,
    required this.contentWidth,
    required this.lookupEnabled,
    required this.activeTokenIndex,
    this.highlightQuery,
    this.highlightMatchIndex,
    this.speechHighlightQuery,
    this.bilingualMode = false,
    this.translation,
    this.streamingTranslation,
    this.translationLoading = false,
    this.translationError,
    this.onTranslate,
    this.onRetranslate,
    required this.annotations,
    this.savedLemmas = const {},
    this.highlightSavedWords = true,
    this.selectionKey,
    this.onAnnotationTap,
    this.onWordHoverEnter,
    this.onWordHoverExit,
    required this.onWordTap,
    required this.onToggleBookmark,
    required this.onEditNote,
    required this.onSpeak,
    required this.onOpenTools,
    required this.onSelectionChanged,
    required this.onSelectionPointerUp,
  });

  final int index;
  final String text;
  final double fontSize;
  final double lineHeight;
  final String fontFamily;
  final ReaderColors colors;
  final bool focusMode;
  final double contentWidth;
  final bool lookupEnabled;
  final int? activeTokenIndex;
  final String? highlightQuery;
  final int? highlightMatchIndex;
  final String? speechHighlightQuery;
  final bool bilingualMode;
  final String? translation;
  final String? streamingTranslation;
  final bool translationLoading;
  final String? translationError;
  final VoidCallback? onTranslate;
  final VoidCallback? onRetranslate;
  final List<ReadingAnnotation> annotations;
  final Set<String> savedLemmas;
  final bool highlightSavedWords;
  final GlobalKey<SelectionAreaState>? selectionKey;
  final ValueChanged<ReadingAnnotation>? onAnnotationTap;
  final void Function(int tokenIndex, String word, Offset position)?
  onWordHoverEnter;
  final void Function(int tokenIndex)? onWordHoverExit;
  final void Function(int tokenIndex, String word, Offset position) onWordTap;
  final VoidCallback onToggleBookmark;
  final VoidCallback onEditNote;
  final VoidCallback onSpeak;
  final VoidCallback onOpenTools;
  final ValueChanged<SelectedContent?> onSelectionChanged;
  final ValueChanged<Offset> onSelectionPointerUp;

  @override
  State<ReaderParagraphBlock> createState() => _ReaderParagraphBlockState();
}

class _ReaderParagraphBlockState extends State<ReaderParagraphBlock> {
  bool _hovered = false;
  bool _focused = false;

  bool get _actionsVisible => _hovered || _focused;

  @override
  Widget build(BuildContext context) {
    final bookmark = widget.annotations.any(
      (item) => item.kind == ReadingAnnotationKind.bookmark,
    );
    final note = widget.annotations
        .where((item) => item.kind == ReadingAnnotationKind.note)
        .firstOrNull;
    return Focus(
      canRequestFocus: false,
      onFocusChange: (focused) {
        if (_focused != focused) setState(() => _focused = focused);
      },
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final layout = ReaderColumnLayout.resolve(
              availableWidth: constraints.maxWidth,
              preferredContentWidth: widget.contentWidth,
              focusMode: widget.focusMode,
            );
            final content = _buildContent();
            final positionedContent = Padding(
              padding: EdgeInsets.only(left: layout.contentLeft),
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(width: layout.contentWidth, child: content),
              ),
            );
            if (widget.focusMode) {
              return positionedContent;
            }
            final actions = _buildActions(bookmark: bookmark, note: note);
            final actionsLeft = layout.actionsLeft;
            if (actionsLeft != null) {
              return Stack(
                children: [
                  positionedContent,
                  Positioned(top: 0, left: actionsLeft, child: actions),
                ],
              );
            }
            return Padding(
              padding: EdgeInsets.only(left: layout.contentLeft),
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: layout.contentWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(alignment: Alignment.centerRight, child: actions),
                      content,
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildActions({
    required bool bookmark,
    required ReadingAnnotation? note,
  }) {
    final hasMarks = bookmark || note != null;
    final restingOpacity = hasMarks ? 0.88 : 0.16;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 140),
      opacity: _actionsVisible ? 1.0 : restingOpacity,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _actionIconButton(
            tooltip: bookmark ? '移除书签' : '收藏段落',
            onPressed: widget.onToggleBookmark,
            icon: bookmark ? Icons.bookmark : Icons.bookmark_border,
            color: bookmark ? widget.colors.accent : widget.colors.muted,
          ),
          _actionIconButton(
            tooltip: note == null ? '添加笔记' : '编辑笔记',
            onPressed: widget.onEditNote,
            icon: note == null ? Icons.note_add_outlined : Icons.note_outlined,
            color: note == null ? widget.colors.muted : widget.colors.accent,
          ),
          _actionIconButton(
            tooltip: '朗读段落',
            onPressed: widget.onSpeak,
            icon: Icons.volume_up_outlined,
            color: widget.colors.muted,
          ),
          _actionIconButton(
            tooltip: '段落翻译与逐句工具',
            onPressed: widget.onOpenTools,
            icon: Icons.translate,
            color: widget.colors.muted,
          ),
        ],
      ),
    );
  }

  Widget _actionIconButton({
    required String tooltip,
    required VoidCallback onPressed,
    required IconData icon,
    required Color color,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      constraints: const BoxConstraints.tightFor(width: 32, height: 32),
      padding: EdgeInsets.zero,
      style: IconButton.styleFrom(
        hoverColor: widget.colors.hover,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      icon: Icon(icon, size: 15.5, color: color),
    );
  }

  Widget _buildContent() {
    final note = widget.annotations
        .where((item) => item.kind == ReadingAnnotationKind.note)
        .firstOrNull;
    final phraseAnnotations = widget.annotations
        .where((item) => item.kind == ReadingAnnotationKind.phrase)
        .toList(growable: false);
    final style = TextStyle(
      fontSize: widget.fontSize,
      height: widget.lineHeight,
      fontFamily: widget.fontFamily,
      fontWeight: FontWeight.w400,
      color: widget.colors.text,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Listener(
            onPointerUp: (event) => widget.onSelectionPointerUp(event.position),
            child: SelectionArea(
              key: widget.selectionKey,
              onSelectionChanged: widget.onSelectionChanged,
              child: ReadingMarkdownText(
                text: widget.text,
                style: style,
                lookupEnabled: widget.lookupEnabled,
                colors: widget.colors,
                activeTokenIndex: widget.activeTokenIndex,
                highlightQuery: widget.highlightQuery,
                highlightMatchIndex: widget.highlightMatchIndex,
                speechHighlightQuery: widget.speechHighlightQuery,
                annotations: phraseAnnotations,
                savedLemmas: widget.savedLemmas,
                highlightSavedWords: widget.highlightSavedWords,
                onAnnotationTap: widget.onAnnotationTap,
                onWordHoverEnter: widget.onWordHoverEnter,
                onWordHoverExit: widget.onWordHoverExit,
                onWordTap: widget.onWordTap,
              ),
            ),
          ),
          if (widget.bilingualMode) ...[
            const SizedBox(height: 8),
            Container(
              key: ValueKey('reading-paragraph-translation-${widget.index}'),
              width: double.infinity,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: widget.colors.panelTint,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: widget.colors.cardBorder),
              ),
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 10, 13, 10),
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: widget.colors.accent, width: 2.5),
                  ),
                ),
                child: widget.translationLoading
                    ? widget.streamingTranslation?.trim().isNotEmpty == true
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    SizedBox(
                                      width: 11,
                                      height: 11,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 1.5,
                                        color: widget.colors.accent,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      '正在生成本段译文…',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: widget.colors.muted,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  widget.streamingTranslation!,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    height: 1.65,
                                    color: widget.colors.secondary,
                                  ),
                                ),
                              ],
                            )
                          : Row(
                              children: [
                                SizedBox(
                                  width: 13,
                                  height: 13,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 1.5,
                                    color: widget.colors.accent,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Text(
                                  '正在生成本段译文…',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: widget.colors.muted,
                                  ),
                                ),
                              ],
                            )
                    : widget.translationError != null
                    ? Row(
                        children: [
                          Expanded(
                            child: Text(
                              widget.translationError!,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: widget.colors.danger,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: widget.onTranslate,
                            child: const Text('重试'),
                          ),
                        ],
                      )
                    : widget.translation != null
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              widget.translation!,
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.65,
                                color: widget.colors.secondary,
                              ),
                            ),
                          ),
                          if (widget.onRetranslate != null)
                            IconButton(
                              key: ValueKey(
                                'reading-paragraph-retranslate-${widget.index}',
                              ),
                              tooltip: '重新翻译本段',
                              onPressed: widget.onRetranslate,
                              constraints: const BoxConstraints.tightFor(
                                width: 26,
                                height: 26,
                              ),
                              padding: EdgeInsets.zero,
                              visualDensity: VisualDensity.compact,
                              icon: Icon(
                                Icons.refresh,
                                size: 14,
                                color: widget.colors.muted,
                              ),
                            ),
                        ],
                      )
                    : Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: widget.onTranslate,
                          icon: const Icon(Icons.translate, size: 14),
                          label: const Text('翻译本段'),
                        ),
                      ),
              ),
            ),
          ],
          if (note?.note?.isNotEmpty == true) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
              decoration: BoxDecoration(
                color: widget.colors.noteTint,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: widget.colors.cardBorder),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.note_outlined,
                    size: 14,
                    color: widget.colors.accent,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      note!.note!,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.55,
                        color: widget.colors.secondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
