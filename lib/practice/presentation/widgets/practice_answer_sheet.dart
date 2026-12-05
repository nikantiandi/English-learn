import 'package:material_ui/material_ui.dart';

import '../../../theme.dart';
import '../../application/practice_controller.dart';
import '../../domain/attempt_state.dart';
import '../../domain/models.dart';

Future<void> showPracticeAnswerSheet({
  required BuildContext context,
  required ActivePracticeSession session,
  required ValueChanged<String> onSelectQuestion,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black.withValues(alpha: 0.18),
    builder: (dialogContext) {
      return Dialog(
        backgroundColor: AppColors.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.border),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640, maxHeight: 560),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.grid_view_rounded,
                      size: 18,
                      color: AppColors.greenDeep,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      '答题卡',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    _LegendChip(color: AppColors.greenSoft, label: '已作答'),
                    _LegendChip(color: Colors.white, label: '未作答'),
                    _LegendChip(
                      color: AppColors.highlight,
                      label: '已标记疑问',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: AppColors.cardBorder),
                const SizedBox(height: 12),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final slice in session.slices) ...[
                          Text(
                            '${slice.paper.year} ${slice.paper.examType.displayName} · ${slice.unit.title}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.inkSoft,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final q in slice.visibleQuestions)
                                _QuestionCell(
                                  number: q.number,
                                  answer: session.answers[
                                    buildQuestionKey(slice.paper.paperId, q.number)
                                  ],
                                  isSubmitted: session.isSubmitted,
                                  onTap: () {
                                    Navigator.of(dialogContext).pop();
                                    onSelectQuestion(
                                      buildQuestionKey(slice.paper.paperId, q.number),
                                    );
                                  },
                                ),
                              for (final s in slice.visibleSubjectiveItems)
                                _QuestionCell(
                                  number: s.number,
                                  answer: session.answers[
                                    buildQuestionKey(slice.paper.paperId, s.number)
                                  ],
                                  isSubmitted: session.isSubmitted,
                                  onTap: () {
                                    Navigator.of(dialogContext).pop();
                                    onSelectQuestion(
                                      buildQuestionKey(slice.paper.paperId, s.number),
                                    );
                                  },
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _QuestionCell extends StatelessWidget {
  const _QuestionCell({
    required this.number,
    required this.answer,
    required this.isSubmitted,
    required this.onTap,
  });

  final int number;
  final AttemptAnswer? answer;
  final bool isSubmitted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final answered = answer != null && answer!.answerText.trim().isNotEmpty;
    final flagged = answer?.isFlagged ?? false;
    final isCorrect = answer?.isCorrect;

    Color bg = Colors.white;
    Color fg = AppColors.inkSoft;
    Color border = AppColors.border;

    if (isSubmitted && isCorrect != null) {
      bg = isCorrect ? AppColors.greenSoft : AppColors.dangerSoft;
      fg = isCorrect ? AppColors.greenDeep : AppColors.danger;
      border = isCorrect ? AppColors.green : AppColors.danger;
    } else if (flagged) {
      bg = AppColors.highlight;
      fg = AppColors.ink;
      border = const Color(0xFFD6A868);
    } else if (answered) {
      bg = AppColors.greenSoft;
      fg = AppColors.greenDeep;
      border = AppColors.green;
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 44,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: border),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Text(
              '$number',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
            if (flagged)
              const Positioned(
                right: 4,
                top: 3,
                child: Icon(Icons.flag, size: 10, color: Color(0xFFB56A1E)),
              ),
          ],
        ),
      ),
    );
  }
}

class _LegendChip extends StatelessWidget {
  const _LegendChip({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(color: AppColors.border),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
        ),
      ],
    );
  }
}
