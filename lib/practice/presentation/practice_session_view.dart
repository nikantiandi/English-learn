import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/ui_primitives.dart';
import '../application/practice_controller.dart';
import '../domain/attempt_state.dart';
import '../domain/models.dart';
import '../domain/scoring.dart';
import 'widgets/practice_answer_sheet.dart';
import 'widgets/practice_passage_pane.dart';

class PracticeSessionView extends StatefulWidget {
  const PracticeSessionView({super.key, this.active = true});

  final bool active;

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
  bool _submitting = false;
  int _narrowPaneIndex = 0;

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
  void didUpdateWidget(covariant PracticeSessionView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active && _focusNode.hasFocus) {
      _focusNode.unfocus();
    }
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
    if (!widget.active || event is! KeyDownEvent || _isEditingText()) {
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

    if (widget.active && session.timeoutDialogPending && !_showingTimeoutDialog) {
      _showingTimeoutDialog = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !widget.active) {
          _showingTimeoutDialog = false;
          return;
        }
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
      autofocus: widget.active,
      onKeyEvent: _handleKeyEvent,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 840;
          final passagePane = RepaintBoundary(
            child: PracticePassagePane(
              slice: slice,
              answers: session.answers,
              activeQuestionKey: session.activeQuestionKey,
              fontSize: fontSize,
              lookupEnabled: session.lookupEnabled,
              isSubmitted: false,
              onTapBlank: (qNum) {
                if (isNarrow && _narrowPaneIndex != 1) {
                  setState(() => _narrowPaneIndex = 1);
                }
                controller.focusQuestion(
                  buildQuestionKey(slice.paper.paperId, qNum),
                );
              },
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
          );
          final answerPane = RepaintBoundary(
            child: _buildRightAnswerPane(
              context,
              controller,
              session,
              slice,
            ),
          );

          return Column(
            children: [
              _buildTopToolbar(
                context,
                controller,
                session,
                fontSize,
                isNarrow: isNarrow,
              ),
              if (session.slices.length > 1)
                _buildUnitStrip(controller, session),
              Divider(height: 1, color: context.palette.cardBorder),
              if (isNarrow) ...[
                Container(
                  color: context.palette.panel,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: SlidingSegmentedControl<int>(
                    value: _narrowPaneIndex,
                    expand: true,
                    compact: true,
                    onChanged: (v) => setState(() => _narrowPaneIndex = v),
                    options: const [
                      SegmentedOption(
                        value: 0,
                        label: '文章材料',
                        icon: Icons.article_outlined,
                      ),
                      SegmentedOption(
                        value: 1,
                        label: '作答区域',
                        icon: Icons.edit_note_rounded,
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: context.palette.cardBorder),
                Expanded(
                  child: IndexedStack(
                    index: _narrowPaneIndex,
                    children: [passagePane, answerPane],
                  ),
                ),
              ] else
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(flex: 11, child: passagePane),
                      VerticalDivider(width: 1, color: context.palette.cardBorder),
                      Expanded(flex: 9, child: answerPane),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTopToolbar(
    BuildContext context,
    PracticeController controller,
    ActivePracticeSession session,
    double fontSize, {
    required bool isNarrow,
  }) {
    final summary = controller.paperSummaryById(session.attempt.paperId);
    final title = session.attempt.mode == AttemptMode.wrongRetry
        ? '错题重练'
        : '${summary?.year ?? ''} ${summary?.examType.displayName ?? ''} · ${session.attempt.mode.displayName}';

    void cycleFontSize(double next) {
      setState(() => _fontSizeOverride = next);
      unawaited(
        controller.updateSettings(
          controller.settings.copyWith(readingFontSize: next),
        ),
      );
    }

    final nextFontSize = fontSize < 15.0
        ? 15.5
        : fontSize < 16.5
        ? 17.0
        : 14.0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      color: context.palette.panelTint,
      child: Row(
        children: [
          AppButton(
            label: '返回',
            icon: Icons.arrow_back,
            variant: AppButtonVariant.ghost,
            size: AppButtonSize.compact,
            onPressed: _submitting ? null : () => controller.exitActiveView(),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: context.palette.ink,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          if (session.attempt.timerMode != TimerMode.none) ...[
            _TimerPill(
              session: session,
              elapsedListenable: controller.sessionElapsedSeconds,
              onToggle: controller.toggleTimerPause,
            ),
            const SizedBox(width: 6),
          ],
          if (isNarrow) ...[
            PopupMenuButton<String>(
              tooltip: '字号、查词与答题卡',
              onSelected: (action) {
                switch (action) {
                  case 'font':
                    cycleFontSize(nextFontSize);
                  case 'lookup':
                    controller.toggleSessionLookup();
                  case 'sheet':
                    showPracticeAnswerSheet(
                      context: context,
                      session: session,
                      onSelectQuestion: controller.focusQuestion,
                    );
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'font',
                  child: Text('切换字号（当前 ${fontSize.toStringAsFixed(1)}）'),
                ),
                PopupMenuItem(
                  value: 'lookup',
                  child: Text('点击查词：${session.lookupEnabled ? '开' : '关'}'),
                ),
                const PopupMenuItem(value: 'sheet', child: Text('打开答题卡')),
              ],
              child: const AppDropdownTrigger(
                label: '工具',
                icon: Icons.tune_rounded,
                compact: true,
              ),
            ),
          ] else ...[
            _FontSizeButton(fontSize: fontSize, onChanged: cycleFontSize),
            const SizedBox(width: 6),
            AppButton(
              label: '查词: ${session.lookupEnabled ? '开' : '关'}',
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.compact,
              tooltip: session.attempt.mode == AttemptMode.fullPaper
                  ? '模考默认关闭查词，可点击临时切换'
                  : '切换文章点击查词',
              foregroundColor: session.lookupEnabled
                  ? context.palette.greenDeep
                  : context.palette.muted,
              backgroundColor: session.lookupEnabled
                  ? context.palette.greenSoft
                  : context.palette.panel,
              borderColor: session.lookupEnabled
                  ? context.palette.green
                  : context.palette.border,
              onPressed: controller.toggleSessionLookup,
            ),
            const SizedBox(width: 6),
            AppButton(
              label: '答题卡',
              icon: Icons.grid_view,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.compact,
              onPressed: () => showPracticeAnswerSheet(
                context: context,
                session: session,
                onSelectQuestion: controller.focusQuestion,
              ),
            ),
          ],
          const SizedBox(width: 8),
          AppButton(
            label: '交卷',
            variant: AppButtonVariant.primary,
            size: AppButtonSize.compact,
            loading: _submitting,
            onPressed: _submitting
                ? null
                : () => _confirmSubmit(context, controller, session),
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
      height: 44,
      color: context.palette.panel,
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
            child: AppChoiceChip(
              label: shortLabel,
              selected: selected,
              compact: true,
              showDot: false,
              onTap: () => controller.selectSlice(index),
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

    return SingleChildScrollView(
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
    );
  }

  Future<void> _confirmSubmit(
    BuildContext context,
    PracticeController controller,
    ActivePracticeSession session,
  ) async {
    if (_submitting) return;
    var totalQuestions = 0;
    var answeredCount = 0;
    for (final slice in session.slices) {
      final pid = slice.paper.paperId;
      for (final q in slice.visibleQuestions) {
        totalQuestions++;
        final ans =
            session.answers[buildQuestionKey(pid, q.number)]?.answerText ?? '';
        if (ans.trim().isNotEmpty) answeredCount++;
      }
      for (final s in slice.visibleSubjectiveItems) {
        totalQuestions++;
        final ans =
            session.answers[buildQuestionKey(pid, s.number)]?.answerText ?? '';
        if (ans.trim().isNotEmpty) answeredCount++;
      }
    }
    final remaining = totalQuestions - answeredCount;

    final confirmed = await showAppConfirmDialog(
      context,
      title: '确认交卷？',
      message: remaining > 0
          ? '还有 $remaining 道题未填写内容，交卷后客观题将立即判分并进入复盘。'
          : '全部题目已作答，交卷后客观题将立即判分并进入复盘。',
      confirmLabel: '确认交卷',
      cancelLabel: '继续作答',
      icon: Icons.task_alt_rounded,
    );
    if (confirmed == true && mounted) {
      setState(() => _submitting = true);
      try {
        await controller.submitActiveAttempt();
      } finally {
        if (mounted) {
          setState(() => _submitting = false);
        }
      }
    }
  }

  Future<void> _showTimeoutDialog(PracticeController controller) async {
    final submitNow = await showAppConfirmDialog(
      context,
      title: '模考倒计时已结束',
      message: '180 分钟模考时间已到。所有已填写答案都已保留，你可以选择立即交卷或继续补完。',
      confirmLabel: '立即交卷',
      cancelLabel: '继续补完',
      icon: Icons.timer_off_outlined,
      barrierDismissible: false,
    );
    _showingTimeoutDialog = false;
    if (!mounted) return;
    if (submitNow == true) {
      setState(() => _submitting = true);
      try {
        await controller.submitActiveAttempt();
      } finally {
        if (mounted) {
          setState(() => _submitting = false);
        }
      }
    } else {
      await controller.continueAfterTimeout();
    }
  }
}

class _TimerPill extends StatefulWidget {
  const _TimerPill({
    required this.session,
    required this.elapsedListenable,
    required this.onToggle,
  });

  final ActivePracticeSession session;
  final ValueNotifier<int> elapsedListenable;
  final VoidCallback onToggle;

  @override
  State<_TimerPill> createState() => _TimerPillState();
}

class _TimerPillState extends State<_TimerPill> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final paused = widget.session.timerPaused;
    final bg = paused
        ? context.palette.highlight
        : (_hovered ? context.palette.hover : context.palette.panel);
    final borderColor = _focused
        ? context.palette.focusRing
        : (paused
              ? context.palette.highlightBorder
              : (_hovered ? context.palette.borderStrong : context.palette.border));

    return Semantics(
      button: true,
      toggled: paused,
      label: paused ? '计时已暂停，点击继续计时' : '计时中，点击暂停计时',
      child: Tooltip(
        message: paused ? '点击继续计时' : '点击暂停计时',
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadii.md),
          child: InkWell(
            onTap: widget.onToggle,
            borderRadius: BorderRadius.circular(AppRadii.md),
            hoverColor: Colors.transparent,
            highlightColor: context.palette.hover,
            onHover: (h) {
              if (_hovered != h) setState(() => _hovered = h);
            },
            onFocusChange: (f) {
              if (_focused != f) setState(() => _focused = f);
            },
            child: Container(
              height: AppControlSizes.buttonCompact,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(
                  color: borderColor,
                  width: _focused ? 2.0 : 1.0,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    paused ? Icons.play_arrow_outlined : Icons.timer_outlined,
                    size: 15,
                    color: paused ? context.palette.starActive : context.palette.greenDeep,
                  ),
                  const SizedBox(width: 5),
                  ValueListenableBuilder<int>(
                    valueListenable: widget.elapsedListenable,
                    builder: (context, elapsed, _) {
                      final limit = widget.session.attempt.timeLimitSeconds;
                      final displaySeconds =
                          widget.session.attempt.timerMode ==
                                  TimerMode.countdown &&
                              limit != null
                          ? (limit - elapsed).clamp(0, limit)
                          : elapsed;
                      return Text(
                        '${formatClock(Duration(seconds: displaySeconds))}${paused ? ' · 已暂停' : ''}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: context.palette.ink,
                          fontFeatures: const [FontFeature.tabularFigures()],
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
    );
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
    return AppButton(
      label: '字号 $label',
      variant: AppButtonVariant.secondary,
      size: AppButtonSize.compact,
      tooltip: '切换文章字号（当前 ${fontSize.toStringAsFixed(1)}）',
      onPressed: () => onChanged(next),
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
        color: context.palette.panelTint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.palette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '备选选项池',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: context.palette.inkSoft,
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
                      ? context.palette.muted
                      : context.palette.ink,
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
          color: context.palette.panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isFocused ? context.palette.green : context.palette.cardBorder,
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
                    color: context.palette.greenSoft,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '第 ${question.number} 题 (${question.points} 分)',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: context.palette.greenDeep,
                    ),
                  ),
                ),
                const Spacer(),
                AppIconButton(
                  icon: isFlagged ? Icons.flag : Icons.outlined_flag,
                  size: 34,
                  iconSize: 16,
                  active: isFlagged,
                  activeColor: context.palette.starActive,
                  backgroundColor: isFlagged ? context.palette.highlight : null,
                  borderColor: isFlagged ? context.palette.highlightBorder : null,
                  tooltip: isFlagged ? '取消疑问标记' : '标记疑问 (M)',
                  onPressed: onToggleFlag,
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
                  color: context.palette.ink,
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
                      usedElsewhereQuestion:
                          unit.partBSubtype != PartBSubtype.trueFalse &&
                              usedLetters[opt.label] != question.number
                          ? usedLetters[opt.label]
                          : null,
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

class _OptionRow extends StatefulWidget {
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
  State<_OptionRow> createState() => _OptionRowState();
}

class _OptionRowState extends State<_OptionRow> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final bg = widget.selected
        ? context.palette.greenSoft
        : (_pressed
              ? context.palette.hover
              : (_hovered ? context.palette.hover.withValues(alpha: 0.55) : context.palette.panelTint));
    final borderColor = _focused
        ? context.palette.focusRing
        : (widget.selected
              ? context.palette.green
              : (_hovered ? context.palette.borderStrong : context.palette.border));

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        button: true,
        selected: widget.selected,
        label: '选项 ${widget.label}，${widget.text}',
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          child: InkWell(
            onTap: widget.onTap,
            canRequestFocus: true,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            hoverColor: context.palette.hover.withValues(alpha: 0.4),
            splashColor: context.palette.green.withValues(alpha: 0.14),
            highlightColor: context.palette.hover.withValues(alpha: 0.55),
            onHover: (h) {
              if (_hovered != h) setState(() => _hovered = h);
            },
            onHighlightChanged: (p) {
              if (_pressed != p) setState(() => _pressed = p);
            },
            onFocusChange: (f) {
              if (_focused != f) setState(() => _focused = f);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.sm),
                border: Border.all(
                  color: borderColor,
                  width: _focused ? 2.0 : (widget.selected ? 1.4 : 1.0),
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
                      color: widget.selected ? context.palette.accent : context.palette.panel,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: widget.selected
                            ? context.palette.accent
                            : context.palette.border,
                      ),
                    ),
                    child: Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: widget.selected
                            ? context.palette.onAccent
                            : context.palette.inkSoft,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.text,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.45,
                        fontWeight:
                            widget.selected ? FontWeight.w600 : FontWeight.w400,
                        color: context.palette.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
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
    this.usedElsewhereQuestion,
    required this.onTap,
  });

  final String label;
  final String? subtitle;
  final bool selected;
  final bool usedElsewhere;
  final int? usedElsewhereQuestion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textLabel = subtitle == null ? label : '$label ($subtitle)';
    Widget button = Semantics(
      button: true,
      selected: selected,
      label: subtitle == null ? '选项 $label' : '选项 $label ($subtitle)',
      child: OutlinedButton(
        onPressed: onTap,
        style: ButtonStyle(
          foregroundColor: WidgetStatePropertyAll(
            selected
                ? context.palette.onAccent
                : usedElsewhere
                ? context.palette.muted
                : context.palette.ink,
          ),
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (selected) return context.palette.accent;
            if (states.contains(WidgetState.pressed)) return context.palette.hover;
            if (states.contains(WidgetState.hovered)) {
              return context.palette.hover.withValues(alpha: 0.72);
            }
            return usedElsewhere ? context.palette.panelTint : context.palette.panel;
          }),
          side: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.focused)) {
              return BorderSide(color: context.palette.focusRing, width: 2.0);
            }
            if (selected) {
              return BorderSide(color: context.palette.accent, width: 1.4);
            }
            if (states.contains(WidgetState.hovered)) {
              return BorderSide(color: context.palette.borderStrong);
            }
            return BorderSide(color: context.palette.border);
          }),
          minimumSize: const WidgetStatePropertyAll(Size(44, 34)),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 12),
          ),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
        ),
        child: Text(
          textLabel,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      ),
    );

    if (usedElsewhere) {
      button = Tooltip(
        message: usedElsewhereQuestion != null
            ? '已用于第 $usedElsewhereQuestion 题，点击可改选到此题'
            : '该选项已用于其他题，点击可改选到此题',
        child: button,
      );
    }

    return button;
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
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.palette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: context.palette.greenSoft,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '第 ${item.number} 题（满分 ${item.maxScore.toStringAsFixed(0)} 分）',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: context.palette.greenDeep,
                  ),
                ),
              ),
              const Spacer(),
              AppIconButton(
                icon: isFlagged ? Icons.flag : Icons.outlined_flag,
                size: 34,
                iconSize: 16,
                active: isFlagged,
                activeColor: context.palette.starActive,
                backgroundColor: isFlagged ? context.palette.highlight : null,
                borderColor: isFlagged ? context.palette.highlightBorder : null,
                tooltip: isFlagged ? '取消疑问标记' : '标记疑问',
                onPressed: onToggleFlag,
              ),
            ],
          ),
          if (isTranslation) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: context.palette.panelTint,
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                item.promptText,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.55,
                  color: context.palette.ink,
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
              fillColor: context.palette.panelTint,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: context.palette.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(color: context.palette.border),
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
                style: TextStyle(fontSize: 12, color: context.palette.muted),
              );
            },
          ),
        ],
      ),
    );
  }
}
