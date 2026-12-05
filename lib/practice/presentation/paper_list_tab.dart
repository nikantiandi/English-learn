import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../theme.dart';
import '../../../utils.dart';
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
                _DraftResumeBanner(draft: draft),
                const SizedBox(height: 16),
              ],
              Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _ExamSegment(
                    selected: exam,
                    onChanged: (v) => setState(() => _selectedExam = v),
                  ),
                  Wrap(
                    spacing: 6,
                    children: [
                      _FilterPill(
                        label: '全部 (${controller.papers.where((p) => p.examType == exam).length})',
                        selected: _filter == _PaperStatusFilter.all,
                        onTap: () =>
                            setState(() => _filter = _PaperStatusFilter.all),
                      ),
                      _FilterPill(
                        label: '未做',
                        selected: _filter == _PaperStatusFilter.todo,
                        onTap: () =>
                            setState(() => _filter = _PaperStatusFilter.todo),
                      ),
                      _FilterPill(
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
  const _DraftResumeBanner({required this.draft});

  final PracticeAttempt draft;

  @override
  Widget build(BuildContext context) {
    final controller = context.read<PracticeController>();
    final summary = controller.paperSummaryById(draft.paperId);
    final label = draft.mode == AttemptMode.wrongRetry
        ? '错题重练草稿'
        : '${summary?.year ?? ''} ${summary?.examType.displayName ?? ''} · ${draft.mode.displayName}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.greenSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD5DFBC)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.play_circle_outline,
            size: 22,
            color: AppColors.greenDeep,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '未完成草稿：$label',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '已用时 ${formatClock(Duration(seconds: draft.elapsedSeconds))} · 上次保存于 ${formatDateLabel(draft.updatedAtUtc.toLocal())}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.inkSoft,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            onPressed: () => controller.resumeAttempt(draft.id),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
              minimumSize: const Size(0, 34),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: const Text('继续作答', style: TextStyle(fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

class _PaperCard extends StatelessWidget {
  const _PaperCard({required this.summary, required this.progress});

  final ExamPaperSummary summary;
  final PaperProgressSummary? progress;

  @override
  Widget build(BuildContext context) {
    final controller = context.read<PracticeController>();
    final hasDraft = progress?.draftAttemptId != null;
    final hasLatestReport = progress?.latestAttemptId != null;
    final wrongCount = progress?.activeWrongCount ?? 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${summary.year} 年考研${summary.examType.displayName}真题',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ),
              if (progress?.bestObjectiveScore != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.greenSoft,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '最高客观 ${progress!.bestObjectiveScore!.toStringAsFixed(1)}/60',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.greenDeep,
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
                    color: AppColors.panelTint,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Text(
                    '未作答',
                    style: TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '完形 10 · 阅读 40 · 新题型 10 · 主观 40'
            '${wrongCount > 0 ? ' · 待攻克错题 $wrongCount' : ''}',
            style: const TextStyle(fontSize: 11.5, color: AppColors.inkSoft),
          ),
          const SizedBox(height: 4),
          Text(
            '${summary.qualityNote}'
            '${summary.hasAnalysisPdf ? ' · 含逐年解析 PDF' : ' · 客观题答案已入库（无逐年解析 PDF）'}',
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (hasDraft)
                FilledButton(
                  onPressed: () =>
                      controller.resumeAttempt(progress!.draftAttemptId!),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.greenDeep,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                  child: const Text('继续草稿'),
                )
              else
                FilledButton(
                  onPressed: () => controller.startFullPaper(summary.paperId),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                  child: Text(hasLatestReport ? '再刷一次' : '开始模考'),
                ),
              if (hasLatestReport)
                OutlinedButton(
                  onPressed: () =>
                      controller.openReview(progress!.latestAttemptId!),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.ink,
                    side: const BorderSide(color: AppColors.border),
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                  child: const Text('查看上次复盘'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ExamSegment extends StatelessWidget {
  const _ExamSegment({required this.selected, required this.onChanged});

  final ExamType selected;
  final ValueChanged<ExamType> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.panelTint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final exam in ExamType.values)
            TextButton(
              onPressed: () => onChanged(exam),
              style: TextButton.styleFrom(
                foregroundColor:
                    selected == exam ? Colors.white : AppColors.inkSoft,
                backgroundColor:
                    selected == exam ? AppColors.accent : Colors.transparent,
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(7),
                ),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: Text('${exam.displayName} (2010–2026)'),
            ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.navActive,
      backgroundColor: Colors.white,
      side: BorderSide(
        color: selected ? AppColors.green : AppColors.border,
      ),
      labelStyle: TextStyle(
        fontSize: 11.5,
        color: selected ? AppColors.ink : AppColors.inkSoft,
      ),
    );
  }
}
