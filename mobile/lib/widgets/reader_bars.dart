import 'package:material_ui/material_ui.dart';

import '../theme/mobile_theme.dart';

class ReaderSearchBar extends StatelessWidget {
  const ReaderSearchBar({
    super.key,
    required this.colors,
    required this.controller,
    required this.query,
    required this.matchIndex,
    required this.matchCount,
    required this.onChanged,
    required this.onPrevious,
    required this.onNext,
    required this.onClose,
  });

  final MobileReaderColors colors;
  final TextEditingController controller;
  final String query;
  final int matchIndex;
  final int matchCount;
  final ValueChanged<String> onChanged;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final countText = query.trim().isEmpty
        ? ''
        : matchCount == 0
            ? '0/0'
            : '${matchIndex + 1}/$matchCount';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: colors.panel,
        border: Border(bottom: BorderSide(color: colors.cardBorder)),
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              key: const ValueKey('reader_search_field'),
              controller: controller,
              autofocus: true,
              onChanged: onChanged,
              style: TextStyle(color: colors.text, fontSize: 14),
              decoration: InputDecoration(
                hintText: '搜索文章关键词…',
                hintStyle: TextStyle(color: colors.muted),
                prefixIcon: Icon(Icons.search, size: 18, color: colors.muted),
                filled: true,
                fillColor: colors.panelTint,
                isDense: true,
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              ),
            ),
          ),
          if (countText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                countText,
                style: TextStyle(
                  fontSize: 12,
                  color: colors.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          IconButton(
            tooltip: '上一处',
            onPressed: onPrevious,
            icon: Icon(Icons.keyboard_arrow_up, color: colors.secondary),
          ),
          IconButton(
            tooltip: '下一处',
            onPressed: onNext,
            icon: Icon(Icons.keyboard_arrow_down, color: colors.secondary),
          ),
          IconButton(
            tooltip: '关闭搜索',
            onPressed: onClose,
            icon: Icon(Icons.close, size: 18, color: colors.muted),
          ),
        ],
      ),
    );
  }
}

class ReaderTtsBar extends StatelessWidget {
  const ReaderTtsBar({
    super.key,
    required this.colors,
    required this.paragraphIndex,
    required this.totalParagraphs,
    required this.isPlaying,
    required this.rate,
    required this.onPrevious,
    required this.onTogglePlayPause,
    required this.onNext,
    required this.onCycleRate,
    required this.onStop,
  });

  final MobileReaderColors colors;
  final int paragraphIndex;
  final int totalParagraphs;
  final bool isPlaying;
  final double rate;
  final VoidCallback? onPrevious;
  final VoidCallback onTogglePlayPause;
  final VoidCallback? onNext;
  final VoidCallback onCycleRate;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: colors.accentSoft,
        border: Border(top: BorderSide(color: colors.accentBorder)),
      ),
      child: Row(
        children: [
          Icon(
            Icons.record_voice_over_outlined,
            size: 18,
            color: colors.accent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '朗读第 ${paragraphIndex + 1} / $totalParagraphs 段',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: colors.text,
              ),
            ),
          ),
          IconButton(
            tooltip: '上一段',
            onPressed: onPrevious,
            icon: Icon(Icons.skip_previous, color: colors.text),
          ),
          IconButton(
            tooltip: isPlaying ? '暂停朗读' : '继续朗读',
            onPressed: onTogglePlayPause,
            icon: Icon(
              isPlaying ? Icons.pause_circle_filled : Icons.play_circle_filled,
              size: 28,
              color: colors.accent,
            ),
          ),
          IconButton(
            tooltip: '下一段',
            onPressed: onNext,
            icon: Icon(Icons.skip_next, color: colors.text),
          ),
          TextButton(
            onPressed: onCycleRate,
            child: Text(
              '${rate}x',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: colors.accent,
              ),
            ),
          ),
          IconButton(
            tooltip: '停止朗读',
            onPressed: onStop,
            icon: Icon(Icons.close, size: 18, color: colors.muted),
          ),
        ],
      ),
    );
  }
}

class ReaderBottomBar extends StatelessWidget {
  const ReaderBottomBar({
    super.key,
    required this.colors,
    required this.hasToc,
    required this.ttsActive,
    required this.ttsPlaying,
    required this.hasTools,
    required this.completed,
    required this.onOpenToc,
    required this.onToggleTts,
    required this.onOpenTools,
    required this.onOpenDisplaySettings,
    required this.onMarkCompleted,
    this.hasTranslations = false,
    this.bilingualMode = false,
    this.onToggleBilingual,
  });

  final MobileReaderColors colors;
  final bool hasToc;
  final bool ttsActive;
  final bool ttsPlaying;
  final bool hasTools;
  final bool completed;
  final bool hasTranslations;
  final bool bilingualMode;
  final VoidCallback onOpenToc;
  final VoidCallback onToggleTts;
  final VoidCallback onOpenTools;
  final VoidCallback onOpenDisplaySettings;
  final VoidCallback? onMarkCompleted;
  final VoidCallback? onToggleBilingual;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 4, 12, 6),
        decoration: BoxDecoration(
          color: colors.panel,
          border: Border(top: BorderSide(color: colors.cardBorder)),
        ),
        child: Row(
          children: [
            if (hasToc)
              IconButton(
                tooltip: '文章目录',
                onPressed: onOpenToc,
                icon: Icon(
                  Icons.format_list_bulleted,
                  color: colors.secondary,
                ),
              ),
            IconButton(
              tooltip: '全文朗读',
              onPressed: onToggleTts,
              icon: Icon(
                ttsPlaying
                    ? Icons.pause_circle_outline
                    : Icons.auto_stories_outlined,
                color: ttsActive ? colors.accent : colors.secondary,
              ),
            ),
            if (hasTranslations && onToggleBilingual != null)
              IconButton(
                tooltip: bilingualMode ? '关闭段落双语' : '开启段落双语',
                onPressed: onToggleBilingual,
                icon: Icon(
                  bilingualMode ? Icons.subtitles : Icons.subtitles_outlined,
                  color: bilingualMode ? colors.accent : colors.secondary,
                ),
              ),
            IconButton(
              tooltip: '本篇笔记与生词',
              onPressed: onOpenTools,
              icon: Icon(
                Icons.sticky_note_2_outlined,
                color: hasTools ? colors.accent : colors.secondary,
              ),
            ),
            IconButton(
              tooltip: '排版与护眼主题',
              onPressed: onOpenDisplaySettings,
              icon: Icon(Icons.tune, color: colors.secondary),
            ),
            const Spacer(),
            Tooltip(
              message: completed ? '点击取消读完标记' : '标记为已读完',
              child: completed
                  ? OutlinedButton.icon(
                      onPressed: onMarkCompleted,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: colors.accentSoft,
                        foregroundColor: colors.accent,
                        side: BorderSide(color: colors.accentBorder),
                      ),
                      icon: const Icon(Icons.check_circle, size: 18),
                      label: const Text('已读完'),
                    )
                  : FilledButton.icon(
                      onPressed: onMarkCompleted,
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.action,
                        foregroundColor: colors.onAction,
                      ),
                      icon: const Icon(Icons.done_all, size: 18),
                      label: const Text('标记已读'),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
