import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../reader_colors.dart';

class ReadingSelectionToolbar extends StatelessWidget {
  const ReadingSelectionToolbar({
    super.key,
    required this.colors,
    required this.onExplain,
    required this.onTranslate,
    required this.onAnalyze,
    required this.onSpeak,
    required this.onHighlight,
    required this.onSave,
    required this.onClose,
  });

  final ReaderColors colors;
  final VoidCallback onExplain;
  final VoidCallback onTranslate;
  final VoidCallback onAnalyze;
  final VoidCallback onSpeak;
  final ValueChanged<String> onHighlight;
  final VoidCallback onSave;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(10),
      color: colors.panel,
      child: Container(
        width: 610,
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.border),
        ),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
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
              PopupMenuButton<String>(
                key: const ValueKey('reading-selection-highlight'),
                tooltip: '划线高亮',
                color: colors.panel,
                icon: Icon(
                  Icons.highlight_outlined,
                  size: 18,
                  color: colors.secondary,
                ),
                itemBuilder: (context) => [
                  for (final item in readingHighlightPalette)
                    PopupMenuItem(
                      value: item.value,
                      child: Row(
                        children: [
                          Container(
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              color: item.color,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: colors.border),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            item.label,
                            style: TextStyle(color: colors.text),
                          ),
                        ],
                      ),
                    ),
                ],
                onSelected: onHighlight,
              ),
              _ToolbarAction(
                key: const ValueKey('reading-selection-save'),
                icon: Icons.bookmark_add_outlined,
                label: '收藏',
                colors: colors,
                onTap: onSave,
              ),
              IconButton(
                tooltip: '关闭',
                onPressed: onClose,
                icon: Icon(Icons.close, size: 18, color: colors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ToolbarAction extends StatelessWidget {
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
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        hoverColor: colors.hover,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          child: Row(
            children: [
              Icon(icon, size: 17, color: colors.secondary),
              const SizedBox(width: 5),
              Text(label, style: TextStyle(fontSize: 11.5, color: colors.text)),
            ],
          ),
        ),
      ),
    );
  }
}

class ReaderSelectionResultCard extends StatelessWidget {
  const ReaderSelectionResultCard({
    super.key,
    required this.title,
    required this.text,
    required this.loading,
    required this.colors,
    required this.onClose,
    this.onRefresh,
  });

  final String title;
  final String? text;
  final bool loading;
  final ReaderColors colors;
  final VoidCallback onClose;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final hasText = text != null && text!.isNotEmpty;
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(10),
      color: colors.panel,
      child: Container(
        width: 360,
        constraints: const BoxConstraints(maxHeight: 300),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: colors.text,
                      ),
                    ),
                  ),
                  if (loading && hasText)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: SizedBox(
                        width: 13,
                        height: 13,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.6,
                          color: colors.accent,
                        ),
                      ),
                    )
                  else if (!loading && onRefresh != null)
                    IconButton(
                      key: const ValueKey('reading-selection-result-refresh'),
                      tooltip: '重新生成',
                      onPressed: onRefresh,
                      constraints: const BoxConstraints.tightFor(
                        width: 28,
                        height: 28,
                      ),
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.refresh, size: 15, color: colors.muted),
                    ),
                  IconButton(
                    tooltip: '关闭',
                    onPressed: onClose,
                    icon: Icon(Icons.close, size: 17, color: colors.muted),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: colors.cardBorder),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: loading && !hasText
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
                              fontSize: 12,
                              color: colors.secondary,
                            ),
                          ),
                        ],
                      )
                    : SelectableText(
                        text ?? '',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.65,
                          color: colors.text,
                        ),
                      ),
              ),
            ),
          ],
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
      borderRadius: BorderRadius.circular(10),
      color: colors.panel,
      child: Container(
        width: 280,
        padding: const EdgeInsets.all(13),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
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
              saved.contextMeaning?.isNotEmpty == true
                  ? saved.contextMeaning!
                  : saved.definition,
              style: TextStyle(fontSize: 12, height: 1.5, color: colors.text),
            ),
            const SizedBox(height: 7),
            Text(
              saved.sentence,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, height: 1.45, color: colors.muted),
            ),
          ],
        ),
      ),
    );
  }
}
