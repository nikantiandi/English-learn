import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';

import '../source_identity.dart';
import 'podcast_catalog.dart';
import 'podcast_models.dart';
import 'podcast_service.dart';
import 'podcast_subscription_store.dart';

abstract class PreviewAudioPlayer {
  Stream<bool> get playingStream;
  Stream<Duration> get positionStream;
  Stream<Duration> get durationStream;
  Stream<bool> get bufferingStream;
  Stream<String> get errorStream;

  Future<void> open(String url, {String? httpProxy});
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> stop();
  Future<void> dispose();
}

abstract class AdjustablePreviewAudioPlayer implements PreviewAudioPlayer {
  Future<void> setRate(double rate);
  Future<void> setVolume(double volume);
}

class MediaKitPreviewAudioPlayer implements AdjustablePreviewAudioPlayer {
  MediaKitPreviewAudioPlayer() : _player = Player();

  final Player _player;

  @override
  Stream<bool> get playingStream => _player.stream.playing;

  @override
  Stream<Duration> get positionStream => _player.stream.position;

  @override
  Stream<Duration> get durationStream => _player.stream.duration;

  @override
  Stream<bool> get bufferingStream => _player.stream.buffering;

  @override
  Stream<String> get errorStream => _player.stream.error;

  @override
  Future<void> open(String url, {String? httpProxy}) async {
    final proxy = httpProxy?.trim() ?? '';
    try {
      final platform = _player.platform;
      if (platform is NativePlayer) {
        await platform.setProperty('http-proxy', proxy);
      }
    } catch (_) {
      // 忽略属性设置异常，退回直接打开流。
    }
    await _player.open(Media(url), play: true);
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> setRate(double rate) => _player.setRate(rate);

  @override
  Future<void> setVolume(double volume) => _player.setVolume(volume);

  @override
  Future<void> dispose() => _player.dispose();
}

class PodcastRefreshSummary {
  const PodcastRefreshSummary({
    required this.total,
    required this.succeeded,
    required this.failed,
    required this.newEpisodes,
  });

  final int total;
  final int succeeded;
  final int failed;
  final int newEpisodes;
}

class PodcastController extends ChangeNotifier {
  PodcastController({
    required this.service,
    PodcastSubscriptionStore? subscriptionStore,
    PreviewAudioPlayer Function()? playerFactory,
    this.previewProxyResolver,
  }) : _subscriptionStore = subscriptionStore ?? FilePodcastSubscriptionStore(),
       _playerFactory = playerFactory ?? MediaKitPreviewAudioPlayer.new;

  final PodcastService service;
  final PodcastSubscriptionStore _subscriptionStore;
  final PreviewAudioPlayer Function() _playerFactory;
  final Future<String?> Function(Uri targetUri)? previewProxyResolver;

  bool get hasPreviewProxyResolver => previewProxyResolver != null;

  PodcastCategory selectedCategory = PodcastCategory.all;
  String searchQuery = '';
  List<PodcastShow> searchResults = const [];
  List<PodcastEpisode> searchEpisodeResults = const [];
  List<String> searchTranslatedTerms = const [];
  bool searching = false;
  String? searchError;

  List<PodcastShow> subscriptions = const [];
  bool initialized = false;
  bool refreshingSubscriptions = false;
  PodcastRefreshSummary? lastRefreshSummary;
  final Map<String, Set<String>> _seenEpisodeGuids = {};
  final Map<String, List<PodcastEpisode>> _subscriptionFeeds = {};

  PodcastShow? activeShow;
  List<PodcastEpisode> activeEpisodes = const [];
  bool feedLoading = false;
  bool feedFromCache = false;
  String? feedError;

  PodcastEpisode? previewEpisode;
  bool previewPlaying = false;
  bool previewBuffering = false;
  double previewRate = 1.0;
  double previewVolume = 100.0;
  bool previewMuted = false;
  final ValueNotifier<Duration> previewPositionNotifier =
      ValueNotifier<Duration>(Duration.zero);
  Duration get previewPosition => previewPositionNotifier.value;
  set previewPosition(Duration value) => previewPositionNotifier.value = value;
  Duration previewDuration = Duration.zero;
  String? previewError;

