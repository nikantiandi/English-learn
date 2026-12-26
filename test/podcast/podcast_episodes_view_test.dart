import 'dart:async';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/podcast/podcast_controller.dart';
import 'package:bilisub_studio/podcast/podcast_models.dart';
import 'package:bilisub_studio/podcast/podcast_service.dart';
import 'package:bilisub_studio/podcast/podcast_subscription_store.dart';
import 'package:bilisub_studio/podcast/presentation/podcast_discover_view.dart';
import 'package:bilisub_studio/services/local_source_history_store.dart';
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

class _FakePlayer implements PreviewAudioPlayer {
  final _playing = StreamController<bool>.broadcast();
  final _pos = StreamController<Duration>.broadcast();
  final _dur = StreamController<Duration>.broadcast();
  final _buf = StreamController<bool>.broadcast();
  final _err = StreamController<String>.broadcast();

  @override
  Stream<bool> get playingStream => _playing.stream;
  @override
  Stream<Duration> get positionStream => _pos.stream;
  @override
  Stream<Duration> get durationStream => _dur.stream;
  @override
  Stream<bool> get bufferingStream => _buf.stream;
  @override
  Stream<String> get errorStream => _err.stream;

  @override
  Future<void> open(String url, {String? httpProxy}) async {
    _playing.add(true);
    _dur.add(const Duration(minutes: 6));
  }

  @override
  Future<void> play() async => _playing.add(true);
  @override
  Future<void> pause() async => _playing.add(false);
  @override
  Future<void> seek(Duration position) async => _pos.add(position);
  @override
  Future<void> stop() async => _playing.add(false);

  @override
  Future<void> dispose() async {
    await _playing.close();
    await _pos.close();
    await _dur.close();
    await _buf.close();
    await _err.close();
  }
}

class _FakeService extends PodcastService {
  @override
  Future<List<PodcastShow>> searchPodcasts(String query) async => const [];

  @override
  Future<PodcastFeedResult> fetchFeed(
    String url, {
    bool forceRefresh = false,
  }) async {
    return const PodcastFeedResult(
      kind: 'podcast',
      show: PodcastShow(
        id: 'bbc',
        title: '6 Minute English',
        author: 'BBC Radio',
        feedUrl: 'https://podcasts.files.bbci.co.uk/p02pc9tn.rss',
      ),
      episodes: [
        PodcastEpisode(
          index: 1,
          guid: 'guid-generated',
          title: 'Already Done Episode',
          audioUrl: 'https://cdn.example.com/done.mp3',
          publishedAt: '2026-11-28',
          durationSeconds: 360,
          summary: 'Generated summary',
          showTitle: '6 Minute English',
          feedUrl: 'https://podcasts.files.bbci.co.uk/p02pc9tn.rss',
        ),
        PodcastEpisode(
          index: 2,
          guid: 'guid-new',
          title: 'Fresh Episode To Learn',
          audioUrl: 'https://cdn.example.com/fresh.mp3',
          publishedAt: '2026-11-21',
          durationSeconds: 390,
          summary: 'Fresh summary',
          showTitle: '6 Minute English',
          feedUrl: 'https://podcasts.files.bbci.co.uk/p02pc9tn.rss',
        ),
      ],
    );
  }

  @override
  Future<ProbeEpisodesResult> listEpisodes(String url) async =>
      const ProbeEpisodesResult(
        kind: 'single',
        title: '',
        defaultIndex: 1,
        episodes: [],
      );
}

