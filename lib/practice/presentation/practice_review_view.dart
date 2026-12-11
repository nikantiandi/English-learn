import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../theme.dart';
import '../../../utils.dart';
import '../../../reading/application/reading_controller.dart';
import '../../../reading/domain/models.dart' show ReadingSourceType;
import '../../../state/app_state.dart';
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
  const PracticeReviewView({super.key});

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

    return Column(
      children: [
        _buildTopBar(context, controller, session, slice, fontSize),
        _buildSummaryBanner(attempt, session),
        if (session.slices.length > 1) _buildSliceStrip(controller, session),
        Divider(height: 1, color: AppColors.cardBorder),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 11,
                child: PracticePassagePane(
                  slice: slice,
                  answers: session.answers,
                  activeQuestionKey: session.activeQuestionKey,
                  fontSize: fontSize,
                  lookupEnabled: session.lookupEnabled,
                  isSubmitted: true,
                  onTapBlank: (qNum) => _focusQuestionFromNavigation(
                    controller,
                    session,
                    buildQuestionKey(slice.paper.paperId, qNum),
                  ),
                  onOpenSourcePdf: () => _launchPdf(
                    context,
                    controller,
                    slice.summary.sourcePdfRelPath,
                  ),
                ),
              ),
              VerticalDivider(width: 1, color: AppColors.cardBorder),
              Expanded(
                flex: 9,
                child: _buildReviewList(context, controller, session, slice),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _importToReading(SessionUnitSlice slice) async {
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
    }
  }

  Widget _buildTopBar(
    BuildContext context,
    PracticeController controller,
    ActivePracticeSession session,
    SessionUnitSlice slice,
    double fontSize,
  ) {
    final summary = slice.summary;
    final analysisRel = summary.analysisPdfRelPath;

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
              '复盘 · ${slice.paper.year} ${slice.paper.examType.displayName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('practice-import-reading'),
            tooltip: '转入文本阅读精读',
            onPressed: () => _importToReading(slice),
            icon: Icon(
              Icons.menu_book_outlined,
              size: 18,
              color: AppColors.greenDeep,
            ),
          ),
          _ReviewFontSizeButton(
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
          OutlinedButton(
            onPressed: controller.toggleSessionLookup,
            style: OutlinedButton.styleFrom(
              foregroundColor: session.lookupEnabled
                  ? AppColors.greenDeep
                  : AppColors.muted,
              backgroundColor: session.lookupEnabled
                  ? AppColors.greenSoft
                  : AppColors.panel,
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              textStyle: const TextStyle(fontSize: 11.5),
            ),
            child: Text('查词: ${session.lookupEnabled ? '开' : '关'}'),
          ),
          const SizedBox(width: 6),
          OutlinedButton.icon(
            key: const ValueKey('practice-review-answer-sheet'),
            onPressed: () => showPracticeAnswerSheet(
              context: context,
              session: session,
              onSelectQuestion: (qKey) =>
                  _focusQuestionFromNavigation(controller, session, qKey),
            ),
            icon: const Icon(Icons.grid_view, size: 14),
            label: const Text('答题卡'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.ink,
              side: BorderSide(color: AppColors.border),
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              textStyle: const TextStyle(fontSize: 11.5),
            ),
          ),
          const SizedBox(width: 6),
          OutlinedButton.icon(
            onPressed: () =>
                _launchPdf(context, controller, summary.sourcePdfRelPath),
            icon: const Icon(Icons.picture_as_pdf_outlined, size: 14),
            label: const Text('原卷 PDF'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              textStyle: const TextStyle(fontSize: 11.5),
            ),
          ),
          const SizedBox(width: 6),
          Tooltip(
            message: analysisRel == null
                ? '该年份暂无逐年解析 PDF，可使用下方 AI 讲题'
                : '打开逐年解析 PDF 原件',
            child: OutlinedButton.icon(
              onPressed: analysisRel == null
                  ? null
                  : () => _launchPdf(context, controller, analysisRel),
              icon: const Icon(Icons.menu_book_outlined, size: 14),
              label: const Text('逐年解析 PDF'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 30),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                textStyle: const TextStyle(fontSize: 11.5),
              ),
            ),
          ),
          const SizedBox(width: 6),
          FilledButton(
            onPressed: () => controller.retrySession(session),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: AppColors.onAccent,
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              textStyle: const TextStyle(fontSize: 11.5),
            ),
            child: const Text('再刷一次'),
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

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: AppColors.greenSoft,
      child: Wrap(
        spacing: 16,
        runSpacing: 6,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              if (attempt.objectiveMaxScore > 0)
                Text(
                  '客观题 ${objScore.toStringAsFixed(1)} / ${attempt.objectiveMaxScore.toStringAsFixed(0)}（对 ${attempt.correctObjectiveCount}/${attempt.totalObjectiveCount}）',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.greenDeep,
                  ),
                ),
              if (attempt.subjectiveMaxScore > 0)
                Text(
                  '主观估分 ${subjScore.toStringAsFixed(1)} / ${attempt.subjectiveMaxScore.toStringAsFixed(0)}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              Text(
                '总分 ${total.toStringAsFixed(1)} / ${totalMax.toStringAsFixed(0)} · 用时 ${formatClock(Duration(seconds: attempt.elapsedSeconds))}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.inkSoft,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            children: [
              ChoiceChip(
                label: const Text('全部'),
                selected: _filter == _ReviewFilter.all,
                onSelected: (_) => setState(() => _filter = _ReviewFilter.all),
                visualDensity: VisualDensity.compact,
              ),
              ChoiceChip(
                label: const Text('只看错题'),
                selected: _filter == _ReviewFilter.wrongOnly,
                onSelected: (_) =>
                    setState(() => _filter = _ReviewFilter.wrongOnly),
                visualDensity: VisualDensity.compact,
              ),
              ChoiceChip(
                label: const Text('只看标记'),
                selected: _filter == _ReviewFilter.flaggedOnly,
                onSelected: (_) =>
                    setState(() => _filter = _ReviewFilter.flaggedOnly),
                visualDensity: VisualDensity.compact,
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
      height: 40,
      color: AppColors.panel,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: session.slices.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final s = session.slices[index];
          return Center(
            child: ChoiceChip(
              label: Text(s.unit.title),
              selected: index == session.currentSliceIndex,
              onSelected: (_) => controller.selectSlice(index),
              visualDensity: VisualDensity.compact,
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

    return Scrollbar(
      controller: _rightScroll,
      child: SingleChildScrollView(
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
                    style: TextStyle(fontSize: 13, color: AppColors.muted),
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
          color: isFocused ? AppColors.panelTint : AppColors.panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isFocused
                ? AppColors.accent
                : (isCorrect ? AppColors.greenBorder : AppColors.dangerBorder),
            width: isFocused ? 1.8 : 1.0,
          ),
        ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isCorrect ? AppColors.greenSoft : AppColors.dangerSoft,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '第 ${q.number} 题 · ${isCorrect ? '正确 (+${q.points})' : '错误'}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: isCorrect ? AppColors.greenDeep : AppColors.danger,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '你的选择：${selected.isEmpty ? '未选' : selected} · 标准答案：${q.correctOption}',
                style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
              ),
              const Spacer(),
              IconButton(
                tooltip: ans?.isFlagged == true ? '取消疑问标记' : '标记疑问',
                onPressed: () => controller.toggleFlag(qKey, slice.unit.unitId),
                icon: Icon(
                  ans?.isFlagged == true ? Icons.flag : Icons.outlined_flag,
                  size: 16,
                  color: ans?.isFlagged == true
                      ? AppColors.starActive
                      : AppColors.muted,
                ),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          if (q.stem.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              q.stem,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: 8),
          for (final opt in options)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${opt.label == q.correctOption ? '✓ ' : (opt.label == selected && !isCorrect) ? '✗ ' : '  '}[${opt.label}] ${opt.text}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: opt.label == q.correctOption
                      ? FontWeight.w700
                      : FontWeight.w400,
                  color: opt.label == q.correctOption
                      ? AppColors.greenDeep
                      : (opt.label == selected && !isCorrect)
                      ? AppColors.danger
                      : AppColors.inkSoft,
                ),
              ),
            ),
          if (wrongEntry != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _noteControllerFor(qKey, wrongEntry.userNote),
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: '记录错因笔记…',
                      border: OutlineInputBorder(),
                    ),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () {
                    final note = _noteControllerFor(
                      qKey,
                      wrongEntry.userNote,
                    ).text;
                    controller.updateWrongBookNote(qKey, note);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('错因笔记已保存。'),
                        duration: Duration(seconds: 1),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                  child: const Text('保存笔记', style: TextStyle(fontSize: 11.5)),
                ),
              ],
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
          color: isFocused ? AppColors.panelTint : AppColors.panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isFocused ? AppColors.accent : AppColors.cardBorder,
            width: isFocused ? 1.8 : 1.0,
          ),
        ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '第 ${item.number} 题 · 满分 ${item.maxScore.toStringAsFixed(0)} 分',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: '减少 0.5 分',
                onPressed: () => controller.setManualSubjectiveScore(
                  qKey,
                  slice.unit.unitId,
                  score - 0.5,
                  item.maxScore,
                ),
                icon: const Icon(Icons.remove_circle_outline, size: 18),
                visualDensity: VisualDensity.compact,
              ),
              Text(
                '${score.toStringAsFixed(1)} 分',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.greenDeep,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              IconButton(
                tooltip: '增加 0.5 分',
                onPressed: () => controller.setManualSubjectiveScore(
                  qKey,
                  slice.unit.unitId,
                  score + 0.5,
                  item.maxScore,
                ),
                icon: const Icon(Icons.add_circle_outline, size: 18),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.panelTint,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.border),
            ),
            child: SelectableText(
              userText.trim().isEmpty ? '（未填写作答内容）' : userText,
              style: TextStyle(
                fontSize: 13,
                height: 1.6,
                color: userText.trim().isEmpty
                    ? AppColors.muted
                    : AppColors.ink,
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
    final res = await controller.openPaperPdf(relPath);
    if (!res.opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.errorMessage ?? '无法打开 PDF 文件'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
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
    return Tooltip(
      message: '切换文章字号（当前 ${fontSize.toStringAsFixed(1)}）',
      child: OutlinedButton(
        key: const ValueKey('practice-review-font-size'),
        onPressed: () => onChanged(next),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.inkSoft,
          side: BorderSide(color: AppColors.border),
          minimumSize: const Size(0, 30),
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
