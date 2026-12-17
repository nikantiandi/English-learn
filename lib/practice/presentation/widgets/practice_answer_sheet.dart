import 'package:material_ui/material_ui.dart';

import '../../../theme.dart';
import '../../../widgets/ui_primitives.dart';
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
    barrierColor: AppColors.dialogBarrier,
    builder: (dialogContext) {
      return Dialog(
        backgroundColor: AppColors.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: AppColors.border),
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
                    Icon(
                      Icons.grid_view_rounded,
                      size: 18,
                      color: AppColors.greenDeep,
                    ),
                    const SizedBox(width: 8),
                    Semantics(
                      header: true,
                      child: Text(
                        '答题卡',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    const Spacer(),
                    AppIconButton(
                      icon: Icons.close,
                      size: 34,
                      iconSize: 18,
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(dialogContext).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    if (session.isSubmitted) ...[
                      _LegendChip(
                        color: AppColors.greenSoft,
                        borderColor: AppColors.green,
                        label: '正确',
                      ),
                      _LegendChip(
                        color: AppColors.dangerSoft,
                        borderColor: AppColors.danger,
                        label: '错误',
                      ),
                    ] else
                      _LegendChip(
                        color: AppColors.greenSoft,
                        borderColor: AppColors.green,
                        label: '已作答',
                      ),
                    _LegendChip(
                      color: AppColors.panel,
                      borderColor: AppColors.border,
                      label: '未作答',
                    ),
                    _LegendChip(
                      color: AppColors.highlight,
                      borderColor: AppColors.highlightBorder,
                      label: '已标记疑问',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Divider(height: 1, color: AppColors.cardBorder),
                const SizedBox(height: 12),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final slice in session.slices) ...[
                          Text(
                            '${slice.paper.year} ${slice.paper.examType.displayName} · ${slice.unit.title}',
                            style: TextStyle(
                              fontSize: 13,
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
                                  isActive:
                                      session.activeQuestionKey ==
                                      buildQuestionKey(slice.paper.paperId, q.number),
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
                                  isActive:
                                      session.activeQuestionKey ==
                                      buildQuestionKey(slice.paper.paperId, s.number),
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

class _QuestionCell extends StatefulWidget {
  const _QuestionCell({
    required this.number,
    required this.answer,
    required this.isSubmitted,
    required this.isActive,
    required this.onTap,
  });

  final int number;
  final AttemptAnswer? answer;
  final bool isSubmitted;
  final bool isActive;
  final VoidCallback onTap;

  @override
  State<_QuestionCell> createState() => _QuestionCellState();
}

class _QuestionCellState extends State<_QuestionCell> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final answer = widget.answer;
    final answered = answer != null && answer.answerText.trim().isNotEmpty;
    final flagged = answer?.isFlagged ?? false;
    final isCorrect = answer?.isCorrect;

    Color bg = AppColors.panel;
    Color fg = AppColors.inkSoft;
    Color border = AppColors.border;

    if (widget.isSubmitted && isCorrect != null) {
      bg = isCorrect ? AppColors.greenSoft : AppColors.dangerSoft;
      fg = isCorrect ? AppColors.greenDeep : AppColors.danger;
      border = isCorrect ? AppColors.green : AppColors.danger;
    } else if (flagged) {
      bg = AppColors.highlight;
      fg = AppColors.ink;
      border = AppColors.highlightBorder;
    } else if (answered) {
      bg = AppColors.greenSoft;
      fg = AppColors.greenDeep;
      border = AppColors.green;
    }

    final effectiveBorder = _focused
        ? AppColors.focusRing
        : (widget.isActive
              ? AppColors.accent
              : (_hovered ? AppColors.borderStrong : border));
    final borderWidth = _focused
        ? 2.2
        : (widget.isActive
              ? 2.2
              : (answered || (widget.isSubmitted && isCorrect != null)
                    ? 1.4
                    : 1.0));

    final stateLabel = widget.isSubmitted && isCorrect != null
        ? (isCorrect ? '正确' : '错误')
        : answered
        ? '已作答'
        : '未作答';
    final semanticLabel =
        '第 ${widget.number} 题，$stateLabel${flagged ? '，已标记疑问' : ''}${widget.isActive ? '，当前题目' : ''}';

    return Semantics(
      button: true,
      selected: widget.isActive,
      label: semanticLabel,
      excludeSemantics: true,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          onTap: widget.onTap,
          canRequestFocus: true,
          borderRadius: BorderRadius.circular(8),
          hoverColor: AppColors.hover.withValues(alpha: 0.45),
          splashColor: AppColors.green.withValues(alpha: 0.14),
          onHover: (h) {
            if (_hovered != h) setState(() => _hovered = h);
          },
          onFocusChange: (f) {
            if (_focused != f) setState(() => _focused = f);
          },
          child: Container(
            width: 46,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: effectiveBorder,
                width: borderWidth,
              ),
              boxShadow: widget.isActive
                  ? [
                      BoxShadow(
                        color: AppColors.accent.withValues(alpha: 0.22),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  '${widget.number}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: fg,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (widget.isSubmitted && isCorrect != null)
                  Positioned(
                    left: 4,
                    top: 3,
                    child: Icon(
                      isCorrect ? Icons.check : Icons.close,
                      size: 10,
                      color: fg,
                    ),
                  ),
                if (flagged)
                  Positioned(
                    right: 4,
                    top: 3,
                    child: Icon(Icons.flag, size: 10, color: AppColors.starActive),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LegendChip extends StatelessWidget {
  const _LegendChip({
    required this.color,
    required this.borderColor,
    required this.label,
  });

  final Color color;
  final Color borderColor;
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
            border: Border.all(color: borderColor),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: AppColors.muted),
        ),
      ],
    );
  }
}
