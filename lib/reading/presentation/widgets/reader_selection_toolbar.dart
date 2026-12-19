import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../theme.dart';
import '../../../widgets/ui_primitives.dart';
import '../../domain/context_meaning.dart';
import '../../domain/models.dart';
import '../reader_colors.dart';
import 'context_meaning_view.dart';
import 'sentence_analysis_view.dart';

class ReadingSelectionToolbar extends StatelessWidget {
  const ReadingSelectionToolbar({
    super.key,
    required this.colors,
    required this.onExplain,
    required this.onTranslate,
    required this.onAnalyze,
    required this.onSpeak,
    this.saved = false,
    required this.onSave,
    required this.onClose,
  });

  final ReaderColors colors;
  final VoidCallback onExplain;
  final VoidCallback onTranslate;
  final VoidCallback onAnalyze;
  final VoidCallback onSpeak;
  final bool saved;
  final VoidCallback onSave;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final viewportWidth = MediaQuery.sizeOf(context).width;
    final maxWidth = math.max(200.0, viewportWidth - 16.0);
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(AppRadii.md),
      color: colors.panel,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth, minHeight: 46),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(color: colors.border),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ToolbarAction(
                  key: const ValueKey('reading-selection-explain'),
                  icon: Icons.auto_awesome_outlined,
                  label: 'AI 语境义',
                  colors: colors,
                  onTap: onExplain,
                ),
                _ToolbarAction(
                  key: const ValueKey('reading-selection-translate'),
                  icon: Icons.translate,
                  label: '翻译',
                  colors: colors,
                  onTap: onTranslate,
                ),
                _ToolbarAction(
                  key: const ValueKey('reading-selection-analyze'),
                  icon: Icons.account_tree_outlined,
                  label: '难句分析',
                  colors: colors,
                  onTap: onAnalyze,
                ),
                _ToolbarAction(
                  key: const ValueKey('reading-selection-speak'),
                  icon: Icons.volume_up_outlined,
                  label: '朗读',
                  colors: colors,
                  onTap: onSpeak,
                ),
                _ToolbarAction(
                  key: const ValueKey('reading-selection-save'),
                  icon: saved
                      ? Icons.bookmark_remove_outlined
                      : Icons.bookmark_add_outlined,
                  label: saved ? '取消收藏' : '收藏',
                  colors: colors,
                  onTap: onSave,
                ),
                const SizedBox(width: 2),
                AppIconButton(
                  tooltip: '关闭',
                  onPressed: onClose,
                  icon: Icons.close,
                  size: AppControlSizes.iconButtonCompact,
                  iconSize: 17,
                  color: colors.muted,
                  focusRingColor: colors.focusRing,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolbarAction extends StatefulWidget {
  const _ToolbarAction({
    super.key,
    required this.icon,
    required this.label,
    required this.colors,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final ReaderColors colors;
  final VoidCallback onTap;

  @override
  State<_ToolbarAction> createState() => _ToolbarActionState();
}

class _ToolbarActionState extends State<_ToolbarAction> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.label,
      child: Tooltip(
        message: widget.label,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.sm),
          hoverColor: Colors.transparent,
          splashFactory: NoSplash.splashFactory,
          onHover: (hovered) {
            if (_hovered != hovered) setState(() => _hovered = hovered);
          },
          onFocusChange: (focused) {
            if (_focused != focused) setState(() => _focused = focused);
          },
          onTap: widget.onTap,
          child: Container(
            constraints: const BoxConstraints(
              minHeight: AppControlSizes.buttonCompact,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
              color: _hovered ? widget.colors.hover : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadii.sm),
              border: _focused
                  ? Border.all(color: widget.colors.focusRing, width: 2.0)
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(widget.icon, size: 17, color: widget.colors.secondary),
                const SizedBox(width: 5),
                Text(
                  widget.label,
                  style: TextStyle(fontSize: 12.5, color: widget.colors.text),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ReaderSelectionResultCard extends StatefulWidget {
  const ReaderSelectionResultCard({
    super.key,
    required this.title,
    required this.text,
    required this.loading,
    required this.colors,
    required this.onClose,
    this.onRefresh,
    this.onDragUpdate,
    this.structuredContextMeaning = false,
    this.structuredSentenceAnalysis = false,
    this.isError = false,
  });

  final String title;
  final String? text;
  final bool loading;
  final ReaderColors colors;
  final VoidCallback onClose;
  final VoidCallback? onRefresh;
  final GestureDragUpdateCallback? onDragUpdate;
  final bool structuredContextMeaning;
  final bool structuredSentenceAnalysis;
  final bool isError;

  @override
  State<ReaderSelectionResultCard> createState() =>
      _ReaderSelectionResultCardState();
}

class _ReaderSelectionResultCardState extends State<ReaderSelectionResultCard> {
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final colors = widget.colors;
    final hasText = widget.text != null && widget.text!.isNotEmpty;
    final hasRenderableStream = widget.structuredContextMeaning
        ? (hasText && ContextMeaningResult.parsePartial(widget.text!).hasItems)
        : hasText;
    final draggable = widget.onDragUpdate != null;
    final viewportSize = MediaQuery.sizeOf(context);
    final cardWidth = math.min(
      360.0,
      math.max(240.0, viewportSize.width - 16.0),
    );
    final maxCardHeight = math.min(
      380.0,
      math.max(200.0, viewportSize.height - 32.0),
    );
    Widget titleArea = Row(
      children: [
        if (draggable) ...[
          Icon(Icons.drag_indicator, size: 15, color: colors.muted),
          const SizedBox(width: 4),
        ],
        Expanded(
          child: Text(
            widget.title,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: colors.text,
            ),
          ),
        ),
      ],
    );
    if (draggable) {
      titleArea = MouseRegion(
        cursor: _dragging
            ? SystemMouseCursors.grabbing
            : SystemMouseCursors.grab,
        child: GestureDetector(
          key: const ValueKey('reading-selection-result-drag-handle'),
          behavior: HitTestBehavior.opaque,
          onPanStart: (_) => setState(() => _dragging = true),
          onPanUpdate: widget.onDragUpdate,
          onPanEnd: (_) => setState(() => _dragging = false),
          onPanCancel: () => setState(() => _dragging = false),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: titleArea,
          ),
        ),
      );
    }
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(AppRadii.md),
      color: colors.panel,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: cardWidth,
          maxHeight: maxCardHeight,
        ),
        child: Container(
          width: cardWidth,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadii.md),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(draggable ? 8 : 14, 6, 8, 6),
                child: Row(
                  children: [
                    Expanded(child: titleArea),
                    if (widget.loading && hasRenderableStream)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.6,
                            color: colors.accent,
                          ),
                        ),
                      )
                    else if (!widget.loading && widget.onRefresh != null)
                      AppIconButton(
                        key: const ValueKey('reading-selection-result-refresh'),
                        tooltip: '重新生成',
                        onPressed: widget.onRefresh,
                        icon: Icons.refresh,
                        size: AppControlSizes.iconButtonCompact,
                        iconSize: 16,
                        color: colors.muted,
                        focusRingColor: colors.focusRing,
                      ),
                    AppIconButton(
                      tooltip: '关闭',
                      onPressed: widget.onClose,
                      icon: Icons.close,
                      size: AppControlSizes.iconButtonCompact,
                      iconSize: 17,
                      color: colors.muted,
                      focusRingColor: colors.focusRing,
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: colors.cardBorder),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(14),
                  child: widget.loading && !hasRenderableStream
                      ? Row(
                          children: [
                            SizedBox(
                              width: 15,
                              height: 15,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.8,
                                color: colors.accent,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '正在生成…',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: colors.secondary,
                              ),
                            ),
                          ],
                        )
                      : widget.isError
                      ? SelectableText(
                          widget.text ?? '',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.6,
                            color: colors.danger,
                          ),
                        )
                      : widget.structuredContextMeaning && hasText
                      ? ContextMeaningView(
                          rawText: widget.text!,
                          colors: colors,
                          compact: false,
                          selectable: true,
                          streaming: widget.loading,
                        )
                      : widget.structuredSentenceAnalysis && hasText
                      ? SentenceAnalysisView(
                          rawText: widget.text!,
                          colors: colors,
                          compact: false,
                          selectable: true,
                        )
                      : SelectableText(
                          widget.text ?? '',
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.65,
                            color: colors.text,
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ReaderSavedWordHoverCard extends StatelessWidget {
  const ReaderSavedWordHoverCard({
    super.key,
    required this.saved,
    required this.colors,
  });

  final SavedWordContext saved;
  final ReaderColors colors;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(AppRadii.md),
      color: colors.panel,
      child: Container(
        width: 280,
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    saved.lemma,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: colors.text,
                    ),
                  ),
                ),
                Icon(Icons.bookmark, size: 15, color: colors.accent),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              saved.contextMeaning?.trim().isNotEmpty == true
                  ? formatContextMeaningPlainText(saved.contextMeaning!)
                  : saved.definition,
              style: TextStyle(fontSize: 13, height: 1.5, color: colors.text),
            ),
            const SizedBox(height: 7),
            Text(
              saved.sentence,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, height: 1.45, color: colors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
