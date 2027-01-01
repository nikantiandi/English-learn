// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../data/database.dart' as db;
import '../data/reading_repository.dart';
import '../domain/article_organization.dart';
import '../domain/article_source.dart';
import '../domain/article_difficulty.dart';
import '../domain/models.dart';
import '../domain/paragraph_study.dart';
import '../domain/reading_guide.dart';
import '../domain/text_utils.dart';
import '../services/article_fetch_service.dart';
import '../services/reading_ai_service.dart';
import 'reading_feed_coordinator.dart';
import 'reading_ai_coordinator.dart';
import '../services/reading_sample_service.dart';
import '../../domain/part_of_speech.dart';
import '../../models.dart' show DownloadSettings;
import '../../practice/services/practice_ai_service.dart';
import '../../services/local_source_history_store.dart';
import '../../services/word_lookup_service.dart';
import '../../source_identity.dart';

class ReadingController extends ChangeNotifier {
  ReadingController({
    required db.ReadingDatabase db,
    ArticleFetchService? articleFetchService,
    ReadingAiService? readingAiService,
    ReadingSampleService? sampleService,
    ReadingRepository? repository,
    Future<DownloadSettings> Function()? downloadSettingsLoader,
    Future<String> Function()? rawProxyUrlLoader,
    bool seedSampleArticles = false,
    Future<void> Function(int activeSeconds)? onReadingCheckIn,
    DateTime Function()? clock,
    Future<void> Function(String directory)? directoryOpener,
  }) : _db = db,
       _repository = repository ?? ReadingRepository(db),
       _sampleService = sampleService ?? ReadingSampleService(),
       _seedSampleArticles = seedSampleArticles,
       _onReadingCheckIn = onReadingCheckIn,
       _clock = clock ?? DateTime.now,
       _directoryOpener = directoryOpener ?? _openDirectoryWithPlatform {
    _feedCoordinator = ReadingFeedCoordinator(
      fetchService: articleFetchService ?? ArticleFetchService(),
      settingsLoader: downloadSettingsLoader,
      rawProxyUrlLoader: rawProxyUrlLoader,
      clock: _clock,
      notifyListeners: notifyListeners,
    );
    _aiCoordinator = ReadingAiCoordinator(
      repository: _repository,
      service: readingAiService,
      activeArticleId: () => activeArticle?.id,
      activeArticle: () => activeArticle,
      notifyListeners: notifyListeners,
      onAiCacheChanged: () {
        if (!_disposed) {
          unawaited(refreshAiCacheStats().catchError((Object _) {}));
        }
      },
    );
  }

  final db.ReadingDatabase _db;
  final ReadingSampleService _sampleService;
  final bool _seedSampleArticles;
  final Future<void> Function(int activeSeconds)? _onReadingCheckIn;
  final DateTime Function() _clock;
  final Future<void> Function(String directory) _directoryOpener;
  final ReadingRepository _repository;
  late final ReadingFeedCoordinator _feedCoordinator;
  late final ReadingAiCoordinator _aiCoordinator;

  bool loading = true;
  String? error;
  List<ArticleListItem> articles = const [];
  List<ArticleListItem> deletedArticles = const [];
  List<SavedWordEntry> savedWords = const [];
  List<SavedAnnotationEntry> savedAnnotations = const [];
  List<ReadingCustomFeed> customFeeds = const [];
  Set<String> savedLemmaSet = const {};
  Map<String, SavedWordContext> savedWordMeanings = const {};
  static const String _importedHistorySettingKey = 'imported_source_history';
  static const int _maxImportedHistoryEntries = 1000;
  List<LocalSourceHistoryEntry> importedSourceHistory = const [];
  Map<String, ArticleListItem> _articlesBySourceUrl = const {};

