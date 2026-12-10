// ignore_for_file: prefer_initializing_formals

import '../../models.dart' show DownloadSettings, ProxyMode;
import '../domain/article_source.dart';
import '../services/article_fetch_service.dart';

/// 负责文章抓取、代理配置、订阅源状态与 15 分钟缓存。
class ReadingFeedCoordinator {
  ReadingFeedCoordinator({
    required ArticleFetchService fetchService,
    required Future<DownloadSettings> Function()? settingsLoader,
    required Future<String> Function()? rawProxyUrlLoader,
    required DateTime Function() clock,
    required void Function() notifyListeners,
  }) : _fetchService = fetchService,
       _settingsLoader = settingsLoader,
       _rawProxyUrlLoader = rawProxyUrlLoader,
       _clock = clock,
       _notifyListeners = notifyListeners;

  static const cacheTtl = Duration(minutes: 15);

  final ArticleFetchService _fetchService;
  final Future<DownloadSettings> Function()? _settingsLoader;
  final Future<String> Function()? _rawProxyUrlLoader;
  final DateTime Function() _clock;
  final void Function() _notifyListeners;
  final Map<String, ({FetchedFeed feed, DateTime cachedAt})> _cache = {};
  int _requestSeq = 0;
  bool _disposed = false;

  ArticleCategory category = ArticleCategory.all;
  ArticleSource? activeSource;
  FetchedFeed? activeFeed;
  bool loading = false;
  String? error;

  List<ArticleSource> get visibleSources => List<ArticleSource>.unmodifiable(
    curatedArticleSources.where(
      (source) =>
          category == ArticleCategory.all || source.category == category,
    ),
  );

  Future<void> configureProxy() async {
    final loader = _settingsLoader;
    if (loader == null) return;
    try {
      final settings = await loader();
      final rawProxyUrl = settings.proxyMode == ProxyMode.custom
          ? await (_rawProxyUrlLoader?.call() ??
                Future.value(settings.proxyUrl))
          : null;
      _fetchService.configureProxy(
        proxyUrl: rawProxyUrl,
        direct: settings.proxyMode == ProxyMode.none,
        bypassCnDirect: settings.bypassCnDirect,
      );
    } catch (_) {
      // 配置不可用时保持系统默认网络行为，不影响离线阅读。
    }
  }

  Future<FetchedArticle> fetchArticle(String url) async {
    await configureProxy();
    return _fetchService.fetchArticle(url);
  }

  Future<FetchedFeed> fetchFeed(String url) async {
    await configureProxy();
    return _fetchService.fetchFeed(url);
  }

  void setCategory(ArticleCategory next) {
    if (category == next) return;
    category = next;
    _notifyListeners();
  }

  Future<void> openSource(
    ArticleSource source, {
    bool forceRefresh = false,
  }) async {
    final seq = ++_requestSeq;
    final cachedEntry = _cache[source.feedUrl];
    final cached =
        cachedEntry != null &&
            _clock().difference(cachedEntry.cachedAt) < cacheTtl
        ? cachedEntry.feed
        : null;
    if (cachedEntry != null && cached == null) {
      _cache.remove(source.feedUrl);
    }
    final current = activeSource?.feedUrl == source.feedUrl ? activeFeed : null;
    activeSource = source;
    activeFeed = cached ?? current;
    error = null;
    if (!forceRefresh && cached != null) {
      loading = false;
      _notifyListeners();
      return;
    }

    loading = true;
    _notifyListeners();
    try {
      final feed = await fetchFeed(source.feedUrl);
      if (seq != _requestSeq || _disposed) return;
      _cache[source.feedUrl] = (feed: feed, cachedAt: _clock());
      activeFeed = feed;
      error = null;
    } catch (err) {
      if (seq != _requestSeq || _disposed) return;
      error = '读取文章失败：$err';
    } finally {
      if (seq == _requestSeq && !_disposed) {
        loading = false;
        _notifyListeners();
      }
    }
  }

  void closeSource() {
    _requestSeq++;
    activeSource = null;
    activeFeed = null;
    loading = false;
    error = null;
    _notifyListeners();
  }

  void clearCache() => _cache.clear();

  void dispose() {
    _disposed = true;
    _requestSeq++;
    _cache.clear();
  }
}
