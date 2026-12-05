import 'dart:async';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/podcast/podcast_controller.dart';
import 'package:bilisub_studio/podcast/podcast_models.dart';
import 'package:bilisub_studio/podcast/podcast_service.dart';
import 'package:bilisub_studio/podcast/podcast_subscription_store.dart';
import 'package:bilisub_studio/screens/home_view.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _MemSubStore extends PodcastSubscriptionStore {
  @override
  Future<List<PodcastShow>> load() async => const [];

  @override
  Future<void> save(List<PodcastShow> shows) async {}
}

class _SpyPreviewPlayer implements PreviewAudioPlayer {
  final _playing = StreamController<bool>.broadcast();
  final _pos = StreamController<Duration>.broadcast();
  final _dur = StreamController<Duration>.broadcast();
  final _buf = StreamController<bool>.broadcast();
  final _err = StreamController<String>.broadcast();
  var stopCount = 0;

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
    _dur.add(const Duration(minutes: 5));
  }

  @override
  Future<void> play() async => _playing.add(true);
  @override
  Future<void> pause() async => _playing.add(false);
  @override
  Future<void> seek(Duration position) async => _pos.add(position);

  @override
  Future<void> stop() async {
    stopCount++;
    _playing.add(false);
  }

  @override
  Future<void> dispose() async {
    await _playing.close();
    await _pos.close();
    await _dur.close();
    await _buf.close();
    await _err.close();
  }
}

class _StubPodcastService extends PodcastService {
  @override
  Future<List<PodcastShow>> searchPodcasts(String query) async => const [];

  @override
  Future<PodcastFeedResult> fetchFeed(
    String url, {
    bool forceRefresh = false,
  }) async {
    return PodcastFeedResult(
      kind: 'podcast',
      show: PodcastShow(
        id: 'bbc',
        title: '6 Minute English',
        author: 'BBC',
        feedUrl: 'https://podcasts.files.bbci.co.uk/p02pc9tn.rss',
        description: 'A long description for the show. ' * 30,
      ),
      episodes: [
        PodcastEpisode(
          index: 1,
          guid: 'ep-1',
          title: 'Episode One',
          audioUrl: 'https://cdn.example.com/1.mp3',
          publishedAt: '2026-11-28',
          durationSeconds: 360,
          summary: 'Summary 1',
          showTitle: '6 Minute English',
          feedUrl: 'https://podcasts.files.bbci.co.uk/p02pc9tn.rss',
        ),
        PodcastEpisode(
          index: 2,
          guid: 'ep-2',
          title: 'Episode Two',
          audioUrl: 'https://cdn.example.com/2.mp3',
          publishedAt: '2026-11-21',
          durationSeconds: 360,
          summary: 'Summary 2',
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
  testWidgets('HomeView 默认展示链接 / 本地导入，切换标签停止试听，生成收起后回到原节目', (tester) async {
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
      ..aiModels = const AiModelSettings(
        whisperModel: 'large-v3',
        providers: [],
        activeProviderId: null,
      );

    final player = _SpyPreviewPlayer();
    final controller = PodcastController(
      service: _StubPodcastService(),
      subscriptionStore: _MemSubStore(),
      playerFactory: () => player,
    );
    addTearDown(controller.dispose);
    await controller.init();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: app),
          ChangeNotifierProvider<PodcastController>.value(value: controller),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(body: HomeView()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 默认在链接 / 本地导入页
    expect(find.text('发现音频'), findsOneWidget);
    expect(find.text('链接 / 本地导入'), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('home-tab-import'))).dx,
      lessThan(
        tester.getTopLeft(find.byKey(const ValueKey('home-tab-discover'))).dx,
      ),
    );
    expect(find.text('听力精听 · 本地生成'), findsOneWidget);
    expect(find.byKey(const ValueKey('composer-url-field')), findsOneWidget);
    expect(find.text('6 Minute English'), findsNothing);

    // 切到发现音频页，点进节目并开启试听
    await tester.tap(find.byKey(const ValueKey('home-tab-discover')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('6 Minute English'));
    await tester.pumpAndSettle();
    expect(find.text('Episode One'), findsWidgets);

    await tester.enterText(
      find.byKey(const ValueKey('podcast-episode-filter')),
      'Episode One',
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('podcast-preview-ep-1')));
    await tester.pumpAndSettle();
    expect(controller.previewEpisode?.guid, 'ep-1');

    // 切换到 链接 / 本地导入 自动停止试听，并保留已输入内容
    await tester.tap(find.byKey(const ValueKey('home-tab-import')));
    await tester.pumpAndSettle();
    expect(controller.previewEpisode, isNull);
    expect(player.stopCount, greaterThanOrEqualTo(1));
    expect(find.byKey(const ValueKey('composer-url-field')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('composer-url-field')),
      'https://example.com/keep-me',
    );
    await tester.pump();

    // 切回发现音频后，单集筛选状态仍在
    await tester.tap(find.byKey(const ValueKey('home-tab-discover')));
    await tester.pumpAndSettle();
    expect(find.text('Episode One'), findsWidgets);
    final filterField = tester.widget<TextField>(
      find.byKey(const ValueKey('podcast-episode-filter')),
    );
    expect(filterField.controller?.text, 'Episode One');

    // 再切回导入页，草稿仍在
    await tester.tap(find.byKey(const ValueKey('home-tab-import')));
    await tester.pumpAndSettle();
    final composerField = tester.widget<TextField>(
      find.byKey(const ValueKey('composer-url-field')),
    );
    expect(composerField.controller?.text, 'https://example.com/keep-me');

    // 回到发现页点击生成，任务面板关闭后浏览状态不丢失
    await tester.tap(find.byKey(const ValueKey('home-tab-discover')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('生成精听').first);
    await tester.pumpAndSettle();
    expect(find.text('生成设置'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('generation-options-confirm')));
    await tester.pumpAndSettle();
    expect(app.taskDirectAudio, isTrue);
    expect(app.taskSeries, '6 Minute English');
    expect(app.taskTitle, 'Episode One');
    expect(app.phase, isNot(TaskPhase.idle));

    app.dismissTask();
    await tester.pumpAndSettle();
    expect(find.text('Episode One'), findsWidgets);
    final restoredFilter = tester.widget<TextField>(
      find.byKey(const ValueKey('podcast-episode-filter')),
    );
    expect(restoredFilter.controller?.text, 'Episode One');
  });
}