  ReadingArticle? activeArticle;
  int? initialParagraphIndex;
  ReadingProgress? activeProgress;
  List<ReadingAnnotation> activeAnnotations = const [];
  List<SavedWordContext> activeSavedWords = const [];
  Map<int, String> get activeTranslations => _aiCoordinator.translations;
  Map<int, String> get streamingTranslations =>
      _aiCoordinator.streamingTranslations;
  Set<int> get translationLoading => _aiCoordinator.translationLoading;
  Map<int, String> get translationErrors => _aiCoordinator.translationErrors;
  ReadingArticleGuide? get activeGuide => _aiCoordinator.guide;
  bool get guideLoading => _aiCoordinator.guideLoading;
  String? get guideError => _aiCoordinator.guideError;
  ReadingSettings settings = const ReadingSettings();
  int aiCacheEntries = 0;
  int aiCacheBytes = 0;
  ReadingDailyStats todayReadingStats = ReadingDailyStats(
    date: DateTime(
      DateTime.now().year,
      DateTime.now().month,
      DateTime.now().day,
    ),
  );
  List<ReadingDailyStats> readingTrend = const [];
  bool _readingCheckInNotified = false;
  bool _disposed = false;

  bool _isReadingCheckInSatisfied(ReadingDailyStats stats) =>
      stats.activeSeconds >= 600 || stats.articlesCompleted > 0;

  ArticleCategory get articleCategory => _feedCoordinator.category;
  set articleCategory(ArticleCategory value) =>
      _feedCoordinator.setCategory(value);
  ArticleSource? get activeArticleSource => _feedCoordinator.activeSource;
  FetchedFeed? get activeArticleFeed => _feedCoordinator.activeFeed;
  bool get articleFeedLoading => _feedCoordinator.loading;
  String? get articleFeedError => _feedCoordinator.error;
  static const articleFeedCacheTtl = ReadingFeedCoordinator.cacheTtl;

  List<ArticleSource> get visibleArticleSources =>
      _feedCoordinator.visibleSources;

  bool get hasActiveArticle => activeArticle != null;

  int? _pendingTabIndex;
  bool _pendingFlashcardReview = false;

  void requestTab(int index) {
    _pendingTabIndex = index;
    notifyListeners();
  }

  int? takePendingTabIndex() {
    final next = _pendingTabIndex;
    _pendingTabIndex = null;
    return next;
  }

  void requestFlashcardReview() {
    _pendingTabIndex = 3;
    _pendingFlashcardReview = true;
    notifyListeners();
  }

  bool takePendingFlashcardReview() {
    final pending = _pendingFlashcardReview;
    _pendingFlashcardReview = false;
    return pending;
  }

  @override
  void dispose() {
    _disposed = true;
    _feedCoordinator.dispose();
    _aiCoordinator.dispose();
    unawaited(_db.close());
    super.dispose();
  }

