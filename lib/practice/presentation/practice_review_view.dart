import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../reading/application/reading_controller.dart';
import '../../reading/domain/models.dart' show ReadingSourceType;
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/mascot_art.dart';
import '../../widgets/ui_primitives.dart';
import '../application/practice_controller.dart';
import '../domain/attempt_state.dart';
import '../domain/models.dart';
import '../services/practice_ai_service.dart';
import 'widgets/practice_ai_card.dart';
import 'widgets/practice_answer_sheet.dart';
import 'widgets/practice_passage_pane.dart';

final RegExp _readingExportBlankPattern = RegExp(r'\[\[(\d{1,2})\]\]');

/// 将考研真题单元整理为适合「文本阅读」精读的完整正文。
///
/// - 段落排序题：从 `optionPool` 重建英文正文（避免仅导出 `paragraphs` 中的中文提示）。
/// - 小标题匹配题：合并引语与各题干段落，并附上标准答案小标题。
/// - 完形填空 / 七选五：用标准答案回填 `[[N]]` 占位符，得到连贯可读的英文原文。
String buildPracticeReadingContent(PracticeUnit unit) {
  final poolByLabel = <String, String>{
    for (final opt in unit.optionPool)
      opt.label.trim().toUpperCase(): opt.text.trim(),
  };
  final questionByNumber = <int, ObjectiveQuestion>{
    for (final q in unit.questions) q.number: q,
  };

  if (unit.sectionKind == SectionKind.partB &&
      unit.partBSubtype == PartBSubtype.paragraphOrdering &&
      unit.optionPool.isNotEmpty) {
    final ordered = <String>[];
    final hasFixedSlots =
        unit.sequenceSlots.isNotEmpty &&
        unit.sequenceSlots.any((slot) => slot.isFixed);
    if (hasFixedSlots) {
      final usedLabels = <String>{};
      for (final slot in unit.sequenceSlots) {
        final label = slot.isFixed
            ? (slot.fixedLabel ?? '').trim().toUpperCase()
            : (questionByNumber[slot.questionNumber]?.correctOption ?? '')
                  .trim()
                  .toUpperCase();
        final text = poolByLabel[label];
        if (text != null && text.isNotEmpty && usedLabels.add(label)) {
          ordered.add(text);
        }
      }
    }
    if (ordered.length == unit.sequenceSlots.length && ordered.isNotEmpty) {
      return ordered.join('\n\n').trim();
    }
    return unit.optionPool
        .where((opt) => opt.text.trim().isNotEmpty)
        .map((opt) => '[${opt.label.trim()}] ${opt.text.trim()}')
        .join('\n\n')
        .trim();
  }

  if (unit.sectionKind == SectionKind.partB &&
      unit.partBSubtype == PartBSubtype.headingMatching &&
      unit.questions.isNotEmpty) {
    final blocks = <String>[];
    for (final para in unit.paragraphs) {
      final trimmed = para.trim();
      if (trimmed.isNotEmpty) blocks.add(trimmed);
    }
    for (final q in unit.questions) {
      final heading = poolByLabel[q.correctOption.trim().toUpperCase()];
      final stem = q.stem.trim();
      if (heading != null && heading.isNotEmpty) {
        blocks.add('### ${q.number}. $heading');
      }
      if (stem.isNotEmpty) {
        blocks.add(stem);
      }
    }
    return blocks.join('\n\n').trim();
  }

  if (unit.sectionKind == SectionKind.cloze) {
    final filled = unit.paragraphs.map((para) {
      return para.replaceAllMapped(_readingExportBlankPattern, (match) {
        final qNum = int.tryParse(match.group(1) ?? '');
        final q = qNum == null ? null : questionByNumber[qNum];
        if (q == null) return match.group(0) ?? '';
        final correct = q.correctOption.trim().toUpperCase();
        for (final opt in q.options) {
          if (opt.label.trim().toUpperCase() == correct &&
              opt.text.trim().isNotEmpty) {
            return opt.text.trim();
          }
        }
        return match.group(0) ?? '';
      });
    });
    return filled.join('\n\n').trim();
  }

  if (unit.sectionKind == SectionKind.partB &&
      unit.partBSubtype == PartBSubtype.gapFilling) {
    final filled = unit.paragraphs.map((para) {
      return para.replaceAllMapped(_readingExportBlankPattern, (match) {
        final qNum = int.tryParse(match.group(1) ?? '');
        final q = qNum == null ? null : questionByNumber[qNum];
        if (q == null) return match.group(0) ?? '';
        final text = poolByLabel[q.correctOption.trim().toUpperCase()];
        return (text != null && text.isNotEmpty) ? text : (match.group(0) ?? '');
      });
    });
    return filled.join('\n\n').trim();
  }

  final direct = unit.paragraphs
      .map((para) => para.trim())
      .where((para) => para.isNotEmpty)
      .join('\n\n')
      .trim();
  if (direct.isNotEmpty) return direct;
  return unit.subjectiveItems
      .map((item) => item.promptText.trim())
      .where((text) => text.isNotEmpty)
      .join('\n\n')
      .trim();
}