void main() {
  testWidgets('单集页区分已生成与未生成，支持筛选、在线试听与生成回调', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const config = AppConfig(
      bilisubRoot: r'D:\__nonexistent__',
      outputDir: r'D:\__nonexistent__\output',
      whisperModel: 'large-v3',
      chatModel: 'deepseek-chat',
    );
    final app = AppState(config)
      ..libraryLoading = false
      ..checkInsLoading = false
      ..episodes = [
        Episode(
          dirPath: r'D:\out\6Min\Done',
          series: '6 Minute English',
          folder: 'Already Done Episode',
          sentencesPath: r'D:\out\6Min\Done\sentences.json',
          translatedPath: r'D:\out\6Min\Done\translated.json',
          audioPath: r'D:\out\6Min\Done\audio.mp3',
          updatedAt: DateTime(2026, 11, 29),
          sourceUrl: 'https://cdn.example.com/done.mp3',
          sourceGuid: 'guid-generated',
        ),
      ];

    final controller = PodcastController(
      service: _FakeService(),
      subscriptionStore: _MemSubStore(),
      playerFactory: _FakePlayer.new,
    );
    addTearDown(controller.dispose);
    await controller.init();
    await controller.openShow(
      const PodcastShow(
        id: 'bbc',
        title: '6 Minute English',
        author: 'BBC Radio',
        feedUrl: 'https://podcasts.files.bbci.co.uk/p02pc9tn.rss',
      ),
    );

    final generated = <PodcastEpisode>[];
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: app),
          ChangeNotifierProvider<PodcastController>.value(value: controller),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: PodcastDiscoverView(onGenerateEpisode: generated.add),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Already Done Episode'), findsOneWidget);
    expect(find.text('Fresh Episode To Learn'), findsOneWidget);
    expect(find.text('已生成 · 去精听'), findsOneWidget);
    expect(find.text('生成精听'), findsOneWidget);

    // 试听按钮浮出底部试听条并可关闭
    await tester.tap(find.byKey(const ValueKey('podcast-preview-guid-new')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('podcast-preview-bar')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('podcast-preview-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('podcast-preview-bar')), findsNothing);

    // 点生成精听回调
    await tester.tap(find.text('生成精听'));
    await tester.pump();
    expect(generated, hasLength(1));
    expect(generated.single.guid, 'guid-new');

    // 点已生成 · 去精听跳转到 StudyScreen
    await tester.tap(find.text('已生成 · 去精听'));
    await tester.pump();
    expect(app.view, AppView.study);
    expect(app.activeEpisode?.folder, 'Already Done Episode');
  });

  testWidgets('单集页在按钮下方标记本地已转写与曾转写记录', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const config = AppConfig(
      bilisubRoot: r'D:\__nonexistent__',
      outputDir: r'D:\__nonexistent__\output',
      whisperModel: 'large-v3',
      chatModel: 'deepseek-chat',
    );
    final now = DateTime.now();
    final app = AppState(config)
      ..libraryLoading = false
      ..checkInsLoading = false
      ..episodes = [
        Episode(
          dirPath: r'D:\out\6Min\Done',
          series: '6 Minute English',
          folder: 'Already Done Episode',
          sentencesPath: r'D:\out\6Min\Done\sentences.json',
          translatedPath: r'D:\out\6Min\Done\translated.json',
          audioPath: r'D:\out\6Min\Done\audio.mp3',
          updatedAt: now,
          sourceUrl: 'https://cdn.example.com/done.mp3',
          sourceGuid: 'guid-generated',
        ),
      ]
      ..localSourceHistory = [
        LocalSourceHistoryEntry(
          url: 'https://cdn.example.com/fresh.mp3',
          guid: 'guid-new',
          title: 'Fresh Episode To Learn',
          processedAt: now,
        ),
      ];

    final controller = PodcastController(
      service: _FakeService(),
      subscriptionStore: _MemSubStore(),
      playerFactory: _FakePlayer.new,
    );
    addTearDown(controller.dispose);
    await controller.init();
    await controller.openShow(
      const PodcastShow(
        id: 'bbc',
        title: '6 Minute English',
        author: 'BBC Radio',
        feedUrl: 'https://podcasts.files.bbci.co.uk/p02pc9tn.rss',
      ),
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: app),
          ChangeNotifierProvider<PodcastController>.value(value: controller),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: PodcastDiscoverView(onGenerateEpisode: (_) {}),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final dateText = formatSourceHistoryDate(now);
    expect(find.textContaining('已转写 1 集'), findsOneWidget);
    expect(find.text('本地已转写 · $dateText'), findsOneWidget);
    expect(find.text('曾转写 · $dateText'), findsOneWidget);
    expect(find.text('生成精听'), findsOneWidget);
    expect(find.text('已生成 · 去精听'), findsOneWidget);
  });
}
