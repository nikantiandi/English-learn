import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../generation_models.dart';
import '../models.dart';
import '../services/task_history_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'ui_primitives.dart';

Future<void> showTaskHistoryDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: context.palette.dialogBarrier,
    builder: (_) => const _TaskHistoryDialog(),
  );
}

class _TaskHistoryDialog extends StatelessWidget {
  const _TaskHistoryDialog();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final entries = app.taskHistory;
    return Dialog(
      backgroundColor: context.palette.panel,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: context.palette.border),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720, maxHeight: 620),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.history_rounded,
                    size: 20,
                    color: context.palette.greenDeep,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '生成任务历史',
                      style: AppTypography.sectionTitleFor(context.palette),
                    ),
                  ),
                  if (entries.isNotEmpty) ...[
                    AppButton(
                      label: '清空历史',
                      variant: AppButtonVariant.danger,
                      size: AppButtonSize.compact,
                      onPressed: () async {
                        final confirmed = await showAppConfirmDialog(
                          context,
                          title: '清空生成任务历史？',
                          message: '会清除所有历史任务记录，不会影响已生成的精听材料文件。',
                          confirmLabel: '清空历史',
                          cancelLabel: '取消',
                          danger: true,
                          icon: Icons.delete_outline,
                        );
                        if (confirmed == true && context.mounted) {
                          app.clearTaskHistory();
                        }
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                  AppIconButton(
                    icon: Icons.close_rounded,
                    size: AppControlSizes.iconButtonCompact,
                    iconSize: 17,
                    tooltip: '关闭',
                    color: context.palette.muted,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (entries.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 36),
                  child: Text(
                    '还没有生成任务记录。',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: context.palette.muted),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: entries.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final entry = entries[index];
                      return _HistoryRow(entry: entry);
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.entry});

  final TaskHistoryEntry entry;

  Episode? _findMatchedEpisode(AppState app) {
    final bySource = app.findGeneratedEpisode(
      sourceUrl: entry.source,
      sourceGuid: entry.guid,
      page: (entry.isLocal || entry.directAudio) ? null : entry.page,
      preferClip:
          entry.clipStartSeconds != null || entry.clipEndSeconds != null,
    );
    if (bySource != null) return bySource;
    final cleanTitle = entry.title.trim();
    if (cleanTitle.isEmpty) return null;
    for (final ep in app.episodes) {
      if (ep.title == cleanTitle || ep.folder == cleanTitle) {
        return ep;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final matchedEpisode = _findMatchedEpisode(app);
    final (label, fg, bg) = switch (entry.status) {
      'success' => ('成功', context.palette.greenDeep, context.palette.greenSoft),
      'failure' => ('失败', context.palette.danger, context.palette.dangerSoft),
      'stopped' => ('已停止', context.palette.muted, context.palette.panelTint),
      _ => ('进行中', context.palette.inkSoft, context.palette.panelTint),
    };
    final clip = entry.clipStartSeconds != null || entry.clipEndSeconds != null
        ? ' · 片段 ${formatGenerationClock(entry.clipStartSeconds ?? 0)}-'
              '${entry.clipEndSeconds == null ? '尾' : formatGenerationClock(entry.clipEndSeconds!)}'
        : '';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(AppRadii.xs),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: fg,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title,
                  maxLines: 2,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: context.palette.ink,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '${_formatDate(entry.startedAt)}$clip',
                  style: TextStyle(
                    fontSize: 12,
                    color: context.palette.muted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (entry.error?.isNotEmpty == true) ...[
                  const SizedBox(height: 2),
                  Text(
                    entry.error!,
                    maxLines: 2,
                    style: TextStyle(
                      fontSize: 12,
                      color: context.palette.danger,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (matchedEpisode != null)
                AppButton(
                  key: ValueKey('task-history-open-${entry.id}'),
                  label: '打开精听',
                  variant: AppButtonVariant.secondary,
                  size: AppButtonSize.compact,
                  foregroundColor: context.palette.greenDeep,
                  onPressed: () {
                    Navigator.of(context).pop();
                    app.openEpisode(matchedEpisode);
                  },
                ),
              if (entry.status != TaskPhase.running.name &&
                  entry.source.trim().isNotEmpty) ...[
                if (matchedEpisode != null) const SizedBox(width: 4),
                AppIconButton(
                  key: ValueKey('task-history-retry-${entry.id}'),
                  icon: Icons.refresh_rounded,
                  size: AppControlSizes.iconButtonCompact,
                  iconSize: 16,
                  tooltip: entry.status == 'failure' ? '重试生成' : '再次加入生成队列',
                  iconColor: context.palette.greenDeep,
                  onPressed: () {
                    Navigator.of(context).pop();
                    app.startTask(
                      url: entry.source,
                      page: entry.page,
                      isLocal: entry.isLocal,
                      directAudio: entry.directAudio,
                      title: entry.title,
                      series: entry.series,
                      feedUrl: entry.feedUrl,
                      guid: entry.guid,
                      clipStartSeconds: entry.clipStartSeconds,
                      clipEndSeconds: entry.clipEndSeconds,
                      resume: true,
                    );
                  },
                ),
              ],
              if (entry.source.trim().isNotEmpty)
                AppIconButton(
                  key: ValueKey('task-history-copy-${entry.id}'),
                  icon: Icons.copy_outlined,
                  size: AppControlSizes.iconButtonCompact,
                  iconSize: 15,
                  tooltip: '复制来源链接或路径',
                  iconColor: context.palette.muted,
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: entry.source));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        const SnackBar(
                          content: Text('已复制来源链接'),
                          behavior: SnackBarBehavior.floating,
                          duration: Duration(seconds: 2),
                        ),
                      );
                  },
                ),
              AppIconButton(
                key: ValueKey('task-history-delete-${entry.id}'),
                icon: Icons.delete_outline,
                size: AppControlSizes.iconButtonCompact,
                iconSize: 15,
                tooltip: '删除此条记录',
                iconColor: context.palette.muted,
                onPressed: () => app.removeTaskHistoryEntry(entry.id),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _formatDate(DateTime value) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${value.year}-${two(value.month)}-${two(value.day)} '
        '${two(value.hour)}:${two(value.minute)}';
  }
}
