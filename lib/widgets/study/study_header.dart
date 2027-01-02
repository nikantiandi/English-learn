import 'package:material_ui/material_ui.dart';

import '../../models.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../ui_primitives.dart';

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
    this.restarting = false,
    this.importingReading = false,
    this.openingFiles = false,
    this.pushingCloud = false,
    required this.onBack,
    this.onPreviousEpisode,
    this.onNextEpisode,
    required this.onToggleStarFilter,
    required this.onRestart,
    required this.onImportReading,
    required this.onOpenFiles,
    this.onPushCloud,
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
  final bool restarting;
  final bool importingReading;
  final bool openingFiles;
  final bool pushingCloud;
  final VoidCallback onBack;
  final VoidCallback? onPreviousEpisode;
  final VoidCallback? onNextEpisode;
  final VoidCallback onToggleStarFilter;
  final VoidCallback onRestart;
  final VoidCallback onImportReading;
  final VoidCallback onOpenFiles;
  final VoidCallback? onPushCloud;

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

    final backButton = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIconButton(
          icon: Icons.arrow_back,
          tooltip: '返回听力工作台 (Esc)',
          semanticLabel: '返回听力工作台 (Esc)',
          size: AppControlSizes.iconButtonCompact,
          iconSize: 18,
          color: context.palette.inkSoft,
          onPressed: onBack,
        ),
        if (onPreviousEpisode != null || onNextEpisode != null) ...[
          const SizedBox(width: 2),
          AppIconButton(
            key: const ValueKey('study-prev-episode'),
            icon: Icons.chevron_left_rounded,
            tooltip: '上一集',
            semanticLabel: '上一集',
            size: AppControlSizes.iconButtonCompact,
            iconSize: 18,
            color: context.palette.inkSoft,
            onPressed: onPreviousEpisode,
          ),
          AppIconButton(
            key: const ValueKey('study-next-episode'),
            icon: Icons.chevron_right_rounded,
            tooltip: '下一集',
            semanticLabel: '下一集',
            size: AppControlSizes.iconButtonCompact,
            iconSize: 18,
            color: context.palette.inkSoft,
            onPressed: onNextEpisode,
          ),
        ],
      ],
    );

    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            episode.folder,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
              color: context.palette.ink,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          metaParts.join(' · '),
          style: TextStyle(
            fontSize: 12,
            color: context.palette.muted,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );

    final actions = <Widget>[
      if (starredCount > 0 || onlyStarred)
        AppChoiceChip(
          key: const ValueKey('study-star-filter'),
          icon: onlyStarred ? Icons.star_rounded : Icons.star_border_rounded,
          label: onlyStarred ? '仅听难句 ($starredCount)' : '难句 ($starredCount)',
          selected: onlyStarred,
          tooltip: onlyStarred ? '切换回显示全部句子' : '只看并连播收藏的难句',
          semanticLabel: onlyStarred
              ? '仅听难句 ($starredCount)'
              : '难句 ($starredCount)',
          onTap: onToggleStarFilter,
        ),
      if (hasProgress)
        AppButton(
          key: const ValueKey('study-restart'),
          label: '从头',
          icon: Icons.replay,
          variant: AppButtonVariant.ghost,
          size: AppButtonSize.compact,
          loading: restarting,
          tooltip: '从头重新精听（保留难句收藏）',
          semanticLabel: '从头重新精听',
          onPressed: restarting ? null : onRestart,
        ),
      AppIconButton(
        key: const ValueKey('study-import-reading'),
        icon: Icons.menu_book_outlined,
        tooltip: '转入文本阅读精读',
        semanticLabel: '转入文本阅读精读',
        size: AppControlSizes.iconButtonCompact,
        iconSize: 17,
        bordered: true,
        loading: importingReading,
        onPressed: importingReading ? null : onImportReading,
      ),
      if (onPushCloud != null)
        AppButton(
          key: const ValueKey('study-push-cloud'),
          label: '推送手机',
          icon: Icons.cloud_upload_outlined,
          variant: AppButtonVariant.ghost,
          size: AppButtonSize.compact,
          loading: pushingCloud,
          tooltip: '将当前精听音频与双语字幕推送到个人云服务器，方便在手机端复习',
          semanticLabel: '推送当前精听集到手机端',
          onPressed: pushingCloud ? null : onPushCloud,
        ),
      AppButton(
        label: '文件',
        icon: Icons.folder_open,
        variant: AppButtonVariant.ghost,
        size: AppButtonSize.compact,
        loading: openingFiles,
        tooltip: episode.audioPath == null ? '打开该集的文件夹' : '在资源管理器中显示当前音频',
        semanticLabel: episode.audioPath == null ? '打开该集的文件夹' : '在资源管理器中显示当前音频',
        onPressed: openingFiles ? null : onOpenFiles,
      ),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 16, 10),
      decoration: BoxDecoration(
        color: context.palette.panel,
        border: Border(bottom: BorderSide(color: context.palette.cardBorder)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 800;
          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    backButton,
                    const SizedBox(width: 8),
                    Expanded(child: titleBlock),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: actions,
                ),
              ],
            );
          }

          return Row(
            children: [
              backButton,
              const SizedBox(width: 8),
              Expanded(child: titleBlock),
              const SizedBox(width: 8),
              for (var i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                actions[i],
              ],
            ],
          );
        },
      ),
    );
  }
}
