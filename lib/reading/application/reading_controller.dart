// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../data/database.dart' as db;
import '../data/reading_repository.dart';
import '../domain/article_source.dart';
import '../domain/article_difficulty.dart';
import '../domain/models.dart';
import '../domain/reading_guide.dart';
import '../domain/text_utils.dart';
import '../services/article_fetch_service.dart';
import '../services/reading_ai_service.dart';
import '../services/reading_sample_service.dart';
import '../../models.dart' show DownloadSettings, ProxyMode;
import '../../services/word_lookup_service.dart';

class ReadingController extends ChangeNotifier {
  ReadingController({
    required db.ReadingDatabase db,
    ArticleFetchService? articleFetchService,
    ReadingAiService? readingAiService,
    ReadingSampleService? sampleService,
    Future<DownloadSettings> Function()? downloadSettingsLoader,
    Future<String> Function()? rawProxyUrlLoader,
    bool seedSampleArticles = false,
    Future<void> Function(int activeSeconds)? onReadingCheckIn,
    DateTime Function()? clock,
    Future<void> Function(String directory)? directoryOpener,
  }) : _db = db,
       _articleFetchService = articleFetchService ?? ArticleFetchService(),
       _readingAiService = readingAiService,
       _sampleService = sampleService ?? ReadingSampleService(),
       _downloadSettingsLoader = downloadSettingsLoader,
       _rawProxyUrlLoader = rawProxyUrlLoader,
       _seedSampleArticles = seedSampleArticles,
       _onReadingCheckIn = onReadingCheckIn,
       _clock = clock ?? DateTime.now,
       _directoryOpener = directoryOpener ?? _openDirectoryWithPlatform;

  final db.ReadingDatabase _db;
  final ArticleFetchService _articleFetchService;
  final ReadingAiService? _readingAiService;
  final ReadingSampleService _sampleService;
  final Future<DownloadSettings> Function()? _downloadSettingsLoader;
  final Future<String> Function()? _rawProxyUrlLoader;
  final bool _seedSampleArticles;
  final Future<void> Function(int activeSeconds)? _onReadingCheckIn;
  final DateTime Function() _clock;
  final Future<void> Function(String directory) _directoryOpener;
  late final ReadingRepository _repository = ReadingRepository(_db);

  bool loading = true;
  String? error;
  List<ArticleListItem> articles = const [];
  List<ArticleListItem> deletedArticles = const [];
  List<SavedWordEntry> savedWords = const [];
  List<SavedAnnotationEntry> savedAnnotations = const [];
  List<ReadingCustomFeed> customFeeds = const [];
  Set<String> savedLemmaSet = const {};
  Map<String, SavedWordContext> savedWordMeanings = const {};

  ReadingArticle? activeArticle;
  int? initialParagraphIndex;
  ReadingProgress? activeProgress;
  List<ReadingAnnotation> activeAnnotations = const [];
  List<SavedWordContext> activeSavedWords = const [];
  Map<int, String> activeTranslations = const {};
  Set<int> translationLoading = const {};
  Map<int, String> translationErrors = const {};
  ReadingArticleGuide? activeGuide;
  bool guideLoading = false;
  String? guideError;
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

  ArticleCategory articleCategory = ArticleCategory.all;
  ArticleSource? activeArticleSource;
  FetchedFeed? activeArticleFeed;
  bool articleFeedLoading = false;
  String? articleFeedError;
  static const articleFeedCacheTtl = Duration(minutes: 15);
  final Map<String, ({FetchedFeed feed, DateTime cachedAt})> _articleFeedCache =
      {};
  final Queue<_ParagraphTranslationTask> _pendingParagraphTranslations =
      Queue();
  int _activeParagraphTranslations = 0;
  int _paragraphTranslationGeneration = 0;
  int _articleFeedRequestSeq = 0;
  bool _disposed = false;

  List<ArticleSource> get visibleArticleSources =>
      List<ArticleSource>.unmodifiable(
        curatedArticleSources.where(
          (source) =>
              articleCategory == ArticleCategory.all ||
              source.category == articleCategory,
        ),
      );

  bool get hasActiveArticle => activeArticle != null;

  @override
  void dispose() {
    _disposed = true;
    _clearParagraphTranslationQueue();
    _articleFeedRequestSeq++;
    _readingAiService?.dispose();
    super.dispose();
  }

