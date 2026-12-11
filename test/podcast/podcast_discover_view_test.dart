import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/podcast/podcast_controller.dart';
import 'package:bilisub_studio/podcast/podcast_models.dart';
import 'package:bilisub_studio/podcast/podcast_service.dart';
import 'package:bilisub_studio/podcast/podcast_subscription_store.dart';
import 'package:bilisub_studio/podcast/presentation/podcast_discover_view.dart';
import 'package:bilisub_studio/podcast/presentation/podcast_episodes_view.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _MemSubStore extends PodcastSubscriptionStore {
  List<PodcastShow> items = const [];

  @override
  Future<List<PodcastShow>> load() async => items;

  @override
  Future<void> save(List<PodcastShow> shows) async {
    items = List<PodcastShow>.from(shows);
  }
}

class _StubService extends PodcastService {
  Future<List<PodcastShow>> Function(String query)? onSearch;
  Future<PodcastSearchResult> Function(String query)? onSearchCatalog;
  Future<PodcastFeedResult> Function(String url)? onFeed;

  @override
  Future<List<PodcastShow>> searchPodcasts(String query) =>
      onSearch?.call(query) ?? Future.value(const []);

  @override
  Future<PodcastSearchResult> searchCatalog(String query) =>
      onSearchCatalog?.call(query) ?? super.searchCatalog(query);

  @override
  Future<PodcastFeedResult> fetchFeed(
    String url, {
    bool forceRefresh = false,
  }) => onFeed!(url);

  @override
  Future<ProbeEpisodesResult> listEpisodes(String url) async =>
      const ProbeEpisodesResult(
        kind: 'single',
        title: '',
        defaultIndex: 1,
        episodes: [],
      );
}

AppState _makeApp() {
  const config = AppConfig(
    bilisubRoot: r'D:\__nonexistent__',
    outputDir: r'D:\__nonexistent__\output',
    whisperModel: 'large-v3',
    chatModel: 'deepseek-chat',
  );
  return AppState(config)
    ..libraryLoading = false
    ..checkInsLoading = false;
}

