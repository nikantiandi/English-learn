import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../services/pronunciation_service.dart';
import '../application/reading_controller.dart';
import '../domain/context_meaning.dart';
import '../domain/models.dart';
import '../domain/vocab_review.dart';
import '../services/reading_markdown_exporter.dart';
import '../services/vocab_review_store.dart';
import '../../theme.dart';
import '../../widgets/mascot_art.dart';
import '../../widgets/ui_primitives.dart';
import 'vocab_flashcard_dialog.dart';

enum _NotebookSort { recent, occurrence }

class SavedWordsView extends StatefulWidget {
  const SavedWordsView({
    super.key,
    required this.onOpenContext,
    this.onOpenExternalContext,
    this.markdownExporter = const ReadingMarkdownExporter(),
    this.reviewStore,
  });

  final void Function(ArticleListItem article, int paragraphIndex)
  onOpenContext;
  final void Function(SavedWordEntry entry)? onOpenExternalContext;
  final ReadingMarkdownExporter markdownExporter;
  final VocabReviewStore? reviewStore;

  @override
  State<SavedWordsView> createState() => _SavedWordsViewState();
}

class _SavedWordsViewState extends State<SavedWordsView> {
  final _searchController = TextEditingController();
  late final PronunciationService _pronunciation;
  late final bool _ownsPronunciation;
  late VocabReviewStore _reviewStore;
  bool _ownsReviewStore = false;
  Map<String, VocabReviewState> _reviewStates = const {};
  String? _articleId;
  SavedWordSourceType? _sourceFilter;
  _NotebookSort _sort = _NotebookSort.recent;
  int _tabIndex = 0;
  bool _exporting = false;
  bool _flashcardDialogOpen = false;

  @override
  void initState() {
    super.initState();
    PronunciationService? sharedPronunciation;
    try {
      sharedPronunciation = context.read<PronunciationService>();
    } catch (_) {
      sharedPronunciation = null;
    }
    _ownsPronunciation = sharedPronunciation == null;
    _pronunciation = sharedPronunciation ?? SystemPronunciationService();
    VocabReviewStore? provided;
    if (widget.reviewStore == null) {
      try {
        provided = context.read<VocabReviewStore>();
      } catch (_) {
        provided = null;
      }
    }
    _ownsReviewStore = widget.reviewStore == null && provided == null;
    _reviewStore = widget.reviewStore ?? provided ?? VocabReviewStore();
    _reviewStates = _reviewStore.states;
    _reviewStore.addListener(_onReviewStoreChanged);
    unawaited(_loadReviewStates());
  }

  void _onReviewStoreChanged() {
    if (!mounted) return;
    setState(() => _reviewStates = _reviewStore.states);
  }

  Future<void> _loadReviewStates() async {
    try {
      final loaded = await _reviewStore.load();
      if (!mounted) return;
      setState(() => _reviewStates = loaded);
    } catch (_) {
      // 读取失败时以空复习状态继续，不影响生词本展示。
    }
  }

  Future<void> _openFlashcards(List<SavedWordEntry> targetWords) async {
    if (targetWords.isEmpty || _flashcardDialogOpen) return;
    _flashcardDialogOpen = true;
    try {
      final updated = await showDialog<Map<String, VocabReviewState>>(
        context: context,
        barrierColor: context.palette.dialogBarrier,
        builder: (_) => VocabFlashcardDialog(
          words: targetWords,
          initialReviewStates: _reviewStates,
          pronunciation: _pronunciation,
          onRecordReview: (wordId, {required mastered}) =>
              _reviewStore.recordReview(wordId, mastered: mastered),
        ),
      );
      if (updated != null && mounted) {
        setState(() => _reviewStates = updated);
      } else {
        await _loadReviewStates();
      }
    } finally {
      _flashcardDialogOpen = false;
    }
  }

  @override
  void dispose() {
    _reviewStore.removeListener(_onReviewStoreChanged);
    if (_ownsReviewStore) {
      _reviewStore.dispose();
    }
    _searchController.dispose();
    if (_ownsPronunciation) {
      _pronunciation.dispose();
    } else {
      unawaited(_pronunciation.stop());
    }
    super.dispose();
  }

