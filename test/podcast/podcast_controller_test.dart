import 'dart:async';

import 'package:bilisub_studio/podcast/podcast_controller.dart';
import 'package:bilisub_studio/podcast/podcast_models.dart';
import 'package:bilisub_studio/podcast/podcast_service.dart';
import 'package:bilisub_studio/podcast/podcast_subscription_store.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemorySubscriptionStore extends PodcastSubscriptionStore {
  List<PodcastShow> stored = const [];
  Map<String, Set<String>> seen = {};

  @override
  Future<List<PodcastShow>> load() async => stored;

  @override
  Future<void> save(List<PodcastShow> shows) async {
    stored = List<PodcastShow>.from(shows);
  }

  @override
  Future<Map<String, Set<String>>> loadSeenEpisodes() async => seen;

  @override
  Future<void> saveSeenEpisodes(Map<String, Set<String>> seenEpisodes) async {
    seen = {
      for (final entry in seenEpisodes.entries)
        entry.key: Set<String>.from(entry.value),
    };
  }
}

class _FakePodcastService extends PodcastService {
  Future<List<PodcastShow>> Function(String query)? onSearch;
  Future<PodcastSearchResult> Function(String query)? onSearchCatalog;
  Future<PodcastSearchResult> Function(PodcastSearchResult result)?
  onEnrichCatalog;
  Future<PodcastFeedResult> Function(String url, bool forceRefresh)? onFeed;
  Future<PodcastFeedResult?> Function(String url)? onCachedFeed;
  Future<Map<String, PodcastFeedResult>> Function()? onAllCachedFeeds;
  Future<ProbeEpisodesResult> Function(String url)? onList;

  @override
  Future<List<PodcastShow>> searchPodcasts(String query) {
    return onSearch?.call(query) ?? Future.value(const []);
  }

  @override
  Future<PodcastSearchResult> searchCatalog(String query) async {
    if (onSearchCatalog != null) return onSearchCatalog!(query);
    final shows = await searchPodcasts(query);
    return PodcastSearchResult(shows: shows);
  }

  @override
  Future<PodcastSearchResult> enrichCatalog(PodcastSearchResult result) {
    return onEnrichCatalog?.call(result) ?? Future.value(result);
  }

  @override
  Future<PodcastFeedResult> fetchFeed(String url, {bool forceRefresh = false}) {
    return onFeed!(url, forceRefresh);
  }

  @override
  Future<PodcastFeedResult?> fetchCachedFeed(String url) {
    return onCachedFeed?.call(url) ?? Future.value(null);
  }

  @override
  Future<Map<String, PodcastFeedResult>> fetchAllCachedFeeds() {
    return onAllCachedFeeds?.call() ?? Future.value(const {});
  }

  @override
  Future<ProbeEpisodesResult> listEpisodes(String url) {
    return onList?.call(url) ??
        Future.value(
          const ProbeEpisodesResult(
            kind: 'single',
            title: '',
            defaultIndex: 1,
            episodes: [],
          ),
        );
  }
}

class _FakePreviewPlayer implements PreviewAudioPlayer {
  final _playing = StreamController<bool>.broadcast();
  final _position = StreamController<Duration>.broadcast();
  final _duration = StreamController<Duration>.broadcast();
  final _buffering = StreamController<bool>.broadcast();
  final _error = StreamController<String>.broadcast();

  String? openedUrl;
  String? openedProxy;
  bool isPlaying = false;
  bool stopped = false;
  int stopCount = 0;
  Duration lastSeek = Duration.zero;
  Completer<void>? openGate;
  final List<Completer<void>> openGates = [];
  int openCount = 0;
  bool failNextOpen = false;

  @override
  Stream<bool> get playingStream => _playing.stream;

  @override
  Stream<Duration> get positionStream => _position.stream;

  @override
  Stream<Duration> get durationStream => _duration.stream;

  @override
  Stream<bool> get bufferingStream => _buffering.stream;

  @override
  Stream<String> get errorStream => _error.stream;

  void emitError(String message) => _error.add(message);

  @override
  Future<void> open(String url, {String? httpProxy}) async {
    openCount++;
    openedUrl = url;
    openedProxy = httpProxy;
    if (failNextOpen) {
      failNextOpen = false;
      throw StateError('network');
    }
    if (openGates.isNotEmpty) {
      await openGates.removeAt(0).future;
    } else if (openGate != null) {
      await openGate!.future;
    }
    stopped = false;
    isPlaying = true;
    _playing.add(true);
    _duration.add(const Duration(minutes: 6));
  }

