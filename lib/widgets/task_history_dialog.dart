import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../generation_models.dart';
import '../services/task_history_service.dart';
import '../state/app_state.dart';
import '../theme.dart';

Future<void> showTaskHistoryDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.18),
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
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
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
                  const Icon(
                    Icons.history_rounded,
                    size: 20,
                    color: AppColors.greenDeep,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      '生成任务历史',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                  ),
                  if (entries.isNotEmpty)
                    TextButton(
                      onPressed: app.clearTaskHistory,
                      child: const Text('清空历史'),
                    ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close, size: 17),
                    color: AppColors.muted,
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 28,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (entries.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 36),
                  child: Text(
                    '还没有生成任务记录。',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: AppColors.muted),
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

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (entry.status) {
      'success' => ('成功', AppColors.greenDeep),
      'failure' => ('失败', AppColors.danger),
      'stopped' => ('已停止', AppColors.muted),
      _ => ('进行中', AppColors.inkSoft),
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
              color: color == AppColors.danger
                  ? AppColors.dangerSoft
                  : AppColors.greenSoft,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(label, style: TextStyle(fontSize: 10.5, color: color)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_formatDate(entry.startedAt)}$clip',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppColors.muted,
                  ),
                ),
                if (entry.error?.isNotEmpty == true) ...[
                  const SizedBox(height: 2),
                  Text(
                    entry.error!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10.5,
                      color: AppColors.danger,
                    ),
                  ),
                ],
              ],
            ),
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