enum _ReviewFilter { all, wrongOnly, flaggedOnly }

class PracticeReviewView extends StatefulWidget {
  const PracticeReviewView({super.key, this.active = true});

  final bool active;

  @override
  State<PracticeReviewView> createState() => _PracticeReviewViewState();
}

class _PracticeReviewViewState extends State<PracticeReviewView> {
  _ReviewFilter _filter = _ReviewFilter.all;
  double? _fontSizeOverride;
  final ScrollController _rightScroll = ScrollController();
  final Map<String, GlobalKey> _questionKeys = {};
  final Map<String, TextEditingController> _noteControllers = {};
  String? _lastFocusedQuestionKey;
  int? _lastSliceIndex;
  bool _importingReading = false;
  String? _launchingPdfPath;
  bool _retrying = false;
  int _narrowPaneIndex = 0;

  @override
  void dispose() {
    _rightScroll.dispose();
    for (final c in _noteControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  GlobalKey _keyForQuestion(String questionKey) =>
      _questionKeys.putIfAbsent(questionKey, GlobalKey.new);

  void _scheduleScrollToQuestion(
    String? questionKey, {
    bool sliceChanged = false,
  }) {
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

  void _focusQuestionFromNavigation(
    PracticeController controller,
    ActivePracticeSession session,
    String questionKey,
  ) {
    final ans = session.answers[questionKey];
    final hiddenByFilter = switch (_filter) {
      _ReviewFilter.all => false,
      _ReviewFilter.wrongOnly => ans?.isCorrect == true,
      _ReviewFilter.flaggedOnly => ans?.isFlagged != true,
    };
    if (hiddenByFilter) {
      setState(() => _filter = _ReviewFilter.all);
    }
    controller.focusQuestion(questionKey);
    _scheduleScrollToQuestion(questionKey);
  }

  TextEditingController _noteControllerFor(String key, String initial) {
    return _noteControllers.putIfAbsent(
      key,
      () => TextEditingController(text: initial),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PracticeController>();
    final session = controller.activeSession;
    if (session == null) return const SizedBox.shrink();

    final slice = session.currentSlice;
    final attempt = session.attempt;
    final fontSize = _fontSizeOverride ?? controller.settings.readingFontSize;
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

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final isNarrow = width < 840;
        final passagePane = PracticePassagePane(
          slice: slice,
          answers: session.answers,
          activeQuestionKey: session.activeQuestionKey,
          fontSize: fontSize,
          lookupEnabled: session.lookupEnabled,
          isSubmitted: true,
          onTapBlank: (qNum) {
            if (isNarrow && _narrowPaneIndex != 1) {
              setState(() => _narrowPaneIndex = 1);
            }
            _focusQuestionFromNavigation(
              controller,
              session,
              buildQuestionKey(slice.paper.paperId, qNum),
            );
          },
          onOpenSourcePdf: () => _launchPdf(
            context,
            controller,
            slice.summary.sourcePdfRelPath,
          ),
        );
        final reviewPane = _buildReviewList(
          context,
          controller,
          session,
          slice,
        );

        return Column(
          children: [
            _buildTopBar(
              context,
              controller,
              session,
              slice,
              fontSize,
              availableWidth: width,
            ),
            _buildSummaryBanner(attempt, session),
            if (session.slices.length > 1) _buildSliceStrip(controller, session),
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
                      label: '原文材料',
                      icon: Icons.article_outlined,
                    ),
                    SegmentedOption(
                      value: 1,
                      label: '复盘与批改',
                      icon: Icons.fact_check_outlined,
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: context.palette.cardBorder),
              Expanded(
                child: IndexedStack(
                  index: _narrowPaneIndex,
                  children: [passagePane, reviewPane],
                ),
              ),
            ] else
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 11, child: passagePane),
                    VerticalDivider(width: 1, color: context.palette.cardBorder),
                    Expanded(flex: 9, child: reviewPane),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Future<void> _importToReading(SessionUnitSlice slice) async {
    if (_importingReading) return;
    final reading = context.read<ReadingController?>();
    if (reading == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('阅读模块当前不可用'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final content = buildPracticeReadingContent(slice.unit);
    if (content.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('当前真题单元没有可导入的文章正文'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    setState(() => _importingReading = true);
    try {
      await reading.importOrOpenText(
        sourceKey: 'practice:${slice.paper.paperId}:${slice.unit.unitId}',
        title:
            '${slice.paper.year} ${slice.paper.examType.displayName} · ${slice.unit.title}',
        content: content,
        sourceType: ReadingSourceType.practice,
        siteName: '考研真题',
        folder: '真题复盘',
        tags: [
          '真题',
          slice.paper.examType.displayName,
          slice.unit.sectionKind.displayName,
        ],
      );
      if (!mounted) return;
      context.read<AppState?>()?.openReading();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('转入文本阅读失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _importingReading = false);
      }
    }
  }

  Future<void> _retrySession(
    PracticeController controller,
    ActivePracticeSession session,
  ) async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      await controller.retrySession(session);
    } finally {
      if (mounted) {
        setState(() => _retrying = false);
      }
    }
  }

  Widget _buildTopBar(
    BuildContext context,
    PracticeController controller,
    ActivePracticeSession session,
    SessionUnitSlice slice,
    double fontSize, {
    required double availableWidth,
  }) {
    final summary = slice.summary;
    final analysisRel = summary.analysisPdfRelPath;
    final isCompactBar = availableWidth < 840;
    final foldPdfButtons = availableWidth < 1120;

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
            onPressed: () => controller.exitActiveView(),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '复盘 · ${slice.paper.year} ${slice.paper.examType.displayName}',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: context.palette.ink,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 6),
          AppIconButton(
            key: const ValueKey('practice-import-reading'),
            icon: Icons.menu_book_outlined,
            size: 34,
            iconSize: 17,
            color: context.palette.greenDeep,
            tooltip: '转入文本阅读精读',
            loading: _importingReading,
            onPressed: _importingReading ? null : () => _importToReading(slice),
          ),
          const SizedBox(width: 6),
          if (!isCompactBar) ...[
            _ReviewFontSizeButton(
              fontSize: fontSize,
              onChanged: cycleFontSize,
            ),
            const SizedBox(width: 6),
            AppButton(
              label: '查词: ${session.lookupEnabled ? '开' : '关'}',
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.compact,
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
          ],
          AppButton(
            key: const ValueKey('practice-review-answer-sheet'),
            label: '答题卡',
            icon: Icons.grid_view,
            variant: AppButtonVariant.secondary,
            size: AppButtonSize.compact,
            onPressed: () => showPracticeAnswerSheet(
              context: context,
              session: session,
              onSelectQuestion: (qKey) =>
                  _focusQuestionFromNavigation(controller, session, qKey),
            ),
          ),
          const SizedBox(width: 6),
          if (isCompactBar)
            PopupMenuButton<String>(
              tooltip: '更多工具与 PDF',
              onSelected: (action) {
                switch (action) {
                  case 'font':
                    cycleFontSize(nextFontSize);
                  case 'lookup':
                    controller.toggleSessionLookup();
                  case 'source_pdf':
                    _launchPdf(context, controller, summary.sourcePdfRelPath);
                  case 'analysis_pdf':
                    if (analysisRel != null) {
                      _launchPdf(context, controller, analysisRel);
                    }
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
                PopupMenuItem(
                  value: 'source_pdf',
                  enabled: _launchingPdfPath == null,
                  child: const Text('原卷 PDF'),
                ),
                PopupMenuItem(
                  value: 'analysis_pdf',
                  enabled: analysisRel != null && _launchingPdfPath == null,
                  child: Text(
                    analysisRel == null ? '逐年解析 PDF（暂无）' : '逐年解析 PDF',
                  ),
                ),
              ],
              child: const AppDropdownTrigger(
                label: '更多',
                icon: Icons.more_horiz_rounded,
                compact: true,
              ),
            )
          else if (foldPdfButtons)
            PopupMenuButton<String>(
              tooltip: '查看原卷或逐年解析 PDF',
              enabled: _launchingPdfPath == null,
              onSelected: (action) {
                if (action == 'source_pdf') {
                  _launchPdf(context, controller, summary.sourcePdfRelPath);
                } else if (action == 'analysis_pdf' && analysisRel != null) {
                  _launchPdf(context, controller, analysisRel);
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(value: 'source_pdf', child: Text('原卷 PDF')),
                PopupMenuItem(
                  value: 'analysis_pdf',
                  enabled: analysisRel != null,
                  child: Text(
                    analysisRel == null ? '逐年解析 PDF（暂无）' : '逐年解析 PDF',
                  ),
                ),
              ],
              child: const AppDropdownTrigger(
                label: 'PDF',
                icon: Icons.picture_as_pdf_outlined,
                compact: true,
              ),
            )
          else ...[
            AppButton(
              label: '原卷 PDF',
              icon: Icons.picture_as_pdf_outlined,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.compact,
              loading: _launchingPdfPath == summary.sourcePdfRelPath,
              onPressed: _launchingPdfPath != null
                  ? null
                  : () => _launchPdf(
                      context,
                      controller,
                      summary.sourcePdfRelPath,
                    ),
            ),
            const SizedBox(width: 6),
            AppButton(
              label: '逐年解析 PDF',
              icon: Icons.menu_book_outlined,
              variant: AppButtonVariant.secondary,
              size: AppButtonSize.compact,
              tooltip: analysisRel == null
                  ? '该年份暂无逐年解析 PDF，可使用下方 AI 讲题'
                  : '打开逐年解析 PDF 原件',
              loading:
                  analysisRel != null && _launchingPdfPath == analysisRel,
              onPressed: (analysisRel == null || _launchingPdfPath != null)
                  ? null
                  : () => _launchPdf(context, controller, analysisRel),
            ),
          ],
          const SizedBox(width: 6),
          AppButton(
            label: '再刷一次',
            variant: AppButtonVariant.primary,
            size: AppButtonSize.compact,
            loading: _retrying,
            onPressed: _retrying
                ? null
                : () => _retrySession(controller, session),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryBanner(
    PracticeAttempt attempt,
    ActivePracticeSession session,
  ) {
    final objScore = attempt.objectiveScore ?? 0.0;
    final subjScore = attempt.subjectiveScore ?? 0.0;
    final total = objScore + subjScore;
    final totalMax = attempt.objectiveMaxScore + attempt.subjectiveMaxScore;
    final hasObjective = attempt.objectiveMaxScore > 0;
    final objRatio = hasObjective ? objScore / attempt.objectiveMaxScore : 0.0;
    final isPerfectObjective =
        attempt.totalObjectiveCount > 0 &&
        attempt.correctObjectiveCount == attempt.totalObjectiveCount;
    final showPraiseBadge = hasObjective && objRatio >= 0.85;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: context.palette.greenSoft,
      child: Wrap(
        spacing: 16,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Wrap(
            spacing: 14,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (showPraiseBadge)
                Container(
                  key: const ValueKey('practice-review-praise-badge'),
                  padding: const EdgeInsets.fromLTRB(5, 2, 9, 2),
                  decoration: BoxDecoration(
                    color: context.palette.panel.withValues(alpha: 0.78),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: context.palette.green.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const MascotCatSticker(size: 22, showHalo: false),
                      const SizedBox(width: 5),
                      Text(
                        isPerfectObjective ? '全对！' : '状态很稳',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: context.palette.greenDeep,
                        ),
                      ),
                    ],
                  ),
                ),
              if (hasObjective)
                Text(
                  '客观题 ${objScore.toStringAsFixed(1)} / ${attempt.objectiveMaxScore.toStringAsFixed(0)}（对 ${attempt.correctObjectiveCount}/${attempt.totalObjectiveCount}）',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.palette.greenDeep,
                  ),
                ),
              if (attempt.subjectiveMaxScore > 0)
                Text(
                  '主观估分 ${subjScore.toStringAsFixed(1)} / ${attempt.subjectiveMaxScore.toStringAsFixed(0)}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.palette.ink,
                  ),
                ),
              Text(
                '总分 ${total.toStringAsFixed(1)} / ${totalMax.toStringAsFixed(0)} · 用时 ${formatClock(Duration(seconds: attempt.elapsedSeconds))}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.palette.inkSoft,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              AppChoiceChip(
                label: '全部',
                selected: _filter == _ReviewFilter.all,
                compact: true,
                showDot: false,
                onTap: () => setState(() => _filter = _ReviewFilter.all),
              ),
              AppChoiceChip(
                label: '只看错题',
                selected: _filter == _ReviewFilter.wrongOnly,
                compact: true,
                showDot: false,
                onTap: () => setState(() => _filter = _ReviewFilter.wrongOnly),
              ),
              AppChoiceChip(
                label: '只看标记',
                selected: _filter == _ReviewFilter.flaggedOnly,
                compact: true,
                showDot: false,
                onTap: () =>
                    setState(() => _filter = _ReviewFilter.flaggedOnly),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSliceStrip(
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
          final s = session.slices[index];
          return Center(
            child: AppChoiceChip(
              label: s.unit.title,
              selected: index == session.currentSliceIndex,
              compact: true,
              showDot: false,
              onTap: () => controller.selectSlice(index),
            ),
          );
        },
      ),
    );
  }

  Widget _buildReviewList(
    BuildContext context,
    PracticeController controller,
    ActivePracticeSession session,
    SessionUnitSlice slice,
  ) {
    final pid = slice.paper.paperId;
    final wrongMap = {
      for (final w in controller.wrongEntries) w.questionKey: w,
    };

    final filteredObj = slice.visibleQuestions
        .where((q) {
          final ans = session.answers[buildQuestionKey(pid, q.number)];
          return switch (_filter) {
            _ReviewFilter.all => true,
            _ReviewFilter.wrongOnly => ans?.isCorrect != true,
            _ReviewFilter.flaggedOnly => ans?.isFlagged == true,
          };
        })
        .toList(growable: false);

    final filteredSubj = slice.visibleSubjectiveItems
        .where((s) {
          final ans = session.answers[buildQuestionKey(pid, s.number)];
          return switch (_filter) {
            _ReviewFilter.all => true,
            _ReviewFilter.wrongOnly => false,
            _ReviewFilter.flaggedOnly => ans?.isFlagged == true,
          };
        })
        .toList(growable: false);

    return SingleChildScrollView(
      controller: _rightScroll,
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (filteredObj.isEmpty && filteredSubj.isEmpty)
              Padding(
                padding: EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    '当前筛选条件下没有题目。',
                    style: TextStyle(fontSize: 13, color: context.palette.muted),
                  ),
                ),
              ),
            for (final q in filteredObj)
              KeyedSubtree(
                key: _keyForQuestion(buildQuestionKey(pid, q.number)),
                child: _buildObjectiveReviewCard(
                  context,
                  controller,
                  slice,
                  q,
                  session.answers[buildQuestionKey(pid, q.number)],
                  wrongMap[buildQuestionKey(pid, q.number)],
                  isFocused:
                      session.activeQuestionKey ==
                      buildQuestionKey(pid, q.number),
                ),
              ),
            for (final item in filteredSubj)
              KeyedSubtree(
                key: _keyForQuestion(buildQuestionKey(pid, item.number)),
                child: _buildSubjectiveReviewCard(
                  context,
                  controller,
                  slice,
                  item,
                  session.answers[buildQuestionKey(pid, item.number)],
                  isFocused:
                      session.activeQuestionKey ==
                      buildQuestionKey(pid, item.number),
                ),
              ),
          ],
        ),
    );
  }

  Widget _buildObjectiveReviewCard(
    BuildContext context,
    PracticeController controller,
    SessionUnitSlice slice,
    ObjectiveQuestion q,
    AttemptAnswer? ans,
    WrongBookEntry? wrongEntry, {
    required bool isFocused,
  }) {
    final qKey = buildQuestionKey(slice.paper.paperId, q.number);
    final selected = ans?.answerText ?? '';
    final isCorrect = ans?.isCorrect ?? false;
    final options = slice.unit.sectionKind == SectionKind.partB
        ? slice.unit.optionPool
        : q.options;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => controller.focusQuestion(qKey),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isFocused ? context.palette.panelTint : context.palette.panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isFocused
                ? context.palette.accent
                : (isCorrect ? context.palette.greenBorder : context.palette.dangerBorder),
            width: isFocused ? 1.8 : 1.0,
          ),
        ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isCorrect
                            ? context.palette.greenSoft
                            : context.palette.dangerSoft,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '第 ${q.number} 题 · ${isCorrect ? '正确 (+${q.points})' : '错误'}',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: isCorrect
                              ? context.palette.greenDeep
                              : context.palette.danger,
                        ),
                      ),
                    ),
                    Text(
                      '你的选择：${selected.isEmpty ? '未选' : selected} · 标准答案：${q.correctOption}',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.palette.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              AppIconButton(
                icon: ans?.isFlagged == true ? Icons.flag : Icons.outlined_flag,
                size: 34,
                iconSize: 16,
                active: ans?.isFlagged == true,
                activeColor: context.palette.starActive,
                backgroundColor:
                    ans?.isFlagged == true ? context.palette.highlight : null,
                borderColor:
                    ans?.isFlagged == true ? context.palette.highlightBorder : null,
                tooltip: ans?.isFlagged == true ? '取消疑问标记' : '标记疑问',
                onPressed: () => controller.toggleFlag(qKey, slice.unit.unitId),
              ),
            ],
          ),
          if (q.stem.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              q.stem,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.5,
                fontWeight: FontWeight.w500,
                color: context.palette.ink,
              ),
            ),
          ],
          const SizedBox(height: 10),
          for (final opt in options) ...[
            _ReviewOptionPill(
              label: opt.label,
              text: opt.text,
              isCorrectOption: opt.label == q.correctOption,
              isWrongSelected: opt.label == selected && !isCorrect,
              isUserSelected: opt.label == selected,
            ),
          ],
          if (wrongEntry != null) ...[
            const SizedBox(height: 8),
            _WrongNoteEditor(
              controller: _noteControllerFor(qKey, wrongEntry.userNote),
              savedNote: wrongEntry.userNote,
              onSave: (note) {
                controller.updateWrongBookNote(qKey, note);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('错因笔记已保存。'),
                    duration: Duration(seconds: 1),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
            ),
          ],
          PracticeAiCard(
            questionKey: qKey,
            actionLabel: 'AI 讲题',
            isLoading: controller.aiLoadingKeys.contains(qKey),
            streamingText: controller.aiStreamingByKey[qKey],
            record: controller.aiResultsByKey[qKey],
            error: controller.aiErrorsByKey[qKey],
            onRequest: () => controller.requestObjectiveAiExplanation(
              _buildExplainRequest(slice, q, qKey, selected),
            ),
            onRefresh: () => controller.requestObjectiveAiExplanation(
              _buildExplainRequest(slice, q, qKey, selected),
              forceRefresh: true,
            ),
          ),
        ],
      ),
      ),
    );
  }

  ObjectiveExplainRequest _buildExplainRequest(
    SessionUnitSlice slice,
    ObjectiveQuestion q,
    String qKey,
    String userOption,
  ) {
    final List<String> contextParas;
    if (slice.unit.sectionKind == SectionKind.partB &&
        slice.unit.partBSubtype == PartBSubtype.paragraphOrdering) {
      final slotLine = slice.unit.sequenceSlots.isEmpty
          ? null
          : '【排序槽位】${slice.unit.sequenceSlots.map((s) => s.isFixed ? '固定[${s.fixedLabel ?? ''}]' : '(${s.questionNumber ?? ''})').join(' → ')}';
      contextParas = [
        ?slotLine,
        ...slice.unit.optionPool.map((o) => '[${o.label}] ${o.text}'),
      ];
    } else {
      contextParas = slice.unit.paragraphs;
    }
    final options = slice.unit.sectionKind == SectionKind.partB
        ? slice.unit.optionPool
        : q.options;
    return ObjectiveExplainRequest(
      questionKey: qKey,
      examTitle: '${slice.paper.year} ${slice.paper.examType.displayName}',
      sectionTitle: slice.unit.title,
      sectionKind: slice.unit.sectionKind,
      contextParagraphs: contextParas,
      questionNumber: q.number,
      stem: q.stem,
      options: options,
      correctOption: q.correctOption,
      userOption: userOption,
    );
  }

  Widget _buildSubjectiveReviewCard(
    BuildContext context,
    PracticeController controller,
    SessionUnitSlice slice,
    SubjectiveItem item,
    AttemptAnswer? ans, {
    required bool isFocused,
  }) {
    final qKey = buildQuestionKey(slice.paper.paperId, item.number);
    final userText = ans?.answerText ?? '';
    final score = ans?.awardedScore ?? 0.0;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTap: () => controller.focusQuestion(qKey),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isFocused ? context.palette.panelTint : context.palette.panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isFocused ? context.palette.accent : context.palette.cardBorder,
            width: isFocused ? 1.8 : 1.0,
          ),
        ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '第 ${item.number} 题 · 满分 ${item.maxScore.toStringAsFixed(0)} 分',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: context.palette.ink,
                  ),
                ),
              ),
              AppIconButton(
                icon: Icons.remove_circle_outline,
                size: 34,
                iconSize: 18,
                tooltip: '减少 0.5 分',
                onPressed: score <= 0
                    ? null
                    : () => controller.setManualSubjectiveScore(
                        qKey,
                        slice.unit.unitId,
                        (score - 0.5).clamp(0.0, item.maxScore),
                        item.maxScore,
                      ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  '${score.toStringAsFixed(1)} 分',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: context.palette.greenDeep,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              AppIconButton(
                icon: Icons.add_circle_outline,
                size: 34,
                iconSize: 18,
                tooltip: '增加 0.5 分',
                onPressed: score >= item.maxScore
                    ? null
                    : () => controller.setManualSubjectiveScore(
                        qKey,
                        slice.unit.unitId,
                        (score + 0.5).clamp(0.0, item.maxScore),
                        item.maxScore,
                      ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: context.palette.panelTint,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: context.palette.border),
            ),
            child: SelectableText(
              userText.trim().isEmpty ? '（未填写作答内容）' : userText,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.6,
                color: userText.trim().isEmpty
                    ? context.palette.muted
                    : context.palette.ink,
              ),
            ),
          ),
          PracticeAiCard(
            questionKey: qKey,
            actionLabel: 'AI 批改',
            isLoading: controller.aiLoadingKeys.contains(qKey),
            record: controller.aiResultsByKey[qKey],
            error: controller.aiErrorsByKey[qKey],
            maxScore: item.maxScore,
            unitId: slice.unit.unitId,
            showTextOnlyVisualNotice:
                item.imageAssetPath != null &&
                (item.visualContext == null ||
                    item.visualContext!.trim().isEmpty),
            onAdoptScore: (suggested) => controller.adoptAiSuggestedScore(
              qKey,
              slice.unit.unitId,
              suggested,
              item.maxScore,
            ),
            onRequest: () => controller.requestSubjectiveAiGrading(
              _buildGradeRequest(slice, item, qKey, userText),
            ),
            onRefresh: () => controller.requestSubjectiveAiGrading(
              _buildGradeRequest(slice, item, qKey, userText),
              forceRefresh: true,
            ),
          ),
        ],
      ),
      ),
    );
  }

  SubjectiveGradeRequest _buildGradeRequest(
    SessionUnitSlice slice,
    SubjectiveItem item,
    String qKey,
    String userText,
  ) {
    return SubjectiveGradeRequest(
      questionKey: qKey,
      examTitle: '${slice.paper.year} ${slice.paper.examType.displayName}',
      sectionTitle: slice.unit.title,
      directions: slice.unit.directions,
      promptText: item.promptText,
      visualContext: item.visualContext,
      hasImagePrompt: item.imageAssetPath != null,
      wordTargetMin: item.wordTargetMin,
      wordTargetMax: item.wordTargetMax,
      maxScore: item.maxScore,
      userAnswer: userText,
    );
  }

  Future<void> _launchPdf(
    BuildContext context,
    PracticeController controller,
    String relPath,
  ) async {
    if (_launchingPdfPath != null) return;
    setState(() => _launchingPdfPath = relPath);
    try {
      final res = await controller.openPaperPdf(relPath);
      if (!res.opened && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res.errorMessage ?? '无法打开 PDF 文件'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _launchingPdfPath = null);
      }
    }
  }
}

