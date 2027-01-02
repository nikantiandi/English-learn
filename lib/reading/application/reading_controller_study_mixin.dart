part of 'reading_controller.dart';

mixin _ReadingControllerStudyMixin on _ReadingControllerBase {
  Future<String> translateText(
    String text, {
    String? articleTitle,
    String? previousContext,
    bool forceRefresh = false,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) => _aiCoordinator.translateText(
    text,
    articleTitle: articleTitle,
    previousContext: previousContext,
    forceRefresh: forceRefresh,
    onPartial: onPartial,
    cancelToken: cancelToken,
  );

  Future<String> analyzeSentence(
    String text, {
    bool forceRefresh = false,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) => _aiCoordinator.analyzeSentence(
    text,
    forceRefresh: forceRefresh,
    onPartial: onPartial,
    cancelToken: cancelToken,
  );

  Future<String?> getCachedTranslation(String text) =>
      _aiCoordinator.getCachedTranslation(text);

  Future<String?> getCachedSentenceAnalysis(String text) =>
      _aiCoordinator.getCachedSentenceAnalysis(text);

  Future<ParagraphStudyReport?> getCachedParagraphStudy(String paragraph) =>
      _aiCoordinator.getCachedParagraphStudy(paragraph);

  Future<Map<String, ParagraphStudyReport>> getCachedParagraphStudiesBatch(
    Iterable<String> paragraphs,
  ) => _aiCoordinator.getCachedParagraphStudiesBatch(paragraphs);

  Future<ParagraphStudyReport> analyzeParagraph(
    String paragraph, {
    String? articleTitle,
    String? previousContext,
    bool forceRefresh = false,
    AiCancelToken? cancelToken,
  }) => _aiCoordinator.analyzeParagraph(
    paragraph,
    articleTitle: articleTitle,
    previousContext: previousContext,
    forceRefresh: forceRefresh,
    cancelToken: cancelToken,
  );

  Future<String> askAboutParagraph({
    required String paragraph,
    required String question,
    String? articleTitle,
    String? previousContext,
    List<({String question, String answer})> history = const [],
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) => _aiCoordinator.askAboutParagraph(
    paragraph: paragraph,
    question: question,
    articleTitle: articleTitle,
    previousContext: previousContext,
    history: history,
    onPartial: onPartial,
    cancelToken: cancelToken,
  );

  Future<Map<String, String>> getCachedTranslationsBatch(
    Iterable<String> texts,
  ) => _aiCoordinator.getCachedTranslationsBatch(texts);

  Future<Map<String, String>> getCachedSentenceAnalysesBatch(
    Iterable<String> texts,
  ) => _aiCoordinator.getCachedSentenceAnalysesBatch(texts);

  @override
  Future<void> loadCachedArticleTranslations(ReadingArticle article) =>
      _aiCoordinator.loadCachedArticleTranslations(article);

  Future<void> translateParagraph(
    int index,
    String text, {
    bool auto = false,
    bool forceRefresh = false,
  }) => _aiCoordinator.translateParagraph(
    index,
    text,
    auto: auto,
    forceRefresh: forceRefresh,
  );

  Future<String> explainWordInContext({
    required String word,
    required String sentence,
    bool forceRefresh = false,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) => _aiCoordinator.explainWordInContext(
    word: word,
    sentence: sentence,
    forceRefresh: forceRefresh,
    onPartial: onPartial,
    cancelToken: cancelToken,
  );

  Future<ReadingArticleGuide?> loadCachedArticleGuide(ReadingArticle article) =>
      _aiCoordinator.loadCachedArticleGuide(article);

  Future<ReadingArticleGuide> generateArticleGuide(
    ReadingArticle article, {
    bool forceRefresh = false,
  }) => _aiCoordinator.generateArticleGuide(
    article,
    forceRefresh: forceRefresh,
  );


  @override
  void _rebuildSavedWordIndex() {
    final previousLemmas = savedLemmaSet;
    final meanings = <String, SavedWordContext>{};
    for (final entry in savedWords) {
      meanings.putIfAbsent(
        normalizeReadingLemma(entry.word.lemma),
        () => entry.word,
      );
    }
    final nextLemmas = Set<String>.unmodifiable(meanings.keys);
    savedLemmaSet = nextLemmas;
    savedWordMeanings = Map<String, SavedWordContext>.unmodifiable(meanings);
    final changed = <String>{
      for (final lemma in previousLemmas)
        if (!nextLemmas.contains(lemma)) lemma,
      for (final lemma in nextLemmas)
        if (!previousLemmas.contains(lemma)) lemma,
    };
    if (changed.isNotEmpty) {
      _onSavedLemmasChanged?.call(changed);
    }
  }

  SavedWordContext? savedWordFor(String word) {
    for (final candidate in buildWordLookupCandidates(word)) {
      final saved = savedWordMeanings[normalizeReadingLemma(candidate)];
      if (saved != null) return saved;
    }
    return null;
  }

  /// 在当前打开文章的生词记录中查找匹配词条（用于区分跨文章收藏与当前文章语境义）。
  SavedWordContext? activeSavedWordFor(String word) {
    if (activeSavedWords.isEmpty) return null;
    final byLemma = <String, SavedWordContext>{};
    for (final item in activeSavedWords) {
      byLemma.putIfAbsent(normalizeReadingLemma(item.lemma), () => item);
    }
    for (final candidate in buildWordLookupCandidates(word)) {
      final saved = byLemma[normalizeReadingLemma(candidate)];
      if (saved != null) return saved;
    }
    return null;
  }

  /// 同步查询本地积累本（供 `WordLookupService.peekSync` 快速命中）。
  LocalWordEntry? lookupSavedWordByCandidatesSync(
    List<String> normalizedCandidates,
  ) {
    for (final candidate in normalizedCandidates) {
      final key = normalizeReadingLemma(candidate);
      if (key.isEmpty) continue;
      final saved = savedWordMeanings[key];
      if (saved != null) {
        return LocalWordEntry(
          id: saved.id,
          lemma: saved.lemma,
          definition: saved.definition,
          pronunciation: saved.pronunciation,
          partOfSpeech: canonicalPartOfSpeech(saved.definition),
          example: saved.sentence.trim().isEmpty ? null : saved.sentence,
          exampleTranslation: saved.sentenceTranslation,
        );
      }
    }
    return null;
  }

  /// 供精听、阅读、考研练习三处查词服务复用的本地积累本离线查询。
  Future<LocalWordEntry?> lookupSavedWordByCandidates(
    List<String> normalizedCandidates,
  ) async {
    return lookupSavedWordByCandidatesSync(normalizedCandidates);
  }

  /// 读取 SQLite 持久化在线查词缓存。
  Future<WordLookupResult?> getCachedWordLookup(
    List<String> normalizedCandidates,
  ) {
    return _repository.getCachedWordLookup(normalizedCandidates);
  }

  /// 写入 SQLite 持久化在线查词缓存。
  Future<void> cacheWordLookup(String normalizedKey, WordLookupResult result) {
    return _repository.cacheWordLookup(normalizedKey, result);
  }

  @override
  List<SavedWordEntry> _enrichSavedWords(
    List<({ArticleListItem? article, SavedWordContext word})> entries,
  ) {
    final occurrenceCounts = <String, int>{};
    for (final entry in entries) {
      final key = normalizeReadingLemma(entry.word.lemma);
      occurrenceCounts[key] = (occurrenceCounts[key] ?? 0) + 1;
    }
    return [
      for (final entry in entries)
        SavedWordEntry(
          article: entry.article,
          word: entry.word,
          occurrenceCount:
              occurrenceCounts[normalizeReadingLemma(entry.word.lemma)] ?? 1,
        ),
    ];
  }


  Future<void> toggleBookmark({
    required String articleId,
    required int paragraphIndex,
    required String paragraphText,
  }) async {
    final existing = activeAnnotations.where(
      (item) =>
          item.paragraphIndex == paragraphIndex &&
          item.kind == ReadingAnnotationKind.bookmark,
    );
    if (existing.isNotEmpty) {
      await _repository.deleteAnnotation(existing.first.id);
    } else {
      final now = DateTime.now();
      await _repository.upsertAnnotation(
        ReadingAnnotation(
          id: _repository.newId(),
          articleId: articleId,
          paragraphIndex: paragraphIndex,
          kind: ReadingAnnotationKind.bookmark,
          selectedText: paragraphText,
          createdAt: now,
          updatedAt: now,
        ),
      );
    }
    await _reloadActiveArticle();
  }

  Future<void> saveNote({
    required String articleId,
    required int paragraphIndex,
    required String paragraphText,
    required String note,
  }) async {
    final trimmed = note.trim();
    final existing = activeAnnotations.where(
      (item) =>
          item.paragraphIndex == paragraphIndex &&
          item.kind == ReadingAnnotationKind.note,
    );
    if (trimmed.isEmpty) {
      for (final item in existing) {
        await _repository.deleteAnnotation(item.id);
      }
    } else {
      final now = DateTime.now();
      final current = existing.firstOrNull;
      await _repository.upsertAnnotation(
        ReadingAnnotation(
          id: current?.id ?? _repository.newId(),
          articleId: articleId,
          paragraphIndex: paragraphIndex,
          kind: ReadingAnnotationKind.note,
          selectedText: paragraphText,
          note: trimmed,
          meaning: current?.meaning,
          startOffset: current?.startOffset,
          endOffset: current?.endOffset,
          createdAt: current?.createdAt ?? now,
          updatedAt: now,
        ),
      );
    }
    await _reloadActiveArticle();
  }

  /// 将 AI 追问解答等新内容追加到段落笔记末尾，避免覆盖用户原有笔记。
  Future<void> appendParagraphNote({
    required String articleId,
    required int paragraphIndex,
    required String paragraphText,
    required String content,
  }) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return;
    final existing = activeAnnotations
        .where(
          (item) =>
              item.articleId == articleId &&
              item.paragraphIndex == paragraphIndex &&
              item.kind == ReadingAnnotationKind.note,
        )
        .firstOrNull;
    final previous = existing?.note?.trim() ?? '';
    final merged = previous.isEmpty ? trimmed : '$previous\n\n$trimmed';
    await saveNote(
      articleId: articleId,
      paragraphIndex: paragraphIndex,
      paragraphText: paragraphText,
      note: merged,
    );
  }

  Future<void> deleteAnnotation(String id) async {
    await _repository.deleteAnnotation(id);
    await _reloadActiveArticle();
  }

  /// 撤销删除标注时恢复原始记录。
  Future<void> restoreAnnotation(ReadingAnnotation annotation) async {
    await _repository.upsertAnnotation(annotation);
    await _reloadActiveArticle();
  }

  Future<void> updateAnnotation({
    required String id,
    String? note,
    String? meaning,
    bool clearNote = false,
    bool clearMeaning = false,
  }) async {
    final current =
        activeAnnotations.where((item) => item.id == id).firstOrNull ??
        savedAnnotations
            .where((entry) => entry.annotation.id == id)
            .map((entry) => entry.annotation)
            .firstOrNull;
    if (current == null) return;
    final now = DateTime.now();
    await _repository.upsertAnnotation(
      ReadingAnnotation(
        id: current.id,
        articleId: current.articleId,
        paragraphIndex: current.paragraphIndex,
        kind: current.kind,
        selectedText: current.selectedText,
        note: clearNote ? null : (note ?? current.note),
        meaning: clearMeaning ? null : (meaning ?? current.meaning),
        startOffset: current.startOffset,
        endOffset: current.endOffset,
        createdAt: current.createdAt,
        updatedAt: now,
      ),
    );
    await _reloadActiveArticle();
  }

  ReadingAnnotation? savedPhraseFor(
    String articleId,
    int paragraphIndex,
    String text,
  ) {
    final trimmed = text.trim();
    return activeAnnotations
        .where(
          (item) =>
              item.articleId == articleId &&
              item.paragraphIndex == paragraphIndex &&
              item.kind == ReadingAnnotationKind.phrase &&
              item.selectedText == trimmed,
        )
        .firstOrNull;
  }

  Future<void> savePhrase({
    required String articleId,
    required int paragraphIndex,
    required String text,
    String? meaning,
    int? startOffset,
    int? endOffset,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final existing = savedPhraseFor(articleId, paragraphIndex, trimmed);
    if (existing != null) {
      if (meaning != null && meaning != existing.meaning) {
        await updateAnnotation(id: existing.id, meaning: meaning);
      }
      return;
    }
    final now = DateTime.now();
    await _repository.upsertAnnotation(
      ReadingAnnotation(
        id: _repository.newId(),
        articleId: articleId,
        paragraphIndex: paragraphIndex,
        kind: ReadingAnnotationKind.phrase,
        selectedText: trimmed,
        meaning: meaning,
        startOffset: startOffset,
        endOffset: endOffset,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await _reloadActiveArticle();
  }

  Future<SavedWordContext> saveLookupWord({
    required WordLookupResult result,
    required String sentence,
    required int paragraphIndex,
    String? contextMeaning,
    String? note,
  }) async {
    final article = activeArticle;
    if (article == null) throw StateError('请先打开一篇文章');
    final normalizedLemma = normalizeReadingLemma(result.lemma);
    if (normalizedLemma.isEmpty) throw ArgumentError('生词不能为空');
    final context = await _repository.upsertSavedWord(
      SavedWordContext(
        id: _repository.newId(),
        articleId: article.id,
        sourceType: SavedWordSourceType.reading,
        sourceId: article.id,
        sourceTitle: article.title,
        lemma: normalizedLemma,
        definition: result.definition,
        pronunciation: result.pronunciation,
        contextMeaning: contextMeaning,
        note: note,
        sentence: sentence,
        paragraphIndex: paragraphIndex,
        createdAt: DateTime.now(),
      ),
    );
    await _reloadActiveArticle();
    return context;
  }

  /// 从听力精听或考研练习页面收藏生词到统一积累本。
  Future<SavedWordContext> saveExternalWord({
    required SavedWordSourceType sourceType,
    required String sourceId,
    required String sourceTitle,
    required String lemma,
    required String definition,
    String? pronunciation,
    String? contextMeaning,
    required String sentence,
    String? sentenceTranslation,
    int paragraphIndex = 0,
    String? note,
  }) async {
    final normalizedLemma = normalizeReadingLemma(lemma);
    if (normalizedLemma.isEmpty) throw ArgumentError('生词不能为空');
    final saved = await _repository.upsertSavedWord(
      SavedWordContext(
        id: _repository.newId(),
        sourceType: sourceType,
        sourceId: sourceId,
        sourceTitle: sourceTitle,
        lemma: normalizedLemma,
        definition: definition,
        pronunciation: pronunciation,
        contextMeaning: contextMeaning,
        note: note,
        sentence: sentence,
        sentenceTranslation: sentenceTranslation,
        paragraphIndex: paragraphIndex,
        createdAt: DateTime.now(),
      ),
    );
    _markSyncDirty();
    await refreshSavedWords();
    return saved;
  }

  Future<void> updateSavedWordNote(String id, String? note) async {
    final normalized = note?.trim();
    await _repository.updateSavedWordNote(
      id,
      normalized == null || normalized.isEmpty ? null : normalized,
    );
    await _reloadActiveArticle();
  }

  Future<void> deleteSavedWord(String id) async {
    await _repository.deleteSavedWord(id);
    await _reloadActiveArticle();
  }

  /// 撤销删除生词时恢复原始记录。
  Future<void> restoreSavedWord(SavedWordContext word) async {
    await _repository.upsertSavedWord(word);
    await _reloadActiveArticle();
  }

  Future<void> updateSettings(ReadingSettings next) async {
    final enableBilingual = next.bilingualMode && !settings.bilingualMode;
    if (!next.bilingualMode) _aiCoordinator.clearQueue();
    settings = next;
    notifyListeners();
    await _repository.saveSettings(next);
    final article = activeArticle;
    if (enableBilingual && article != null) {
      await loadCachedArticleTranslations(article);
    }
  }

}