  PreviewAudioPlayer? _player;
  final List<StreamSubscription<dynamic>> _playerSubs = [];
  int _feedRequestSeq = 0;
  int _searchRequestSeq = 0;
  int _previewSeq = 0;
  Future<void> _previewOpenChain = Future<void>.value();
  String? _previewProxy;
  final Map<String, String> _feedUrlAliases = {};
  bool _disposed = false;

  String _canonicalFeedKey(String feedUrl) {
    final normalized = normalizeSourceUrl(feedUrl);
    if (normalized.isEmpty) return '';
    return _feedUrlAliases[normalized] ?? normalized;
  }

  void _registerFeedAlias({
    required String requestedUrl,
    required String resolvedUrl,
  }) {
    final reqKey = normalizeSourceUrl(requestedUrl);
    final resKey = normalizeSourceUrl(resolvedUrl);
    if (reqKey.isEmpty || resKey.isEmpty || reqKey == resKey) return;
    final canonical = _feedUrlAliases[reqKey] ?? reqKey;
    _feedUrlAliases[resKey] = canonical;
  }

  bool get isSearchActive => searchQuery.trim().isNotEmpty;

  Future<void> init() async {
    if (initialized) return;
    await reloadUserData();
  }

  /// 重新从磁盘加载播客订阅与已见单集状态（用于全量备份恢复）。
  Future<void> reloadUserData() async {
    try {
      try {
        final loaded = await _subscriptionStore.load();
        final seen = await _subscriptionStore.loadSeenEpisodes();
        _seenEpisodeGuids
          ..clear()
          ..addAll(seen);
        _subscriptionFeeds.clear();
        subscriptions = List<PodcastShow>.unmodifiable([
          for (final sub in loaded)
            if (sub.artworkUrl.trim().isEmpty)
              sub.copyWith(artworkUrl: curatedArtworkForFeed(sub.feedUrl) ?? '')
            else
              sub,
        ]);
      } catch (_) {
        _seenEpisodeGuids.clear();
        _subscriptionFeeds.clear();
        subscriptions = const [];
        return;
      }

      try {
        final cachedFeeds = await service.fetchAllCachedFeeds();
        for (final subscription in subscriptions) {
          final key = _canonicalFeedKey(subscription.feedUrl);
          if (key.isEmpty) continue;
          try {
            final cached =
                cachedFeeds[key] ??
                await service.fetchCachedFeed(subscription.feedUrl);
            if (cached != null) {
              _registerFeedAlias(
                requestedUrl: subscription.feedUrl,
                resolvedUrl: cached.show.feedUrl,
              );
              _subscriptionFeeds[key] = cached.episodes;
            }
          } catch (_) {
            // 单条离线缓存读取失败不影响已订阅列表与其余节目。
          }
        }
      } catch (_) {
        // 缓存目录整体不可读时保留已加载的订阅列表与已见状态。
      }
    } finally {
      initialized = true;
      _notify();
    }
  }

  int newEpisodeCount(String feedUrl) {
    final key = _canonicalFeedKey(feedUrl);
    final episodes = _subscriptionFeeds[key] ?? const <PodcastEpisode>[];
    final seen = _seenEpisodeGuids[key] ?? const <String>{};
    return episodes.where((episode) => !seen.contains(episode.guid)).length;
  }

