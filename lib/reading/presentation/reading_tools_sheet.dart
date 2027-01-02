import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../practice/services/practice_ai_service.dart';
import '../../theme.dart';
import '../../widgets/study_word_popover.dart';
import '../../widgets/ui_primitives.dart';
import '../application/reading_ai_coordinator.dart';
import '../application/reading_controller.dart';
import '../domain/context_meaning.dart';
import '../domain/models.dart';
import '../domain/paragraph_study.dart';
import '../domain/reading_guide.dart';
import '../domain/text_utils.dart';
import 'reader_colors.dart';
import 'widgets/paragraph_study_section.dart';
import 'widgets/sentence_analysis_view.dart';

/// 桌面端右侧精读分栏，整合段落级备考语法精读、追问笔记、全文导读与本篇积累。
class ReadingToolsPanel extends StatefulWidget {
  const ReadingToolsPanel({
    super.key,
    required this.article,
    required this.paragraphs,
    required this.focusedParagraphIndex,
    required this.selectedParagraphs,
    required this.onRemoveParagraph,
    required this.tabIndex,
    required this.colors,
    required this.onTabChanged,
    required this.onClose,
    required this.onJump,
    required this.onWordTap,
    required this.onEditAnnotation,
    required this.onEditWord,
    required this.onSpeak,
    this.onPlayParagraph,
    this.onStartFlashcards,
    this.isPinned = false,
    this.onStepParagraph,
    this.onTogglePin,
  });

  final ReadingArticle article;
  final List<String> paragraphs;
  final List<int> selectedParagraphs;
  final ValueChanged<int> onRemoveParagraph;
  final int focusedParagraphIndex;
  List<int> get analysisIndices => paragraphs.isEmpty
      ? const []
      : selectedParagraphs.isEmpty
      ? [focusedParagraphIndex]
      : selectedParagraphs;
  final int tabIndex;
  final ReaderColors colors;
  final ValueChanged<int> onTabChanged;
  final VoidCallback onClose;
  final ValueChanged<int> onJump;
  final void Function(
    int paragraphIndex,
    int tokenIndex,
    String word,
    Offset position, {
    String? sentence,
  })
  onWordTap;
  final ValueChanged<ReadingAnnotation> onEditAnnotation;
  final ValueChanged<SavedWordContext> onEditWord;
  final ValueChanged<String> onSpeak;
  final ValueChanged<int>? onPlayParagraph;
  final VoidCallback? onStartFlashcards;
  final bool isPinned;
  final ValueChanged<int>? onStepParagraph;
  final VoidCallback? onTogglePin;

  @override
  State<ReadingToolsPanel> createState() => _ReadingToolsPanelState();
}

