import 'package:material_ui/material_ui.dart';

import '../../../theme.dart';
import '../../domain/context_meaning.dart';
import '../reader_colors.dart';

/// 结构化展示 AI 语境义条目，兼容旧版非 JSON 纯文本。
class ContextMeaningView extends StatelessWidget {
  const ContextMeaningView({
    super.key,
    required this.rawText,
    required this.colors,
    this.compact = false,
    this.selectable = true,
    this.streaming = false,
  });

  final String rawText;
  final ReaderColors colors;
  final bool compact;
  final bool selectable;
  final bool streaming;

  @override
  Widget build(BuildContext context) {
    final parsed = streaming
        ? ContextMeaningResult.parsePartial(rawText)
        : ContextMeaningResult.parse(rawText);
    if (!parsed.hasItems) {
      final fallback = parsed.fallbackText ?? '';
      final style = TextStyle(
        fontSize: compact ? 12.5 : 13,
        height: 1.6,
        color: colors.text,
      );
      return selectable
          ? SelectableText(fallback, style: style)
          : Text(fallback, style: style);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < parsed.items.length; i++) ...[
          if (i > 0)
            Padding(
              padding: EdgeInsets.symmetric(vertical: compact ? 8 : 10),
              child: Divider(height: 1, thickness: 1, color: colors.cardBorder),
            ),
          _ContextMeaningItemBlock(
            key: ValueKey('context-meaning-item-$i'),
            index: i,
            item: parsed.items[i],
            colors: colors,
            compact: compact,
            selectable: selectable,
          ),
        ],
      ],
    );
  }
}

class _ContextMeaningItemBlock extends StatefulWidget {
  const _ContextMeaningItemBlock({
    super.key,
    required this.index,
    required this.item,
    required this.colors,
    required this.compact,
    required this.selectable,
  });

  final int index;
  final ContextMeaningItem item;
  final ReaderColors colors;
  final bool compact;
  final bool selectable;

  @override
  State<_ContextMeaningItemBlock> createState() =>
      _ContextMeaningItemBlockState();
}

class _ContextMeaningItemBlockState extends State<_ContextMeaningItemBlock> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final colors = widget.colors;
    final compact = widget.compact;
    final noteStyle = TextStyle(
      fontSize: compact ? 12 : 12.5,
      height: 1.6,
      color: colors.secondary,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (item.term.isNotEmpty || item.meaning.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (item.term.isNotEmpty)
                Text(
                  item.term,
                  style: TextStyle(
                    fontSize: compact ? 13 : 13.5,
                    fontWeight: FontWeight.w700,
                    color: colors.text,
                    height: 1.35,
                  ),
                ),
              if (item.meaning.isNotEmpty)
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
                    item.meaning,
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
        if (item.note.isNotEmpty) ...[
          if (item.term.isNotEmpty || item.meaning.isNotEmpty)
            const SizedBox(height: 5),
          widget.selectable
              ? SelectableText(item.note, style: noteStyle)
              : Text(item.note, style: noteStyle),
        ],
        if (item.hasDetail) ...[
          const SizedBox(height: 6),
          Semantics(
            button: true,
            expanded: _expanded,
            child: InkWell(
              key: ValueKey('context-meaning-detail-toggle-${widget.index}'),
              borderRadius: BorderRadius.circular(AppRadii.sm),
              onTap: () => setState(() => _expanded = !_expanded),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                child: Text(
                  _expanded ? '收起解析 ▴' : '详细解析 ▾',
                  style: TextStyle(
                    fontSize: compact ? 11.5 : 12,
                    fontWeight: FontWeight.w500,
                    color: colors.accent,
                  ),
                ),
              ),
            ),
          ),
          if (_expanded) ...[
            const SizedBox(height: 6),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: compact ? colors.panel : colors.panelTint,
                borderRadius: BorderRadius.circular(AppRadii.sm),
                border: Border.all(color: colors.cardBorder),
              ),
              child: widget.selectable
                  ? SelectableText(item.detail!, style: noteStyle)
                  : Text(item.detail!, style: noteStyle),
            ),
          ],
        ],
      ],
    );
  }
}
