part of 'reading_controller.dart';

mixin _ReadingControllerFeedsAndSyncMixin on _ReadingControllerBase {
  Future<String> exportAllData() => _repository.exportAllData();

  Future<void> importAllData(String raw) async {
    await _repository.importAllData(raw);
    closeArticle();
    _feedCoordinator.clearCache();
    settings = await _repository.loadSettings();
    await _loadImportedSourceHistory();
    todayReadingStats = await _repository.getDailyStats(_clock());
    _readingCheckInNotified = _isReadingCheckInSatisfied(todayReadingStats);
    await Future.wait([
      refresh(),
      loadDeletedArticles(),
      refreshReadingTrend(),
      refreshAiCacheStats(),
    ]);
  }

  /// 非破坏性应用云端双向同步结果：事务内按 LWW 增量合并，不清空表也不关闭当前阅读中的文章。
  Future<({
    bool updated,
    int articleCount,
    int savedWordCount,
    Set<String> activeWordIds,
    Set<String> activeAnnotationIds,
  })> applySyncedRemote(Map<String, dynamic> normalizedRemote) async {
    final openId = activeArticle?.id;
    final res = await _repository.mergeSyncedRemote(normalizedRemote);
    if (!res.updated) return res;
    _feedCoordinator.clearCache();
    settings = await _repository.loadSettings();
    await _loadImportedSourceHistory();
    todayReadingStats = await _repository.getDailyStats(_clock());
    _readingCheckInNotified = _isReadingCheckInSatisfied(todayReadingStats);
    await Future.wait([
      refresh(),
      loadDeletedArticles(),
      refreshReadingTrend(),
      refreshAiCacheStats(),
    ]);
    if (openId != null && !_disposed) {
      final refreshed = await _repository.getArticle(openId);
      if (_disposed) return res;
      if (refreshed == null) {
        closeArticle();
      } else {
        activeArticle = refreshed;
        activeProgress = await _repository.getProgress(openId);
        activeAnnotations = await _repository.listAnnotations(openId);
        activeSavedWords = await _repository.listSavedWords(openId);
        if (!_disposed) {
          notifyListeners();
        }
      }
    }
    return res;
  }

  /// 非破坏性应用云端双向同步结果（全量快照回退路径）：不关闭当前阅读中的文章，原地刷新正文、标注与生词。
  Future<void> applySyncedData(String raw) async {
    final openId = activeArticle?.id;
    await _repository.importAllData(raw);
    _feedCoordinator.clearCache();
    settings = await _repository.loadSettings();
    await _loadImportedSourceHistory();
    todayReadingStats = await _repository.getDailyStats(_clock());
    _readingCheckInNotified = _isReadingCheckInSatisfied(todayReadingStats);
    await Future.wait([
      refresh(),
      loadDeletedArticles(),
      refreshReadingTrend(),
      refreshAiCacheStats(),
    ]);
    if (openId != null && !_disposed) {
      final refreshed = await _repository.getArticle(openId);
      if (_disposed) return;
      if (refreshed == null) {
        closeArticle();
      } else {
        activeArticle = refreshed;
        activeProgress = await _repository.getProgress(openId);
        activeAnnotations = await _repository.listAnnotations(openId);
        activeSavedWords = await _repository.listSavedWords(openId);
        if (!_disposed) {
          notifyListeners();
        }
      }
    }
  }

  Future<void> openDataDirectory() async {
    final directory = dataDirectory;
    if (directory == null) {
      throw StateError('当前数据库为内存模式，没有可打开的数据目录。');
    }
    await _directoryOpener(directory);
  }

  @override
  Future<int> importSampleArticles({bool force = false}) async {
    if (!force && articles.isNotEmpty) return 0;
    final samples = await _sampleService.loadSamples();
    var imported = 0;
    for (final sample in samples) {
      final existing = await _repository.findArticleBySourceName(
        'sample:${sample.id}',
      );
      if (existing != null) continue;
      final metrics = assessArticleDifficulty(sample.content);
      final now = DateTime.now();
      await _repository.insertArticle(
        ReadingArticle(
          id: _repository.newId(),
          title: sample.title,
          content: normalizeReadingText(sample.content),
          sourceType: ReadingSourceType.markdown,
          sourceName: 'sample:${sample.id}',
          summary: sample.content.length > 280
              ? '${sample.content.substring(0, 277)}…'
              : sample.content,
          siteName: '内置示范',
          wordCount: metrics.wordCount,
          difficulty: sample.difficulty,
          folder: sample.folder,
          tags: sample.tags,
          createdAt: now,
          updatedAt: now,
        ),
      );
      imported++;
    }
    await _repository.setSetting('samples_seeded', 'true');
    await refreshArticles();
    return imported;
  }

  Future<ReadingCustomFeed> saveCustomFeed({
    String? id,
    required String title,
    required String feedUrl,
    String? siteUrl,
    ArticleCategory category = ArticleCategory.society,
  }) async {
    final normalizedUrl = normalizeArticleUrl(feedUrl).toString();
    final now = DateTime.now();
    final existing = id == null
        ? customFeeds.where((feed) => feed.feedUrl == normalizedUrl).firstOrNull
        : customFeeds.where((feed) => feed.id == id).firstOrNull;
    final duplicateByUrl = customFeeds
        .where(
          (feed) =>
              feed.feedUrl == normalizedUrl && feed.id != (existing?.id ?? id),
        )
        .firstOrNull;
    if (duplicateByUrl != null) {
      throw ArgumentError('该订阅地址已存在（${duplicateByUrl.title}），请勿重复添加');
    }
    final feed = ReadingCustomFeed(
      id: existing?.id ?? id ?? _repository.newId(),
      title: title.trim().isEmpty
          ? Uri.parse(normalizedUrl).host
          : title.trim(),
      feedUrl: normalizedUrl,
      siteUrl: siteUrl?.trim().isNotEmpty == true
          ? siteUrl!.trim()
          : existing?.siteUrl,
      category: category,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );
    await _repository.upsertCustomFeed(feed);
    await refreshCustomFeeds();
    return feed;
  }

  Future<void> deleteCustomFeed(String id) async {
    await _repository.deleteCustomFeed(id);
    await refreshCustomFeeds();
  }

  Future<void> openCustomFeed(
    ReadingCustomFeed feed, {
    bool forceRefresh = false,
  }) {
    return openArticleSource(
      feed.toArticleSource(),
      forceRefresh: forceRefresh,
    );
  }

  Future<void> recordReadingActivity({
    required int activeSeconds,
    required int wordsRead,
    required int articlesCompleted,
  }) async {
    if (activeSeconds <= 0 && wordsRead <= 0 && articlesCompleted <= 0) return;
    final now = _clock();
    final today = DateTime(now.year, now.month, now.day);
    if (todayReadingStats.date != today) {
      todayReadingStats = await _repository.getDailyStats(now);
      _readingCheckInNotified = _isReadingCheckInSatisfied(todayReadingStats);
    }
    todayReadingStats = await _repository.addReadingActivity(
      date: now,
      activeSeconds: activeSeconds,
      wordsRead: wordsRead,
      articlesCompleted: articlesCompleted,
    );
    readingTrend = await _loadReadingTrend();
    notifyListeners();
    if (!_readingCheckInNotified &&
        _isReadingCheckInSatisfied(todayReadingStats)) {
      _readingCheckInNotified = true;
      try {
        await _onReadingCheckIn?.call(todayReadingStats.activeSeconds);
      } catch (err, stack) {
        debugPrint('ReadingController.recordReadingActivity: $err\n$stack');
      }
    }
  }


  @override
  void _rebuildArticleSourceIndex() {
    final bySource = <String, ArticleListItem>{};
    for (final item in articles) {
      final raw = item.article.sourceName;
      if (raw == null || raw.trim().isEmpty) continue;
      final normalized = normalizeSourceUrl(raw);
      if (normalized.isEmpty) continue;
      bySource.putIfAbsent(normalized, () => item);
    }
    _articlesBySourceUrl = Map<String, ArticleListItem>.unmodifiable(bySource);
  }

  @override
  Future<void> _loadImportedSourceHistory() async {
    try {
      final raw = await _repository.getSetting(_importedHistorySettingKey);
      if (raw == null || raw.trim().isEmpty) {
        importedSourceHistory = const [];
        return;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        importedSourceHistory = const [];
        return;
      }
      final entries = <LocalSourceHistoryEntry>[];
      for (final item in decoded) {
        final entry = LocalSourceHistoryEntry.fromJson(item);
        if (entry != null) entries.add(entry);
      }
      entries.sort((a, b) => b.processedAt.compareTo(a.processedAt));
      importedSourceHistory = List<LocalSourceHistoryEntry>.unmodifiable(
        entries.take(_maxImportedHistoryEntries),
      );
    } catch (_) {
      importedSourceHistory = const [];
    }
  }

  Future<void> _persistImportedSourceHistory() async {
    final encoded = jsonEncode(
      importedSourceHistory
          .take(_maxImportedHistoryEntries)
          .map((entry) => entry.toJson())
          .toList(growable: false),
    );
    await _repository.setSetting(_importedHistorySettingKey, encoded);
  }

  bool _isTrackableSourceUrl(String? raw) {
    if (raw == null) return false;
    final trimmed = raw.trim();
    return trimmed.startsWith('http://') || trimmed.startsWith('https://');
  }

  @override
  Future<void> _recordImportedSource({
    required String? sourceUrl,
    String title = '',
    DateTime? processedAt,
    bool onlyIfAbsent = false,
  }) async {
    if (!_isTrackableSourceUrl(sourceUrl)) return;
    final normalized = normalizeSourceUrl(sourceUrl!);
    if (normalized.isEmpty) return;
    if (onlyIfAbsent && findImportHistoryRecord(normalized) != null) return;
    importedSourceHistory = upsertLocalSourceHistory(
      importedSourceHistory,
      LocalSourceHistoryEntry(
        url: normalized,
        title: title,
        processedAt: processedAt ?? _clock(),
      ),
      maxEntries: _maxImportedHistoryEntries,
    );
    await _persistImportedSourceHistory();
  }

  /// 查找当前文章库中是否已存在指定链接导入的文章。
  ArticleListItem? findImportedArticle(String? sourceUrl) {
    if (sourceUrl == null || sourceUrl.trim().isEmpty) return null;
    final normalized = normalizeSourceUrl(sourceUrl);
    if (normalized.isEmpty) return null;
    return _articlesBySourceUrl[normalized];
  }

  /// 查找历史上是否曾从指定链接导入过文章（即便后续已删除）。
  LocalSourceHistoryEntry? findImportHistoryRecord(String? sourceUrl) {
    if (sourceUrl == null || sourceUrl.trim().isEmpty) return null;
    return findLocalSourceHistoryEntry(
      importedSourceHistory,
      sourceUrl: sourceUrl,
    );
  }

  /// 查找指定链接当前是否已导入，或曾经导入过。
  ({ArticleListItem? article, LocalSourceHistoryEntry? history})
  importStatusForUrl(String? sourceUrl) {
    return (
      article: findImportedArticle(sourceUrl),
      history: findImportHistoryRecord(sourceUrl),
    );
  }

  /// 补充记录发生重定向的订阅文章原始链接，确保发现页也能命中历史标记。
  Future<void> recordImportedSourceUrl(
    String? sourceUrl, {
    String title = '',
    DateTime? processedAt,
  }) async {
    await _recordImportedSource(
      sourceUrl: sourceUrl,
      title: title,
      processedAt: processedAt,
    );
    notifyListeners();
  }


  Future<FetchedFeed> discoverFeed(String url) =>
      _feedCoordinator.fetchFeed(url);

  void setArticleCategory(ArticleCategory category) =>
      _feedCoordinator.setCategory(category);

  @override
  Future<void> openArticleSource(
    ArticleSource source, {
    bool forceRefresh = false,
  }) => _feedCoordinator.openSource(source, forceRefresh: forceRefresh);

  void closeArticleSource() => _feedCoordinator.closeSource();

}