class _ReviewOptionPill extends StatelessWidget {
  const _ReviewOptionPill({
    required this.label,
    required this.text,
    required this.isCorrectOption,
    required this.isWrongSelected,
    required this.isUserSelected,
  });

  final String label;
  final String text;
  final bool isCorrectOption;
  final bool isWrongSelected;
  final bool isUserSelected;

  @override
  Widget build(BuildContext context) {
    final bg = isCorrectOption
        ? context.palette.greenSoft
        : (isWrongSelected ? context.palette.dangerSoft : context.palette.panelTint);
    final border = isCorrectOption
        ? context.palette.greenBorder
        : (isWrongSelected ? context.palette.dangerBorder : context.palette.border);
    final badgeBg = isCorrectOption
        ? context.palette.green
        : (isWrongSelected ? context.palette.danger : context.palette.panel);
    final badgeFg = isCorrectOption
        ? context.palette.onAccent
        : (isWrongSelected ? context.palette.onDanger : context.palette.inkSoft);
    final textColor = isCorrectOption
        ? context.palette.greenDeep
        : (isWrongSelected ? context.palette.danger : context.palette.inkSoft);

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadii.sm),
        border: Border.all(
          color: border,
          width: (isCorrectOption || isWrongSelected) ? 1.2 : 1.0,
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
              color: badgeBg,
              shape: BoxShape.circle,
              border: Border.all(
                color: isCorrectOption || isWrongSelected
                    ? badgeBg
                    : context.palette.border,
              ),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: badgeFg,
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
                fontWeight: (isCorrectOption || isUserSelected)
                    ? FontWeight.w600
                    : FontWeight.w400,
                color: textColor,
              ),
            ),
          ),
          if (isCorrectOption || isWrongSelected) ...[
            const SizedBox(width: 6),
            Icon(
              isCorrectOption
                  ? Icons.check_circle_rounded
                  : Icons.cancel_rounded,
              size: 16,
              color: isCorrectOption ? context.palette.greenDeep : context.palette.danger,
            ),
          ],
        ],
      ),
    );
  }
}