  /// 检查所有已订阅播客的最新单集，更新未读新单集计数。
  Future<int> refreshSubscriptions() async {
    if (refreshingSubscriptions || subscriptions.isEmpty) return 0;
    refreshingSubscriptions = true;
    _notify();
    final snapshot = List<PodcastShow>.from(subscriptions);
    const maxConcurrency = 3;
    var cursor = 0;
    var succeeded = 0;
    var failed = 0;
    Future<void> worker() async {
      while (!_disposed) {
        final index = cursor++;
        if (index >= snapshot.length) return;
        final show = snapshot[index];
        final key = _canonicalFeedKey(show.feedUrl);
        if (key.isEmpty) continue;
        try {
          final result = await service.fetchFeed(
            show.feedUrl,
            forceRefresh: true,
          );
          if (_disposed) return;
          _registerFeedAlias(
            requestedUrl: show.feedUrl,
            resolvedUrl: result.show.feedUrl,
          );
          _subscriptionFeeds[key] = result.episodes;
          if (!_seenEpisodeGuids.containsKey(key)) {
            // 首次拉取到单集列表时，若此前没有记录已见单集，默认不把历史全量标为未读。
            _seenEpisodeGuids[key] = <String>{
              for (final ep in result.episodes) ep.guid,
            };
          }
          if (result.fromCache) {
            failed++;
          } else {
            succeeded++;
          }
        } catch (_) {
          // 单个订阅源刷新失败不影响其它订阅继续检查。
          failed++;
        }
      }
    }

    try {
      await Future.wait([
        for (var i = 0; i < maxConcurrency; i++) worker(),
      ]);
      try {
        await _subscriptionStore.saveSeenEpisodes(_seenEpisodeGuids);
      } catch (_) {
        // 忽略已见状态落盘失败。
      }
      var totalNew = 0;
      for (final show in subscriptions) {
        totalNew += newEpisodeCount(show.feedUrl);
      }
      lastRefreshSummary = PodcastRefreshSummary(
        total: snapshot.length,
        succeeded: succeeded,
        failed: failed,
        newEpisodes: totalNew,
      );
      return totalNew;
    } finally {
      refreshingSubscriptions = false;
      _notify();
    }
  }

  Future<void> markFeedSeen(String feedUrl) async {
    final key = _canonicalFeedKey(feedUrl);
    if (key.isEmpty) return;
    final episodes = _subscriptionFeeds[key] ?? const <PodcastEpisode>[];
    if (episodes.isEmpty) return;
    final next = <String>{
      ...?_seenEpisodeGuids[key],
      for (final episode in episodes) episode.guid,
    };
    _seenEpisodeGuids[key] = next;
    _notify();
    try {
      await _subscriptionStore.saveSeenEpisodes(_seenEpisodeGuids);
    } catch (_) {
      // 已见状态保留在本次会话内。
    }
  }

  void setCategory(PodcastCategory category) {
    if (selectedCategory == category) return;
    selectedCategory = category;
    _notify();
  }

  bool isSubscribed(String feedUrl) {
    final key = _canonicalFeedKey(feedUrl);
    if (key.isEmpty) return false;
    return subscriptions.any((s) => _canonicalFeedKey(s.feedUrl) == key);
  }

  List<PodcastShow> get visibleShows {
    if (selectedCategory == PodcastCategory.subscribed) {
      return List<PodcastShow>.unmodifiable(subscriptions);
    }

    final merged = <PodcastShow>[...curatedPodcastShows];
    final seenFeeds = {
      for (final s in curatedPodcastShows)
        if (_canonicalFeedKey(s.feedUrl).isNotEmpty)
          _canonicalFeedKey(s.feedUrl),
    };
    for (final sub in subscriptions) {
      final key = _canonicalFeedKey(sub.feedUrl);
      if (key.isNotEmpty && !seenFeeds.contains(key)) {
        seenFeeds.add(key);
        merged.add(sub);
      }
    }

    if (selectedCategory == PodcastCategory.all) {
      return List<PodcastShow>.unmodifiable(merged);
    }
    return List<PodcastShow>.unmodifiable(
      merged.where((s) => s.category == selectedCategory),
    );
  }

