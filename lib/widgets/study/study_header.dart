import 'package:material_ui/material_ui.dart';

import '../../models.dart';
import '../../theme.dart';
import '../../utils.dart';
import 'study_widgets.dart';

class StudyHeader extends StatelessWidget {
  const StudyHeader({
    super.key,
    required this.episode,
    required this.sentenceCount,
    required this.duration,
    required this.progressPercent,
    required this.completed,
    required this.starredCount,
    required this.onlyStarred,
    required this.hasProgress,
    required this.switching,
    required this.onBack,
    required this.onToggleStarFilter,
    required this.onRestart,
    required this.onImportReading,
    required this.onOpenFiles,
  });

  final Episode episode;
  final int sentenceCount;
  final Duration duration;
  final int progressPercent;
  final bool completed;
  final int starredCount;
  final bool onlyStarred;
  final bool hasProgress;
  final bool switching;
  final VoidCallback onBack;
  final VoidCallback onToggleStarFilter;
  final VoidCallback onRestart;
  final VoidCallback onImportReading;
  final VoidCallback onOpenFiles;

  @override
  Widget build(BuildContext context) {
    final metaParts = switching
        ? <String>[episode.series]
        : <String>[
            episode.series,
            '$sentenceCount 句',
            formatClock(duration),
            if (completed)
              '已听完'
            else if (progressPercent > 0)
              '已听 $progressPercent%',
            if (starredCount > 0) '★ $starredCount 难句',
          ];

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 16, 10),
      decoration: const BoxDecoration(
        color: AppColors.panel,
        border: Border(bottom: BorderSide(color: AppColors.cardBorder)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: '返回听力工作台 (Esc)',
            onPressed: onBack,
            icon: const Icon(
              Icons.arrow_back,
              size: 18,
              color: AppColors.inkSoft,
            ),
            constraints: const BoxConstraints.tightFor(width: 34, height: 34),
            padding: EdgeInsets.zero,
            style: IconButton.styleFrom(
              hoverColor: AppColors.hover,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    episode.folder,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: AppColors.ink,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  metaParts.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (starredCount > 0 || onlyStarred) ...[
            StudyHeaderTogglePill(
              key: const ValueKey('study-star-filter'),
              icon: onlyStarred
                  ? Icons.star_rounded
                  : Icons.star_border_rounded,
              label: onlyStarred
                  ? '仅听难句 ($starredCount)'
                  : '难句 ($starredCount)',
              active: onlyStarred,
              tooltip: onlyStarred ? '切换回显示全部句子' : '只看并连播收藏的难句',
              onTap: onToggleStarFilter,
            ),
            const SizedBox(width: 6),
          ],
          if (hasProgress) ...[
            Tooltip(
              message: '从头重新精听（保留难句收藏）',
              child: TextButton.icon(
                key: const ValueKey('study-restart'),
                onPressed: onRestart,
                icon: const Icon(Icons.replay, size: 14),
                label: const Text('从头'),
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.inkSoft,
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 9),
                  textStyle: const TextStyle(fontSize: 11.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
          ],
          IconButton(
            key: const ValueKey('study-import-reading'),
            tooltip: '转入文本阅读精读',
            onPressed: onImportReading,
            icon: const Icon(
              Icons.menu_book_outlined,
              size: 17,
              color: AppColors.greenDeep,
            ),
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            padding: EdgeInsets.zero,
            style: IconButton.styleFrom(
              backgroundColor: AppColors.greenSoft,
              hoverColor: AppColors.hover,
              side: const BorderSide(color: AppColors.greenBorder),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Tooltip(
            message: episode.audioPath == null ? '打开该集的文件夹' : '在资源管理器中显示当前音频',
            child: TextButton.icon(
              onPressed: onOpenFiles,
              icon: const Icon(Icons.folder_open, size: 14),
              label: const Text('文件'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.inkSoft,
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 9),
                textStyle: const TextStyle(fontSize: 11.5),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
