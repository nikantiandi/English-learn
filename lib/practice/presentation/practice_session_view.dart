import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../theme.dart';
import '../../../utils.dart';
import '../application/practice_controller.dart';
import '../domain/attempt_state.dart';
import '../domain/models.dart';
import '../domain/scoring.dart';
import 'widgets/practice_answer_sheet.dart';
import 'widgets/practice_passage_pane.dart';

class PracticeSessionView extends StatefulWidget {
  const PracticeSessionView({super.key});

  @override
  State<PracticeSessionView> createState() => _PracticeSessionViewState();
}

class _PracticeSessionViewState extends State<PracticeSessionView> {
  final FocusNode _focusNode = FocusNode();
  final ScrollController _rightScroll = ScrollController();
  final Map<String, GlobalKey> _questionKeys = {};
  final Map<String, TextEditingController> _textControllers = {};
  String? _lastFocusedQuestionKey;
  int? _lastSliceIndex;
  double? _fontSizeOverride;
  bool _showingTimeoutDialog = false;

  GlobalKey _keyForQuestion(String questionKey) =>
      _questionKeys.putIfAbsent(questionKey, GlobalKey.new);

  void _scheduleScrollToQuestion(String? questionKey, {bool sliceChanged = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (questionKey != null) {
        final ctx = _questionKeys[questionKey]?.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            alignment: 0.15,
          );
          return;
        }
      }
      if (sliceChanged && _rightScroll.hasClients) {
        _rightScroll.jumpTo(0);
      }
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _rightScroll.dispose();
    for (final c in _textControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _controllerFor(String key, String initial) {
    return _textControllers.putIfAbsent(
      key,
      () => TextEditingController(text: initial),
    );
  }

  bool _isEditingText() {
    final focus = FocusManager.instance.primaryFocus;
    final ctx = focus?.context;
    if (ctx == null) return false;
    if (ctx.widget is EditableText) return true;
    return ctx.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || _isEditingText()) {
      return KeyEventResult.ignored;
    }
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final controller = context.read<PracticeController>();
    final session = controller.activeSession;
    if (session == null || session.isSubmitted) return KeyEventResult.ignored;

    final slice = session.currentSlice;
    final questions = slice.visibleQuestions;
    if (questions.isEmpty) return KeyEventResult.ignored;

    final pid = slice.paper.paperId;
    final currentKey = session.activeQuestionKey ??
        buildQuestionKey(pid, questions.first.number);
    final idx = questions.indexWhere(
      (q) => buildQuestionKey(pid, q.number) == currentKey,
    );
    final activeIndex = idx < 0 ? 0 : idx;
    final activeQ = questions[activeIndex];
    final activeKey = buildQuestionKey(pid, activeQ.number);

    final logical = event.logicalKey;
    final validLabels = slice.unit.sectionKind == SectionKind.partB
        ? slice.unit.optionPool.map((o) => o.label.toUpperCase()).toSet()
        : activeQ.options.map((o) => o.label.toUpperCase()).toSet();

    if (logical == LogicalKeyboardKey.keyM ||
        (logical == LogicalKeyboardKey.keyF && !validLabels.contains('F'))) {
      controller.toggleFlag(activeKey, slice.unit.unitId);
      return KeyEventResult.handled;
    }
    if (logical == LogicalKeyboardKey.arrowDown) {
      final nextIdx = (activeIndex + 1).clamp(0, questions.length - 1);
      controller.focusQuestion(buildQuestionKey(pid, questions[nextIdx].number));
      return KeyEventResult.handled;
    }
    if (logical == LogicalKeyboardKey.arrowUp) {
      final prevIdx = (activeIndex - 1).clamp(0, questions.length - 1);
      controller.focusQuestion(buildQuestionKey(pid, questions[prevIdx].number));
      return KeyEventResult.handled;
    }

    String? chosenOption;
    if (logical == LogicalKeyboardKey.digit1 || logical == LogicalKeyboardKey.keyA) {
      chosenOption = 'A';
    } else if (logical == LogicalKeyboardKey.digit2 || logical == LogicalKeyboardKey.keyB) {
      chosenOption = 'B';
    } else if (logical == LogicalKeyboardKey.digit3 || logical == LogicalKeyboardKey.keyC) {
      chosenOption = 'C';
    } else if (logical == LogicalKeyboardKey.digit4 || logical == LogicalKeyboardKey.keyD) {
      chosenOption = 'D';
    } else if (logical == LogicalKeyboardKey.digit5 || logical == LogicalKeyboardKey.keyE) {
      chosenOption = 'E';
    } else if (logical == LogicalKeyboardKey.digit6 || logical == LogicalKeyboardKey.keyF) {
      chosenOption = 'F';
    } else if (logical == LogicalKeyboardKey.digit7 || logical == LogicalKeyboardKey.keyG) {
      chosenOption = 'G';
    } else if (logical == LogicalKeyboardKey.keyT) {
      chosenOption = 'T';
    }

    if (chosenOption != null && validLabels.contains(chosenOption)) {
      controller.selectObjectiveOption(
        activeKey,
        slice.unit.unitId,
        chosenOption,
      );
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PracticeController>();
    final session = controller.activeSession;
    if (session == null) return const SizedBox.shrink();

    if (session.timeoutDialogPending && !_showingTimeoutDialog) {
      _showingTimeoutDialog = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _showTimeoutDialog(controller);
      });
    }