  Future<void> toggleSubscription(PodcastShow show) async {
    final url = show.feedUrl.trim();
    if (url.isEmpty) return;
    final key = _canonicalFeedKey(url);
    if (key.isEmpty) return;
    final next = List<PodcastShow>.from(subscriptions);
    final idx = next.indexWhere((s) => _canonicalFeedKey(s.feedUrl) == key);
    if (idx >= 0) {
      next.removeAt(idx);
      _seenEpisodeGuids.remove(key);
    } else {
      next.insert(0, show);
      final cached = _subscriptionFeeds[key] ?? const <PodcastEpisode>[];
      if (cached.isNotEmpty) {
        _seenEpisodeGuids[key] = <String>{
          for (final episode in cached) episode.guid,
        };
      }
    }
    subscriptions = List<PodcastShow>.unmodifiable(next);
    _notify();
    try {
      await _subscriptionStore.save(subscriptions);
      await _subscriptionStore.saveSeenEpisodes(_seenEpisodeGuids);
    } catch (_) {
      // 落盘失败时保留本次会话内状态，不打断浏览。
    }
  }

  Future<void> search(String query) async {
    final trimmed = query.trim();
    searchQuery = trimmed;
    searchError = null;
    searchResults = const [];
    searchEpisodeResults = const [];
    searchTranslatedTerms = const [];
    final seq = ++_searchRequestSeq;
    if (trimmed.isEmpty) {
      searching = false;
      _notify();
      return;
    }

    searching = true;
    _notify();
    PodcastSearchResult? result;
    try {
      result = await service.searchCatalog(trimmed);
      if (seq != _searchRequestSeq || _disposed) return;
      searchResults = result.shows;
      searchEpisodeResults = result.episodes;
      searchTranslatedTerms = result.translatedTerms;
      searchError = null;
    } catch (error) {
      if (seq != _searchRequestSeq || _disposed) return;
      searchResults = const [];
      searchEpisodeResults = const [];
      searchTranslatedTerms = const [];
      searchError = '$error';
    } finally {
      if (seq == _searchRequestSeq && !_disposed) {
        searching = false;
        _notify();
      }
    }

    if (result != null &&
        !result.isEmpty &&
        seq == _searchRequestSeq &&
        !_disposed) {
      unawaited(_enrichSearch(seq, result));
    }
  }

  Future<void> _enrichSearch(int seq, PodcastSearchResult baseResult) async {
    try {
      final enriched = await service.enrichCatalog(baseResult);
      if (seq != _searchRequestSeq || _disposed) return;
      searchResults = enriched.shows.isEmpty
          ? baseResult.shows
          : enriched.shows;
      searchEpisodeResults = enriched.episodes.isEmpty
          ? baseResult.episodes
          : enriched.episodes;
      searchTranslatedTerms = enriched.translatedTerms.isEmpty
          ? baseResult.translatedTerms
          : enriched.translatedTerms;
      _notify();
    } catch (_) {
      // 简介与中文译名属于渐进增强；失败时保留已经展示的基础搜索结果。
    }
  }

  void clearSearch() {
    _searchRequestSeq++;
    searchQuery = '';
    searchResults = const [];
    searchEpisodeResults = const [];
    searchTranslatedTerms = const [];
    searching = false;
    searchError = null;
    _notify();
  }

  void _applyShowFeed(
    PodcastShow show,
    PodcastFeedResult result, {
    required bool fromCache,
    String? error,
  }) {
    final fetchedDesc = result.show.description.trim();
    final mergedDesc = !show.isCurated && fetchedDesc.isNotEmpty
        ? fetchedDesc
        : (show.description.isNotEmpty ? show.description : fetchedDesc);
    final requestedFeedUrl = show.feedUrl.trim();
    _registerFeedAlias(
      requestedUrl: requestedFeedUrl,
      resolvedUrl: result.show.feedUrl,
    );
    final canonicalFeedUrl = requestedFeedUrl.isNotEmpty
        ? requestedFeedUrl
        : result.show.feedUrl;
    final updatedShow = show.copyWith(
      title: show.title.isNotEmpty ? show.title : result.show.title,
      author: show.author.isNotEmpty ? show.author : result.show.author,
      artworkUrl: show.artworkUrl.isNotEmpty
          ? show.artworkUrl
          : result.show.artworkUrl,
      description: mergedDesc,
      feedUrl: canonicalFeedUrl,
    );
    activeShow = updatedShow;
    if (fetchedDesc.isNotEmpty && searchResults.isNotEmpty) {
      final targetFeed = _canonicalFeedKey(updatedShow.feedUrl);
      var changed = false;
      final nextResults = [
        for (final item in searchResults)
          if (_canonicalFeedKey(item.feedUrl) == targetFeed &&
              item.description.trim().isEmpty)
            (() {
              changed = true;
              return item.copyWith(description: fetchedDesc);
            })()
          else
            item,
      ];
      if (changed) {
        searchResults = List<PodcastShow>.unmodifiable(nextResults);
      }
    }
    activeEpisodes = result.episodes;
    feedFromCache = fromCache;
    feedError = error;
    final feedKey = _canonicalFeedKey(updatedShow.feedUrl);
    _subscriptionFeeds[feedKey] = result.episodes;
    if (isSubscribed(updatedShow.feedUrl)) {
      unawaited(markFeedSeen(updatedShow.feedUrl));
    }
  }