class _ReadingToolsPanelState extends State<ReadingToolsPanel>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _qaInputController = TextEditingController();

  // 段落级备考精读报告状态
  final Map<String, ParagraphStudyReport> _paragraphStudies = {};
  final Map<String, String> _paragraphStudyErrors = {};
  final Set<String> _paragraphStudyLoading = {};
  final Map<String, AiCancelToken> _paragraphStudyTokens = {};

  // 段落级追问状态
  final Map<int, List<ParagraphQaEntry>> _qaHistory = {};
  final Map<int, AiCancelToken> _qaTokens = {};
  final Set<int> _qaLoading = {};

  // 逐句细查折叠与缓存状态
  final Map<int, bool> _sentencesExpandedOverride = {};
  final Set<String> _collapsedTranslations = {};
  final Set<String> _collapsedAnalyses = {};
  final Map<String, String> _translations = {};
  final Map<String, String> _translationErrors = {};
  final Set<String> _translationLoading = {};
  final Map<String, String> _analyses = {};
  final Map<String, String> _analysisErrors = {};
  final Set<String> _analysisLoading = {};

  // 导读自测状态
  final Map<int, int> _selectedAnswers = {};
  final Set<int> _revealedAnswers = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      initialIndex: widget.tabIndex.clamp(0, 2),
      vsync: this,
    )..addListener(_onTabChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_loadCachedParagraphAndSentenceData());
    });
  }

  @override
  void didUpdateWidget(covariant ReadingToolsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tabIndex != widget.tabIndex &&
        _tabController.index != widget.tabIndex) {
      _tabController.animateTo(widget.tabIndex.clamp(0, 2));
    }
    if (oldWidget.article.id != widget.article.id) {
      _cancelAllTokens();
      _selectedAnswers.clear();
      _revealedAnswers.clear();
      _paragraphStudies.clear();
      _paragraphStudyErrors.clear();
      _paragraphStudyLoading.clear();
      _qaHistory.clear();
      _qaLoading.clear();
      _qaInputController.clear();
      _sentencesExpandedOverride.clear();
      _collapsedTranslations.clear();
      _collapsedAnalyses.clear();
      _translationErrors.clear();
      _analysisErrors.clear();
    }
    if (oldWidget.article.id != widget.article.id ||
        oldWidget.article.content != widget.article.content) {
      unawaited(_loadCachedParagraphAndSentenceData());
    } else if (oldWidget.selectedParagraphs != widget.selectedParagraphs ||
        oldWidget.focusedParagraphIndex != widget.focusedParagraphIndex) {
      unawaited(_loadCachedParagraphAndSentenceData(oldWidget.analysisIndices));
    }
  }

  void _onTabChanged() {
    if (!_tabController.indexIsChanging) return;
    widget.onTabChanged(_tabController.index);
  }

  void _cancelAllTokens() {
    for (final token in _paragraphStudyTokens.values) {
      token.cancel();
    }
    _paragraphStudyTokens.clear();
    for (final token in _qaTokens.values) {
      token.cancel();
    }
    _qaTokens.clear();
  }

  @override
  void dispose() {
    _cancelAllTokens();
    _qaInputController.dispose();
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadCachedParagraphAndSentenceData([
    List<int> previous = const [],
  ]) async {
    final controller = context.read<ReadingController>();
    final articleId = widget.article.id;
    final indices = [
      for (final index in widget.analysisIndices)
        if (!previous.contains(index) &&
            index >= 0 &&
            index < widget.paragraphs.length)
          index,
    ];
    if (indices.isEmpty) return;
    final paragraphs = [for (final index in indices) widget.paragraphs[index]];
    final sentences = [
      for (final paragraph in paragraphs) ...splitReadingSentences(paragraph),
    ];
    final results = await Future.wait([
      controller.getCachedParagraphStudiesBatch(paragraphs),
      if (sentences.isNotEmpty)
        controller.getCachedTranslationsBatch(sentences)
      else
        Future.value(const <String, String>{}),
      if (sentences.isNotEmpty)
        controller.getCachedSentenceAnalysesBatch(sentences)
      else
        Future.value(const <String, String>{}),
    ]);
    if (!mounted || widget.article.id != articleId) return;
    final cachedStudies = results[0] as Map<String, ParagraphStudyReport>;
    final cachedTranslations = results[1] as Map<String, String>;
    final cachedAnalyses = results[2] as Map<String, String>;
    if (cachedStudies.isEmpty &&
        cachedTranslations.isEmpty &&
        cachedAnalyses.isEmpty) {
      return;
    }
    setState(() {
      for (final paragraph in paragraphs) {
        final study = cachedStudies[paragraph.trim()];
        if (study != null) _paragraphStudies[paragraph] = study;
      }
      for (final sentence in sentences) {
        final key = sentence.trim();
        final translation = cachedTranslations[key];
        final analysis = cachedAnalyses[key];
        if (translation != null) _translations[sentence] = translation;
        if (analysis != null) _analyses[sentence] = analysis;
      }
    });
  }

  String? _previousParagraphContext(int paragraphIndex) {
    if (paragraphIndex <= 0 || paragraphIndex - 1 >= widget.paragraphs.length) {
      return null;
    }
    return ReadingAiCoordinator.extractTrailingContext(
      widget.paragraphs[paragraphIndex - 1],
    );
  }

  String? _previousSentenceContext(
    int paragraphIndex,
    List<String> sentences,
    int sentenceIndex,
  ) {
    if (sentenceIndex > 0) {
      return ReadingAiCoordinator.extractTrailingContext(
        sentences.sublist(0, sentenceIndex).join(' '),
      );
    }
    return _previousParagraphContext(paragraphIndex);
  }

  Future<void> _analyzeParagraph(
    int paragraphIndex, {
    bool forceRefresh = false,
  }) async {
    final paragraph = widget.paragraphs[paragraphIndex];
    final articleId = widget.article.id;
    _paragraphStudyTokens[paragraph]?.cancel();
    final cancelToken = AiCancelToken();
    _paragraphStudyTokens[paragraph] = cancelToken;
    setState(() {
      _paragraphStudyLoading.add(paragraph);
      _paragraphStudyErrors.remove(paragraph);
      if (forceRefresh) _paragraphStudies.remove(paragraph);
    });
    try {
      final report = await context.read<ReadingController>().analyzeParagraph(
        paragraph,
        articleTitle: widget.article.title,
        previousContext: _previousParagraphContext(paragraphIndex),
        forceRefresh: forceRefresh,
        cancelToken: cancelToken,
      );
      if (!mounted || widget.article.id != articleId) return;
      setState(() => _paragraphStudies[paragraph] = report);
    } on AiCancelledException {
      // 用户主动取消，保持原状态。
    } catch (error) {
      if (!mounted || widget.article.id != articleId) return;
      setState(() => _paragraphStudyErrors[paragraph] = '$error');
    } finally {
      if (identical(_paragraphStudyTokens[paragraph], cancelToken)) {
        _paragraphStudyTokens.remove(paragraph);
      }
      if (mounted && widget.article.id == articleId) {
        setState(() => _paragraphStudyLoading.remove(paragraph));
      }
    }
  }

  void _cancelAnalyzeParagraph(int paragraphIndex) {
    final paragraph = widget.paragraphs[paragraphIndex];
    _paragraphStudyTokens[paragraph]?.cancel();
    _paragraphStudyTokens.remove(paragraph);
    if (mounted) {
      setState(() => _paragraphStudyLoading.remove(paragraph));
    }
  }

  Future<void> _askAboutParagraph(int paragraphIndex, String question) async {
    final trimmed = question.trim();
    if (trimmed.isEmpty ||
        paragraphIndex < 0 ||
        paragraphIndex >= widget.paragraphs.length) {
      return;
    }
    final paragraph = widget.paragraphs[paragraphIndex];
    final articleId = widget.article.id;
    _qaTokens[paragraphIndex]?.cancel();
    final cancelToken = AiCancelToken();
    _qaTokens[paragraphIndex] = cancelToken;

    final existing = List<ParagraphQaEntry>.of(
      _qaHistory[paragraphIndex] ?? const [],
    );
    final priorHistory = [
      for (final item in existing)
        if (!item.loading && item.error == null && item.answer.isNotEmpty)
          (question: item.question, answer: item.answer),
    ];
    final entryIndex = existing.length;
    existing.add(ParagraphQaEntry(question: trimmed, loading: true));
    setState(() {
      _qaHistory[paragraphIndex] = existing;
      _qaLoading.add(paragraphIndex);
    });

    try {
      final answer = await context.read<ReadingController>().askAboutParagraph(
        paragraph: paragraph,
        question: trimmed,
        articleTitle: widget.article.title,
        previousContext: _previousParagraphContext(paragraphIndex),
        history: priorHistory,
        onPartial: (partial) {
          if (!mounted || widget.article.id != articleId) return;
          final list = _qaHistory[paragraphIndex];
          if (list == null || entryIndex >= list.length) return;
          setState(() {
            list[entryIndex] = list[entryIndex].copyWith(answer: partial);
          });
        },
        cancelToken: cancelToken,
      );
      if (!mounted || widget.article.id != articleId) return;
      final list = _qaHistory[paragraphIndex];
      if (list == null || entryIndex >= list.length) return;
      setState(() {
        list[entryIndex] = list[entryIndex].copyWith(
          answer: answer,
          loading: false,
        );
      });
    } on AiCancelledException {
      if (!mounted || widget.article.id != articleId) return;
      final list = _qaHistory[paragraphIndex];
      if (list != null && entryIndex < list.length) {
        setState(() {
          if (list[entryIndex].answer.isEmpty) {
            list.removeAt(entryIndex);
          } else {
            list[entryIndex] = list[entryIndex].copyWith(loading: false);
          }
        });
      }
    } catch (error) {
      if (!mounted || widget.article.id != articleId) return;
      final list = _qaHistory[paragraphIndex];
      if (list != null && entryIndex < list.length) {
        setState(() {
          list[entryIndex] = list[entryIndex].copyWith(
            loading: false,
            error: '$error',
          );
        });
      }
    } finally {
      if (identical(_qaTokens[paragraphIndex], cancelToken)) {
        _qaTokens.remove(paragraphIndex);
      }
      if (mounted && widget.article.id == articleId) {
        setState(() => _qaLoading.remove(paragraphIndex));
      }
    }
  }

  void _cancelQa(int paragraphIndex) {
    _qaTokens[paragraphIndex]?.cancel();
    _qaTokens.remove(paragraphIndex);
    if (mounted) {
      setState(() => _qaLoading.remove(paragraphIndex));
    }
  }

  Future<void> _saveQaToNote(
    int paragraphIndex,
    int entryIndex,
    ParagraphQaEntry entry,
  ) async {
    if (entry.answer.trim().isEmpty) return;
    final articleId = widget.article.id;
    final content = '【精读追问】${entry.question}\n${entry.answer.trim()}';
    await context.read<ReadingController>().appendParagraphNote(
      articleId: articleId,
      paragraphIndex: paragraphIndex,
      paragraphText: widget.paragraphs[paragraphIndex],
      content: content,
    );
    if (!mounted || widget.article.id != articleId) return;
    final list = _qaHistory[paragraphIndex];
    if (list != null && entryIndex < list.length) {
      setState(() {
        list[entryIndex] = list[entryIndex].copyWith(savedToNote: true);
      });
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('已追加到本段笔记与「本篇积累」'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _translateParagraph(
    int paragraphIndex, {
    bool forceRefresh = false,
  }) async {
    await context.read<ReadingController>().translateParagraph(
      paragraphIndex,
      widget.paragraphs[paragraphIndex],
      forceRefresh: forceRefresh,
    );
  }

  Future<void> _translateSentence(
    String sentence, {
    String? previousContext,
    bool forceRefresh = false,
  }) async {
    setState(() {
      _collapsedTranslations.remove(sentence);
      _translationLoading.add(sentence);
      _translationErrors.remove(sentence);
      if (forceRefresh) _translations.remove(sentence);
    });
    try {
      final result = await context.read<ReadingController>().translateText(
        sentence,
        articleTitle: widget.article.title,
        previousContext: previousContext,
        forceRefresh: forceRefresh,
        onPartial: (partial) {
          if (!mounted) return;
          setState(() => _translations[sentence] = partial);
        },
      );
      if (!mounted) return;
      setState(() => _translations[sentence] = result);
    } catch (error) {
      if (!mounted) return;
      setState(() => _translationErrors[sentence] = '$error');
    } finally {
      if (mounted) {
        setState(() => _translationLoading.remove(sentence));
      }
    }
  }

  Future<void> _analyzeSentence(
    String sentence, {
    bool forceRefresh = false,
  }) async {
    setState(() {
      _collapsedAnalyses.remove(sentence);
      _analysisLoading.add(sentence);
      _analysisErrors.remove(sentence);
      if (forceRefresh) _analyses.remove(sentence);
    });
    try {
      final result = await context.read<ReadingController>().analyzeSentence(
        sentence,
        forceRefresh: forceRefresh,
        onPartial: (partial) {
          if (!mounted) return;
          setState(() => _analyses[sentence] = partial);
        },
      );
      if (!mounted) return;
      setState(() => _analyses[sentence] = result);
    } catch (error) {
      if (!mounted) return;
      setState(() => _analysisErrors[sentence] = '$error');
    } finally {
      if (mounted) {
        setState(() => _analysisLoading.remove(sentence));
      }
    }
  }

  Future<void> _togglePhrase(
    int paragraphIndex,
    String text,
    ReadingAnnotation? saved, {
    String? meaning,
    String savedMessage = '已收藏到「本篇积累」',
  }) async {
    final controller = context.read<ReadingController>();
    if (saved == null) {
      await controller.savePhrase(
        articleId: widget.article.id,
        paragraphIndex: paragraphIndex,
        text: text,
        meaning: meaning,
      );
    } else {
      await controller.deleteAnnotation(saved.id);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved == null ? savedMessage : '已取消收藏'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _generateGuide({bool forceRefresh = false}) async {
    try {
      await context.read<ReadingController>().generateArticleGuide(
        widget.article,
        forceRefresh: forceRefresh,
      );
      if (forceRefresh && mounted) {
        setState(() {
          _selectedAnswers.clear();
          _revealedAnswers.clear();
        });
      }
    } catch (_) {
      // 错误状态由 ReadingController 保留并在面板中展示。
    }
  }

  bool _hasCachedSentenceData(List<String> sentences) {
    for (final sentence in sentences) {
      if (_translations.containsKey(sentence) ||
          _analyses.containsKey(sentence)) {
        return true;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ReadingController>();
    return Theme(
      data: readingDialogTheme(widget.colors),
      child: Material(
        color: widget.colors.panel,
        child: Container(
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: widget.colors.border)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 56,
                padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
                decoration: BoxDecoration(
                  border: Border(bottom: BorderSide(color: widget.colors.border)),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.auto_awesome_outlined,
                      size: 17,
                      color: widget.colors.accent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '精读工作台',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: widget.colors.text,
                        ),
                      ),
                    ),
                    AppIconButton(
                      key: const ValueKey('reading-tools-close'),
                      tooltip: '折叠精读栏',
                      onPressed: widget.onClose,
                      icon: Icons.close,
                      size: AppControlSizes.iconButtonCompact,
                      iconSize: 17,
                      color: widget.colors.secondary,
                      focusRingColor: widget.colors.focusRing,
                    ),
                  ],
                ),
              ),
              TabBar(
                controller: _tabController,
                isScrollable: true,
                labelColor: widget.colors.accent,
                unselectedLabelColor: widget.colors.muted,
                indicatorColor: widget.colors.accent,
                dividerColor: widget.colors.border,
                labelStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
                tabs: const [
                  Tab(text: '精读分析'),
                  Tab(text: '导读 & 自测'),
                  Tab(text: '本篇积累'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildAnalysisTab(controller),
                    _buildGuideTab(controller),
                    _buildCollectionTab(controller),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAnalysisTab(ReadingController controller) {
    final indices = widget.analysisIndices;
    final total = widget.paragraphs.length;
    final focusedIndex = total == 0
        ? 0
        : widget.focusedParagraphIndex.clamp(0, total - 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (total > 0) _buildParagraphNavBar(focusedIndex, total),
        Expanded(
          child: ListView.builder(
            key: ValueKey('reading-tools-analysis-$focusedIndex'),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            itemCount: indices.length,
            itemBuilder: (context, i) => Column(
              key: ValueKey(indices[i]),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (i > 0)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Divider(height: 1, color: widget.colors.border),
                  ),
                ..._buildParagraph(controller, indices[i]),
              ],
            ),
          ),
        ),
        if (total > 0)
          ParagraphQaComposer(
            paragraphIndex: focusedIndex,
            controller: _qaInputController,
            loading: _qaLoading.contains(focusedIndex),
            colors: widget.colors,
            onSubmit: (question) =>
                unawaited(_askAboutParagraph(focusedIndex, question)),
            onCancel: () => _cancelQa(focusedIndex),
          ),
      ],
    );
  }

  Widget _buildParagraphNavBar(int focusedIndex, int total) {
    final canPrev = focusedIndex > 0 && widget.onStepParagraph != null;
    final canNext = focusedIndex < total - 1 && widget.onStepParagraph != null;
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
      decoration: BoxDecoration(
        color: widget.colors.panelTint,
        border: Border(bottom: BorderSide(color: widget.colors.cardBorder)),
      ),
      child: Row(
        children: [
          AppIconButton(
            key: const ValueKey('reading-tools-prev-paragraph'),
            tooltip: '上一段',
            onPressed: canPrev ? () => widget.onStepParagraph!(-1) : null,
            icon: Icons.chevron_left,
            size: AppControlSizes.iconButtonCompact,
            iconSize: 18,
            color: widget.colors.secondary,
            focusRingColor: widget.colors.focusRing,
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadii.sm),
              onTap: () => widget.onJump(focusedIndex),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  '第 ${focusedIndex + 1} / $total 段',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: widget.colors.text,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ),
          AppIconButton(
            key: const ValueKey('reading-tools-next-paragraph'),
            tooltip: '下一段',
            onPressed: canNext ? () => widget.onStepParagraph!(1) : null,
            icon: Icons.chevron_right,
            size: AppControlSizes.iconButtonCompact,
            iconSize: 18,
            color: widget.colors.secondary,
            focusRingColor: widget.colors.focusRing,
          ),
          if (widget.onTogglePin != null) ...[
            const SizedBox(width: 2),
            AppIconButton(
              key: const ValueKey('reading-tools-toggle-pin'),
              tooltip: widget.isPinned ? '切回跟随滚动' : '锁定当前段',
              onPressed: widget.onTogglePin,
              icon: widget.isPinned ? Icons.push_pin : Icons.push_pin_outlined,
              size: AppControlSizes.iconButtonCompact,
              iconSize: 15,
              color: widget.isPinned
                  ? widget.colors.accent
                  : widget.colors.muted,
              focusRingColor: widget.colors.focusRing,
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _buildParagraph(
    ReadingController controller,
    int paragraphIndex,
  ) {
    final paragraph = widget.paragraphs[paragraphIndex];
    final sentences = splitReadingSentences(paragraph);
    final singleSentence = sentences.length == 1;
    final paragraphTranslation = controller.activeTranslations[paragraphIndex];
    final paragraphStreaming = controller.streamingTranslations[paragraphIndex];
    final paragraphLoading = controller.translationLoading.contains(
      paragraphIndex,
    );
    final paragraphError = controller.translationErrors[paragraphIndex];
    final displayedParagraphTranslation =
        paragraphLoading && paragraphStreaming?.trim().isNotEmpty == true
        ? paragraphStreaming
        : paragraphTranslation;
    final sentencesExpanded =
        _sentencesExpandedOverride[paragraphIndex] ??
        _hasCachedSentenceData(sentences);

    return [
      Row(
        children: [
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadii.sm),
              onTap: () => widget.onJump(paragraphIndex),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Text(
                  '第 ${paragraphIndex + 1} 段 · 段落精读',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: widget.colors.text,
                  ),
                ),
              ),
            ),
          ),
          if (widget.selectedParagraphs.isNotEmpty)
            AppIconButton(
              tooltip: '移出精读',
              onPressed: () => widget.onRemoveParagraph(paragraphIndex),
              icon: Icons.close,
              size: AppControlSizes.iconButtonCompact,
              iconSize: 16,
              color: widget.colors.secondary,
              focusRingColor: widget.colors.focusRing,
            ),
          AppIconButton(
            tooltip: '朗读段落',
            onPressed: () {
              final playParagraph = widget.onPlayParagraph;
              if (playParagraph != null) {
                playParagraph(paragraphIndex);
              } else {
                widget.onSpeak(paragraph);
              }
            },
            icon: Icons.volume_up_outlined,
            size: AppControlSizes.iconButtonCompact,
            iconSize: 16,
            color: widget.colors.secondary,
            focusRingColor: widget.colors.focusRing,
          ),
          AppIconButton(
            tooltip: paragraphTranslation != null ? '重新翻译段落' : '翻译段落',
            onPressed: paragraphLoading
                ? null
                : () => _translateParagraph(
                    paragraphIndex,
                    forceRefresh: paragraphTranslation != null,
                  ),
            icon: paragraphTranslation != null
                ? Icons.refresh
                : Icons.translate,
            size: AppControlSizes.iconButtonCompact,
            iconSize: 16,
            loading: paragraphLoading,
            color: widget.colors.secondary,
            focusRingColor: widget.colors.focusRing,
          ),
        ],
      ),
      const SizedBox(height: 8),
      if (paragraphError != null) ...[
        _ErrorText(message: paragraphError, colors: widget.colors),
        const SizedBox(height: 8),
      ],
      if (!singleSentence && displayedParagraphTranslation != null) ...[
        _TranslationCard(
          text: displayedParagraphTranslation,
          colors: widget.colors,
          onRefresh: paragraphLoading
              ? null
              : () => _translateParagraph(paragraphIndex, forceRefresh: true),
        ),
        const SizedBox(height: 12),
      ],
      ParagraphStudyCard(
        paragraphIndex: paragraphIndex,
        report: _paragraphStudies[paragraph],
        loading: _paragraphStudyLoading.contains(paragraph),
        error: _paragraphStudyErrors[paragraph],
        colors: widget.colors,
        savedLemmas: controller.savedLemmaSet,
        highlightSavedWords: controller.settings.highlightSavedWords,
        onGenerate: ({forceRefresh = false}) =>
            unawaited(_analyzeParagraph(paragraphIndex, forceRefresh: forceRefresh)),
        onCancel: () => _cancelAnalyzeParagraph(paragraphIndex),
        onSpeak: widget.onSpeak,
        onWordTap: (word, position, {sentence}) => widget.onWordTap(
          paragraphIndex,
          -1,
          word,
          position,
          sentence: sentence,
        ),
        savedAnnotationFor: (text) =>
            controller.savedPhraseFor(widget.article.id, paragraphIndex, text),
        onTogglePhrase: (text, saved, {meaning}) => unawaited(
          _togglePhrase(paragraphIndex, text, saved, meaning: meaning),
        ),
      ),
      const SizedBox(height: 12),
      // 可折叠的「逐句细查」区域
      InkWell(
        key: ValueKey('paragraph-sentences-toggle-$paragraphIndex'),
        borderRadius: BorderRadius.circular(9),
        onTap: () => setState(() {
          _sentencesExpandedOverride[paragraphIndex] = !sentencesExpanded;
        }),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: widget.colors.panelTint,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: widget.colors.cardBorder),
          ),
          child: Row(
            children: [
              Icon(
                sentencesExpanded
                    ? Icons.keyboard_arrow_down
                    : Icons.keyboard_arrow_right,
                size: 18,
                color: widget.colors.secondary,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '逐句细查（共 ${sentences.length} 句）',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: widget.colors.secondary,
                  ),
                ),
              ),
              Text(
                sentencesExpanded ? '收起' : '展开',
                style: TextStyle(fontSize: 11.5, color: widget.colors.muted),
              ),
            ],
          ),
        ),
      ),
      if (sentencesExpanded) ...[
        const SizedBox(height: 8),
        for (var i = 0; i < sentences.length; i++)
          _buildCompactSentenceCard(
            controller,
            paragraphIndex,
            sentences[i],
            singleSentence: singleSentence,
            paragraphTranslation: displayedParagraphTranslation,
            paragraphLoading: paragraphLoading,
            previousContext: _previousSentenceContext(
              paragraphIndex,
              sentences,
              i,
            ),
          ),
      ],
      ParagraphQaSection(
        paragraphIndex: paragraphIndex,
        entries: _qaHistory[paragraphIndex] ?? const [],
        colors: widget.colors,
        onSaveNote: (entryIndex, entry) =>
            unawaited(_saveQaToNote(paragraphIndex, entryIndex, entry)),
      ),
    ];
  }

  Widget _buildCompactSentenceCard(
    ReadingController controller,
    int paragraphIndex,
    String sentence, {
    required bool singleSentence,
    required String? paragraphTranslation,
    required bool paragraphLoading,
    String? previousContext,
  }) {
    final translation = singleSentence
        ? paragraphTranslation ?? _translations[sentence]
        : _translations[sentence];
    final analysis = _analyses[sentence];
    final translationLoading = singleSentence
        ? paragraphLoading
        : _translationLoading.contains(sentence);
    Future<void> translate({bool forceRefresh = false}) => singleSentence
        ? _translateParagraph(paragraphIndex, forceRefresh: forceRefresh)
        : _translateSentence(
            sentence,
            previousContext: previousContext,
            forceRefresh: forceRefresh,
          );

    final analysisLoading = _analysisLoading.contains(sentence);
    final translationCollapsed = _collapsedTranslations.contains(sentence);
    final analysisCollapsed = _collapsedAnalyses.contains(sentence);
    final saved = controller.savedPhraseFor(
      widget.article.id,
      paragraphIndex,
      sentence,
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(11, 9, 8, 9),
      decoration: BoxDecoration(
        color: widget.colors.panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: widget.colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InteractiveSentenceText(
            text: sentence,
            style: TextStyle(
              fontSize: 13,
              height: 1.55,
              color: widget.colors.text,
            ),
            enabled: true,
            savedLemmas: controller.savedLemmaSet,
            highlightSavedWords: controller.settings.highlightSavedWords,
            onWordTap: (_, word, position) => widget.onWordTap(
              paragraphIndex,
              -1,
              word,
              position,
              sentence: sentence,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Spacer(),
              AppIconButton(
                tooltip: '朗读',
                onPressed: () => widget.onSpeak(sentence),
                icon: Icons.volume_up_outlined,
                size: AppControlSizes.iconButtonCompact,
                iconSize: 15,
                color: widget.colors.muted,
                focusRingColor: widget.colors.focusRing,
              ),
              AppIconButton(
                tooltip: translation != null
                    ? (translationCollapsed ? '展开译文' : '收起译文')
                    : '翻译句子',
                onPressed: translationLoading
                    ? null
                    : translation != null
                    ? () => setState(() {
                        if (translationCollapsed) {
                          _collapsedTranslations.remove(sentence);
                        } else {
                          _collapsedTranslations.add(sentence);
                        }
                      })
                    : () => unawaited(translate()),
                icon: Icons.translate,
                size: AppControlSizes.iconButtonCompact,
                iconSize: 15,
                loading: translationLoading,
                color: translation != null && !translationCollapsed
                    ? widget.colors.accent
                    : widget.colors.muted,
                focusRingColor: widget.colors.focusRing,
              ),
              AppIconButton(
                tooltip: analysis != null
                    ? (analysisCollapsed ? '展开难句分析' : '收起难句分析')
                    : '难句分析',
                onPressed: analysisLoading
                    ? null
                    : analysis != null
                    ? () => setState(() {
                        if (analysisCollapsed) {
                          _collapsedAnalyses.remove(sentence);
                        } else {
                          _collapsedAnalyses.add(sentence);
                        }
                      })
                    : () => unawaited(_analyzeSentence(sentence)),
                icon: Icons.account_tree_outlined,
                size: AppControlSizes.iconButtonCompact,
                iconSize: 15,
                loading: analysisLoading,
                color: analysis != null && !analysisCollapsed
                    ? widget.colors.accent
                    : widget.colors.muted,
                focusRingColor: widget.colors.focusRing,
              ),
              AppIconButton(
                tooltip: saved != null ? '取消收藏' : '收藏句子',
                onPressed: () => unawaited(
                  _togglePhrase(
                    paragraphIndex,
                    sentence,
                    saved,
                    savedMessage: '句子已收藏到本篇短语与句子',
                  ),
                ),
                icon: saved != null
                    ? Icons.bookmark
                    : Icons.bookmark_add_outlined,
                size: AppControlSizes.iconButtonCompact,
                iconSize: 15,
                color: saved != null
                    ? widget.colors.accent
                    : widget.colors.muted,
                focusRingColor: widget.colors.focusRing,
              ),
            ],
          ),
          if (_translationErrors[sentence] != null) ...[
            const SizedBox(height: 6),
            _ErrorText(
              message: _translationErrors[sentence]!,
              colors: widget.colors,
            ),
          ],
          if (translation != null && !translationCollapsed) ...[
            const SizedBox(height: 6),
            _TranslationCard(
              text: translation,
              colors: widget.colors,
              onRefresh: translationLoading
                  ? null
                  : () => unawaited(translate(forceRefresh: true)),
            ),
          ],
          if (_analysisErrors[sentence] != null) ...[
            const SizedBox(height: 6),
            _ErrorText(
              message: _analysisErrors[sentence]!,
              colors: widget.colors,
            ),
          ],
          if (analysis != null && !analysisCollapsed) ...[
            const SizedBox(height: 6),
            _AnalysisCard(
              text: analysis,
              colors: widget.colors,
              onRefresh: analysisLoading
                  ? null
                  : () => unawaited(
                      _analyzeSentence(sentence, forceRefresh: true),
                    ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildGuideTab(ReadingController controller) {
    final guide = controller.activeGuide;
    return ListView(
      key: const ValueKey('reading-tools-guide'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        if (guide == null) ...[
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: widget.colors.panelTint,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: widget.colors.cardBorder),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.menu_book_outlined,
                  size: 34,
                  color: widget.colors.accent,
                ),
                const SizedBox(height: 10),
                Text(
                  '生成全文导读与理解自测',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: widget.colors.text,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '包含文章结构与段落主旨、高频地道表达，以及 2–3 道带解析的理解题。结果会持久化缓存。',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.6,
                    color: widget.colors.muted,
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  key: const ValueKey('reading-generate-guide'),
                  onPressed: controller.guideLoading ? null : _generateGuide,
                  icon: controller.guideLoading
                      ? SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 1.6,
                            color: widget.colors.onAction,
                          ),
                        )
                      : const Icon(Icons.auto_awesome_outlined, size: 15),
                  label: Text(controller.guideLoading ? '生成中…' : '生成导读'),
                ),
                if (controller.guideError != null) ...[
                  const SizedBox(height: 10),
                  _ErrorText(
                    message: controller.guideError!,
                    colors: widget.colors,
                  ),
                ],
              ],
            ),
          ),
        ] else ...[
          Row(
            children: [
              Expanded(
                child: _PanelSectionTitle('文章结构与段落主旨', colors: widget.colors),
              ),
              AppIconButton(
                key: const ValueKey('reading-refresh-guide'),
                tooltip: '重新生成导读',
                onPressed: controller.guideLoading
                    ? null
                    : () => _generateGuide(forceRefresh: true),
                icon: Icons.refresh,
                size: AppControlSizes.iconButtonCompact,
                iconSize: 16,
                loading: controller.guideLoading,
                color: widget.colors.muted,
                focusRingColor: widget.colors.focusRing,
              ),
            ],
          ),
          if (controller.guideError != null) ...[
            _ErrorText(message: controller.guideError!, colors: widget.colors),
            const SizedBox(height: 8),
          ],
          for (final summary in guide.paragraphSummaries)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              color: widget.colors.panelTint,
              child: ListTile(
                dense: true,
                title: Text(
                  '第 ${summary.paragraphIndex + 1} 段'
                  '${summary.structureRole == null ? '' : ' · ${summary.structureRole}'}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: widget.colors.accent,
                  ),
                ),
                subtitle: Text(
                  summary.mainIdea,
                  style: TextStyle(fontSize: 13, color: widget.colors.text),
                ),
                onTap: () => widget.onJump(summary.paragraphIndex),
              ),
            ),
          const SizedBox(height: 14),
          _PanelSectionTitle('高频地道表达', colors: widget.colors),
          for (var i = 0; i < guide.collocations.length; i++)
            _buildCollocationCard(controller, guide.collocations[i], i),
          const SizedBox(height: 14),
          _PanelSectionTitle('理解自测', colors: widget.colors),
          for (var i = 0; i < guide.questions.length; i++)
            _buildQuestionCard(guide.questions[i], i),
        ],
      ],
    );
  }

  int _paragraphIndexForCollocation(ReadingCollocation item) {
    final phraseLower = item.phrase.trim().toLowerCase();
    if (phraseLower.isNotEmpty) {
      for (var i = 0; i < widget.paragraphs.length; i++) {
        if (widget.paragraphs[i].toLowerCase().contains(phraseLower)) {
          return i;
        }
      }
    }
    return widget.focusedParagraphIndex.clamp(
      0,
      widget.paragraphs.isEmpty ? 0 : widget.paragraphs.length - 1,
    );
  }

  Widget _buildCollocationCard(
    ReadingController controller,
    ReadingCollocation item,
    int index,
  ) {
    final paragraphIdx = _paragraphIndexForCollocation(item);
    final savedPhrase = controller.savedPhraseFor(
      widget.article.id,
      paragraphIdx,
      item.phrase,
    );
    final isSaved = savedPhrase != null;
    return Container(
      key: ValueKey('reading-guide-collocation-$index'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: widget.colors.panelTint,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isSaved ? widget.colors.accentBorder : widget.colors.cardBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  item.phrase,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: widget.colors.text,
                  ),
                ),
              ),
              AppIconButton(
                key: ValueKey('reading-guide-collocation-speak-$index'),
                tooltip: '朗读表达',
                icon: Icons.volume_up_outlined,
                size: AppControlSizes.iconButtonCompact,
                iconSize: 15,
                color: widget.colors.muted,
                focusRingColor: widget.colors.focusRing,
                onPressed: () => widget.onSpeak(item.phrase),
              ),
              AppIconButton(
                key: ValueKey('reading-guide-collocation-save-$index'),
                tooltip: isSaved ? '已收藏到本篇短语（点击取消）' : '收藏到本篇短语',
                icon: isSaved ? Icons.bookmark_rounded : Icons.bookmark_add_outlined,
                size: AppControlSizes.iconButtonCompact,
                iconSize: 15,
                color: isSaved ? widget.colors.accent : widget.colors.muted,
                focusRingColor: widget.colors.focusRing,
                onPressed: () async {
                  if (isSaved) {
                    await _deleteAnnotationWithUndo(controller, savedPhrase);
                  } else {
                    await controller.savePhrase(
                      articleId: widget.article.id,
                      paragraphIndex: paragraphIdx,
                      text: item.phrase,
                      meaning: item.meaning,
                    );
                    if (!mounted) return;
                    ScaffoldMessenger.maybeOf(context)
                      ?..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text('已收藏表达「${item.phrase}」'),
                          behavior: SnackBarBehavior.floating,
                          duration: const Duration(seconds: 2),
                        ),
                      );
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            item.meaning,
            style: TextStyle(
              fontSize: 13,
              color: widget.colors.secondary,
            ),
          ),
          if (item.example?.isNotEmpty == true) ...[
            const SizedBox(height: 4),
            Text(
              item.example!,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: widget.colors.muted,
              ),
            ),
          ],
        ],
      ),
    );
  }

  bool _isQuestionOptionCorrect(
    ReadingComprehensionQuestion question,
    int optionIndex,
  ) {
    if (optionIndex == question.correctOptionIndex) return true;
    final answer = question.answer.trim();
    if (answer.isEmpty || optionIndex < 0 || optionIndex >= question.options.length) {
      return false;
    }
    final optionText = question.options[optionIndex].trim();
    if (optionText.toLowerCase() == answer.toLowerCase()) return true;
    if (answer.length == 1) {
      final letterIndex = answer.toUpperCase().codeUnitAt(0) - 65;
      if (letterIndex >= 0 && letterIndex < question.options.length) {
        return optionIndex == letterIndex;
      }
    }
    return false;
  }

  Widget _buildQuestionCard(ReadingComprehensionQuestion question, int index) {
    final selected = _selectedAnswers[index];
    final revealed = _revealedAnswers.contains(index);
    final isCorrect =
        revealed && selected != null && _isQuestionOptionCorrect(question, selected);
    return Container(
      key: ValueKey('reading-guide-question-$index'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: widget.colors.panel,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: !revealed
              ? widget.colors.border
              : (isCorrect ? widget.colors.accentBorder : widget.colors.danger),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  '${index + 1}. ${question.question}',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.55,
                    fontWeight: FontWeight.w600,
                    color: widget.colors.text,
                  ),
                ),
              ),
              if (revealed) ...[
                const SizedBox(width: 8),
                Container(
                  key: ValueKey('reading-guide-question-grade-$index'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: isCorrect
                        ? widget.colors.accentSoft
                        : widget.colors.danger.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    isCorrect ? '回答正确' : '回答有误',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: isCorrect
                          ? widget.colors.accent
                          : widget.colors.danger,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Material(
            type: MaterialType.transparency,
            child: RadioGroup<int>(
              groupValue: selected,
              onChanged: (value) {
                if (revealed || value == null) return;
                setState(() => _selectedAnswers[index] = value);
              },
              child: Column(
                children: [
                  for (var i = 0; i < question.options.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: RadioListTile<int>(
                        dense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        tileColor:
                            revealed &&
                                (_isQuestionOptionCorrect(question, i) ||
                                    selected == i)
                            ? (_isQuestionOptionCorrect(question, i)
                                  ? widget.colors.accentSoft
                                  : widget.colors.danger.withValues(alpha: 0.1))
                            : null,
                        value: i,
                        title: Text(
                          question.options[i],
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight:
                                revealed &&
                                    _isQuestionOptionCorrect(question, i)
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color:
                                revealed &&
                                    selected == i &&
                                    !_isQuestionOptionCorrect(question, i)
                                ? widget.colors.danger
                                : widget.colors.text,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: selected == null || revealed
                  ? null
                  : () => setState(() => _revealedAnswers.add(index)),
              child: Text(revealed ? '答案已展开' : '提交并查看解析'),
            ),
          ),
          if (revealed) ...[
            const SizedBox(height: 4),
            Text(
              '正确答案：${question.answer}',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: widget.colors.accent,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              question.explanation,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.6,
                color: widget.colors.secondary,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _deleteAnnotationWithUndo(
    ReadingController controller,
    ReadingAnnotation annotation,
  ) async {
    await controller.deleteAnnotation(annotation.id);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          switch (annotation.kind) {
            ReadingAnnotationKind.bookmark => '已移除段落书签',
            ReadingAnnotationKind.phrase => '已移除收藏短语',
            ReadingAnnotationKind.note => '已移除段落笔记',
          },
        ),
        behavior: SnackBarBehavior.floating,
        persist: false,
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: '撤销',
          onPressed: () {
            unawaited(controller.restoreAnnotation(annotation));
          },
        ),
      ),
    );
  }

  Future<void> _deleteWordWithUndo(
    ReadingController controller,
    SavedWordContext word,
  ) async {
    await controller.deleteSavedWord(word.id);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text('已移除生词「${word.lemma}」'),
        behavior: SnackBarBehavior.floating,
        persist: false,
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: '撤销',
          onPressed: () {
            unawaited(controller.restoreSavedWord(word));
          },
        ),
      ),
    );
  }

  Widget _buildCollectionTab(ReadingController controller) {
    final annotations = controller.activeAnnotations;
    final words = controller.activeSavedWords;
    return ListView(
      key: const ValueKey('reading-tools-collection'),
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
      children: [
        if (annotations.isNotEmpty) ...[
          _PanelSectionTitle('笔记、短语与书签', colors: widget.colors),
          for (final annotation in annotations)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              color: widget.colors.panelTint,
              child: ListTile(
                dense: true,
                leading: Icon(
                  switch (annotation.kind) {
                    ReadingAnnotationKind.bookmark => Icons.bookmark_outline,
                    ReadingAnnotationKind.note => Icons.note_outlined,
                    ReadingAnnotationKind.phrase => Icons.format_quote_outlined,
                  },
                  size: 18,
                  color: widget.colors.accent,
                ),
                title: Text(
                  annotation.note?.isNotEmpty == true
                      ? annotation.note!
                      : annotation.selectedText ?? '段落书签',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, color: widget.colors.text),
                ),
                subtitle: Text(
                  '第 ${annotation.paragraphIndex + 1} 段'
                  '${annotation.meaning?.isNotEmpty == true ? ' · ${annotation.meaning}' : ''}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: widget.colors.muted),
                ),
                onTap: () => widget.onJump(annotation.paragraphIndex),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppIconButton(
                      tooltip: '编辑',
                      onPressed: () => widget.onEditAnnotation(annotation),
                      icon: Icons.edit_outlined,
                      size: AppControlSizes.iconButtonCompact,
                      iconSize: 16,
                      color: widget.colors.muted,
                      focusRingColor: widget.colors.focusRing,
                    ),
                    AppIconButton(
                      tooltip: '删除',
                      onPressed: () =>
                          _deleteAnnotationWithUndo(controller, annotation),
                      icon: Icons.delete_outline,
                      size: AppControlSizes.iconButtonCompact,
                      iconSize: 16,
                      danger: true,
                      iconColor: widget.colors.danger,
                      focusRingColor: widget.colors.focusRing,
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 14),
        ],
        if (words.isNotEmpty) ...[
          Row(
            children: [
              Expanded(
                child: _PanelSectionTitle('本篇语境生词', colors: widget.colors),
              ),
              if (widget.onStartFlashcards != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: AppButton(
                    key: const ValueKey('reading-tools-article-flashcards'),
                    label: '闪卡复习本篇生词',
                    icon: Icons.style_outlined,
                    variant: AppButtonVariant.secondary,
                    size: AppButtonSize.compact,
                    onPressed: widget.onStartFlashcards,
                  ),
                ),
            ],
          ),
          for (final word in words)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              color: widget.colors.panelTint,
              child: ListTile(
                dense: true,
                leading: Icon(
                  Icons.bookmark_border,
                  size: 18,
                  color: widget.colors.accent,
                ),
                title: Text(
                  word.lemma,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: widget.colors.text,
                  ),
                ),
                subtitle: Text(
                  '${word.contextMeaning?.trim().isNotEmpty == true ? formatContextMeaningPlainText(word.contextMeaning!) : word.definition}\n${word.sentence}',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.45,
                    color: widget.colors.secondary,
                  ),
                ),
                onTap: () => widget.onJump(word.paragraphIndex),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppIconButton(
                      tooltip: '编辑笔记',
                      onPressed: () => widget.onEditWord(word),
                      icon: Icons.edit_outlined,
                      size: AppControlSizes.iconButtonCompact,
                      iconSize: 16,
                      color: widget.colors.muted,
                      focusRingColor: widget.colors.focusRing,
                    ),
                    AppIconButton(
                      tooltip: '删除收藏',
                      onPressed: () => _deleteWordWithUndo(controller, word),
                      icon: Icons.delete_outline,
                      size: AppControlSizes.iconButtonCompact,
                      iconSize: 16,
                      danger: true,
                      iconColor: widget.colors.danger,
                      focusRingColor: widget.colors.focusRing,
                    ),
                  ],
                ),
              ),
            ),
        ],
        if (annotations.isEmpty && words.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 70),
            child: Column(
              children: [
                Icon(
                  Icons.sticky_note_2_outlined,
                  size: 38,
                  color: widget.colors.muted,
                ),
                const SizedBox(height: 10),
                Text(
                  '本篇还没有积累',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: widget.colors.secondary,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  '划词收藏、添加笔记或保存语境生词后会显示在这里',
                  style: TextStyle(fontSize: 12.5, color: widget.colors.muted),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _TranslationCard extends StatelessWidget {
  const _TranslationCard({
    required this.text,
    required this.colors,
    this.onRefresh,
  });

  final String text;
  final ReaderColors colors;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.accentSoft,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                height: 1.65,
                color: colors.accent,
              ),
            ),
          ),
          if (onRefresh != null)
            AppIconButton(
              tooltip: '重新生成',
              onPressed: onRefresh,
              icon: Icons.refresh,
              size: AppControlSizes.iconButtonCompact,
              iconSize: 15,
              color: colors.muted,
              focusRingColor: colors.focusRing,
            ),
        ],
      ),
    );
  }
}

class _AnalysisCard extends StatelessWidget {
  const _AnalysisCard({
    required this.text,
    required this.colors,
    this.onRefresh,
  });

  final String text;
  final ReaderColors colors;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.highlight,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: SentenceAnalysisView(
              rawText: text,
              colors: colors,
              compact: true,
              selectable: true,
            ),
          ),
          if (onRefresh != null)
            AppIconButton(
              tooltip: '重新生成',
              onPressed: onRefresh,
              icon: Icons.refresh,
              size: AppControlSizes.iconButtonCompact,
              iconSize: 15,
              color: colors.muted,
              focusRingColor: colors.focusRing,
            ),
        ],
      ),
    );
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText({required this.message, required this.colors});

  final String message;
  final ReaderColors colors;

  @override
  Widget build(BuildContext context) {
    return Text(
      message,
      style: TextStyle(fontSize: 12.5, color: colors.danger),
    );
  }
}

class _PanelSectionTitle extends StatelessWidget {
  const _PanelSectionTitle(this.text, {required this.colors});

  final String text;
  final ReaderColors colors;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: colors.muted,
        ),
      ),
    );
  }
}
