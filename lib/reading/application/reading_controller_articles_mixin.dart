part of 'reading_controller.dart';

mixin _ReadingControllerArticlesMixin on _ReadingControllerBase {
  Future<ReadingArticle> importText({
    required String content,
    String? title,
    ReadingSourceType sourceType = ReadingSourceType.paste,
    String? sourceName,
    String? author,
    DateTime? publishedAt,
    String? summary,
    String? siteName,
    ArticleDifficulty? difficulty,
    String? folder,
    List<String> tags = const [],
  }) async {
    final normalized = normalizeReadingText(content);
    if (normalized.isEmpty) {
      throw ArgumentError('文章内容不能为空');
    }
    if (normalized.length > 2 * 1024 * 1024) {
      throw ArgumentError('文章过大，请拆分后再导入');
    }
    final now = _clock();
    final metrics = assessArticleDifficulty(normalized);
    final article = ReadingArticle(
      id: _repository.newId(),
      title: inferArticleTitle(content: normalized, explicitTitle: title),
      content: normalized,
      sourceType: sourceType,
      sourceName: sourceName,
      author: author,
      publishedAt: publishedAt,
      summary:
          summary ??
          (normalized.length > 280
              ? '${normalized.substring(0, 277)}…'
              : normalized),
      siteName: siteName,
      wordCount: metrics.wordCount,
      difficulty: difficulty ?? metrics.difficulty,
      folder: folder,
      tags: List<String>.unmodifiable(tags),
      createdAt: now,
      updatedAt: now,
    );
    await _repository.insertArticle(article);
    await _recordImportedSource(
      sourceUrl: article.sourceName,
      title: article.title,
      processedAt: article.createdAt,
    );
    _markSyncDirty();
    await refreshArticles();
    return article;
  }

  Future<ReadingArticle> importOrOpenText({
    required String sourceKey,
    required String title,
    required String content,
    ReadingSourceType sourceType = ReadingSourceType.paste,
    String? siteName,
    String? folder,
    List<String> tags = const [],
  }) async {
    if (sourceKey.trim().isEmpty) throw ArgumentError('缺少来源标识');
    final existing = await _repository.findArticleBySourceName(sourceKey);
    if (existing != null) {
      await openArticle(existing.id);
      return existing;
    }
    final article = await importText(
      title: title,
      content: content,
      sourceType: sourceType,
      sourceName: sourceKey,
      siteName: siteName,
      folder: folder,
      tags: tags,
    );
    await openArticle(article.id);
    return article;
  }

  Future<ArticleImportPreview> previewContent({
    required String content,
    required String title,
    ReadingSourceType sourceType = ReadingSourceType.paste,
    String? sourceName,
    String? siteName,
    String? folder,
    List<String> tags = const [],
    List<String> warnings = const [],
  }) async {
    final normalized = normalizeReadingText(content);
    if (normalized.isEmpty) throw ArgumentError('文章内容不能为空');
    final metrics = assessArticleDifficulty(normalized);
    final duplicate = sourceName == null
        ? null
        : await _repository.findArticleBySourceName(sourceName);
    return ArticleImportPreview(
      title: title,
      content: normalized,
      sourceUrl: sourceName ?? title,
      wordCount: metrics.wordCount,
      difficulty: metrics.difficulty,
      warnings: warnings,
      siteName: siteName,
      duplicate: duplicate,
      sourceType: sourceType,
      sourceName: sourceName,
      folder: folder,
      tags: tags,
    );
  }

  Future<ArticleImportPreview> previewWebArticle(String url) async {
    final fetched = await _feedCoordinator.fetchArticle(url);
    return _buildImportPreview(fetched);
  }

  @override
  Future<ArticleImportPreview> previewFeedItem(FetchedFeedItem item) async {
    final fetched = await _feedCoordinator.fetchArticle(item.link);
    return _buildImportPreview(
      fetched,
      fallbackTitle: item.title,
      fallbackSummary: item.summary,
      fallbackAuthor: item.author,
      fallbackPublishedAt: tryParseFeedDate(item.publishedAt),
    );
  }

  Future<ArticleImportPreview> _buildImportPreview(
    FetchedArticle fetched, {
    String? fallbackTitle,
    String? fallbackSummary,
    String? fallbackAuthor,
    DateTime? fallbackPublishedAt,
  }) async {
    final metrics = assessArticleDifficulty(fetched.content);
    final duplicate = await _repository.findArticleBySourceName(
      fetched.sourceUrl,
    );
    return ArticleImportPreview(
      title: fetched.title.trim().isEmpty
          ? (fallbackTitle ?? '未命名文章')
          : fetched.title.trim(),
      content: fetched.content,
      sourceUrl: fetched.sourceUrl,
      wordCount: metrics.wordCount,
      difficulty: metrics.difficulty,
      warnings: fetched.warnings,
      listBased: fetched.listBased,
      author: fetched.author ?? fallbackAuthor,
      publishedAt: fetched.publishedAt ?? fallbackPublishedAt,
      summary: fetched.summary ?? fallbackSummary,
      siteName: fetched.siteName ?? Uri.tryParse(fetched.sourceUrl)?.host,
      duplicate: duplicate,
      sourceType: ReadingSourceType.web,
      sourceName: fetched.sourceUrl,
    );
  }

  Future<ReadingAiAvailability> checkAiAvailability() =>
      _aiCoordinator.checkAvailability();

  Future<ArticleOrganizationOutcome> organizeImportDetailed(
    ArticleImportPreview preview, {
    ArticleOrganizationMode? mode,
    bool manual = false,
    bool forceRefresh = false,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async {
    final plan = planImport(preview, settings);
    final resolvedMode =
        mode ??
        (manual
            ? defaultOrganizationMode(preview)
            : ArticleOrganizationMode.fragmented);
    if (plan == ImportPlan.overLimit ||
        (!manual && plan != ImportPlan.automatic)) {
      final words = countEnglishWords(preview.content);
      return ArticleOrganizationOutcome(
        content: preview.content,
        unchanged: true,
        mode: resolvedMode,
        validation: OrganizationValidationResult(
          status: OrganizationValidationStatus.passed,
          reasons: const [],
          addedNumbers: const {},
          removedNumbers: const {},
          inputWordCount: words,
          outputWordCount: words,
          retainedInputRatio: 1,
          retainedOutputRatio: 1,
        ),
      );
    }
    return _aiCoordinator.organizeArticleDetailed(
      preview.content,
      mode: resolvedMode,
      sourceType: preview.sourceType,
      manual: manual,
      forceRefresh: forceRefresh,
      onPartial: onPartial,
      cancelToken: cancelToken,
    );
  }

  Future<String> organizeImport(
    ArticleImportPreview preview, {
    ArticleOrganizationMode? mode,
    bool manual = false,
    bool forceRefresh = false,
  }) async {
    final outcome = await organizeImportDetailed(
      preview,
      mode: mode,
      manual: manual,
      forceRefresh: forceRefresh,
    );
    if (!manual && !outcome.validation.isPassed) {
      return preview.content;
    }
    return outcome.content;
  }

  @override
  Future<ReadingArticle> importPreview(
    ArticleImportPreview preview, {
    String? title,
    String? content,
  }) async {
    // 对话框传入的是最终选择，不得再次整理。无预览的直接导入也遵守同一预算。
    if (content == null) {
      try {
        content = await organizeImport(preview);
      } catch (_) {
        content = preview.content;
      }
    }
    return importText(
      title: title ?? preview.title,
      content: content,
      sourceType: preview.sourceType,
      sourceName:
          preview.sourceName ??
          (preview.sourceType == ReadingSourceType.web
              ? preview.sourceUrl
              : null),
      author: preview.author,
      publishedAt: preview.publishedAt,
      summary: preview.summary,
      siteName: preview.siteName,
      folder: preview.folder,
      tags: preview.tags,
    );
  }

  Future<ReadingArticle?> getArticleForEdit(String id) {
    return _repository.getArticle(id);
  }

  Future<void> updateArticle({
    required String id,
    required String title,
    required String content,
    String? folder,
    List<String> tags = const [],
  }) async {
    final current = await _repository.getArticle(id);
    if (current == null) throw StateError('文章不存在或已被删除');
    final normalized = normalizeReadingText(content);
    if (normalized.isEmpty) throw ArgumentError('文章正文不能为空');
    final now = DateTime.now();
    final updated = ReadingArticle(
      id: current.id,
      title: title.trim().isEmpty ? current.title : title.trim(),
      content: normalized,
      sourceType: current.sourceType,
      sourceName: current.sourceName,
      author: current.author,
      publishedAt: current.publishedAt,
      summary: normalized.length > 280
          ? '${normalized.substring(0, 277)}…'
          : normalized,
      siteName: current.siteName,
      wordCount: countEnglishWords(normalized),
      difficulty: assessArticleDifficulty(normalized).difficulty,
      folder: folder,
      tags: List<String>.unmodifiable(tags),
      createdAt: current.createdAt,
      updatedAt: now,
    );
    final contentChanged = normalized != current.content;
    await _repository.updateArticle(updated);
    if (activeArticle?.id == id) {
      if (contentChanged) {
        _aiCoordinator.resetForArticle();
      }
      activeArticle = updated;
      activeAnnotations = await _repository.listAnnotations(id);
      activeSavedWords = await _repository.listSavedWords(id);
      activeProgress = await _repository.getProgress(id);
    }
    _markSyncDirty();
    await refreshArticles();
  }

  Future<ReadingArticle> importWebArticle(String url) async {
    return importPreview(await previewWebArticle(url));
  }


  Future<ReadingArticle> importFeedItem(FetchedFeedItem item) async {
    return importPreview(await previewFeedItem(item));
  }

  Future<void> openArticle(String id, {int? paragraphIndex}) async {
    try {
      final article = await _repository.getArticle(id);
      if (article == null) throw StateError('文章不存在或已被删除');
      _aiCoordinator.resetForArticle();
      final progress = await _repository.getProgress(id);
      final annotations = await _repository.listAnnotations(id);
      final words = await _repository.listSavedWords(id);
      activeArticle = article;
      initialParagraphIndex = paragraphIndex;
      activeProgress = progress;
      activeAnnotations = annotations;
      activeSavedWords = words;
      error = null;
      notifyListeners();
      await Future.wait([
        loadCachedArticleTranslations(article),
        _aiCoordinator.loadCachedGuideIntoState(article),
      ]);
    } catch (err, stack) {
      error = '打开文章失败：$err';
      debugPrint('ReadingController.openArticle: $err\n$stack');
      notifyListeners();
      rethrow;
    }
  }

  @override
  void closeArticle() {
    _aiCoordinator.resetForArticle();
    activeArticle = null;
    initialParagraphIndex = null;
    activeProgress = null;
    activeAnnotations = const [];
    activeSavedWords = const [];
    notifyListeners();
  }

  @override
  Future<void> loadDeletedArticles() async {
    deletedArticles = await _repository.listDeletedArticles();
    notifyListeners();
  }

  Future<void> deleteArticle(String id) async {
    final existing = articles
        .where((item) => item.article.id == id)
        .firstOrNull;
    if (existing != null) {
      await _recordImportedSource(
        sourceUrl: existing.article.sourceName,
        title: existing.article.title,
        processedAt: existing.article.createdAt,
        onlyIfAbsent: true,
      );
    }
    await _repository.deleteArticle(id);
    if (activeArticle?.id == id) closeArticle();
    deletedArticles = await _repository.listDeletedArticles();
    _markSyncDirty();
    await refresh(loadCustomFeeds: false);
  }

  Future<void> restoreArticle(String id) async {
    await _repository.restoreArticle(id);
    _markSyncDirty();
    await Future.wait([refresh(loadCustomFeeds: false), loadDeletedArticles()]);
  }

  Future<void> permanentlyDeleteArticle(String id) async {
    final existing = [
      ...articles,
      ...deletedArticles,
    ].where((item) => item.article.id == id).firstOrNull;
    if (existing != null) {
      await _recordImportedSource(
        sourceUrl: existing.article.sourceName,
        title: existing.article.title,
        processedAt: existing.article.createdAt,
        onlyIfAbsent: true,
      );
    }
    await _repository.permanentlyDeleteArticle(id);
    await loadDeletedArticles();
  }

  Future<void> deleteArticles(Iterable<String> ids) async {
    final articleIds = ids.toSet().toList(growable: false);
    if (articleIds.isEmpty) return;
    for (final item in articles) {
      if (articleIds.contains(item.article.id)) {
        await _recordImportedSource(
          sourceUrl: item.article.sourceName,
          title: item.article.title,
          processedAt: item.article.createdAt,
          onlyIfAbsent: true,
        );
      }
    }
    await _repository.deleteArticles(articleIds);
    if (articleIds.contains(activeArticle?.id)) closeArticle();
    deletedArticles = await _repository.listDeletedArticles();
    _markSyncDirty();
    await refresh(loadCustomFeeds: false);
  }

  Future<void> restoreArticles(Iterable<String> ids) async {
    final articleIds = ids.toSet().toList(growable: false);
    if (articleIds.isEmpty) return;
    await _repository.restoreArticles(articleIds);
    _markSyncDirty();
    await Future.wait([refresh(loadCustomFeeds: false), loadDeletedArticles()]);
  }

  Future<void> organizeArticles(
    Iterable<String> ids, {
    String? folder,
    List<String>? tags,
    bool appendTags = false,
  }) async {
    final articleIds = ids.toSet().toList(growable: false);
    if (articleIds.isEmpty) return;
    await _repository.organizeArticles(
      articleIds,
      folder: folder,
      tags: tags,
      appendTags: appendTags,
    );
    await refreshArticles();
    if (articleIds.contains(activeArticle?.id)) {
      activeArticle = await _repository.getArticle(activeArticle!.id);
    }
  }

  Future<void> saveProgress({
    required String articleId,
    required int paragraphIndex,
    required double percent,
  }) async {
    final normalizedPercent = percent.clamp(0.0, 1.0).toDouble();
    final now = DateTime.now();
    final previous = activeArticle?.id == articleId
        ? activeProgress
        : articles
              .where((item) => item.article.id == articleId)
              .map((item) => item.progress)
              .firstOrNull;
    final progress = ReadingProgress(
      articleId: articleId,
      paragraphIndex: paragraphIndex,
      percent: normalizedPercent,
      updatedAt: now,
      completedAt:
          previous?.completedAt ?? (normalizedPercent >= 0.95 ? now : null),
    );
    await _repository.saveProgress(progress);
    if (activeArticle?.id == articleId) {
      activeProgress = progress;
    }
    final index = articles.indexWhere((item) => item.article.id == articleId);
    if (index >= 0) {
      final current = articles[index];
      final next = List<ArticleListItem>.from(articles);
      next[index] = ArticleListItem(
        article: current.article,
        progress: progress,
        annotationCount: current.annotationCount,
        savedWordCount: current.savedWordCount,
        contentPreview: current.contentPreview,
      );
      next.sort((a, b) => b.lastReadAt.compareTo(a.lastReadAt));
      articles = List<ArticleListItem>.unmodifiable(next);
    }
    _markSyncDirty();
    notifyListeners();
  }

}