  /// 打开播客节目详情与单集列表，永不跳过详情页直接生成精听。
  /// 若本地已有缓存则立即渲染（Stale-While-Revalidate），过期时在后台静默刷新。
  Future<void> openShow(PodcastShow show, {bool forceRefresh = false}) async {
    final seq = ++_feedRequestSeq;
    final sameShow =
        activeShow != null &&
        _canonicalFeedKey(activeShow!.feedUrl) ==
            _canonicalFeedKey(show.feedUrl);
    activeShow = show;
    if (!forceRefresh && !sameShow) {
      activeEpisodes = const [];
      feedFromCache = false;
    }
    feedLoading = true;
    feedError = null;
    _notify();

    PodcastFeedResult? shownCache;
    if (!forceRefresh) {
      try {
        final cached = await service.fetchCachedFeed(show.feedUrl);
        if (seq != _feedRequestSeq || _disposed) return;
        if (cached != null) {
          shownCache = cached;
          _applyShowFeed(show, cached, fromCache: true);
          final fetchedAt = cached.fetchedAt;
          final isFresh =
              fetchedAt != null &&
              DateTime.now().difference(fetchedAt) < service.feedCacheTtl;
          if (isFresh) {
            feedLoading = false;
            _notify();
            return;
          }
          // 缓存已过期：先让用户看到旧列表，右上角刷新图标保持转圈并后台拉取最新数据。
          _notify();
        }
      } catch (_) {
        // 忽略缓存读取异常，直接回退网络请求。
      }
    }

    try {
      final result = await service.fetchFeed(
        show.feedUrl,
        forceRefresh: forceRefresh,
      );
      if (seq != _feedRequestSeq || _disposed) return;
      _applyShowFeed(
        show,
        result,
        fromCache: result.fromCache,
        error: (forceRefresh && result.fromCache)
            ? '无法连接网络获取最新单集，当前展示离线缓存。'
            : null,
      );
    } catch (error) {
      if (seq != _feedRequestSeq || _disposed) return;
      if (forceRefresh || shownCache != null) {
        if (forceRefresh) {
          feedError = '$error';
        }
      } else {
        final cached = await service.fetchCachedFeed(show.feedUrl);
        if (seq != _feedRequestSeq || _disposed) return;
        if (cached != null) {
          _applyShowFeed(show, cached, fromCache: true);
        } else {
          feedError = '$error';
        }
      }
    } finally {
      if (seq == _feedRequestSeq && !_disposed) {
        feedLoading = false;
        _notify();
      }
    }
  }