    final fontSize = _fontSizeOverride ?? controller.settings.readingFontSize;
    final slice = session.currentSlice;
    final sliceChanged =
        _lastSliceIndex != null && _lastSliceIndex != session.currentSliceIndex;
    final focusChanged = session.activeQuestionKey != _lastFocusedQuestionKey;
    _lastSliceIndex = session.currentSliceIndex;
    _lastFocusedQuestionKey = session.activeQuestionKey;
    if (focusChanged || sliceChanged) {
      _scheduleScrollToQuestion(
        session.activeQuestionKey,
        sliceChanged: sliceChanged,
      );
    }

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _handleKeyEvent,
      child: Column(
        children: [
          _buildTopToolbar(context, controller, session, fontSize),
          if (session.slices.length > 1)
            _buildUnitStrip(controller, session),
          Divider(height: 1, color: AppColors.cardBorder),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 11,
                  child: RepaintBoundary(
                    child: PracticePassagePane(
                      slice: slice,
                      answers: session.answers,
                      activeQuestionKey: session.activeQuestionKey,
                      fontSize: fontSize,
                      lookupEnabled: session.lookupEnabled,
                      isSubmitted: false,
                      onTapBlank: (qNum) => controller.focusQuestion(
                        buildQuestionKey(slice.paper.paperId, qNum),
                      ),
                      onOpenSourcePdf: () async {
                        final res = await controller.openPaperPdf(
                          slice.summary.sourcePdfRelPath,
                        );
                        if (!res.opened && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(res.errorMessage ?? '打开原卷 PDF 失败'),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      },
                    ),
                  ),
                ),
                VerticalDivider(width: 1, color: AppColors.cardBorder),
                Expanded(
                  flex: 9,
                  child: RepaintBoundary(
                    child: _buildRightAnswerPane(
                      context,
                      controller,
                      session,
                      slice,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopToolbar(
    BuildContext context,
    PracticeController controller,
    ActivePracticeSession session,
    double fontSize,
  ) {
    final summary = controller.paperSummaryById(session.attempt.paperId);
    final title = session.attempt.mode == AttemptMode.wrongRetry
        ? '错题重练'
        : '${summary?.year ?? ''} ${summary?.examType.displayName ?? ''} · ${session.attempt.mode.displayName}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      color: AppColors.panelTint,
      child: Row(
        children: [
          TextButton.icon(
            onPressed: () => controller.exitActiveView(),
            icon: const Icon(Icons.arrow_back, size: 16),
            label: const Text('返回'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.inkSoft,
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              textStyle: const TextStyle(fontSize: 12),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ),
          if (session.attempt.timerMode != TimerMode.none)
            Semantics(
              button: true,
              label: session.timerPaused ? '计时已暂停，点击继续计时' : '计时中，点击暂停计时',
              child: Tooltip(
                message: session.timerPaused ? '点击继续计时' : '点击暂停计时',
                child: Material(
                  color: session.timerPaused
                      ? AppColors.highlight
                      : AppColors.panel,
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    onTap: controller.toggleTimerPause,
                    borderRadius: BorderRadius.circular(8),
                    hoverColor: AppColors.hover,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: session.timerPaused
                              ? AppColors.highlightBorder
                              : AppColors.border,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            session.timerPaused
                                ? Icons.play_arrow_outlined
                                : Icons.timer_outlined,
                            size: 14,
                            color: session.timerPaused
                                ? AppColors.starActive
                                : AppColors.greenDeep,
                          ),
                          const SizedBox(width: 5),
                          ValueListenableBuilder<int>(
                            valueListenable: controller.sessionElapsedSeconds,
                            builder: (context, elapsed, _) {
                              final limit = session.attempt.timeLimitSeconds;
                              final displaySeconds =
                                  session.attempt.timerMode ==
                                          TimerMode.countdown &&
                                      limit != null
                                  ? (limit - elapsed).clamp(0, limit)
                                  : elapsed;
                              return Text(
                                '${formatClock(Duration(seconds: displaySeconds))}${session.timerPaused ? ' · 已暂停' : ''}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.ink,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(width: 8),
          _FontSizeButton(
            fontSize: fontSize,
            onChanged: (next) {
              setState(() => _fontSizeOverride = next);
              unawaited(
                controller.updateSettings(
                  controller.settings.copyWith(readingFontSize: next),
                ),
              );
            },
          ),
          const SizedBox(width: 6),
          Tooltip(
            message: session.attempt.mode == AttemptMode.fullPaper
                ? '模考默认关闭查词，可点击临时切换'
                : '切换文章点击查词',
            child: OutlinedButton(
              onPressed: controller.toggleSessionLookup,
              style: OutlinedButton.styleFrom(
                foregroundColor:
                    session.lookupEnabled ? AppColors.greenDeep : AppColors.muted,
                backgroundColor:
                    session.lookupEnabled ? AppColors.greenSoft : AppColors.panel,
                side: BorderSide(
                  color: session.lookupEnabled
                      ? AppColors.green
                      : AppColors.border,
                ),
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: const TextStyle(fontSize: 11.5),
              ),
              child: Text('查词: ${session.lookupEnabled ? '开' : '关'}'),
            ),
          ),
          const SizedBox(width: 6),
          OutlinedButton.icon(
            onPressed: () => showPracticeAnswerSheet(
              context: context,
              session: session,
              onSelectQuestion: controller.focusQuestion,
            ),
            icon: const Icon(Icons.grid_view, size: 14),
            label: const Text('答题卡'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.ink,
              side: BorderSide(color: AppColors.border),
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              textStyle: const TextStyle(fontSize: 12),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: () => _confirmSubmit(context, controller, session),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: AppColors.onAccent,
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              textStyle: const TextStyle(fontSize: 12),
            ),
            child: const Text('交卷'),
          ),
        ],
      ),
    );
  }

  Widget _buildUnitStrip(
    PracticeController controller,
    ActivePracticeSession session,
  ) {
    return Container(
      height: 42,
      color: AppColors.panel,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: session.slices.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final slice = session.slices[index];
          final selected = index == session.currentSliceIndex;
          final shortLabel = _shortUnitLabel(slice);
          return Center(
            child: ChoiceChip(
              label: Text(shortLabel),
              selected: selected,
              onSelected: (_) => controller.selectSlice(index),
              selectedColor: AppColors.navActive,
              backgroundColor: AppColors.panelTint,
              visualDensity: VisualDensity.compact,
              labelStyle: TextStyle(
                fontSize: 11.5,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? AppColors.ink : AppColors.inkSoft,
              ),
            ),
          );
        },
      ),
    );
  }

  String _shortUnitLabel(SessionUnitSlice slice) {
    return switch (slice.unit.unitId) {
      'cloze' => '完形',
      'reading_1' => 'R1',
      'reading_2' => 'R2',
      'reading_3' => 'R3',
      'reading_4' => 'R4',
      'part_b' => '新题型',
      'translation' => '翻译',
      'writing_a' => '小作文',
      'writing_b' => '大作文',
      _ => slice.unit.title,
    };
  }

  Widget _buildRightAnswerPane(
    BuildContext context,
    PracticeController controller,
    ActivePracticeSession session,
    SessionUnitSlice slice,
  ) {
    final unit = slice.unit;
    final pid = slice.paper.paperId;

    // For Part B (non-trueFalse), track which letters A-G are assigned to which question
    final usedLetters = <String, int>{};
    if (unit.sectionKind == SectionKind.partB &&
        unit.partBSubtype != PartBSubtype.trueFalse) {
      for (final q in slice.visibleQuestions) {
        final key = buildQuestionKey(pid, q.number);
        final chosen = session.answers[key]?.answerText ?? '';
        if (chosen.isNotEmpty) {
          usedLetters[chosen] = q.number;
        }
      }
    }

    return Scrollbar(
      controller: _rightScroll,
      child: SingleChildScrollView(
        controller: _rightScroll,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (unit.sectionKind == SectionKind.partB &&
                unit.partBSubtype != PartBSubtype.paragraphOrdering &&
                unit.partBSubtype != PartBSubtype.trueFalse &&
                unit.optionPool.isNotEmpty) ...[
              _PartBOptionPoolBox(
                pool: unit.optionPool,
                usedLetters: usedLetters,
              ),
              const SizedBox(height: 16),
            ],
            for (final q in slice.visibleQuestions)
              KeyedSubtree(
                key: _keyForQuestion(buildQuestionKey(pid, q.number)),
                child: _ObjectiveQuestionCard(
                  questionKey: buildQuestionKey(pid, q.number),
                  question: q,
                  unit: unit,
                  answer: session.answers[buildQuestionKey(pid, q.number)],
                  isFocused:
                      session.activeQuestionKey ==
                      buildQuestionKey(pid, q.number),
                  usedLetters: usedLetters,
                  onSelectOption: (opt) => controller.selectObjectiveOption(
                    buildQuestionKey(pid, q.number),
                    unit.unitId,
                    opt,
                  ),
                  onToggleFlag: () => controller.toggleFlag(
                    buildQuestionKey(pid, q.number),
                    unit.unitId,
                  ),
                  onFocus: () => controller.focusQuestion(
                    buildQuestionKey(pid, q.number),
                  ),
                ),
              ),
            for (final item in slice.visibleSubjectiveItems)
              KeyedSubtree(
                key: _keyForQuestion(buildQuestionKey(pid, item.number)),
                child: _SubjectiveEditorCard(
                  questionKey: buildQuestionKey(pid, item.number),
                  item: item,
                  unit: unit,
                  textController: _controllerFor(
                    buildQuestionKey(pid, item.number),
                    session.answers[buildQuestionKey(pid, item.number)]
                            ?.answerText ??
                        '',
                  ),
                  isFlagged:
                      session
                          .answers[buildQuestionKey(pid, item.number)]
                          ?.isFlagged ??
                      false,
                  onChanged: (val) => controller.updateSubjectiveAnswer(
                    buildQuestionKey(pid, item.number),
                    unit.unitId,
                  val,
                ),
                onToggleFlag: () => controller.toggleFlag(
                  buildQuestionKey(pid, item.number),
                  unit.unitId,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmSubmit(
    BuildContext context,
    PracticeController controller,
    ActivePracticeSession session,
  ) async {
    var totalQuestions = 0;
    var answeredCount = 0;
    for (final slice in session.slices) {
      final pid = slice.paper.paperId;
      for (final q in slice.visibleQuestions) {
        totalQuestions++;
        final ans = session.answers[buildQuestionKey(pid, q.number)]?.answerText ?? '';
        if (ans.trim().isNotEmpty) answeredCount++;
      }
      for (final s in slice.visibleSubjectiveItems) {
        totalQuestions++;
        final ans = session.answers[buildQuestionKey(pid, s.number)]?.answerText ?? '';
        if (ans.trim().isNotEmpty) answeredCount++;
      }
    }
    final remaining = totalQuestions - answeredCount;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('确认交卷？', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        content: Text(
          remaining > 0
              ? '还有 $remaining 道题未填写内容，交卷后客观题将立即判分并进入复盘。'
              : '全部题目已作答，交卷后客观题将立即判分并进入复盘。',
          style: TextStyle(fontSize: 13, height: 1.6, color: AppColors.inkSoft),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('继续作答'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.accent),
            child: const Text('确认交卷'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      await controller.submitActiveAttempt();
    }
  }

  Future<void> _showTimeoutDialog(PracticeController controller) async {
    final submitNow = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.panel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: const Text('模考倒计时已结束', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        content: Text(
          '180 分钟模考时间已到。所有已填写答案都已保留，你可以选择立即交卷或继续补完。',
          style: TextStyle(fontSize: 13, height: 1.6, color: AppColors.inkSoft),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('继续补完'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.accent),
            child: const Text('立即交卷'),
          ),
        ],
      ),
    );
    _showingTimeoutDialog = false;
    if (!mounted) return;
    if (submitNow == true) {
      await controller.submitActiveAttempt();
    } else {
      await controller.continueAfterTimeout();
    }
  }
}

class _FontSizeButton extends StatelessWidget {
  const _FontSizeButton({required this.fontSize, required this.onChanged});

  final double fontSize;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final next = fontSize < 15.0
        ? 15.5
        : fontSize < 16.5
        ? 17.0
        : 14.0;
    final label = fontSize < 15.0
        ? 'A-'
        : fontSize < 16.5
        ? 'A'
        : 'A+';
    return Tooltip(
      message: '切换文章字号（当前 ${fontSize.toStringAsFixed(1)}）',
      child: OutlinedButton(
        onPressed: () => onChanged(next),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.inkSoft,
          side: BorderSide(color: AppColors.border),
          minimumSize: const Size(0, 32),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          textStyle: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        child: Text('字号 $label'),
      ),
    );
  }
}

class _PartBOptionPoolBox extends StatelessWidget {
  const _PartBOptionPoolBox({
    required this.pool,
    required this.usedLetters,
  });

  final List<OptionItem> pool;
  final Map<String, int> usedLetters;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.panelTint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '备选选项池',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.inkSoft,
            ),
          ),
          const SizedBox(height: 8),
          for (final item in pool)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '[${item.label}] ${item.text}'
                '${usedLetters[item.label] != null ? '  （已用于第 ${usedLetters[item.label]} 题）' : ''}',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.5,
                  color: usedLetters[item.label] != null
                      ? AppColors.muted
                      : AppColors.ink,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ObjectiveQuestionCard extends StatelessWidget {
  const _ObjectiveQuestionCard({
    required this.questionKey,
    required this.question,
    required this.unit,
    required this.answer,
    required this.isFocused,
    required this.usedLetters,
    required this.onSelectOption,
    required this.onToggleFlag,
    required this.onFocus,
  });

  final String questionKey;
  final ObjectiveQuestion question;
  final PracticeUnit unit;
  final AttemptAnswer? answer;
  final bool isFocused;
  final Map<String, int> usedLetters;
  final ValueChanged<String> onSelectOption;
  final VoidCallback onToggleFlag;
  final VoidCallback onFocus;

  @override
  Widget build(BuildContext context) {
    final selected = answer?.answerText ?? '';
    final isFlagged = answer?.isFlagged ?? false;
    final options = unit.sectionKind == SectionKind.partB
        ? unit.optionPool
        : question.options;
    final isPartBCompact = unit.sectionKind == SectionKind.partB;

    return GestureDetector(
      onTap: onFocus,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isFocused ? AppColors.green : AppColors.cardBorder,
            width: isFocused ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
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
                    '第 ${question.number} 题 (${question.points} 分)',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.greenDeep,
                    ),
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: isFlagged ? '取消疑问标记' : '标记疑问 (F)',
                  onPressed: onToggleFlag,
                  icon: Icon(
                    isFlagged ? Icons.flag : Icons.outlined_flag,
                    size: 16,
                    color: isFlagged
                        ? AppColors.starActive
                        : AppColors.muted,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            if (question.stem.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                question.stem,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.55,
                  fontWeight: FontWeight.w500,
                  color: AppColors.ink,
                ),
              ),
            ],
            const SizedBox(height: 10),
            if (isPartBCompact)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final opt in options)
                    _CompactOptionButton(
                      label: opt.label,
                      subtitle: unit.partBSubtype == PartBSubtype.trueFalse
                          ? opt.text
                          : null,
                      selected: selected == opt.label,
                      usedElsewhere: unit.partBSubtype != PartBSubtype.trueFalse &&
                          usedLetters[opt.label] != null &&
                          usedLetters[opt.label] != question.number,
                      onTap: () => onSelectOption(opt.label),
                    ),
                ],
              )
            else
              for (final opt in options)
                _OptionRow(
                  label: opt.label,
                  text: opt.text,
                  selected: selected == opt.label,
                  onTap: () => onSelectOption(opt.label),
                ),
          ],
        ),
      ),
    );
  }
}

class _OptionRow extends StatelessWidget {
  const _OptionRow({
    required this.label,
    required this.text,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String text;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.greenSoft : AppColors.panelTint,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected ? AppColors.green : AppColors.border,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? AppColors.accent : AppColors.panel,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? AppColors.accent : AppColors.border,
                ),
              ),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: selected ? AppColors.onAccent : AppColors.inkSoft,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.45,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompactOptionButton extends StatelessWidget {
  const _CompactOptionButton({
    required this.label,
    this.subtitle,
    required this.selected,
    required this.usedElsewhere,
    required this.onTap,
  });

  final String label;
  final String? subtitle;
  final bool selected;
  final bool usedElsewhere;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: selected
            ? AppColors.onAccent
            : usedElsewhere
            ? AppColors.muted
            : AppColors.ink,
        backgroundColor: selected
            ? AppColors.accent
            : usedElsewhere
            ? AppColors.panelTint
            : AppColors.panel,
        side: BorderSide(
          color: selected ? AppColors.accent : AppColors.border,
        ),
        minimumSize: const Size(44, 34),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Text(
        subtitle == null ? label : '$label ($subtitle)',
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class _SubjectiveEditorCard extends StatelessWidget {
  const _SubjectiveEditorCard({
    required this.questionKey,
    required this.item,
    required this.unit,
    required this.textController,
    required this.isFlagged,
    required this.onChanged,
    required this.onToggleFlag,
  });

  final String questionKey;
  final SubjectiveItem item;
  final PracticeUnit unit;
  final TextEditingController textController;
  final bool isFlagged;
  final ValueChanged<String> onChanged;
  final VoidCallback onToggleFlag;

  @override
  Widget build(BuildContext context) {
    final isTranslation = unit.sectionKind == SectionKind.translation;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.greenSoft,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '第 ${item.number} 题（满分 ${item.maxScore.toStringAsFixed(0)} 分）',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.greenDeep,
                  ),
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: isFlagged ? '取消疑问标记' : '标记疑问',
                onPressed: onToggleFlag,
                icon: Icon(
                  isFlagged ? Icons.flag : Icons.outlined_flag,
                  size: 16,
                  color:
                      isFlagged ? AppColors.starActive : AppColors.muted,
                ),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          if (isTranslation) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.panelTint,
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                item.promptText,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.55,
                  color: AppColors.ink,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: textController,
            onChanged: onChanged,
            maxLines: isTranslation ? 5 : 12,
            minLines: isTranslation ? 3 : 8,
            style: const TextStyle(fontSize: 13.5, height: 1.6),
            decoration: InputDecoration(
              hintText: isTranslation ? '在此输入中文译文（自动保存草稿）…' : '在此输入英文作文（自动保存草稿）…',
              filled: true,
              fillColor: AppColors.panelTint,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: AppColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: AppColors.border),
              ),
            ),
          ),
          const SizedBox(height: 6),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: textController,
            builder: (context, value, _) {
              final currentText = value.text;
              final countText = isTranslation
                  ? '已输入 ${countChineseChars(currentText)} 个汉字'
                  : '已输入 ${countEnglishWords(currentText)} 词'
                        '${item.wordTargetMin != null && item.wordTargetMax != null ? '（建议 ${item.wordTargetMin}–${item.wordTargetMax} 词）' : ''}';
              return Text(
                countText,
                style: TextStyle(fontSize: 11.5, color: AppColors.muted),
              );
            },
          ),
        ],
      ),
    );
  }
}