  @override
  Future<void> play() async {
    isPlaying = true;
    _playing.add(true);
  }

  @override
  Future<void> pause() async {
    isPlaying = false;
    _playing.add(false);
  }

  @override
  Future<void> seek(Duration position) async {
    lastSeek = position;
    _position.add(position);
  }

  @override
  Future<void> stop() async {
    stopCount++;
    stopped = true;
    isPlaying = false;
    _playing.add(false);
  }

  @override
  Future<void> dispose() async {
    await _playing.close();
    await _position.close();
    await _duration.close();
    await _buffering.close();
    await _error.close();
  }
}

PodcastEpisode _ep(String id, String title) => PodcastEpisode(
  index: 1,
  guid: id,
  title: title,
  audioUrl: 'https://cdn.example.com/$id.mp3',
  publishedAt: '2026-11-28',
  durationSeconds: 360,
  summary: 'desc',
  showTitle: 'Show',
  feedUrl: 'https://example.com/feed.rss',
);

void main() {
  test('分类筛选合并预置与自定义订阅并支持收藏持久化', () async {
    final store = _MemorySubscriptionStore();
    final controller = PodcastController(
      service: _FakePodcastService(),
      subscriptionStore: store,
      playerFactory: _FakePreviewPlayer.new,
    );
    addTearDown(controller.dispose);
    await controller.init();

    expect(controller.visibleShows, hasLength(13));

    const custom = PodcastShow(
      id: 'custom-show',
      title: 'Custom Show',
      author: 'Author',
      feedUrl: 'https://example.com/custom.rss',
      category: PodcastCategory.techCulture,
    );
    await controller.toggleSubscription(custom);
    expect(controller.isSubscribed(custom.feedUrl), isTrue);
    expect(store.stored, hasLength(1));

    controller.setCategory(PodcastCategory.subscribed);
    expect(controller.visibleShows.map((s) => s.feedUrl), [custom.feedUrl]);

    controller.setCategory(PodcastCategory.all);
    expect(controller.visibleShows, hasLength(14));
  });

  test('订阅根据缓存单集与已见记录展示新集角标', () async {
    const show = PodcastShow(
      id: 'cached-show',
      title: 'Cached Show',
      author: 'Host',
      feedUrl: 'https://example.com/cached.rss',
    );
    final store = _MemorySubscriptionStore()
      ..stored = const [show]
      ..seen = {
        'https://example.com/cached.rss': {'old'},
      };
    final service = _FakePodcastService()
      ..onCachedFeed = (_) async => PodcastFeedResult(
        kind: 'podcast',
        show: show,
        episodes: [_ep('old', 'Old Episode'), _ep('new', 'New Episode')],
        fromCache: true,
      );
    final controller = PodcastController(
      service: service,
      subscriptionStore: store,
      playerFactory: _FakePreviewPlayer.new,
    );
    addTearDown(controller.dispose);

    await controller.init();
    expect(controller.newEpisodeCount(show.feedUrl), 1);

    await controller.markFeedSeen(show.feedUrl);
    expect(controller.newEpisodeCount(show.feedUrl), 0);
    expect(store.seen[show.feedUrl], containsAll(['old', 'new']));
  });

  test('快速切换节目时丢弃过期响应，避免慢请求覆盖新节目', () async {
    final slowCompleter = Completer<PodcastFeedResult>();
    final service = _FakePodcastService()
      ..onFeed = (url, forceRefresh) {
        if (url == 'https://slow/feed.rss') return slowCompleter.future;
        return Future.value(
          PodcastFeedResult(
            kind: 'podcast',
            show: const PodcastShow(
              id: 'fast',
              title: 'Fast Show',
              author: 'B',
              feedUrl: 'https://fast/feed.rss',
            ),
            episodes: [_ep('fast-1', 'Fast Episode')],
          ),
        );
      };

    final controller = PodcastController(
      service: service,
      subscriptionStore: _MemorySubscriptionStore(),
      playerFactory: _FakePreviewPlayer.new,
    );
    addTearDown(controller.dispose);

    const showA = PodcastShow(
      id: 'slow',
      title: 'Slow Show',
      author: 'A',
      feedUrl: 'https://slow/feed.rss',
    );
    const showB = PodcastShow(
      id: 'fast',
      title: 'Fast Show',
      author: 'B',
      feedUrl: 'https://fast/feed.rss',
    );

    final fA = controller.openShow(showA);
    final fB = controller.openShow(showB);
    await fB;
    slowCompleter.complete(
      PodcastFeedResult(
        kind: 'podcast',
        show: showA,
        episodes: [_ep('slow-1', 'Slow Episode')],
      ),
    );
    await fA;

    expect(controller.activeShow?.feedUrl, 'https://fast/feed.rss');
    expect(controller.activeEpisodes.single.title, 'Fast Episode');
  });

  test('resolveExternalUrl 单集直接返回不打开选集，多集打开单集列表', () async {
    final service = _FakePodcastService()
      ..onFeed = (url, _) async {
        if (url.contains('single')) {
          return PodcastFeedResult(
            kind: 'single_audio',
            show: const PodcastShow(
              id: 's',
              title: 'Single',
              author: '',
              feedUrl: '',
            ),
            episodes: [_ep('single-1', 'Only Episode')],
          );
        }
        return PodcastFeedResult(
          kind: 'podcast',
          show: const PodcastShow(
            id: 'multi',
            title: 'Multi Show',
            author: 'Host',
            feedUrl: 'https://example.com/multi.rss',
          ),
          episodes: [_ep('m1', 'Ep 1'), _ep('m2', 'Ep 2')],
        );
      };

    final controller = PodcastController(
      service: service,
      subscriptionStore: _MemorySubscriptionStore(),
      playerFactory: _FakePreviewPlayer.new,
    );
    addTearDown(controller.dispose);

    final directEp = await controller.resolveExternalUrl(
      'https://cdn.example.com/single.mp3',
    );
    expect(directEp?.title, 'Only Episode');
    expect(controller.activeShow, isNull);

    final multiEp = await controller.resolveExternalUrl(
      'https://example.com/multi.rss',
    );
    expect(multiEp, isNull);
    expect(controller.activeShow?.title, 'Multi Show');
    expect(controller.activeEpisodes, hasLength(2));
  });

  test('在线试听播放、暂停、停止及错误提示不阻断主流程', () async {
    final fakePlayer = _FakePreviewPlayer();
    final controller = PodcastController(
      service: _FakePodcastService(),
      subscriptionStore: _MemorySubscriptionStore(),
      playerFactory: () => fakePlayer,
    );
    addTearDown(controller.dispose);

    final ep = _ep('ep1', 'Preview Ep');
    await controller.togglePreview(ep, httpProxy: 'http://127.0.0.1:7890');
    await Future<void>.delayed(Duration.zero);

    expect(controller.previewEpisode?.guid, 'ep1');
    expect(fakePlayer.openedProxy, 'http://127.0.0.1:7890');
    expect(controller.previewPlaying, isTrue);

    await controller.togglePreview(ep);
    await Future<void>.delayed(Duration.zero);
    expect(controller.previewPlaying, isFalse);

    fakePlayer.emitError('network timeout');
    await Future<void>.delayed(Duration.zero);
    expect(controller.previewError, contains('试听'));

    await controller.stopPreview();
    expect(controller.previewEpisode, isNull);
    expect(fakePlayer.stopped, isTrue);
  });

  test('togglePreview 尚在 open 时调用 stopPreview，后续延迟完成必须立即停止且不泄漏播放', () async {
    final gate = Completer<void>();
    final fakePlayer = _FakePreviewPlayer()..openGate = gate;
    final controller = PodcastController(
      service: _FakePodcastService(),
      subscriptionStore: _MemorySubscriptionStore(),
      playerFactory: () => fakePlayer,
    );
    addTearDown(controller.dispose);

    final openFuture = controller.togglePreview(_ep('slow-ep', 'Slow Stream'));
    await Future<void>.delayed(Duration.zero);
    await controller.stopPreview();
    expect(controller.previewEpisode, isNull);

    gate.complete();
    await openFuture;
    await Future<void>.delayed(Duration.zero);

    expect(controller.previewEpisode, isNull);
    expect(controller.previewPlaying, isFalse);
    expect(fakePlayer.stopped, isTrue);
    expect(fakePlayer.stopCount, greaterThanOrEqualTo(2));
  });

  test('试听失败后 retryPreview 会重新打开流并恢复播放', () async {
    final fakePlayer = _FakePreviewPlayer()..failNextOpen = true;
    final controller = PodcastController(
      service: _FakePodcastService(),
      subscriptionStore: _MemorySubscriptionStore(),
      playerFactory: () => fakePlayer,
    );
    addTearDown(controller.dispose);

    final ep = _ep('retry-ep', 'Retry Stream');
    await controller.togglePreview(ep);
    expect(controller.previewError, contains('重试'));
    expect(fakePlayer.openCount, 1);

    await controller.retryPreview();
    expect(fakePlayer.openCount, 2);
    expect(controller.previewError, isNull);
    expect(controller.previewPlaying, isTrue);
  });

  test('快速切换试听时过期 open 只暂停旧流，不停止新试听', () async {
    final gateA = Completer<void>();
    final gateB = Completer<void>();
    final fakePlayer = _FakePreviewPlayer()..openGates.addAll([gateA, gateB]);
    final controller = PodcastController(
      service: _FakePodcastService(),
      subscriptionStore: _MemorySubscriptionStore(),
      playerFactory: () => fakePlayer,
    );
    addTearDown(controller.dispose);

    final epA = _ep('race-a', 'Race A');
    final epB = _ep('race-b', 'Race B');
    final futureA = controller.togglePreview(epA);
    await Future<void>.delayed(Duration.zero);
    final futureB = controller.togglePreview(epB);
    await Future<void>.delayed(Duration.zero);

    gateA.complete();
    await futureA;
    expect(controller.previewEpisode?.guid, 'race-b');
    expect(fakePlayer.stopped, isFalse);

    gateB.complete();
    await futureB;
    expect(fakePlayer.openedUrl, epB.audioUrl);
    expect(controller.previewPlaying, isTrue);
    expect(fakePlayer.stopCount, 0);
  });

  test('search 保存翻译后的英文关键词与相关英文单集并在 clearSearch 时重置', () async {
    final service = _FakePodcastService()
      ..onSearchCatalog = (query) async => PodcastSearchResult(
        translatedTerms: const ['vascular', 'blood vessel'],
        shows: const [
          PodcastShow(
            id: 'yale',
            title: 'Yale Vascular Review',
            author: 'Yale',
            feedUrl: 'https://example.com/yale.rss',
          ),
        ],
        episodes: [_ep('ep-v1', 'Blueberries and Vascular Health')],
      );

    final controller = PodcastController(
      service: service,
      subscriptionStore: _MemorySubscriptionStore(),
      playerFactory: _FakePreviewPlayer.new,
    );
    addTearDown(controller.dispose);

    await controller.search('血管');
    expect(controller.searchTranslatedTerms, ['vascular', 'blood vessel']);
    expect(controller.searchResults.single.title, 'Yale Vascular Review');
    expect(
      controller.searchEpisodeResults.single.title,
      'Blueberries and Vascular Health',
    );

    controller.clearSearch();
    expect(controller.searchTranslatedTerms, isEmpty);
    expect(controller.searchEpisodeResults, isEmpty);
  });

  test('搜索先展示基础结果，简介与中文译名在后台更新', () async {
    final enrichment = Completer<PodcastSearchResult>();
    final service = _FakePodcastService()
      ..onSearchCatalog = (_) async {
        return const PodcastSearchResult(
          translatedTerms: ['vascular'],
          shows: [
            PodcastShow(
              id: 'yale',
              title: 'Yale Vascular Review',
              author: 'Yale',
              feedUrl: 'https://example.com/yale.rss',
            ),
          ],
          episodes: [
            PodcastEpisode(
              index: 1,
              guid: 'ep-v1',
              title: 'Blueberries and Vascular Health',
              audioUrl: 'https://cdn.example.com/ep-v1.mp3',
              publishedAt: '',
              durationSeconds: 360,
              summary: '',
              showTitle: 'Yale Vascular Review',
              feedUrl: 'https://example.com/yale.rss',
            ),
          ],
        );
      }
      ..onEnrichCatalog = (_) => enrichment.future;

    final controller = PodcastController(
      service: service,
      subscriptionStore: _MemorySubscriptionStore(),
      playerFactory: _FakePreviewPlayer.new,
    );
    addTearDown(controller.dispose);

    await controller.search('vascular');
    expect(controller.searching, isFalse);
    expect(controller.searchResults.single.description, isEmpty);
    expect(controller.searchEpisodeResults.single.titleZh, isEmpty);

    enrichment.complete(
      const PodcastSearchResult(
        translatedTerms: ['vascular'],
        shows: [
          PodcastShow(
            id: 'yale',
            title: 'Yale Vascular Review',
            titleZh: '耶鲁血管医学评论',
            author: 'Yale',
            feedUrl: 'https://example.com/yale.rss',
            description: 'Discussions on vascular surgery.',
          ),
        ],
        episodes: [
          PodcastEpisode(
            index: 1,
            guid: 'ep-v1',
            title: 'Blueberries and Vascular Health',
            titleZh: '蓝莓与血管健康',
            audioUrl: 'https://cdn.example.com/ep-v1.mp3',
            publishedAt: '',
            durationSeconds: 360,
            summary: '',
            showTitle: 'Yale Vascular Review',
            feedUrl: 'https://example.com/yale.rss',
          ),
        ],
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(controller.searchResults.single.titleZh, '耶鲁血管医学评论');
    expect(
      controller.searchResults.single.description,
      'Discussions on vascular surgery.',
    );
    expect(controller.searchEpisodeResults.single.titleZh, '蓝莓与血管健康');
  });

  test('新搜索立即清空旧结果且过期增强不会覆盖新搜索', () async {
    final firstEnrichment = Completer<PodcastSearchResult>();
    final secondSearch = Completer<PodcastSearchResult>();
    final service = _FakePodcastService()
      ..onSearchCatalog = (query) {
        if (query == 'first') {
          return Future.value(
            const PodcastSearchResult(
              translatedTerms: ['first'],
              shows: [
                PodcastShow(
                  id: 'first',
                  title: 'First Show',
                  author: 'First Author',
                  feedUrl: 'https://example.com/first.rss',
                ),
              ],
            ),
          );
        }
        return secondSearch.future;
      }
      ..onEnrichCatalog = (_) => firstEnrichment.future;

    final controller = PodcastController(
      service: service,
      subscriptionStore: _MemorySubscriptionStore(),
      playerFactory: _FakePreviewPlayer.new,
    );
    addTearDown(controller.dispose);

    await controller.search('first');
    expect(controller.searchResults.single.title, 'First Show');

    final secondFuture = controller.search('second');
    expect(controller.searching, isTrue);
    expect(controller.searchResults, isEmpty);
    expect(controller.searchTranslatedTerms, isEmpty);

    firstEnrichment.complete(
      const PodcastSearchResult(
        shows: [
          PodcastShow(
            id: 'first',
            title: 'Stale Enriched Show',
            author: 'First Author',
            feedUrl: 'https://example.com/first.rss',
          ),
        ],
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.searchResults, isEmpty);

    secondSearch.complete(
      const PodcastSearchResult(
        translatedTerms: ['second'],
        shows: [
          PodcastShow(
            id: 'second',
            title: 'Second Show',
            author: 'Second Author',
            feedUrl: 'https://example.com/second.rss',
          ),
        ],
      ),
    );
    await secondFuture;
    expect(controller.searchResults.single.title, 'Second Show');
  });

  test('openShow 对单集播客也停留在详情页并用 RSS 完整简介覆盖简要概述', () async {
    const fullDescription =
        'Heart and Blood Vessel Diseases explores cardiology, hypertension, '
        'atherosclerosis, and practical vascular prevention strategies.';
    final service = _FakePodcastService()
      ..onSearchCatalog = (query) async {
        return const PodcastSearchResult(
          shows: [
            PodcastShow(
              id: 'heart-1',
              title: 'Heart and Blood Vessel Diseases',
              author: 'Tadacip',
              feedUrl: 'https://example.com/heart.rss',
              levelTag: 'Medicine · 1 集',
            ),
          ],
        );
      }
      ..onFeed = (url, _) async => PodcastFeedResult(
        kind: 'podcast',
        show: const PodcastShow(
          id: 'heart-1',
          title: 'Heart and Blood Vessel Diseases',
          author: 'Tadacip',
          feedUrl: 'https://example.com/heart.rss',
          description: fullDescription,
        ),
        episodes: [_ep('only-1', 'Episode 1: Vascular Basics')],
      );

    final controller = PodcastController(
      service: service,
      subscriptionStore: _MemorySubscriptionStore(),
      playerFactory: _FakePreviewPlayer.new,
    );
    addTearDown(controller.dispose);

    await controller.search('vascular');
    final show = controller.searchResults.single;
    await controller.openShow(show);

    expect(controller.activeShow, isNotNull);
    expect(controller.activeShow?.description, fullDescription);
    expect(controller.activeEpisodes, hasLength(1));
    expect(controller.searchResults.single.description, fullDescription);
  });

  test('订阅判重与取消订阅按归一化 URL 匹配，避免尾斜杠或协议差异导致重复订阅', () async {
    final store = _MemorySubscriptionStore();
    final controller = PodcastController(
      service: _FakePodcastService(),
      subscriptionStore: store,
      playerFactory: _FakePreviewPlayer.new,
    );
    addTearDown(controller.dispose);
    await controller.init();

    const showA = PodcastShow(
      id: 's1',
      title: 'Normalized Show',
      author: 'Host',
      feedUrl: 'https://example.com/feed.rss',
    );
    const showVariant = PodcastShow(
      id: 's1-var',
      title: 'Normalized Show',
      author: 'Host',
      feedUrl: 'https://EXAMPLE.COM/feed.rss/',
    );

    await controller.toggleSubscription(showA);
    expect(controller.isSubscribed(showVariant.feedUrl), isTrue);
    expect(controller.subscriptions, hasLength(1));

    // 用带尾斜杠和大写域名的变体取消订阅应移除原记录，而不是新增重复项
    await controller.toggleSubscription(showVariant);
    expect(controller.subscriptions, isEmpty);
    expect(controller.isSubscribed(showA.feedUrl), isFalse);
  });

  test('试听进度流仅更新 previewPositionNotifier，不触发全局 notifyListeners', () async {
    late _FakePreviewPlayer player;
    final controller = PodcastController(
      service: _FakePodcastService(),
      subscriptionStore: _MemorySubscriptionStore(),
      playerFactory: () => player = _FakePreviewPlayer(),
    );
    addTearDown(controller.dispose);

    await controller.togglePreview(_ep('ep-1', 'Episode 1'));
    var controllerNotifies = 0;
    var positionNotifies = 0;
    controller.addListener(() => controllerNotifies++);
    controller.previewPositionNotifier.addListener(() => positionNotifies++);

    player._position.add(const Duration(seconds: 12));
    player._position.add(const Duration(seconds: 25));
    await Future<void>.delayed(Duration.zero);

    expect(controller.previewPosition, const Duration(seconds: 25));
    expect(positionNotifies, 2);
    expect(controllerNotifies, 0);
  });

  test('refreshSubscriptions 强制拉取订阅源并统计新单集数量', () async {
    const show = PodcastShow(
      id: 'sub-1',
      title: 'Subscribed Show',
      author: 'Host',
      feedUrl: 'https://example.com/sub.rss',
    );
    final store = _MemorySubscriptionStore()
      ..stored = const [show]
      ..seen = {
        'https://example.com/sub.rss': {'ep-old'},
      };
    final service = _FakePodcastService()
      ..onFeed = (url, forceRefresh) async {
        expect(forceRefresh, isTrue);
        return PodcastFeedResult(
          kind: 'podcast',
          show: show,
          episodes: [_ep('ep-old', 'Old'), _ep('ep-new', 'New')],
        );
      };
    final controller = PodcastController(
      service: service,
      subscriptionStore: store,
      playerFactory: _FakePreviewPlayer.new,
    );
    addTearDown(controller.dispose);

    await controller.init();
    final newCount = await controller.refreshSubscriptions();
    expect(newCount, 1);
    expect(controller.newEpisodeCount(show.feedUrl), 1);
    expect(controller.lastRefreshSummary?.succeeded, 1);
    expect(controller.lastRefreshSummary?.failed, 0);
  });

  test('试听与重试实时解析最新代理配置（支持系统/认证/SOCKS5）', () async {
    late _FakePreviewPlayer player;
    var activeProxy = 'http://user:pass@127.0.0.1:7890';
    final controller = PodcastController(
      service: _FakePodcastService(),
      subscriptionStore: _MemorySubscriptionStore(),
      playerFactory: () => player = _FakePreviewPlayer(),
      previewProxyResolver: (_) async => activeProxy,
    );
    addTearDown(controller.dispose);

    await controller.togglePreview(_ep('ep-1', 'Episode 1'));
    expect(player.openedProxy, 'http://user:pass@127.0.0.1:7890');

    activeProxy = 'socks5://127.0.0.1:1080';
    await controller.retryPreview();
    expect(player.openedProxy, 'socks5://127.0.0.1:1080');
  });

  test('重定向后的 RSS Feed URL 保持规范订阅状态、清除未读并避免重复订阅', () async {
    const subscribedUrl = 'https://feeds.feedburner.com/TEDTalks_audio';
    const redirectedUrl = 'https://feeds.acast.com/public/shows/ted-talks-daily';
    const show = PodcastShow(
      id: subscribedUrl,
      title: 'TED Talks Daily',
      author: 'TED',
      feedUrl: subscribedUrl,
    );
    final store = _MemorySubscriptionStore()
      ..stored = const [show]
      ..seen = {
        subscribedUrl: {'ep-1'},
      };
    final service = _FakePodcastService()
      ..onFeed = (url, forceRefresh) async {
        return PodcastFeedResult(
          kind: 'podcast',
          show: show.copyWith(feedUrl: redirectedUrl),
          episodes: [_ep('ep-1', 'Ep 1'), _ep('ep-2', 'Ep 2')],
        );
      };
    final controller = PodcastController(
      service: service,
      subscriptionStore: store,
      playerFactory: _FakePreviewPlayer.new,
    );
    addTearDown(controller.dispose);

    await controller.init();
    await controller.refreshSubscriptions();
    expect(controller.newEpisodeCount(subscribedUrl), 1);

    // 打开已订阅节目：即使后端返回重定向后的 feedUrl，仍应保持已订阅并清除未读
    await controller.openShow(show);
    expect(controller.activeShow?.feedUrl, subscribedUrl);
    expect(controller.isSubscribed(subscribedUrl), isTrue);
    expect(controller.isSubscribed(redirectedUrl), isTrue);
    expect(controller.newEpisodeCount(subscribedUrl), 0);

    // 即使直接用重定向 URL 取消订阅/解析，也不产生重复订阅
    await controller.resolveExternalUrl(redirectedUrl);
    expect(controller.activeShow?.feedUrl, subscribedUrl);
    expect(controller.isSubscribed(controller.activeShow!.feedUrl), isTrue);
    expect(controller.subscriptions, hasLength(1));
  });

  test('reloadUserData 读取离线缓存抛异常时不会清空已加载订阅列表', () async {
    const show = PodcastShow(
      id: 'sub-keep',
      title: 'Keep Me',
      author: 'Host',
      feedUrl: 'https://example.com/keep.rss',
    );
    final store = _MemorySubscriptionStore()..stored = const [show];
    final service = _FakePodcastService()
      ..onAllCachedFeeds = () async => throw Exception('corrupted cache dir');
    final controller = PodcastController(
      service: service,
      subscriptionStore: store,
      playerFactory: _FakePreviewPlayer.new,
    );
    addTearDown(controller.dispose);

    await controller.reloadUserData();
    expect(controller.initialized, isTrue);
    expect(controller.subscriptions, hasLength(1));
    expect(controller.subscriptions.first.feedUrl, show.feedUrl);
  });

  test('open 期间 errorStream 触发后不会被覆盖为 previewPlaying=true 且 seek 被拦截', () async {
    final gate = Completer<void>();
    final fakePlayer = _FakePreviewPlayer()..openGates.add(gate);
    final controller = PodcastController(
      service: _FakePodcastService(),
      subscriptionStore: _MemorySubscriptionStore(),
      playerFactory: () => fakePlayer,
    );
    addTearDown(controller.dispose);

    final ep = _ep('err-stream', 'Error During Open');
    final openFuture = controller.togglePreview(ep);
    await Future<void>.delayed(Duration.zero);

    fakePlayer._error.add('http 404');
    await Future<void>.delayed(Duration.zero);
    gate.complete();
    await openFuture;

    expect(controller.previewError, isNotNull);
    expect(controller.previewPlaying, isFalse);

    await controller.seekPreview(const Duration(seconds: 30));
    expect(fakePlayer.lastSeek, Duration.zero);
  });

  test('resolveExternalUrl 与 search 并发时互相通过序列号取消过期状态', () async {
    final searchGate = Completer<PodcastSearchResult>();
    final feedGate = Completer<PodcastFeedResult>();
    final service = _FakePodcastService()
      ..onSearchCatalog = ((_) => searchGate.future)
      ..onFeed = ((_, _) => feedGate.future);
    final controller = PodcastController(
      service: service,
      subscriptionStore: _MemorySubscriptionStore(),
      playerFactory: _FakePreviewPlayer.new,
    );
    addTearDown(controller.dispose);

    final searchFuture = controller.search('economy');
    await Future<void>.delayed(Duration.zero);
    final resolveFuture = controller.resolveExternalUrl(
      'https://example.com/feed.rss',
    );
    await Future<void>.delayed(Duration.zero);

    searchGate.complete(
      const PodcastSearchResult(
        shows: [
          PodcastShow(
            id: 'stale',
            title: 'Stale Search',
            author: 'A',
            feedUrl: 'https://example.com/stale.rss',
          ),
        ],
      ),
    );
    await searchFuture;
    // 过期的 search 完成不应把 resolveExternalUrl 的 searching 置为 false
    expect(controller.searching, isTrue);
    expect(controller.searchResults, isEmpty);

    feedGate.complete(
      PodcastFeedResult(
        kind: 'rss',
        show: const PodcastShow(
          id: 'rss',
          title: 'Resolved Feed',
          author: 'Host',
          feedUrl: 'https://example.com/feed.rss',
        ),
        episodes: [_ep('e1', 'Episode 1')],
      ),
    );
    await resolveFuture;
    expect(controller.searching, isFalse);
    expect(controller.activeShow?.title, 'Resolved Feed');
  });

  test('openShow 命中未过期缓存时立即展示且不触发 fetchFeed', () async {
    const show = PodcastShow(
      id: 'fresh',
      title: 'Fresh Show',
      author: 'Host',
      feedUrl: 'https://example.com/fresh.rss',
    );
    var fetchCalls = 0;
    final service = _FakePodcastService()
      ..onCachedFeed = (_) async {
        return PodcastFeedResult(
          kind: 'podcast',
          show: show,
          episodes: [_ep('fresh-1', 'Fresh Ep')],
          fromCache: true,
          fetchedAt: DateTime.now().subtract(const Duration(minutes: 5)),
        );
      }
      ..onFeed = (_, _) async {
        fetchCalls++;
        throw StateError('should not fetch');
      };
    final controller = PodcastController(
      service: service,
      subscriptionStore: _MemorySubscriptionStore(),
      playerFactory: _FakePreviewPlayer.new,
    );
    addTearDown(controller.dispose);

    await controller.openShow(show);
    expect(fetchCalls, 0);
    expect(controller.feedLoading, isFalse);
    expect(controller.activeEpisodes.single.title, 'Fresh Ep');
    expect(controller.feedError, isNull);
  });

  test('openShow 命中过期缓存时先渲染旧列表并后台静默刷新，失败时保留旧列表', () async {
    const show = PodcastShow(
      id: 'stale',
      title: 'Stale Show',
      author: 'Host',
      feedUrl: 'https://example.com/stale.rss',
    );
    final refreshGate = Completer<PodcastFeedResult>();
    final service = _FakePodcastService()
      ..onCachedFeed = (_) async {
        return PodcastFeedResult(
          kind: 'podcast',
          show: show,
          episodes: [_ep('old-1', 'Old Ep')],
          fromCache: true,
          fetchedAt: DateTime.now().subtract(const Duration(hours: 5)),
        );
      }
      ..onFeed = (_, _) => refreshGate.future;
    final controller = PodcastController(
      service: service,
      subscriptionStore: _MemorySubscriptionStore(),
      playerFactory: _FakePreviewPlayer.new,
    );
    addTearDown(controller.dispose);

    final openFuture = controller.openShow(show);
    await Future<void>.delayed(Duration.zero);

    // 后台刷新尚未结束，但旧列表已立即可见
    expect(controller.activeEpisodes.single.title, 'Old Ep');
    expect(controller.feedFromCache, isTrue);
    expect(controller.feedLoading, isTrue);

    refreshGate.complete(
      PodcastFeedResult(
        kind: 'podcast',
        show: show,
        episodes: [_ep('new-1', 'New Ep')],
      ),
    );
    await openFuture;

    expect(controller.feedLoading, isFalse);
    expect(controller.feedFromCache, isFalse);
    expect(controller.activeEpisodes.single.title, 'New Ep');
    expect(controller.feedError, isNull);

    // 后台静默刷新失败时仍保留缓存列表且不弹红错
    service.onFeed = (_, _) async => throw Exception('offline');
    await controller.openShow(show);
    expect(controller.feedLoading, isFalse);
    expect(controller.activeEpisodes.single.title, 'Old Ep');
    expect(controller.feedFromCache, isTrue);
    expect(controller.feedError, isNull);
  });
}