  Future<void> init() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      settings = await _repository.loadSettings();
      todayReadingStats = await _repository.getDailyStats(DateTime.now());
      readingTrend = await _loadReadingTrend();
      _readingCheckInNotified = todayReadingStats.activeSeconds >= 600;
      await _repository.backfillArticleStats();
      await refresh();
      await _configureProxy();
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

  Future<void> refresh() async {
    try {
      articles = await _repository.listArticleSummaries();
      final articlesById = {for (final item in articles) item.article.id: item};
      savedWords = _enrichSavedWords(
        await _repository.listAllSavedWords(articlesById: articlesById),
      );
      savedAnnotations = await _repository.listAllAnnotations(
        articlesById: articlesById,
      );
      customFeeds = await _repository.listCustomFeeds();
      _rebuildSavedWordIndex();
      error = null;
    } catch (err, stack) {
      error = '阅读数据读取失败：$err';
      debugPrint('ReadingController.refresh: $err\n$stack');
    }
    notifyListeners();
  }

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
    aiCacheEntries = stats.entries;
    aiCacheBytes = stats.bytes;
    notifyListeners();
  }

  Future<void> clearAiCache() async {
    await _repository.clearAiCache();
    await refreshAiCacheStats();
  }

  Future<String> exportAllData() => _repository.exportAllData();

  Future<void> importAllData(String raw) async {
    await _repository.importAllData(raw);
    closeArticle();
    _articleFeedCache.clear();
    settings = await _repository.loadSettings();
    todayReadingStats = await _repository.getDailyStats(_clock());
    await Future.wait([
      refresh(),
      refreshReadingTrend(),
      refreshAiCacheStats(),
    ]);
  }

  Future<void> openDataDirectory() async {
    final directory = dataDirectory;
    if (directory == null) {
      throw StateError('当前数据库为内存模式，没有可打开的数据目录。');
    }
    await _directoryOpener(directory);
  }

  Future<void> _configureProxy() async {
    final loader = _downloadSettingsLoader;
    if (loader == null) return;
    try {
      final settings = await loader();
      final rawProxyUrl = settings.proxyMode == ProxyMode.custom
          ? await (_rawProxyUrlLoader?.call() ??
                Future.value(settings.proxyUrl))
          : null;
      _articleFetchService.configureProxy(
        proxyUrl: rawProxyUrl,
        direct: settings.proxyMode == ProxyMode.none,
      );
    } catch (_) {
      // 配置不可用时保持系统默认网络行为，不影响离线阅读。
    }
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
    await refresh();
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
    await refresh();
    return feed;
  }

  Future<void> deleteCustomFeed(String id) async {
    await _repository.deleteCustomFeed(id);
    await refresh();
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
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    if (todayReadingStats.date != today) {
      todayReadingStats = await _repository.getDailyStats(now);
      _readingCheckInNotified = todayReadingStats.activeSeconds >= 600;
    }
    todayReadingStats = await _repository.addReadingActivity(
      date: now,
      activeSeconds: activeSeconds,
      wordsRead: wordsRead,
      articlesCompleted: articlesCompleted,
    );
    readingTrend = await _loadReadingTrend();
    notifyListeners();
    if (!_readingCheckInNotified && todayReadingStats.activeSeconds >= 600) {
      _readingCheckInNotified = true;
      try {
        await _onReadingCheckIn?.call(todayReadingStats.activeSeconds);
      } catch (err, stack) {
        debugPrint('ReadingController.recordReadingActivity: $err\n$stack');
      }
    }
  }

  Future<String> translateText(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) throw ArgumentError('没有可翻译的内容');
    final cached = await _repository.getCachedAi('translate', trimmed);
    if (cached != null) return cached;
    final service = _readingAiService;
    if (service == null) {
      throw StateError('请先在「设置 → 基础设置」配置 AI 模型');
    }
    final result = await service.translate(trimmed);
    await _repository.cacheAi('translate', trimmed, result);
    return result;
  }

  Future<String> analyzeSentence(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) throw ArgumentError('没有可分析的句子');
    final cached = await _repository.getCachedAi('analyze', trimmed);
    if (cached != null) return cached;
    final service = _readingAiService;
    if (service == null) {
      throw StateError('请先在「设置 → 基础设置」配置 AI 模型');
    }
    final result = await service.analyzeSentence(trimmed);
    await _repository.cacheAi('analyze', trimmed, result);
    return result;
  }

  Future<String?> getCachedTranslation(String text) {
    return _repository.getCachedAi('translate', text.trim());
  }

  Future<String?> getCachedSentenceAnalysis(String text) {
    return _repository.getCachedAi('analyze', text.trim());
  }

  Future<void> loadCachedArticleTranslations(ReadingArticle article) async {
    final paragraphs = splitReadingParagraphs(article.content);
    final cachedByText = await _repository.getCachedAiBatch(
      'translate',
      paragraphs,
    );
    final cached = <int, String>{
      for (var i = 0; i < paragraphs.length; i++)
        i: ?cachedByText[paragraphs[i]],
    };
    if (_disposed || activeArticle?.id != article.id) return;
    activeTranslations = Map.unmodifiable(cached);
    translationErrors = const {};
    notifyListeners();
  }

  Future<void> translateParagraph(
    int index,
    String text, {
    bool auto = false,
  }) async {
    final article = activeArticle;
    if (article == null || translationLoading.contains(index)) return;
    if (activeTranslations.containsKey(index)) return;
    if (auto) {
      final generation = _paragraphTranslationGeneration;
      final alreadyQueued = _pendingParagraphTranslations.any(
        (task) =>
            task.articleId == article.id &&
            task.index == index &&
            task.generation == generation,
      );
      if (alreadyQueued) return;
      _pendingParagraphTranslations.add(
        _ParagraphTranslationTask(
          articleId: article.id,
          index: index,
          text: text,
          generation: generation,
        ),
      );
      _drainParagraphTranslationQueue();
      return;
    }
    await _executeParagraphTranslation(
      articleId: article.id,
      index: index,
      text: text,
      generation: _paragraphTranslationGeneration,
    );
  }

  void _drainParagraphTranslationQueue() {
    while (!_disposed &&
        _activeParagraphTranslations < 2 &&
        _pendingParagraphTranslations.isNotEmpty) {
      final task = _pendingParagraphTranslations.removeFirst();
      if (task.generation != _paragraphTranslationGeneration ||
          activeArticle?.id != task.articleId) {
        continue;
      }
      _activeParagraphTranslations++;
      unawaited(_runQueuedParagraphTranslation(task));
    }
  }

  Future<void> _runQueuedParagraphTranslation(
    _ParagraphTranslationTask task,
  ) async {
    try {
      await _executeParagraphTranslation(
        articleId: task.articleId,
        index: task.index,
        text: task.text,
        generation: task.generation,
      );
    } finally {
      _activeParagraphTranslations--;
      _drainParagraphTranslationQueue();
    }
  }

  Future<void> _executeParagraphTranslation({
    required String articleId,
    required int index,
    required String text,
    required int generation,
  }) async {
    bool isCurrent() =>
        !_disposed &&
        generation == _paragraphTranslationGeneration &&
        activeArticle?.id == articleId;
    translationLoading = {...translationLoading, index};
    translationErrors = {...translationErrors}..remove(index);
    notifyListeners();
    try {
      final result = await translateText(text);
      if (!isCurrent()) return;
      activeTranslations = {...activeTranslations, index: result};
    } catch (error) {
      if (!isCurrent()) return;
      translationErrors = {...translationErrors, index: '$error'};
    } finally {
      if (isCurrent()) {
        translationLoading = {...translationLoading}..remove(index);
        notifyListeners();
      }
    }
  }

  void _clearParagraphTranslationQueue() {
    _paragraphTranslationGeneration++;
    _pendingParagraphTranslations.clear();
    translationLoading = const {};
  }

  Future<String> explainWordInContext({
    required String word,
    required String sentence,
  }) async {
    final normalizedWord = normalizeReadingLemma(word);
    final trimmedSentence = sentence.trim();
    if (normalizedWord.isEmpty || trimmedSentence.isEmpty) {
      throw ArgumentError('缺少单词或所在句子');
    }
    final cacheKey = '$normalizedWord|$trimmedSentence';
    final cached = await _repository.getCachedAi('context', cacheKey);
    if (cached != null) return cached;
    final service = _readingAiService;
    if (service == null) {
      throw StateError('请先在「设置 → 基础设置」配置 AI 模型');
    }
    final result = await service.explainWordInContext(
      word: normalizedWord,
      sentence: trimmedSentence,
    );
    await _repository.cacheAi('context', cacheKey, result);
    return result;
  }

  String _guideCacheKey(ReadingArticle article) =>
      '${article.id}|${article.updatedAt.toUtc().toIso8601String()}';

  Future<ReadingArticleGuide?> loadCachedArticleGuide(
    ReadingArticle article,
  ) async {
    final cached = await _repository.getCachedAi(
      'guide',
      _guideCacheKey(article),
    );
    if (cached == null) return null;
    try {
      final decoded = jsonDecode(cached);
      if (decoded is! Map<String, dynamic>) return null;
      return ReadingArticleGuide.fromJson(decoded);
    } on FormatException {
      return null;
    }
  }

  Future<void> _loadCachedGuideIntoState(ReadingArticle article) async {
    final cached = await loadCachedArticleGuide(article);
    if (_disposed || activeArticle?.id != article.id || cached == null) return;
    activeGuide = cached;
    guideError = null;
    notifyListeners();
  }

  Future<ReadingArticleGuide> generateArticleGuide(
    ReadingArticle article,
  ) async {
    if (activeArticle?.id == article.id && activeGuide != null) {
      return activeGuide!;
    }
    final cacheKey = _guideCacheKey(article);
    final cached = await loadCachedArticleGuide(article);
    if (cached != null) {
      if (!_disposed && activeArticle?.id == article.id) {
        activeGuide = cached;
        guideError = null;
        notifyListeners();
      }
      return cached;
    }
    final service = _readingAiService;
    if (service == null) {
      throw StateError('请先在「设置 → 基础设置」配置 AI 模型');
    }
    if (!_disposed && activeArticle?.id == article.id) {
      guideLoading = true;
      guideError = null;
      notifyListeners();
    }
    try {
      final guide = await service.generateArticleGuide(
        title: article.title,
        paragraphs: splitReadingParagraphs(article.content),
      );
      await _repository.cacheAi('guide', cacheKey, jsonEncode(guide.toJson()));
      if (!_disposed && activeArticle?.id == article.id) {
        activeGuide = guide;
        guideLoading = false;
        notifyListeners();
      }
      return guide;
    } catch (error) {
      if (!_disposed && activeArticle?.id == article.id) {
        guideError = '$error';
        guideLoading = false;
        notifyListeners();
      }
      rethrow;
    }
  }

  void _rebuildSavedWordIndex() {
    final meanings = <String, SavedWordContext>{};
    for (final entry in savedWords) {
      meanings.putIfAbsent(
        normalizeReadingLemma(entry.word.lemma),
        () => entry.word,
      );
    }
    savedLemmaSet = Set<String>.unmodifiable(meanings.keys);
    savedWordMeanings = Map<String, SavedWordContext>.unmodifiable(meanings);
  }

  SavedWordContext? savedWordFor(String word) {
    for (final candidate in buildWordLookupCandidates(word)) {
      final saved = savedWordMeanings[normalizeReadingLemma(candidate)];
      if (saved != null) return saved;
    }
    return null;
  }

  List<SavedWordEntry> _enrichSavedWords(
    List<({ArticleListItem article, SavedWordContext word})> entries,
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
    final now = DateTime.now();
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
    await refresh();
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
    await _configureProxy();
    final fetched = await _articleFetchService.fetchArticle(url);
    return _buildImportPreview(fetched);
  }

  Future<ArticleImportPreview> previewFeedItem(FetchedFeedItem item) async {
    await _configureProxy();
    final fetched = await _articleFetchService.fetchArticle(item.link);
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
      author: fetched.author ?? fallbackAuthor,
      publishedAt: fetched.publishedAt ?? fallbackPublishedAt,
      summary: fetched.summary ?? fallbackSummary,
      siteName: fetched.siteName ?? Uri.tryParse(fetched.sourceUrl)?.host,
      duplicate: duplicate,
      sourceType: ReadingSourceType.web,
      sourceName: fetched.sourceUrl,
    );
  }

  Future<ReadingArticle> importPreview(
    ArticleImportPreview preview, {
    String? title,
    String? content,
  }) {
    return importText(
      title: title ?? preview.title,
      content: content ?? preview.content,
      sourceType: preview.sourceType,
      sourceName: preview.sourceName ?? preview.sourceUrl,
      author: preview.author,
      publishedAt: preview.publishedAt,
      summary: preview.summary,
      siteName: preview.siteName,
      difficulty: preview.difficulty,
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
    await _repository.updateArticle(updated);
    if (activeArticle?.id == id) {
      _clearParagraphTranslationQueue();
      activeArticle = updated;
      activeTranslations = const {};
      translationLoading = const {};
      translationErrors = const {};
      activeGuide = null;
      activeAnnotations = await _repository.listAnnotations(id);
      activeSavedWords = await _repository.listSavedWords(id);
      activeProgress = await _repository.getProgress(id);
    }
    await refresh();
  }

  Future<ReadingArticle> importWebArticle(String url) async {
    return importPreview(await previewWebArticle(url));
  }

  Future<FetchedFeed> discoverFeed(String url) async {
    await _configureProxy();
    return _articleFetchService.fetchFeed(url);
  }

  void setArticleCategory(ArticleCategory category) {
    if (articleCategory == category) return;
    articleCategory = category;
    notifyListeners();
  }

  Future<void> openArticleSource(
    ArticleSource source, {
    bool forceRefresh = false,
  }) async {
    final seq = ++_articleFeedRequestSeq;
    final cachedEntry = _articleFeedCache[source.feedUrl];
    final cached =
        cachedEntry != null &&
            _clock().difference(cachedEntry.cachedAt) < articleFeedCacheTtl
        ? cachedEntry.feed
        : null;
    if (cachedEntry != null && cached == null) {
      _articleFeedCache.remove(source.feedUrl);
    }
    final current = activeArticleSource?.feedUrl == source.feedUrl
        ? activeArticleFeed
        : null;
    activeArticleSource = source;
    activeArticleFeed = cached ?? current;
    articleFeedError = null;
    if (!forceRefresh && cached != null) {
      articleFeedLoading = false;
      notifyListeners();
      return;
    }

    articleFeedLoading = true;
    notifyListeners();
    try {
      final feed = await discoverFeed(source.feedUrl);
      if (seq != _articleFeedRequestSeq || _disposed) return;
      _articleFeedCache[source.feedUrl] = (feed: feed, cachedAt: _clock());
      activeArticleFeed = feed;
      articleFeedError = null;
    } catch (error) {
      if (seq != _articleFeedRequestSeq || _disposed) return;
      articleFeedError = '读取文章失败：$error';
    } finally {
      if (seq == _articleFeedRequestSeq && !_disposed) {
        articleFeedLoading = false;
        notifyListeners();
      }
    }
  }

  void closeArticleSource() {
    _articleFeedRequestSeq++;
    activeArticleSource = null;
    activeArticleFeed = null;
    articleFeedLoading = false;
    articleFeedError = null;
    notifyListeners();
  }

  Future<ReadingArticle> importFeedItem(FetchedFeedItem item) async {
    return importPreview(await previewFeedItem(item));
  }

  Future<void> openArticle(String id, {int? paragraphIndex}) async {
    try {
      final article = await _repository.getArticle(id);
      if (article == null) throw StateError('文章不存在或已被删除');
      _clearParagraphTranslationQueue();
      final progress = await _repository.getProgress(id);
      final annotations = await _repository.listAnnotations(id);
      final words = await _repository.listSavedWords(id);
      activeArticle = article;
      initialParagraphIndex = paragraphIndex;
      activeProgress = progress;
      activeAnnotations = annotations;
      activeSavedWords = words;
      activeTranslations = const {};
      translationLoading = const {};
      translationErrors = const {};
      activeGuide = null;
      guideLoading = false;
      guideError = null;
      error = null;
      notifyListeners();
      await Future.wait([
        loadCachedArticleTranslations(article),
        _loadCachedGuideIntoState(article),
      ]);
    } catch (err, stack) {
      error = '打开文章失败：$err';
      debugPrint('ReadingController.openArticle: $err\n$stack');
      notifyListeners();
      rethrow;
    }
  }

  void closeArticle() {
    _clearParagraphTranslationQueue();
    activeArticle = null;
    initialParagraphIndex = null;
    activeProgress = null;
    activeAnnotations = const [];
    activeSavedWords = const [];
    activeTranslations = const {};
    translationLoading = const {};
    translationErrors = const {};
    activeGuide = null;
    guideLoading = false;
    guideError = null;
    notifyListeners();
  }

  Future<void> loadDeletedArticles() async {
    deletedArticles = await _repository.listDeletedArticles();
    notifyListeners();
  }

  Future<void> deleteArticle(String id) async {
    await _repository.deleteArticle(id);
    if (activeArticle?.id == id) closeArticle();
    deletedArticles = await _repository.listDeletedArticles();
    await refresh();
  }

  Future<void> restoreArticle(String id) async {
    await _repository.restoreArticle(id);
    await Future.wait([refresh(), loadDeletedArticles()]);
  }

  Future<void> permanentlyDeleteArticle(String id) async {
    await _repository.permanentlyDeleteArticle(id);
    await loadDeletedArticles();
  }

  Future<void> deleteArticles(Iterable<String> ids) async {
    final articleIds = ids.toSet().toList(growable: false);
    if (articleIds.isEmpty) return;
    await _repository.deleteArticles(articleIds);
    if (articleIds.contains(activeArticle?.id)) closeArticle();
    deletedArticles = await _repository.listDeletedArticles();
    await refresh();
  }

  Future<void> restoreArticles(Iterable<String> ids) async {
    final articleIds = ids.toSet().toList(growable: false);
    if (articleIds.isEmpty) return;
    await _repository.restoreArticles(articleIds);
    await Future.wait([refresh(), loadDeletedArticles()]);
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
    await refresh();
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
    final previous = activeArticle?.id == articleId ? activeProgress : null;
    final progress = ReadingProgress(
      articleId: articleId,
      paragraphIndex: paragraphIndex,
      percent: normalizedPercent,
      updatedAt: now,
      completedAt: normalizedPercent >= 0.95
          ? (previous?.completedAt ?? now)
          : null,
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
          color: current?.color,
          startOffset: current?.startOffset,
          endOffset: current?.endOffset,
          createdAt: current?.createdAt ?? now,
          updatedAt: now,
        ),
      );
    }
    await _reloadActiveArticle();
  }

  Future<void> deleteAnnotation(String id) async {
    await _repository.deleteAnnotation(id);
    await _reloadActiveArticle();
  }

  Future<void> updateAnnotation({
    required String id,
    String? note,
    String? meaning,
    String? color,
    bool clearNote = false,
    bool clearMeaning = false,
    bool clearColor = false,
  }) async {
    final current = activeAnnotations
        .where((item) => item.id == id)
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
        color: clearColor ? null : (color ?? current.color),
        startOffset: current.startOffset,
        endOffset: current.endOffset,
        createdAt: current.createdAt,
        updatedAt: now,
      ),
    );
    await _reloadActiveArticle();
  }

  Future<void> savePhrase({
    required String articleId,
    required int paragraphIndex,
    required String text,
    String? meaning,
    String? color,
    int? startOffset,
    int? endOffset,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final exists = activeAnnotations.any(
      (item) =>
          item.paragraphIndex == paragraphIndex &&
          item.kind == ReadingAnnotationKind.phrase &&
          item.selectedText == trimmed,
    );
    if (exists) return;
    final now = DateTime.now();
    await _repository.upsertAnnotation(
      ReadingAnnotation(
        id: _repository.newId(),
        articleId: articleId,
        paragraphIndex: paragraphIndex,
        kind: ReadingAnnotationKind.phrase,
        selectedText: trimmed,
        meaning: meaning,
        color: color,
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

  Future<void> updateSettings(ReadingSettings next) async {
    final enableBilingual = next.bilingualMode && !settings.bilingualMode;
    if (!next.bilingualMode) _clearParagraphTranslationQueue();
    settings = next;
    notifyListeners();
    await _repository.saveSettings(next);
    final article = activeArticle;
    if (enableBilingual && article != null) {
      await loadCachedArticleTranslations(article);
    }
  }

  Future<void> _reloadActiveArticle() async {
    final article = activeArticle;
    if (article == null) return;
    activeAnnotations = await _repository.listAnnotations(article.id);
    activeSavedWords = await _repository.listSavedWords(article.id);
    await refresh();
  }
}

class _ParagraphTranslationTask {
  const _ParagraphTranslationTask({
    required this.articleId,
    required this.index,
    required this.text,
    required this.generation,
  });

  final String articleId;
  final int index;
  final String text;
  final int generation;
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