class _WrongNoteEditor extends StatelessWidget {
  const _WrongNoteEditor({
    required this.controller,
    required this.savedNote,
    required this.onSave,
  });

  final TextEditingController controller;
  final String savedNote;
  final ValueChanged<String> onSave;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final isDirty = value.text != savedNote;
        return Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                onSubmitted: onSave,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: '记录错因笔记…',
                  suffixIcon: isDirty
                      ? Padding(
                          padding: const EdgeInsets.only(right: 10),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: context.palette.starActive,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '未保存',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: context.palette.starActive,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        )
                      : null,
                  suffixIconConstraints: const BoxConstraints(
                    minHeight: 20,
                    minWidth: 20,
                  ),
                ),
                style: TextStyle(fontSize: 13, color: context.palette.ink),
              ),
            ),
            const SizedBox(width: 8),
            AppButton(
              label: '保存笔记',
              icon: isDirty ? Icons.save_outlined : Icons.check_rounded,
              variant: isDirty
                  ? AppButtonVariant.primary
                  : AppButtonVariant.secondary,
              size: AppButtonSize.compact,
              onPressed: () => onSave(controller.text),
            ),
          ],
        );
      },
    );
  }
}

class _ReviewFontSizeButton extends StatelessWidget {
  const _ReviewFontSizeButton({
    required this.fontSize,
    required this.onChanged,
  });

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
      key: const ValueKey('practice-review-font-size'),
      label: '字号 $label',
      variant: AppButtonVariant.secondary,
      size: AppButtonSize.compact,
      tooltip: '切换文章字号（当前 ${fontSize.toStringAsFixed(1)}）',
      onPressed: () => onChanged(next),
    );
  }
}
