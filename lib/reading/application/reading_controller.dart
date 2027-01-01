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


part 'reading_controller_feeds_and_sync_mixin.dart';
part 'reading_controller_articles_mixin.dart';
part 'reading_controller_study_mixin.dart';

const String _importedHistorySettingKey = 'imported_source_history';
const int _maxImportedHistoryEntries = 1000;

abstract class _ReadingControllerBase extends ChangeNotifier {
  _ReadingControllerBase({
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
      if (await _repository.getSetting('article_stats_backfilled_v1') !=
          'true') {
        await _repository.backfillArticleStats();
        await _repository.setSetting('article_stats_backfilled_v1', 'true');
      }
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

  void Function(Set<String> changedLemmas)? _onSavedLemmasChanged;

  void attachSavedWordChangeListener(
    void Function(Set<String> changedLemmas)? listener,
  ) {
    _onSavedLemmasChanged = listener;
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

  Future<int> importSampleArticles({bool force = false});
  Future<void> loadDeletedArticles();
  void closeArticle();
  void _rebuildArticleSourceIndex();
  void _rebuildSavedWordIndex();
  Future<void> _loadImportedSourceHistory();
  Future<void> _recordImportedSource({
    required String? sourceUrl,
    String title = '',
    DateTime? processedAt,
    bool onlyIfAbsent = false,
  });
  List<SavedWordEntry> _enrichSavedWords(
    List<({ArticleListItem? article, SavedWordContext word})> entries,
  );
  Future<void> openArticleSource(
    ArticleSource source, {
    bool forceRefresh = false,
  });
  Future<ArticleImportPreview> previewFeedItem(FetchedFeedItem item);
  Future<ReadingArticle> importPreview(
    ArticleImportPreview preview, {
    String? title,
    String? content,
  });
  Future<void> loadCachedArticleTranslations(ReadingArticle article);
}

class ReadingController extends _ReadingControllerBase
    with
        _ReadingControllerFeedsAndSyncMixin,
        _ReadingControllerArticlesMixin,
        _ReadingControllerStudyMixin {
  static const articleFeedCacheTtl = ReadingFeedCoordinator.cacheTtl;

  ReadingController({
    required super.db,
    super.articleFetchService,
    super.readingAiService,
    super.sampleService,
    super.repository,
    super.downloadSettingsLoader,
    super.rawProxyUrlLoader,
    super.seedSampleArticles,
    super.onReadingCheckIn,
    super.clock,
    super.directoryOpener,
  });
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
