import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../theme.dart';
import '../../../utils.dart';
import '../application/practice_controller.dart';
import '../domain/models.dart';

class HistoryTab extends StatelessWidget {
  const HistoryTab({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PracticeController>();
    final history = controller.attemptHistory;
    final stats = controller.sectionStats;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 8, 28, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.panel,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '各题型历史客观题正确率',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 12),
                    for (final st in stats) ...[
                      Row(
                        children: [
                          SizedBox(
                            width: 72,
                            child: Text(
                              st.sectionKind.displayName,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.inkSoft,
                              ),
                            ),
                          ),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: st.accuracy,
                                minHeight: 8,
                                backgroundColor: AppColors.panelTint,
                                color: AppColors.greenDeep,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 110,
                            child: Text(
                              st.totalAnswered == 0
                                  ? '暂无作答'
                                  : '${(st.accuracy * 100).round()}% (${st.correctCount}/${st.totalAnswered})',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: AppColors.inkSoft,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (history.isEmpty)
                Container(
                  padding: const EdgeInsets.all(36),
                  decoration: BoxDecoration(
                    color: AppColors.panel,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: Center(
                    child: Text(
                      '还没有练习记录，去「套卷」或「专项」开始刷题吧。',
                      style: TextStyle(fontSize: 13, color: AppColors.muted),
                    ),
                  ),
                )
              else
                for (final a in history)
                  _HistoryItemCard(attempt: a),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryItemCard extends StatelessWidget {
  const _HistoryItemCard({required this.attempt});

  final PracticeAttempt attempt;

  @override
  Widget build(BuildContext context) {
    final controller = context.read<PracticeController>();
    final summary = controller.paperSummaryById(attempt.paperId);
    final unitTitle = attempt.unitId == null
        ? ''
        : ' · ${summary?.units.where((u) => u.unitId == attempt.unitId).map((u) => u.title).firstOrNull ?? attempt.unitId}';
    final title = attempt.mode == AttemptMode.wrongRetry
        ? '错题重练（${attempt.totalObjectiveCount} 题）'
        : '${summary?.year ?? ''} ${summary?.examType.displayName ?? attempt.paperId}$unitTitle';
    final isDraft = attempt.status == AttemptStatus.inProgress;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isDraft ? AppColors.highlight : AppColors.greenSoft,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        isDraft ? '进行中草稿' : attempt.mode.displayName,
                        style: TextStyle(
                          fontSize: 11,
                          color: isDraft
                              ? AppColors.starActive
                              : AppColors.greenDeep,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  isDraft
                      ? '已用时 ${formatClock(Duration(seconds: attempt.elapsedSeconds))} · 更新于 ${formatDateLabel(attempt.updatedAtUtc.toLocal())}'
                      : '客观 ${attempt.objectiveScore?.toStringAsFixed(1) ?? '0'}/${attempt.objectiveMaxScore.toStringAsFixed(0)}'
                          '${attempt.subjectiveMaxScore > 0 ? ' · 主观 ${attempt.subjectiveScore?.toStringAsFixed(1) ?? '0'}/${attempt.subjectiveMaxScore.toStringAsFixed(0)}' : ''}'
                          ' · 用时 ${formatClock(Duration(seconds: attempt.elapsedSeconds))}'
                          ' · ${formatDateLabel(attempt.updatedAtUtc.toLocal())}',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.inkSoft,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            onPressed: () {
              if (isDraft) {
                controller.resumeAttempt(attempt.id);
              } else {
                controller.openReview(attempt.id);
              }
            },
            style: FilledButton.styleFrom(
              backgroundColor: isDraft ? AppColors.green : AppColors.accent,
              foregroundColor: AppColors.onAccent,
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              textStyle: const TextStyle(fontSize: 12),
            ),
            child: Text(isDraft ? '继续作答' : '查看复盘'),
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: '删除记录',
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                barrierColor: AppColors.dialogBarrier,
                builder: (dialogContext) => AlertDialog(
                  backgroundColor: AppColors.panel,
                  title: Text(
                    '删除练习记录？',
                    style: TextStyle(color: AppColors.ink, fontSize: 16),
                  ),
                  content: Text(
                    '确定要删除「$title」的这次练习记录吗？删除后无法恢复。',
                    style: TextStyle(color: AppColors.inkSoft, fontSize: 13),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: const Text('取消'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.danger,
                        foregroundColor: AppColors.onDanger,
                      ),
                      child: const Text('删除'),
                    ),
                  ],
                ),
              );
              if (confirmed == true) {
                await controller.deleteAttempt(attempt.id);
              }
            },
            icon: Icon(
              Icons.delete_outline,
              size: 18,
              color: AppColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}
