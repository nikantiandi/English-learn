import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../theme.dart';
import '../../widgets/ui_primitives.dart';
import '../application/reading_ai_coordinator.dart';
import '../application/reading_controller.dart';
import '../domain/context_meaning.dart';
import '../domain/models.dart';
import '../domain/reading_guide.dart';
import '../domain/text_utils.dart';
import '../../widgets/study_word_popover.dart';
import 'reader_colors.dart';
import 'widgets/sentence_analysis_view.dart';

/// 桌面端右侧精读分栏，整合逐句分析、全文导读与本篇积累。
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

  @override
  State<ReadingToolsPanel> createState() => _ReadingToolsPanelState();
}

class _ReadingToolsPanelState extends State<ReadingToolsPanel>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final Map<String, String> _translations = {};
  final Map<String, String> _translationErrors = {};
  final Set<String> _translationLoading = {};
  final Map<String, String> _analyses = {};
  final Map<String, String> _analysisErrors = {};
  final Set<String> _analysisLoading = {};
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
      if (mounted) unawaited(_loadCachedSentenceData());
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
      _selectedAnswers.clear();
      _revealedAnswers.clear();
      _translationErrors.clear();
      _analysisErrors.clear();
    }
    if (oldWidget.article.id != widget.article.id ||
        oldWidget.article.content != widget.article.content) {
      unawaited(_loadCachedSentenceData());
    } else if (oldWidget.selectedParagraphs != widget.selectedParagraphs ||
        oldWidget.focusedParagraphIndex != widget.focusedParagraphIndex) {
      unawaited(_loadCachedSentenceData(oldWidget.analysisIndices));
    }
  }

  void _onTabChanged() {
    if (!_tabController.indexIsChanging) return;
    widget.onTabChanged(_tabController.index);
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadCachedSentenceData([List<int> previous = const []]) async {
    final controller = context.read<ReadingController>();
    final articleId = widget.article.id;
    final sentences = [
      for (final index in widget.analysisIndices)
        if (!previous.contains(index))
          ...splitReadingSentences(widget.paragraphs[index]),
    ];
    if (sentences.isEmpty) return;
    final results = await Future.wait([
      controller.getCachedTranslationsBatch(sentences),
      controller.getCachedSentenceAnalysesBatch(sentences),
    ]);
    if (!mounted || widget.article.id != articleId) return;
    final cachedTranslations = results[0];
    final cachedAnalyses = results[1];
    if (cachedTranslations.isEmpty && cachedAnalyses.isEmpty) return;
    setState(() {
      for (final sentence in sentences) {
        final key = sentence.trim();
        final translation = cachedTranslations[key];
        final analysis = cachedAnalyses[key];
        if (translation != null) _translations[sentence] = translation;
        if (analysis != null) _analyses[sentence] = analysis;
      }
    });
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

    if (paragraphIndex > 0 && paragraphIndex - 1 < widget.paragraphs.length) {
      return ReadingAiCoordinator.extractTrailingContext(
        widget.paragraphs[paragraphIndex - 1],
      );
    }
    return null;
  }

  Future<void> _translateSentence(
    String sentence, {
    String? previousContext,
    bool forceRefresh = false,
  }) async {
    setState(() {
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

  Future<void> _toggleSentence(
    int paragraphIndex,
    String sentence,
    ReadingAnnotation? saved,
  ) async {
    final controller = context.read<ReadingController>();
    if (saved == null) {
      await controller.savePhrase(
        articleId: widget.article.id,
        paragraphIndex: paragraphIndex,
        text: sentence,
      );
    } else {
      await controller.deleteAnnotation(saved.id);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(saved == null ? '句子已收藏到本篇短语与句子' : '已取消收藏'),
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
    return ListView.builder(
      key: ValueKey('reading-tools-analysis-${widget.focusedParagraphIndex}'),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      itemCount: indices.length,
      itemBuilder: (context, i) => Column(
        key: ValueKey(indices[i]),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _buildParagraph(controller, indices[i]),
      ),
    );
  }

  List<Widget> _buildParagraph(
    ReadingController controller,
    int paragraphIndex,
  ) {
    final sentences = splitReadingSentences(widget.paragraphs[paragraphIndex]);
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
    return [
      Row(
        children: [
          Expanded(
            child: Text(
              '第 ${paragraphIndex + 1} 段 · 逐句精读',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: widget.colors.text,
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
                widget.onSpeak(widget.paragraphs[paragraphIndex]);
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
        const SizedBox(height: 14),
      ],
      for (var i = 0; i < sentences.length; i++)
        _buildSentenceCard(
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
    ];
  }

  Widget _buildSentenceCard(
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
    final saved = controller.savedPhraseFor(
      widget.article.id,
      paragraphIndex,
      sentence,
    );
    final actionButtonStyle = TextButton.styleFrom(
      minimumSize: const Size(0, AppControlSizes.buttonCompact),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      textStyle: const TextStyle(
        fontFamily: AppTypography.fontFamily,
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: widget.colors.panel,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: widget.colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InteractiveSentenceText(
            text: sentence,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.65,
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
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              TextButton.icon(
                style: actionButtonStyle,
                onPressed: () => widget.onSpeak(sentence),
                icon: const Icon(Icons.volume_up_outlined, size: 15),
                label: const Text('朗读'),
              ),
              TextButton.icon(
                style: actionButtonStyle,
                onPressed: translationLoading ? null : translate,
                icon: const Icon(Icons.translate, size: 15),
                label: Text(translationLoading ? '翻译中…' : '翻译句子'),
              ),
              TextButton.icon(
                style: actionButtonStyle,
                onPressed: analysisLoading
                    ? null
                    : () => _analyzeSentence(sentence),
                icon: const Icon(Icons.account_tree_outlined, size: 15),
                label: Text(analysisLoading ? '分析中…' : '难句分析'),
              ),
              TextButton.icon(
                style: actionButtonStyle,
                onPressed: () =>
                    _toggleSentence(paragraphIndex, sentence, saved),
                icon: Icon(
                  saved != null
                      ? Icons.bookmark_remove_outlined
                      : Icons.bookmark_add_outlined,
                  size: 15,
                ),
                label: Text(saved != null ? '取消收藏' : '收藏句子'),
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
          if (translation != null) ...[
            const SizedBox(height: 6),
            _TranslationCard(
              text: translation,
              colors: widget.colors,
              onRefresh: translationLoading
                  ? null
                  : () => translate(forceRefresh: true),
            ),
          ],
          if (_analysisErrors[sentence] != null) ...[
            const SizedBox(height: 6),
            _ErrorText(
              message: _analysisErrors[sentence]!,
              colors: widget.colors,
            ),
          ],
          if (analysis != null) ...[
            const SizedBox(height: 6),
            _AnalysisCard(
              text: analysis,
              colors: widget.colors,
              onRefresh: analysisLoading
                  ? null
                  : () => _analyzeSentence(sentence, forceRefresh: true),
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
          for (final item in guide.collocations)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(11),
              decoration: BoxDecoration(
                color: widget.colors.panelTint,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: widget.colors.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.phrase,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: widget.colors.text,
                    ),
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
            ),
          const SizedBox(height: 14),
          _PanelSectionTitle('理解自测', colors: widget.colors),
          for (var i = 0; i < guide.questions.length; i++)
            _buildQuestionCard(guide.questions[i], i),
        ],
      ],
    );
  }

  Widget _buildQuestionCard(ReadingComprehensionQuestion question, int index) {
    final selected = _selectedAnswers[index];
    final revealed = _revealedAnswers.contains(index);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: widget.colors.panel,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: widget.colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '${index + 1}. ${question.question}',
            style: TextStyle(
              fontSize: 13,
              height: 1.55,
              fontWeight: FontWeight.w600,
              color: widget.colors.text,
            ),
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
                    RadioListTile<int>(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: i,
                      title: Text(
                        question.options[i],
                        style: TextStyle(
                          fontSize: 12.5,
                          color: widget.colors.text,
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
                  '第 ${annotation.paragraphIndex + 1} 段',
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
                          controller.deleteAnnotation(annotation.id),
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
          _PanelSectionTitle('本篇语境生词', colors: widget.colors),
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
                      onPressed: () => controller.deleteSavedWord(word.id),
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