  /// 解析外部 RSS / Apple Podcasts / 单音频链接：
  /// 仅当输入为单个音频直链（kind == single_audio）时直接返回单集；播客订阅源一律进入详情与单集界面。
  Future<PodcastEpisode?> resolveExternalUrl(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return null;
    final feedSeq = ++_feedRequestSeq;
    final searchSeq = ++_searchRequestSeq;
    searching = true;
    searchError = null;
    _notify();

    try {
      final result = await service.fetchFeed(trimmed);
      if (feedSeq != _feedRequestSeq ||
          searchSeq != _searchRequestSeq ||
          _disposed) {
        return null;
      }
      if (result.isSingleAudio && result.episodes.length == 1) {
        return result.episodes.first;
      }
      if (isSubscribed(trimmed)) {
        _registerFeedAlias(
          requestedUrl: trimmed,
          resolvedUrl: result.show.feedUrl,
        );
      }
      final canonicalKey = _canonicalFeedKey(result.show.feedUrl);
      final existingSub = subscriptions
          .where((s) => _canonicalFeedKey(s.feedUrl) == canonicalKey)
          .firstOrNull;
      final resolvedShow = existingSub != null
          ? result.show.copyWith(feedUrl: existingSub.feedUrl)
          : result.show;
      activeShow = resolvedShow;
      activeEpisodes = result.episodes;
      feedFromCache = result.fromCache;
      feedLoading = false;
      feedError = null;
      final feedKey = _canonicalFeedKey(resolvedShow.feedUrl);
      _subscriptionFeeds[feedKey] = result.episodes;
      if (isSubscribed(resolvedShow.feedUrl)) {
        unawaited(markFeedSeen(resolvedShow.feedUrl));
      }
      return null;
    } catch (error) {
      if (feedSeq != _feedRequestSeq ||
          searchSeq != _searchRequestSeq ||
          _disposed) {
        return null;
      }
      searchError = '$error';
      return null;
    } finally {
      if (searchSeq == _searchRequestSeq && !_disposed) {
        searching = false;
        _notify();
      }
    }
  }

  void closeShow() {
    _feedRequestSeq++;
    activeShow = null;
    activeEpisodes = const [];
    feedLoading = false;
    feedFromCache = false;
    feedError = null;
    _notify();
  }

  bool _previewOpening = false;

  PreviewAudioPlayer _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    final created = _playerFactory();
    _player = created;
    _playerSubs.addAll([
      created.playingStream.listen((value) {
        if (previewEpisode == null || previewError != null || _previewOpening) {
          return;
        }
        previewPlaying = value;
        _notify();
      }),
      created.positionStream.listen((value) {
        if (previewEpisode == null || _disposed) return;
        previewPositionNotifier.value = value;
      }),
      created.durationStream.listen((value) {
        if (previewEpisode == null) return;
        previewDuration = value;
        _notify();
      }),
      created.bufferingStream.listen((value) {
        if (previewEpisode == null || previewError != null) return;
        previewBuffering = value;
        _notify();
      }),
      created.errorStream.listen((value) {
        if (value.trim().isEmpty || previewEpisode == null) return;
        previewError = '在线试听连接失败，可直接点「生成精听」下载到本地';
        previewPlaying = false;
        previewBuffering = false;
        _notify();
      }),
    ]);
    return created;
  }