  Future<void> init() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      settings = await _repository.loadSettings();
      await _loadImportedSourceHistory();
      todayReadingStats = await _repository.getDailyStats(_clock());
      readingTrend = await _loadReadingTrend();
      _readingCheckInNotified = _isReadingCheckInSatisfied(todayReadingStats);
      final cacheStats = await _repository.getAiCacheStats();
      aiCacheEntries = cacheStats.entries;
      aiCacheBytes = cacheStats.bytes;
      await _repository.backfillArticleStats();
      final dbPath = _db.filePath;
      if (dbPath != null && dbPath.isNotEmpty) {
        await _repository.migrateLegacyVocabularySqlite(
          p.join(p.dirname(dbPath), 'vocabulary.sqlite'),
        );
      }
      await refresh();
      await _feedCoordinator.configureProxy();
      if (_seedSampleArticles &&
          articles.isEmpty &&
          await _repository.getSetting('samples_seeded') != 'true') {
        await importSampleArticles();
      }
    } catch (err, stack) {
      error = '阅读数据加载失败：$err';
      debugPrint('ReadingController.init: $err\n$stack');
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> refresh({
    bool loadArticles = true,
    bool loadSavedWords = true,
    bool loadSavedAnnotations = true,
    bool loadCustomFeeds = true,
  }) async {
    try {
      if (loadArticles) {
        articles = await _repository.listArticleSummaries();
        _rebuildArticleSourceIndex();
      }
      final articlesById = {for (final item in articles) item.article.id: item};
      if (loadSavedWords) {
        savedWords = _enrichSavedWords(
          await _repository.listAllSavedWords(articlesById: articlesById),
        );
      }
      if (loadSavedAnnotations) {
        savedAnnotations = await _repository.listAllAnnotations(
          articlesById: articlesById,
        );
      }
      if (loadCustomFeeds) {
        customFeeds = await _repository.listCustomFeeds();
      }
      if (loadSavedWords) _rebuildSavedWordIndex();
      error = null;
    } catch (err, stack) {
      error = '阅读数据读取失败：$err';
      debugPrint('ReadingController.refresh: $err\n$stack');
    }
    notifyListeners();
  }

  Future<void> refreshArticles() => refresh(
    loadSavedWords: false,
    loadSavedAnnotations: false,
    loadCustomFeeds: false,
  );

  Future<Set<String>> searchArticleIds(
    String query, {
    bool deletedOnly = false,
  }) => _repository.searchArticleIds(query, deletedOnly: deletedOnly);

  Future<void> refreshSavedWords() => refresh(
    loadArticles: false,
    loadSavedAnnotations: false,
    loadCustomFeeds: false,
  );

  Future<void> refreshCustomFeeds() => refresh(
    loadArticles: false,
    loadSavedWords: false,
    loadSavedAnnotations: false,
  );

  Future<List<ReadingDailyStats>> _loadReadingTrend() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return _repository.getDailyStatsRange(
      start: DateTime(today.year, today.month, today.day - 29),
      end: today,
    );
  }

  Future<void> refreshReadingTrend() async {
    readingTrend = await _loadReadingTrend();
    notifyListeners();
  }

  String? get dataDirectory {
    final file = _db.filePath;
    return file == null ? null : p.dirname(file);
  }

  Future<void> refreshAiCacheStats() async {
    final stats = await _repository.getAiCacheStats();
    if (_disposed) return;
    aiCacheEntries = stats.entries;
    aiCacheBytes = stats.bytes;
    notifyListeners();
  }

  Future<void> clearAiCache() async {
    await _repository.clearAiCache();
    await refreshAiCacheStats();
  }

  int _syncRevision = 0;
  int get syncRevision => _syncRevision;

  void _markSyncDirty() {
    _syncRevision++;
  }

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

  void Function(Set<String> changedLemmas)? _onSavedLemmasChanged;

  void attachSavedWordChangeListener(
    void Function(Set<String> changedLemmas)? listener,
  ) {
    _onSavedLemmasChanged = listener;
  }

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

  Future<FetchedFeed> discoverFeed(String url) =>
      _feedCoordinator.fetchFeed(url);

  void setArticleCategory(ArticleCategory category) =>
      _feedCoordinator.setCategory(category);

  Future<void> openArticleSource(
    ArticleSource source, {
    bool forceRefresh = false,
  }) => _feedCoordinator.openSource(source, forceRefresh: forceRefresh);

  void closeArticleSource() => _feedCoordinator.closeSource();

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

  void closeArticle() {
    _aiCoordinator.resetForArticle();
    activeArticle = null;
    initialParagraphIndex = null;
    activeProgress = null;
    activeAnnotations = const [];
    activeSavedWords = const [];
    notifyListeners();
  }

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

  Future<void> _reloadActiveArticle() async {
    _markSyncDirty();
    final article = activeArticle;
    if (article != null) {
      activeAnnotations = await _repository.listAnnotations(article.id);
      activeSavedWords = await _repository.listSavedWords(article.id);
    }
    await refresh(loadCustomFeeds: false);
  }
}

Future<void> _openDirectoryWithPlatform(String directory) async {
  final process = await Process.start(
    Platform.isWindows
        ? 'explorer'
        : Platform.isMacOS
        ? 'open'
        : 'xdg-open',
    [directory],
  );
  await process.exitCode;
}