  Future<void> _editWordNote(
    ReadingController controller,
    SavedWordContext word,
  ) async {
    final textController = TextEditingController(text: word.note ?? '');
    final saved = await showDialog<bool>(
      context: context,
      barrierColor: context.palette.dialogBarrier,
      builder: (dialogContext) => Dialog(
        backgroundColor: context.palette.panel,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.dialog),
          side: BorderSide(color: context.palette.border),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    '编辑笔记 · ${word.lemma}',
                    style: AppTypography.sectionTitleFor(context.palette),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                TextField(
                  controller: textController,
                  autofocus: true,
                  maxLines: 4,
                  minLines: 2,
                  style: TextStyle(fontSize: 13.5, color: context.palette.ink),
                  decoration: const InputDecoration(
                    hintText: '记录记忆技巧、搭配或易错点…',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    AppButton(
                      label: '取消',
                      variant: AppButtonVariant.secondary,
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    AppButton(
                      label: '保存',
                      variant: AppButtonVariant.primary,
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    final note = textController.text;
    textController.dispose();
    if (saved == true && mounted) {
      await controller.updateSavedWordNote(word.id, note);
    }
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
          annotation.kind == ReadingAnnotationKind.phrase
              ? '已移除短语「${annotation.selectedText ?? ''}」'
              : '已移除段落笔记',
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

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ReadingController>();
    if (TickerMode.valuesOf(context).enabled &&
        !controller.loading &&
        controller.takePendingFlashcardReview()) {
      final targetWords = List<SavedWordEntry>.of(controller.savedWords);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (targetWords.isEmpty) {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text('生词本暂无可复习生词，先在阅读或精听中收藏几个生词吧'),
              behavior: SnackBarBehavior.floating,
            ),
          );
          return;
        }
        unawaited(_openFlashcards(targetWords));
      });
    }
    final query = _searchController.text.trim().toLowerCase();
    final articles = <String, String>{
      for (final entry in controller.savedWords)
        if (entry.article case final article?)
          article.article.id: article.article.title,
      for (final entry in controller.savedAnnotations)
        entry.article.article.id: entry.article.article.title,
    };
    final effectiveArticleId = articles.containsKey(_articleId)
        ? _articleId
        : null;
    final words = _filterWords(
      controller.savedWords,
      query,
      effectiveArticleId,
      _sourceFilter,
    );
    final annotations = _filterAnnotations(
      controller.savedAnnotations,
      query,
      effectiveArticleId,
    );
    final phrases = annotations
        .where((entry) => entry.annotation.kind == ReadingAnnotationKind.phrase)
        .toList(growable: false);
    final notes = annotations
        .where((entry) => entry.annotation.kind == ReadingAnnotationKind.note)
        .toList(growable: false);

    return DefaultTabController(
      length: 3,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Wrap(
                  spacing: 18,
                  runSpacing: 8,
                  children: [
                    _SummaryMetric(
                      value: '${controller.savedWords.length}',
                      label: '生词',
                    ),
                    _SummaryMetric(
                      value:
                          '${controller.savedAnnotations.where((entry) => entry.annotation.kind == ReadingAnnotationKind.phrase).length}',
                      label: '短语与好句',
                    ),
                    _SummaryMetric(
                      value:
                          '${controller.savedAnnotations.where((entry) => entry.annotation.kind == ReadingAnnotationKind.note).length}',
                      label: '段落笔记',
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AppButton(
                      key: const ValueKey('reading-vocab-flashcards'),
                      label: words.isEmpty
                          ? '闪卡复习'
                          : () {
                              final uniqueWords = deduplicateFlashcardEntries(
                                words,
                                _reviewStates,
                              );
                              final due = VocabReviewStore.countDue(
                                uniqueWords.map((e) => e.word.id),
                                _reviewStates,
                              );
                              return due > 0 ? '闪卡复习 ($due)' : '闪卡复习';
                            }(),
                      icon: Icons.style_outlined,
                      variant: AppButtonVariant.primary,
                      onPressed: words.isEmpty
                          ? null
                          : () => _openFlashcards(words),
                    ),
                    PopupMenuButton<VocabularyExportFormat>(
                      key: const ValueKey('reading-export-vocab-menu'),
                      tooltip: '导出 Anki / CSV 词表',
                      enabled: !_exporting && controller.savedWords.isNotEmpty,
                      onSelected: (format) => _exportFormat(
                        controller,
                        format,
                        effectiveArticleId,
                        articles[effectiveArticleId],
                        _tabIndex == 0 ? _sourceFilter : null,
                      ),
                      itemBuilder: (context) => const [
                        PopupMenuItem(
                          value: VocabularyExportFormat.ankiTsv,
                          child: Text('导出 Anki 词表 (.tsv)'),
                        ),
                        PopupMenuItem(
                          value: VocabularyExportFormat.csv,
                          child: Text('导出 Excel 表格 (.csv)'),
                        ),
                      ],
                      child: IgnorePointer(
                        child: AppButton(
                          label: 'Anki / CSV',
                          icon: Icons.table_view_outlined,
                          variant: AppButtonVariant.secondary,
                          onPressed:
                              _exporting || controller.savedWords.isEmpty
                              ? null
                              : () {},
                        ),
                      ),
                    ),
                    AppButton(
                      key: const ValueKey('reading-export-markdown'),
                      label: _exporting ? '正在导出…' : '导出 Markdown',
                      icon: Icons.download_outlined,
                      loading: _exporting,
                      variant: AppButtonVariant.secondary,
                      onPressed:
                          _exporting ||
                              controller.savedWords.isEmpty &&
                                  controller.savedAnnotations.isEmpty
                          ? null
                          : () => _export(
                              controller,
                              effectiveArticleId,
                              articles[effectiveArticleId],
                              _tabIndex == 0 ? _sourceFilter : null,
                            ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            AppSearchField(
              controller: _searchController,
              hintText: '搜索单词、释义、原句、笔记或文章',
              onChanged: (_) => setState(() {}),
              focusRingColor: context.palette.focusRing,
            ),
            const SizedBox(height: 10),
            TabBar(
              isScrollable: false,
              labelColor: context.palette.greenDeep,
              unselectedLabelColor: context.palette.muted,
              indicatorColor: context.palette.green,
              dividerColor: Colors.transparent,
              onTap: (index) => setState(() => _tabIndex = index),
              tabs: const [
                Tab(text: '生词'),
                Tab(text: '短语与好句'),
                Tab(text: '段落笔记'),
              ],
            ),
            const SizedBox(height: 8),
            if (_tabIndex == 0) ...[
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  AppChoiceChip(
                    key: const ValueKey('saved-words-source-all'),
                    label: '全部来源',
                    selected: _sourceFilter == null,
                    onTap: () => setState(() => _sourceFilter = null),
                  ),
                  for (final source in SavedWordSourceType.values)
                    AppChoiceChip(
                      key: ValueKey('saved-words-source-${source.code}'),
                      label: source.label,
                      selected: _sourceFilter == source,
                      onTap: () => setState(() {
                        _sourceFilter = source;
                        if (source != SavedWordSourceType.reading) {
                          _articleId = null;
                        }
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            LayoutBuilder(
              builder: (context, constraints) {
                final articleDropdown = DropdownButtonFormField<String?>(
                  initialValue: effectiveArticleId,
                  isDense: true,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: '文章范围',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('全部文章'),
                    ),
                    for (final entry in articles.entries)
                      DropdownMenuItem<String?>(
                        value: entry.key,
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                entry.value,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  onChanged:
                      _tabIndex == 0 &&
                          _sourceFilter != null &&
                          _sourceFilter != SavedWordSourceType.reading
                      ? null
                      : (value) => setState(() => _articleId = value),
                );
                final sortDropdown = DropdownButtonFormField<_NotebookSort>(
                  initialValue: _tabIndex == 0 ? _sort : _NotebookSort.recent,
                  isDense: true,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: '排序',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: _NotebookSort.recent,
                      child: Text('收藏时间'),
                    ),
                    if (_tabIndex == 0)
                      const DropdownMenuItem(
                        value: _NotebookSort.occurrence,
                        child: Text('累计出现频次'),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _sort = value);
                  },
                );

                if (constraints.maxWidth < 520) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      articleDropdown,
                      const SizedBox(height: 8),
                      sortDropdown,
                    ],
                  );
                }

                return Row(
                  children: [
                    Expanded(child: articleDropdown),
                    const SizedBox(width: 10),
                    SizedBox(width: 170, child: sortDropdown),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Expanded(
              child: TabBarView(
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _EntryList(
                    emptyTitle: words.isEmpty && controller.savedWords.isEmpty
                        ? '还没有收藏生词'
                        : '没有匹配的生词',
                    emptyHint: '在精听、阅读或考研练习中点击单词，即可收藏到统一积累本。',
                    entries: words,
                    itemBuilder: (entry) {
                      final wordEntry = entry as SavedWordEntry;
                      return _SavedWordCard(
                        entry: wordEntry,
                        onOpen: () {
                          final article = wordEntry.article;
                          if (article != null) {
                            widget.onOpenContext(
                              article,
                              wordEntry.word.paragraphIndex,
                            );
                          } else {
                            widget.onOpenExternalContext?.call(wordEntry);
                          }
                        },
                        onSpeak: () =>
                            unawaited(_pronunciation.speak(wordEntry.word.lemma)),
                        onEditNote: () =>
                            _editWordNote(controller, wordEntry.word),
                        onDelete: () =>
                            _deleteWordWithUndo(controller, wordEntry.word),
                      );
                    },
                  ),
                  _EntryList(
                    emptyTitle:
                        phrases.isEmpty && controller.savedAnnotations.isEmpty
                        ? '还没有短语与好句'
                        : '没有匹配的短语与好句',
                    emptyHint: '选中文章中的表达，点击工具栏的收藏按钮。',
                    entries: phrases,
                    itemBuilder: (entry) => _SavedAnnotationCard(
                      entry: entry,
                      onOpen: () => widget.onOpenContext(
                        entry.article,
                        entry.annotation.paragraphIndex,
                      ),
                      onDelete: () =>
                          _deleteAnnotationWithUndo(controller, entry.annotation),
                    ),
                  ),
                  _EntryList(
                    emptyTitle:
                        notes.isEmpty && controller.savedAnnotations.isEmpty
                        ? '还没有段落笔记'
                        : '没有匹配的段落笔记',
                    emptyHint: '在段落右侧添加笔记，记录理解和疑问。',
                    entries: notes,
                    itemBuilder: (entry) => _SavedAnnotationCard(
                      entry: entry,
                      onOpen: () => widget.onOpenContext(
                        entry.article,
                        entry.annotation.paragraphIndex,
                      ),
                      onDelete: () =>
                          _deleteAnnotationWithUndo(controller, entry.annotation),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<SavedWordEntry> _filterWords(
    List<SavedWordEntry> source,
    String query,
    String? articleId,
    SavedWordSourceType? sourceFilter,
  ) {
    final items = source.where((entry) {
      if (sourceFilter != null && entry.sourceType != sourceFilter) {
        return false;
      }
      if (articleId != null && entry.article?.article.id != articleId) {
        return false;
      }
      if (query.isEmpty) return true;
      final word = entry.word;
      return [
        word.lemma,
        word.definition,
        word.pronunciation ?? '',
        word.contextMeaning == null
            ? ''
            : formatContextMeaningPlainText(word.contextMeaning!),
        word.note ?? '',
        word.sentence,
        word.sentenceTranslation ?? '',
        entry.sourceTitle,
        entry.sourceType.label,
      ].join('\n').toLowerCase().contains(query);
    }).toList();
    items.sort((a, b) {
      if (_sort == _NotebookSort.occurrence &&
          a.occurrenceCount != b.occurrenceCount) {
        return b.occurrenceCount.compareTo(a.occurrenceCount);
      }
      return b.word.createdAt.compareTo(a.word.createdAt);
    });
    return items;
  }

  List<SavedAnnotationEntry> _filterAnnotations(
    List<SavedAnnotationEntry> source,
    String query,
    String? articleId,
  ) {
    final items = source.where((entry) {
      if (articleId != null && entry.article.article.id != articleId) {
        return false;
      }
      if (query.isEmpty) return true;
      final annotation = entry.annotation;
      return [
        annotation.selectedText ?? '',
        annotation.note ?? '',
        annotation.meaning ?? '',
        entry.article.article.title,
      ].join('\n').toLowerCase().contains(query);
    }).toList();
    items.sort(
      (a, b) => b.annotation.createdAt.compareTo(a.annotation.createdAt),
    );
    return items;
  }

  Future<void> _export(
    ReadingController controller,
    String? articleId,
    String? articleTitle,
    SavedWordSourceType? sourceFilter,
  ) async {
    setState(() => _exporting = true);
    try {
      final saved = await widget.markdownExporter.save(
        words: controller.savedWords,
        annotations: controller.savedAnnotations,
        articleId: articleId,
        articleTitle: articleTitle,
        sourceFilter: sourceFilter,
      );
      if (!mounted || !saved) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('积累本已导出为 Markdown。'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('导出失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _exportFormat(
    ReadingController controller,
    VocabularyExportFormat format,
    String? articleId,
    String? articleTitle,
    SavedWordSourceType? sourceFilter,
  ) async {
    setState(() => _exporting = true);
    try {
      final saved = await widget.markdownExporter.saveFormat(
        format: format,
        words: controller.savedWords,
        annotations: controller.savedAnnotations,
        articleId: articleId,
        articleTitle: articleTitle,
        sourceFilter: sourceFilter,
      );
      if (!mounted || !saved) return;
      final label = switch (format) {
        VocabularyExportFormat.markdown => 'Markdown',
        VocabularyExportFormat.ankiTsv => 'Anki TSV 词表',
        VocabularyExportFormat.csv => 'CSV 表格',
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('生词本已导出为 $label。'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('导出失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }
}

class _EntryList extends StatelessWidget {
  const _EntryList({
    required this.emptyTitle,
    required this.emptyHint,
    required this.entries,
    required this.itemBuilder,
  });

  final String emptyTitle;
  final String emptyHint;
  final List<dynamic> entries;
  final Widget Function(dynamic entry) itemBuilder;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MascotCatSticker(size: 74),
            const SizedBox(height: 8),
            Text(
              emptyTitle,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: context.palette.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              emptyHint,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: context.palette.muted),
            ),
          ],
        ),
      );
    }
    return ListView.separated(
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) => itemBuilder(entries[index]),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: context.palette.ink,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: context.palette.muted),
        ),
      ],
    );
  }
}

class _SavedWordCard extends StatefulWidget {
  const _SavedWordCard({
    required this.entry,
    required this.onOpen,
    required this.onSpeak,
    required this.onEditNote,
    required this.onDelete,
  });

  final SavedWordEntry entry;
  final VoidCallback onOpen;
  final VoidCallback onSpeak;
  final VoidCallback onEditNote;
  final VoidCallback onDelete;

  @override
  State<_SavedWordCard> createState() => _SavedWordCardState();
}

class _SavedWordCardState extends State<_SavedWordCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final word = entry.word;
    return Material(
      color: context.palette.panel,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onFocusChange: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
        },
        onTap: widget.onOpen,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _focused ? context.palette.focusRing : context.palette.border,
              width: _focused ? 2.0 : 1.0,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          word.lemma,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: context.palette.ink,
                          ),
                        ),
                        if (word.pronunciation?.isNotEmpty == true)
                          Text(
                            word.pronunciation!,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: context.palette.muted,
                              fontFamily: 'Consolas',
                            ),
                          ),
                        _MetaText(entry.sourceType.label),
                        if (entry.occurrenceCount > 1)
                          _MetaText('累计 ${entry.occurrenceCount} 次'),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      word.definition,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: context.palette.inkSoft,
                      ),
                    ),
                    if (word.contextMeaning?.trim().isNotEmpty == true) ...[
                      const SizedBox(height: 4),
                      Text(
                        '语境义：${formatContextMeaningPlainText(word.contextMeaning!)}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: context.palette.greenDeep,
                        ),
                      ),
                    ],
                    if (word.sentence.trim().isNotEmpty) ...[
                      const SizedBox(height: 7),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: context.palette.panelTint,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              word.sentence,
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.55,
                                color: context.palette.inkSoft,
                              ),
                            ),
                            if (word.sentenceTranslation?.trim().isNotEmpty ==
                                true) ...[
                              const SizedBox(height: 4),
                              Text(
                                word.sentenceTranslation!,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  height: 1.45,
                                  color: context.palette.muted,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                    if (word.note?.trim().isNotEmpty == true) ...[
                      const SizedBox(height: 6),
                      Text(
                        '笔记：${word.note}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: context.palette.muted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      _sourceFooter(entry),
                      style: TextStyle(
                        fontSize: 12,
                        color: context.palette.muted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppIconButton(
                    tooltip: '朗读单词',
                    onPressed: widget.onSpeak,
                    icon: Icons.volume_up_outlined,
                    size: AppControlSizes.iconButtonCompact,
                    iconSize: 17,
                    iconColor: context.palette.inkSoft,
                  ),
                  AppIconButton(
                    tooltip: '编辑笔记',
                    onPressed: widget.onEditNote,
                    icon: Icons.edit_note_outlined,
                    size: AppControlSizes.iconButtonCompact,
                    iconSize: 18,
                    iconColor: context.palette.inkSoft,
                  ),
                  AppIconButton(
                    tooltip: '删除收藏',
                    onPressed: widget.onDelete,
                    icon: Icons.delete_outline,
                    size: AppControlSizes.iconButtonCompact,
                    iconSize: 17,
                    danger: true,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SavedAnnotationCard extends StatefulWidget {
  const _SavedAnnotationCard({
    required this.entry,
    required this.onOpen,
    required this.onDelete,
  });

  final SavedAnnotationEntry entry;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  State<_SavedAnnotationCard> createState() => _SavedAnnotationCardState();
}

class _SavedAnnotationCardState extends State<_SavedAnnotationCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final annotation = entry.annotation;
    final isPhrase = annotation.kind == ReadingAnnotationKind.phrase;
    final title = isPhrase
        ? annotation.selectedText ?? '未命名句子'
        : annotation.note ?? '段落笔记';
    return Material(
      color: context.palette.panel,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onFocusChange: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
        },
        onTap: widget.onOpen,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _focused ? context.palette.focusRing : context.palette.border,
              width: _focused ? 2.0 : 1.0,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isPhrase ? Icons.format_quote : Icons.note_outlined,
                size: 18,
                color: context.palette.greenDeep,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: isPhrase ? 14 : 13,
                        height: 1.5,
                        fontWeight: isPhrase
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: context.palette.ink,
                      ),
                    ),
                    if (annotation.meaning?.trim().isNotEmpty == true) ...[
                      const SizedBox(height: 5),
                      Text(
                        '释义：${annotation.meaning}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: context.palette.greenDeep,
                        ),
                      ),
                    ],
                    if (isPhrase &&
                        annotation.note?.trim().isNotEmpty == true) ...[
                      const SizedBox(height: 5),
                      Text(
                        '批注：${annotation.note!.trim()}',
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.5,
                          color: context.palette.inkSoft,
                        ),
                      ),
                    ],
                    if (!isPhrase &&
                        annotation.selectedText?.isNotEmpty == true) ...[
                      const SizedBox(height: 6),
                      Text(
                        annotation.selectedText!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.5,
                          color: context.palette.inkSoft,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      '${entry.article.article.title} · 第 ${annotation.paragraphIndex + 1} 段 · ${_formatDate(annotation.createdAt)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.palette.muted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              AppIconButton(
                tooltip: '删除',
                onPressed: widget.onDelete,
                icon: Icons.delete_outline,
                size: AppControlSizes.iconButtonCompact,
                iconSize: 17,
                danger: true,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetaText extends StatelessWidget {
  const _MetaText(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: context.palette.greenSoft,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: context.palette.greenDeep,
        ),
      ),
    );
  }
}

String _sourceFooter(SavedWordEntry entry) {
  final word = entry.word;
  final date = _formatDate(word.createdAt);
  return switch (entry.sourceType) {
    SavedWordSourceType.reading =>
      '${entry.sourceTitle} · 第 ${word.paragraphIndex + 1} 段 · $date',
    SavedWordSourceType.listening =>
      '${entry.sourceTitle} · 第 ${word.paragraphIndex + 1} 句 · $date',
    SavedWordSourceType.practice => '${entry.sourceTitle} · $date',
  };
}

String _formatDate(DateTime value) =>
    '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
