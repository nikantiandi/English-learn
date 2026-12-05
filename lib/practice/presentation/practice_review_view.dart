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
import 'widgets/practice_passage_pane.dart';

enum _ReviewFilter { all, wrongOnly, flaggedOnly }

class PracticeReviewView extends StatefulWidget {
  const PracticeReviewView({super.key});

  @override
  State<PracticeReviewView> createState() => _PracticeReviewViewState();
}

class _PracticeReviewViewState extends State<PracticeReviewView> {
  _ReviewFilter _filter = _ReviewFilter.all;
  double? _fontSizeOverride;
  final Map<String, TextEditingController> _noteControllers = {};

  @override
  void dispose() {
    for (final c in _noteControllers.values) {
      c.dispose();
    }
    super.dispose();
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

    return Column(
      children: [
        _buildTopBar(context, controller, session, slice, fontSize),
        _buildSummaryBanner(attempt, session),
        if (session.slices.length > 1) _buildSliceStrip(controller, session),
        const Divider(height: 1, color: AppColors.cardBorder),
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
                  onTapBlank: (qNum) => controller.focusQuestion(
                    buildQuestionKey(slice.paper.paperId, qNum),
                  ),
                  onOpenSourcePdf: () => _launchPdf(
                    context,
                    controller,
                    slice.summary.sourcePdfRelPath,
                  ),
                ),
              ),
              const VerticalDivider(width: 1, color: AppColors.cardBorder),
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
    final content = slice.unit.paragraphs.join('\n\n').trim();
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
              style: const TextStyle(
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
            icon: const Icon(
              Icons.menu_book_outlined,
              size: 18,
              color: AppColors.greenDeep,
            ),
          ),
          OutlinedButton(
            onPressed: controller.toggleSessionLookup,
            style: OutlinedButton.styleFrom(
              foregroundColor: session.lookupEnabled
                  ? AppColors.greenDeep
                  : AppColors.muted,
              backgroundColor: session.lookupEnabled
                  ? AppColors.greenSoft
                  : Colors.white,
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              textStyle: const TextStyle(fontSize: 11.5),
            ),
            child: Text('查词: ${session.lookupEnabled ? '开' : '关'}'),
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
            onPressed: () async {
              final mode = session.attempt.mode;
              final pid = slice.paper.paperId;
              final uid = slice.unit.unitId;
              await controller.exitActiveView();
              if (mode == AttemptMode.singleUnit) {
                await controller.startSingleUnit(pid, uid);
              } else {
                await controller.startFullPaper(pid);
              }
            },
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.white,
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
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.greenDeep,
                  ),
                ),
              if (attempt.subjectiveMaxScore > 0)
                Text(
                  '主观估分 ${subjScore.toStringAsFixed(1)} / ${attempt.subjectiveMaxScore.toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              Text(
                '总分 ${total.toStringAsFixed(1)} / ${totalMax.toStringAsFixed(0)} · 用时 ${formatClock(Duration(seconds: attempt.elapsedSeconds))}',
                style: const TextStyle(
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
      color: Colors.white,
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

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (filteredObj.isEmpty && filteredSubj.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text(
                  '当前筛选条件下没有题目。',
                  style: TextStyle(fontSize: 13, color: AppColors.muted),
                ),
              ),
            ),
          for (final q in filteredObj)
            _buildObjectiveReviewCard(
              context,
              controller,
              slice,
              q,
              session.answers[buildQuestionKey(pid, q.number)],
              wrongMap[buildQuestionKey(pid, q.number)],
            ),
          for (final item in filteredSubj)
            _buildSubjectiveReviewCard(
              context,
              controller,
              slice,
              item,
              session.answers[buildQuestionKey(pid, item.number)],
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
    WrongBookEntry? wrongEntry,
  ) {
    final qKey = buildQuestionKey(slice.paper.paperId, q.number);
    final selected = ans?.answerText ?? '';
    final isCorrect = ans?.isCorrect ?? false;
    final options = slice.unit.sectionKind == SectionKind.partB
        ? slice.unit.optionPool
        : q.options;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isCorrect ? const Color(0xFFD5E2BE) : const Color(0xFFE7C5BF),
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
                style: const TextStyle(fontSize: 12, color: AppColors.inkSoft),
              ),
              const Spacer(),
              IconButton(
                tooltip: '标记疑问',
                onPressed: () => controller.toggleFlag(qKey, slice.unit.unitId),
                icon: Icon(
                  ans?.isFlagged == true ? Icons.flag : Icons.outlined_flag,
                  size: 16,
                  color: ans?.isFlagged == true
                      ? const Color(0xFFB56A1E)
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
                '[${opt.label}] ${opt.text}',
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
    );
  }

  ObjectiveExplainRequest _buildExplainRequest(
    SessionUnitSlice slice,
    ObjectiveQuestion q,
    String qKey,
    String userOption,
  ) {
    final contextParas =
        slice.unit.sectionKind == SectionKind.partB &&
            slice.unit.partBSubtype == PartBSubtype.paragraphOrdering
        ? slice.unit.optionPool.map((o) => '[${o.label}] ${o.text}').toList()
        : slice.unit.paragraphs;
    final options = slice.unit.sectionKind == SectionKind.partB
        ? slice.unit.optionPool
        : q.options;
    return ObjectiveExplainRequest(
      questionKey: qKey,
      examTitle: '${slice.paper.year} ${slice.paper.examType.displayName}',
      sectionTitle: slice.unit.title,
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
    AttemptAnswer? ans,
  ) {
    final qKey = buildQuestionKey(slice.paper.paperId, item.number);
    final userText = ans?.answerText ?? '';
    final score = ans?.awardedScore ?? 0.0;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '第 ${item.number} 题 · 满分 ${item.maxScore.toStringAsFixed(0)} 分',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const Spacer(),
              IconButton(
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
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.greenDeep,
                ),
              ),
              IconButton(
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