  Future<void> _openPreview(PodcastEpisode episode, String? httpProxy) {
    final seq = ++_previewSeq;
    _previewProxy = httpProxy;
    previewEpisode = episode;
    previewPosition = Duration.zero;
    previewDuration = episode.duration;
    previewError = null;
    previewBuffering = true;
    previewPlaying = false;
    _previewOpening = true;
    _notify();

    final player = _ensurePlayer();
    final operation = _previewOpenChain.then((_) async {
      if (seq != _previewSeq || _disposed) return;
      String? effectiveProxy = httpProxy;
      if (effectiveProxy == null && previewProxyResolver != null) {
        final uri = Uri.tryParse(episode.audioUrl);
        if (uri != null) {
          try {
            effectiveProxy = await previewProxyResolver!(uri);
          } catch (_) {
            effectiveProxy = null;
          }
        }
      }
      if (seq != _previewSeq || _disposed) return;
      try {
        await player.open(episode.audioUrl, httpProxy: effectiveProxy);
        if (player is AdjustablePreviewAudioPlayer) {
          await player.setRate(previewRate);
          await player.setVolume(previewMuted ? 0.0 : previewVolume);
        }
        if (seq != _previewSeq || _disposed) {
          try {
            if (previewEpisode == null) {
              await player.stop();
            } else {
              await player.pause();
            }
          } catch (_) {
            // 过期请求只暂停旧流，不能停止已经切换的新试听。
          }
          return;
        }
        if (previewError == null) {
          previewPlaying = true;
        }
      } catch (_) {
        if (seq != _previewSeq || _disposed) return;
        previewError = '在线试听连接失败，可点左侧按钮重试，或直接生成精听';
        previewPlaying = false;
      } finally {
        if (seq == _previewSeq && !_disposed) {
          _previewOpening = false;
          previewBuffering = false;
          _notify();
        }
      }
    });
    _previewOpenChain = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> togglePreview(
    PodcastEpisode episode, {
    String? httpProxy,
  }) async {
    final current = previewEpisode;
    if (current != null &&
        current.audioUrl == episode.audioUrl &&
        current.guid == episode.guid) {
      final player = _player;
      if (player == null || previewBuffering) return;
      if (previewError != null) {
        await _openPreview(
          episode,
          httpProxy ?? (previewProxyResolver != null ? null : _previewProxy),
        );
        return;
      }
      if (previewPlaying) {
        await player.pause();
      } else {
        previewError = null;
        await player.play();
      }
      _notify();
      return;
    }

    await _openPreview(episode, httpProxy);
  }

  Future<void> retryPreview() async {
    final episode = previewEpisode;
    if (episode == null) return;
    await _openPreview(
      episode,
      previewProxyResolver != null ? null : _previewProxy,
    );
  }

  Future<void> seekPreview(Duration position) async {
    final player = _player;
    if (player == null || previewError != null || previewBuffering) return;
    final maxMs = previewDuration.inMilliseconds;
    final clampedMs = maxMs > 0
        ? position.inMilliseconds.clamp(0, maxMs)
        : (position.inMilliseconds < 0 ? 0 : position.inMilliseconds);
    final target = Duration(milliseconds: clampedMs);
    previewPositionNotifier.value = target;
    await player.seek(target);
  }

  Future<void> skipPreviewBy(Duration delta) {
    return seekPreview(previewPosition + delta);
  }

  Future<void> setPreviewRate(double rate) async {
    final clamped = rate.clamp(0.5, 2.0).toDouble();
    if ((previewRate - clamped).abs() < 0.001) return;
    previewRate = clamped;
    _notify();
    final player = _player;
    if (player is AdjustablePreviewAudioPlayer) {
      try {
        await player.setRate(clamped);
      } catch (_) {}
    }
  }

  Future<void> setPreviewVolume(double volume) async {
    final clamped = volume.clamp(0.0, 100.0).toDouble();
    previewVolume = clamped;
    previewMuted = clamped <= 0.1;
    _notify();
    final player = _player;
    if (player is AdjustablePreviewAudioPlayer) {
      try {
        await player.setVolume(clamped);
      } catch (_) {}
    }
  }

  Future<void> togglePreviewMute() async {
    previewMuted = !previewMuted;
    if (!previewMuted && previewVolume <= 0.1) {
      previewVolume = 80.0;
    }
    _notify();
    final player = _player;
    if (player is AdjustablePreviewAudioPlayer) {
      try {
        await player.setVolume(previewMuted ? 0.0 : previewVolume);
      } catch (_) {}
    }
  }

  Future<void> stopPreview() async {
    final hadActive =
        previewEpisode != null || previewPlaying || previewBuffering;
    _previewSeq++;
    _previewOpening = false;
    if (!hadActive) return;
    previewEpisode = null;
    previewPlaying = false;
    previewBuffering = false;
    previewPosition = Duration.zero;
    previewDuration = Duration.zero;
    previewError = null;
    _previewProxy = null;
    _notify();
    try {
      await _player?.stop();
    } catch (_) {
      // 忽略释放时的播放器停止异常。
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// 应用退出前同步结束仍在运行的播客探测子进程。
  void cancelActiveRequestsSync() {
    service.cancelActiveRequestsSync();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    service.cancelActiveRequestsSync();
    for (final sub in _playerSubs) {
      sub.cancel().ignore();
    }
    _playerSubs.clear();
    _player?.dispose().ignore();
    _player = null;
    previewPositionNotifier.dispose();
    super.dispose();
  }
}
