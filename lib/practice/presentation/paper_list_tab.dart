import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/ui_primitives.dart';
import '../application/practice_controller.dart';
import '../domain/models.dart';

enum _PaperStatusFilter { all, todo, done }

class PaperListTab extends StatefulWidget {
  const PaperListTab({super.key});

  @override
  State<PaperListTab> createState() => _PaperListTabState();
}

class _PaperListTabState extends State<PaperListTab> {
  ExamType? _selectedExam;
  _PaperStatusFilter _filter = _PaperStatusFilter.all;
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
    final exam = _selectedExam ?? controller.settings.defaultExamType;
    final draft = controller.latestDraft;
    final summaries = controller.paperSummaries;

    final filtered = controller.papers.where((p) {
      if (p.examType != exam) return false;
      final s = summaries[p.paperId];
      final hasSubmitted = s?.bestObjectiveScore != null;
      return switch (_filter) {
        _PaperStatusFilter.all => true,
        _PaperStatusFilter.todo => !hasSubmitted,
        _PaperStatusFilter.done => hasSubmitted,
      };
    }).toList()
      ..sort((a, b) => b.year.compareTo(a.year));

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(28, 8, 28, 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (draft != null) ...[
                _DraftResumeBanner(
                  draft: draft,
                  busyActionKey: _busyActionKey,
                  onResume: () => _runAction(
                    'draft:${draft.id}',
                    () => controller.resumeAttempt(draft.id),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SlidingSegmentedControl<ExamType>(
                    value: exam,
                    onChanged: (v) => setState(() => _selectedExam = v),
                    focusRingColor: context.palette.focusRing,
                    options: [
                      for (final e in ExamType.values)
                        SegmentedOption(
                          value: e,
                          label: '${e.displayName} (2010–2026)',
                        ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      AppChoiceChip(
                        label:
                            '全部 (${controller.papers.where((p) => p.examType == exam).length})',
                        selected: _filter == _PaperStatusFilter.all,
                        onTap: () =>
                            setState(() => _filter = _PaperStatusFilter.all),
                      ),
                      AppChoiceChip(
                        label: '未做',
                        selected: _filter == _PaperStatusFilter.todo,
                        onTap: () =>
                            setState(() => _filter = _PaperStatusFilter.todo),
                      ),
                      AppChoiceChip(
                        label: '已交卷',
                        selected: _filter == _PaperStatusFilter.done,
                        onTap: () =>
                            setState(() => _filter = _PaperStatusFilter.done),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final twoCols = constraints.maxWidth >= 680;
                  final cardWidth = twoCols
                      ? (constraints.maxWidth - 14) / 2
                      : constraints.maxWidth;
                  return Wrap(
                    spacing: 14,
                    runSpacing: 14,
                    children: [
                      for (final paper in filtered)
                        SizedBox(
                          width: cardWidth,
                          child: _PaperCard(
                            summary: paper,
                            progress: summaries[paper.paperId],
                            busyActionKey: _busyActionKey,
                            onRunAction: _runAction,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DraftResumeBanner extends StatelessWidget {
  const _DraftResumeBanner({
    required this.draft,
    required this.busyActionKey,
    required this.onResume,
  });

  final PracticeAttempt draft;
  final String? busyActionKey;
  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    final controller = context.read<PracticeController>();
    final summary = controller.paperSummaryById(draft.paperId);
    final label = draft.mode == AttemptMode.wrongRetry
        ? '错题重练草稿'
        : '${summary?.year ?? ''} ${summary?.examType.displayName ?? ''} · ${draft.mode.displayName}';
    final actionKey = 'draft:${draft.id}';
    final isLoading = busyActionKey == actionKey;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: context.palette.greenSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.palette.greenBorder),
      ),
      child: Row(
        children: [
          Icon(
            Icons.play_circle_outline,
            size: 22,
            color: context.palette.greenDeep,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '未完成草稿：$label',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: context.palette.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '已用时 ${formatClock(Duration(seconds: draft.elapsedSeconds))} · 上次保存于 ${formatDateLabel(draft.updatedAtUtc.toLocal())}',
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
            label: '继续作答',
            variant: AppButtonVariant.primary,
            size: AppButtonSize.compact,
            loading: isLoading,
            onPressed: busyActionKey != null ? null : onResume,
          ),
        ],
      ),
    );
  }
}

class _PaperCard extends StatelessWidget {
  const _PaperCard({
    required this.summary,
    required this.progress,
    required this.busyActionKey,
    required this.onRunAction,
  });

  final ExamPaperSummary summary;
  final PaperProgressSummary? progress;
  final String? busyActionKey;
  final Future<void> Function(String actionKey, Future<void> Function() action)
  onRunAction;

  @override
  Widget build(BuildContext context) {
    final controller = context.read<PracticeController>();
    final hasDraft = progress?.draftAttemptId != null;
    final hasLatestReport = progress?.latestAttemptId != null;
    final wrongCount = progress?.activeWrongCount ?? 0;
    final primaryKey = hasDraft
        ? 'resume:${summary.paperId}'
        : 'start:${summary.paperId}';
    final reviewKey = 'review:${summary.paperId}';
    final isBusy = busyActionKey != null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.palette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${summary.year} 年考研${summary.examType.displayName}真题',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: context.palette.ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (progress?.bestObjectiveScore != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: context.palette.greenSoft,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '最高客观 ${progress!.bestObjectiveScore!.toStringAsFixed(1)}/60',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: context.palette.greenDeep,
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: context.palette.panelTint,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: context.palette.border),
                  ),
                  child: Text(
                    '未作答',
                    style: TextStyle(fontSize: 12, color: context.palette.muted),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '完形 10 · 阅读 40 · 新题型 10 · 主观 40'
            '${wrongCount > 0 ? ' · 待攻克错题 $wrongCount' : ''}',
            style: TextStyle(fontSize: 12.5, color: context.palette.inkSoft),
          ),
          const SizedBox(height: 4),
          Text(
            '${summary.qualityNote}'
            '${summary.hasAnalysisPdf ? ' · 含逐年解析 PDF' : ' · 客观题答案已入库（无逐年解析 PDF）'}',
            style: TextStyle(fontSize: 12, color: context.palette.muted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (hasDraft)
                AppButton(
                  label: '继续草稿',
                  variant: AppButtonVariant.primary,
                  size: AppButtonSize.compact,
                  backgroundColor: context.palette.green,
                  foregroundColor: context.palette.onAccent,
                  loading: busyActionKey == primaryKey,
                  onPressed: isBusy
                      ? null
                      : () => onRunAction(
                          primaryKey,
                          () => controller.resumeAttempt(
                            progress!.draftAttemptId!,
                          ),
                        ),
                )
              else
                AppButton(
                  label: hasLatestReport ? '再刷一次' : '开始模考',
                  variant: AppButtonVariant.primary,
                  size: AppButtonSize.compact,
                  loading: busyActionKey == primaryKey,
                  onPressed: isBusy
                      ? null
                      : () => onRunAction(
                          primaryKey,
                          () => controller.startFullPaper(summary.paperId),
                        ),
                ),
              if (hasLatestReport)
                AppButton(
                  label: '查看上次复盘',
                  variant: AppButtonVariant.secondary,
                  size: AppButtonSize.compact,
                  loading: busyActionKey == reviewKey,
                  onPressed: isBusy
                      ? null
                      : () => onRunAction(
                          reviewKey,
                          () =>
                              controller.openReview(progress!.latestAttemptId!),
                        ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