Widget _wrap(AppState app, PodcastController controller, Widget child) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AppState>.value(value: app),
      ChangeNotifierProvider<PodcastController>.value(value: controller),
    ],
    child: MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets('发现页展示分类筛选、精选节目并支持关键词切换解析链接按钮', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final generated = <PodcastEpisode>[];
    final service = _StubService()
      ..onFeed = (url) async => PodcastFeedResult(
        kind: 'single_audio',
        show: const PodcastShow(
          id: 'single',
          title: 'Daily Clip',
          author: 'CDN',
          feedUrl: '',
        ),
        episodes: const [
          PodcastEpisode(
            index: 1,
            guid: 'clip-1',
            title: 'Daily Clip',
            audioUrl: 'https://cdn.example.com/clip.mp3',
            publishedAt: '',
            durationSeconds: 180,
            summary: '',
            showTitle: 'Daily Clip',
            feedUrl: '',
          ),
        ],
      );

    final controller = PodcastController(
      service: service,
      subscriptionStore: _MemSubStore(),
    );
    addTearDown(controller.dispose);
    await controller.init();

    await tester.pumpWidget(
      _wrap(
        _makeApp(),
        controller,
        PodcastDiscoverView(onGenerateEpisode: generated.add),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('6 Minute English'), findsOneWidget);
    expect(find.text('6M'), findsNothing);
    expect(find.byType(Image), findsWidgets);
    expect(find.text('英语学习'), findsOneWidget);
    expect(find.text('每日新闻'), findsOneWidget);
    expect(find.text('搜索'), findsOneWidget);

    await tester.tap(find.text('每日新闻'));
    await tester.pumpAndSettle();
    expect(find.text('NPR Up First'), findsOneWidget);
    expect(find.text('6 Minute English'), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('podcast-search-field')),
      'https://cdn.example.com/clip.mp3',
    );
    await tester.pump();
    expect(find.text('解析链接'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('podcast-search-submit')));
    await tester.pumpAndSettle();
    expect(generated, hasLength(1));
    expect(generated.single.audioUrl, 'https://cdn.example.com/clip.mp3');
  });

  testWidgets('中文搜索展示翻译后的英文关键词提示与相关英文单集（可直接生成精听）', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final generated = <PodcastEpisode>[];
    final service = _StubService()
      ..onSearchCatalog = (query) async => const PodcastSearchResult(
        translatedTerms: ['vascular', 'blood vessel'],
        shows: [
          PodcastShow(
            id: 'yale',
            title: 'Yale Vascular Review',
            author: 'Yale Vascular Surgery',
            feedUrl: 'https://example.com/yale.rss',
            levelTag: 'Medicine · 42 集',
          ),
        ],
        episodes: [
          PodcastEpisode(
            index: 1,
            guid: 'ep-115',
            title: '#115 Science of Blueberries for Vascular Health',
            audioUrl: 'https://cdn.example.com/115.mp3',
            publishedAt: '2026-10-01',
            durationSeconds: 1800,
            summary: 'How blueberries support blood vessel health.',
            showTitle: 'FoundMyFitness',
            feedUrl: 'https://cdn.example.com/fmf.rss',
          ),
        ],
      );

    final controller = PodcastController(
      service: service,
      subscriptionStore: _MemSubStore(),
    );
    addTearDown(controller.dispose);
    await controller.init();

    await tester.pumpWidget(
      _wrap(
        _makeApp(),
        controller,
        PodcastDiscoverView(onGenerateEpisode: generated.add),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('podcast-search-field')),
      '血管',
    );
    await tester.tap(find.byKey(const ValueKey('podcast-search-submit')));
    await tester.pumpAndSettle();

    final backButton = find.byKey(const ValueKey('podcast-search-back'));
    final searchField = find.byKey(const ValueKey('podcast-search-field'));
    expect(backButton, findsOneWidget);
    expect(
      tester.getTopLeft(backButton).dx,
      lessThan(tester.getTopLeft(searchField).dx),
    );

    await tester.tap(backButton);
    await tester.pumpAndSettle();
    expect(controller.isSearchActive, isFalse);
    expect(tester.widget<TextField>(searchField).controller?.text, isEmpty);
    expect(find.textContaining('相关单集'), findsNothing);

    await tester.enterText(searchField, '血管');
    await tester.tap(find.byKey(const ValueKey('podcast-search-submit')));
    await tester.pumpAndSettle();

    expect(find.textContaining('vascular / blood vessel'), findsOneWidget);
    expect(find.text('相关英文单集'), findsOneWidget);
    expect(
      find.text('#115 Science of Blueberries for Vascular Health'),
      findsOneWidget,
    );
    expect(find.text('相关英文播客节目'), findsOneWidget);
    expect(find.text('Yale Vascular Review'), findsOneWidget);

    await tester.tap(find.text('生成精听').first);
    await tester.pump();
    expect(generated, hasLength(1));
    expect(generated.single.guid, 'ep-115');
  });

  testWidgets('相关英文播客节目外层展示内容简要概述，点击单集节目进入详情介绍页而非直接生成精听', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const briefOverview =
        'Short medical podcast introducing heart and blood vessel health.';
    const detailedIntro =
        'Heart and Blood Vessel Diseases covers coronary artery disease, '
        'vascular inflammation, blood pressure control, and clinical studies '
        'in accessible English for medical learners and curious listeners. '
        'Each episode walks through key terminology, diagnostic clues, and '
        'evidence-based prevention habits.';

    final generated = <PodcastEpisode>[];
    final service = _StubService()
      ..onSearchCatalog = (query) async {
        return const PodcastSearchResult(
          translatedTerms: ['vascular'],
          shows: [
            PodcastShow(
              id: 'heart-show',
              title: 'Heart and Blood Vessel Diseases',
              author: 'Tadacip',
              feedUrl: 'https://example.com/heart.rss',
              levelTag: 'Medicine · 1 集',
              description: briefOverview,
            ),
          ],
        );
      }
      ..onFeed = (url) async => const PodcastFeedResult(
        kind: 'podcast',
        show: PodcastShow(
          id: 'heart-show',
          title: 'Heart and Blood Vessel Diseases',
          author: 'Tadacip',
          feedUrl: 'https://example.com/heart.rss',
          description: detailedIntro,
        ),
        episodes: [
          PodcastEpisode(
            index: 1,
            guid: 'heart-ep-1',
            title: 'Understanding Vascular Health',
            audioUrl: 'https://cdn.example.com/heart-1.mp3',
            publishedAt: '2026-10-01',
            durationSeconds: 420,
            summary: 'An overview of how blood vessels adapt to daily habits.',
            showTitle: 'Heart and Blood Vessel Diseases',
            feedUrl: 'https://example.com/heart.rss',
          ),
        ],
      );

    final controller = PodcastController(
      service: service,
      subscriptionStore: _MemSubStore(),
    );
    addTearDown(controller.dispose);
    await controller.init();

    await tester.pumpWidget(
      _wrap(
        _makeApp(),
        controller,
        PodcastDiscoverView(onGenerateEpisode: generated.add),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('podcast-search-field')),
      '血管',
    );
    await tester.tap(find.byKey(const ValueKey('podcast-search-submit')));
    await tester.pumpAndSettle();

    expect(find.text(briefOverview), findsOneWidget);
    expect(find.textContaining('一键生成精听。'), findsNothing);

    // 点击只有 1 集的播客卡片：不应直接生成精听，而是进入详细介绍页
    await tester.tap(find.text('Heart and Blood Vessel Diseases'));
    await tester.pumpAndSettle();

    expect(generated, isEmpty);
    expect(find.byKey(const ValueKey('podcast-show-intro')), findsOneWidget);
    expect(find.text('节目简介'), findsOneWidget);
    expect(find.text(detailedIntro), findsOneWidget);
    expect(find.text('展开全部简介'), findsOneWidget);
    expect(find.text('Understanding Vascular Health'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('podcast-show-intro-toggle')));
    await tester.pumpAndSettle();
    expect(find.text('收起简介'), findsOneWidget);

    // 只有用户在详情页主动点击“生成精听”才触发生成
    await tester.tap(find.text('生成精听'));
    await tester.pump();
    expect(generated, hasLength(1));
    expect(generated.single.guid, 'heart-ep-1');
  });

  testWidgets('搜索结果单集卡片与节目卡片优先展示中文译名标题并保留英文简介与图标', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final service = _StubService()
      ..onSearchCatalog = (_) async => const PodcastSearchResult(
        translatedTerms: ['college students'],
        shows: [
          PodcastShow(
            id: 'https://example.com/campus.rss',
            title: 'Campus Voices',
            titleZh: '校园之声',
            author: 'University Radio',
            feedUrl: 'https://example.com/campus.rss',
            levelTag: 'Education · 12 集',
            description:
                'Conversations with college students about campus life.',
          ),
        ],
        episodes: [
          PodcastEpisode(
            index: 1,
            guid: 'campus-ep-1',
            title: 'Surviving Freshman Year',
            titleZh: '大一新生适应指南',
            audioUrl: 'https://cdn.example.com/campus-1.mp3',
            publishedAt: '2026-11-10',
            durationSeconds: 320,
            summary: 'Tips for college students starting their first semester.',
            showTitle: 'Campus Voices',
            feedUrl: 'https://example.com/campus.rss',
          ),
        ],
      );

    final controller = PodcastController(
      service: service,
      subscriptionStore: _MemSubStore(),
    );
    addTearDown(controller.dispose);
    await controller.init();

    await tester.pumpWidget(
      _wrap(
        _makeApp(),
        controller,
        PodcastDiscoverView(onGenerateEpisode: (_) {}),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('podcast-search-field')),
      '大学生',
    );
    await tester.tap(find.byKey(const ValueKey('podcast-search-submit')));
    await tester.pumpAndSettle();

    expect(find.text('大一新生适应指南'), findsOneWidget);
    expect(
      find.text('Tips for college students starting their first semester.'),
      findsOneWidget,
    );
    expect(find.text('Campus Voices · 2026-11-10 · 05:20'), findsOneWidget);
    expect(find.text('校园之声'), findsOneWidget);
    expect(
      find.text('Conversations with college students about campus life.'),
      findsOneWidget,
    );
    expect(find.byType(PodcastArtworkTile), findsAtLeastNWidgets(2));
  });

  testWidgets('点击检查订阅更新在完成与失败时弹出明确提示', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const show = PodcastShow(
      id: 'sub-show',
      title: 'Sub Show',
      author: 'Host',
      feedUrl: 'https://example.com/sub.rss',
    );
    final store = _MemSubStore()..items = const [show];
    var shouldFail = false;
    final service = _StubService()
      ..onFeed = (url) async {
        if (shouldFail) throw PodcastServiceException('offline');
        return const PodcastFeedResult(
          kind: 'podcast',
          show: show,
          episodes: [],
        );
      };
    final controller = PodcastController(
      service: service,
      subscriptionStore: store,
    );
    addTearDown(controller.dispose);
    await controller.init();

    await tester.pumpWidget(
      _wrap(
        _makeApp(),
        controller,
        PodcastDiscoverView(onGenerateEpisode: (_) {}),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('podcast-refresh-subscriptions')));
    await tester.pumpAndSettle();
    expect(find.text('已检查 1 个订阅，暂无新单集。'), findsOneWidget);

    shouldFail = true;
    await tester.tap(find.byKey(const ValueKey('podcast-refresh-subscriptions')));
    await tester.pumpAndSettle();
    expect(find.textContaining('检查订阅更新失败'), findsOneWidget);
  });
}
