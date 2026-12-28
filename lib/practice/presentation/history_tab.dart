import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/ui_primitives.dart';
import '../application/practice_controller.dart';
import '../domain/models.dart';

class HistoryTab extends StatefulWidget {
  const HistoryTab({super.key});

  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> {
  String? _busyActionKey;

  Future<void> _runAction(
    String actionKey,
    Future<void> Function() action,
  ) async {
    if (_busyActionKey != null) return;
    setState(() => _busyActionKey = actionKey);
    try {
      await action();
    } finally {
      if (mounted) {
        setState(() => _busyActionKey = null);
      }
    }
  }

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
                  color: context.palette.panel,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: context.palette.cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '各题型历史客观题正确率',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: context.palette.ink,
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
                                fontSize: 12.5,
                                color: context.palette.inkSoft,
                              ),
                            ),
                          ),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: st.accuracy,
                                minHeight: 8,
                                backgroundColor: context.palette.panelTint,
                                color: context.palette.greenDeep,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          SizedBox(
                            width: 116,
                            child: Text(
                              st.totalAnswered == 0
                                  ? '暂无作答'
                                  : '${(st.accuracy * 100).round()}% (${st.correctCount}/${st.totalAnswered})',
                              textAlign: TextAlign.right,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: context.palette.inkSoft,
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
                    color: context.palette.panel,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: context.palette.cardBorder),
                  ),
                  child: Center(
                    child: Text(
                      '还没有练习记录，去「套卷」或「专项」开始刷题吧。',
                      style: TextStyle(fontSize: 13, color: context.palette.muted),
                    ),
                  ),
                )
              else
                for (final a in history)
                  _HistoryItemCard(
                    attempt: a,
                    busyActionKey: _busyActionKey,
                    onRunAction: _runAction,
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryItemCard extends StatelessWidget {
  const _HistoryItemCard({
    required this.attempt,
    required this.busyActionKey,
    required this.onRunAction,
  });

  final PracticeAttempt attempt;
  final String? busyActionKey;
  final Future<void> Function(String actionKey, Future<void> Function() action)
  onRunAction;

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
    final openKey = 'open:${attempt.id}';
    final deleteKey = 'delete:${attempt.id}';
    final isBusy = busyActionKey != null;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.palette.cardBorder),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: context.palette.ink,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: isDraft ? context.palette.highlight : context.palette.greenSoft,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        isDraft ? '进行中草稿' : attempt.mode.displayName,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDraft
                              ? context.palette.starActive
                              : context.palette.greenDeep,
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
                    fontSize: 12.5,
                    color: context.palette.inkSoft,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          AppButton(
            label: isDraft ? '继续作答' : '查看复盘',
            variant: AppButtonVariant.primary,
            size: AppButtonSize.compact,
            backgroundColor: isDraft ? context.palette.green : context.palette.accent,
            foregroundColor: context.palette.onAccent,
            loading: busyActionKey == openKey,
            onPressed: isBusy
                ? null
                : () => onRunAction(
                    openKey,
                    () => isDraft
                        ? controller.resumeAttempt(attempt.id)
                        : controller.openReview(attempt.id),
                  ),
          ),
          const SizedBox(width: 6),
          AppIconButton(
            icon: Icons.delete_outline,
            size: 34,
            iconSize: 17,
            danger: true,
            tooltip: '删除记录',
            loading: busyActionKey == deleteKey,
            onPressed: isBusy
                ? null
                : () async {
                    final confirmed = await showAppConfirmDialog(
                      context,
                      title: '删除练习记录？',
                      message: '确定要删除「$title」的这次练习记录吗？删除后无法恢复。',
                      confirmLabel: '删除',
                      cancelLabel: '取消',
                      danger: true,
                      icon: Icons.delete_outline,
                    );
                    if (confirmed == true) {
                      await onRunAction(
                        deleteKey,
                        () => controller.deleteAttempt(attempt.id),
                      );
                    }
                  },
          ),
        ],
      ),
    );
  }
}
