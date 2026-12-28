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
    barrierColor: context.palette.dialogBarrier,
    builder: (dialogContext) {
      return Dialog(
        backgroundColor: context.palette.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: context.palette.border),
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
                      color: context.palette.greenDeep,
                    ),
                    const SizedBox(width: 8),
                    Semantics(
                      header: true,
                      child: Text(
                        '答题卡',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: context.palette.ink,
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
                        color: context.palette.greenSoft,
                        borderColor: context.palette.green,
                        label: '正确',
                      ),
                      _LegendChip(
                        color: context.palette.dangerSoft,
                        borderColor: context.palette.danger,
                        label: '错误',
                      ),
                    ] else
                      _LegendChip(
                        color: context.palette.greenSoft,
                        borderColor: context.palette.green,
                        label: '已作答',
                      ),
                    _LegendChip(
                      color: context.palette.panel,
                      borderColor: context.palette.border,
                      label: '未作答',
                    ),
                    _LegendChip(
                      color: context.palette.highlight,
                      borderColor: context.palette.highlightBorder,
                      label: '已标记疑问',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Divider(height: 1, color: context.palette.cardBorder),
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
                              color: context.palette.inkSoft,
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

    Color bg = context.palette.panel;
    Color fg = context.palette.inkSoft;
    Color border = context.palette.border;

    if (widget.isSubmitted && isCorrect != null) {
      bg = isCorrect ? context.palette.greenSoft : context.palette.dangerSoft;
      fg = isCorrect ? context.palette.greenDeep : context.palette.danger;
      border = isCorrect ? context.palette.green : context.palette.danger;
    } else if (flagged) {
      bg = context.palette.highlight;
      fg = context.palette.ink;
      border = context.palette.highlightBorder;
    } else if (answered) {
      bg = context.palette.greenSoft;
      fg = context.palette.greenDeep;
      border = context.palette.green;
    }

    final effectiveBorder = _focused
        ? context.palette.focusRing
        : (widget.isActive
              ? context.palette.accent
              : (_hovered ? context.palette.borderStrong : border));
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
          hoverColor: context.palette.hover.withValues(alpha: 0.45),
          splashColor: context.palette.green.withValues(alpha: 0.14),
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
                        color: context.palette.accent.withValues(alpha: 0.22),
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
                    child: Icon(Icons.flag, size: 10, color: context.palette.starActive),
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
          style: TextStyle(fontSize: 12, color: context.palette.muted),
        ),
      ],
    );
  }
}
