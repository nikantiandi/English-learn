import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:english_learn_mobile/data/mobile_local_store.dart';
import 'package:english_learn_mobile/models/models.dart';
import 'package:english_learn_mobile/screens/listening_player_screen.dart';
import 'package:english_learn_mobile/screens/listening_tab.dart';
import 'package:english_learn_mobile/services/listening_audio_handler.dart';
import 'package:english_learn_mobile/services/mobile_audio_cache.dart';
import 'package:english_learn_mobile/services/mobile_cloud_client.dart';
import 'package:english_learn_mobile/services/mobile_offline_dictionary.dart';
import 'package:english_learn_mobile/state/mobile_app_state.dart';
import 'package:english_learn_mobile/widgets/mini_player_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<void> _tapAndWaitForNotify(
  WidgetTester tester,
  Finder finder,
  Listenable notifier,
  bool Function() predicate, {
  Duration timeout = const Duration(seconds: 5),
  Duration step = const Duration(milliseconds: 20),
}) async {
  var notified = false;
  void onNotify() => notified = true;
  notifier.addListener(onNotify);
  try {
    await tester.tap(finder);
    final deadline = DateTime.now().add(timeout);
    while (!(notified && predicate())) {
      if (DateTime.now().isAfter(deadline)) {
        throw TestFailure('Timed out waiting for condition after $timeout');
      }
      await tester.runAsync(() => Future<void>.delayed(step));
      await tester.pump();
    }
  } finally {
    notifier.removeListener(onNotify);
  }
}

class FakePlaybackController extends ChangeNotifier
    implements ListeningPlaybackController {
  @override
  MobileListeningEpisode? currentEpisode;
  @override
  List<MobileSubtitleItem> subtitles = const [];
  @override
  bool isPlaying = false;
  @override
  Duration position = Duration.zero;
  @override
  Duration duration = const Duration(seconds: 30);
  @override
  int activeSentenceIndex = 0;
  @override
  double speed = 1.0;
  @override
  bool singleSentenceLoop = false;
  @override
  bool pauseAfterEachSentence = false;
  @override
  int? abLoopStartIndex;
  @override
  int? abLoopEndIndex;
  @override
  bool onlyStarredPlayback = false;
  @override
  Set<int> starredIndices = <int>{};
  @override
  Duration? sleepTimerRemaining;
  final ValueNotifier<Duration?> _sleepTimerNotifier =
      ValueNotifier<Duration?>(null);
  @override
  ValueNotifier<Duration?> get sleepTimerListenable => _sleepTimerNotifier;
  @override
  bool sleepAtEpisodeEnd = false;

  int seekCalls = 0;

  void emitPositionTick(Duration nextPos) {
    position = nextPos;
    notifyListeners();
  }

  @override
  Future<void> loadEpisode({
    required MobileListeningEpisode episode,
    required File localAudioFile,
    required List<MobileSubtitleItem> subtitles,
    MobileEpisodeProgress? initialProgress,
    ProgressPersistCallback? onPersistProgress,
    Uri? artUri,
  }) async {
    currentEpisode = episode;
    this.subtitles = subtitles;
    starredIndices = {...?initialProgress?.starredIndices};
    activeSentenceIndex = initialProgress?.activeSentenceIndex ?? 0;
    duration = Duration(milliseconds: (episode.duration * 1000).round());
    notifyListeners();
  }

  @override
  Future<void> togglePlayPause() async {
    isPlaying = !isPlaying;
    notifyListeners();
  }

  @override
  Future<void> pausePlayback() async {
    isPlaying = false;
    notifyListeners();
  }

  @override
  Future<void> seek(Duration position) async {
    seekCalls++;
    this.position = position;
    if (subtitles.isNotEmpty) {
      activeSentenceIndex = resolveActiveSubtitleIndex(
        subtitles,
        position.inMilliseconds / 1000.0,
      );
    }
    notifyListeners();
  }

  @override
  Future<void> seekRelative(Duration delta) => seek(position + delta);

  @override
  Future<void> replayCurrentSentence() =>
      jumpToSentence(activeSentenceIndex, autoPlay: true);

  @override
  Future<void> jumpToSentence(int index, {bool autoPlay = true}) async {
    if (subtitles.isEmpty) return;
    activeSentenceIndex = index.clamp(0, subtitles.length - 1);
    position = Duration(
      milliseconds: (subtitles[activeSentenceIndex].start * 1000).round(),
    );
    if (autoPlay) isPlaying = true;
    notifyListeners();
  }

  @override
  Future<void> nextSentence() {
    if (onlyStarredPlayback && starredIndices.isNotEmpty) {
      final next = findNextStarredIndex(starredIndices, activeSentenceIndex);
      if (next == null) return Future<void>.value();
      return jumpToSentence(next);
    }
    return jumpToSentence(activeSentenceIndex + 1);
  }

  @override
  Future<void> previousSentence() {
    if (onlyStarredPlayback && starredIndices.isNotEmpty) {
      final prev =
          findPreviousStarredIndex(starredIndices, activeSentenceIndex);
      if (prev == null) return Future<void>.value();
      return jumpToSentence(prev);
    }
    return jumpToSentence(activeSentenceIndex - 1);
  }

  @override
  Future<void> setSpeed(double speed) async {
    this.speed = speed;
    notifyListeners();
  }

  @override
  void toggleSingleLoop() {
    singleSentenceLoop = !singleSentenceLoop;
    if (singleSentenceLoop) {
      pauseAfterEachSentence = false;
      abLoopStartIndex = null;
      abLoopEndIndex = null;
    }
    notifyListeners();
  }

  @override
  void togglePauseAfterEachSentence() {
    pauseAfterEachSentence = !pauseAfterEachSentence;
    if (pauseAfterEachSentence) {
      singleSentenceLoop = false;
      abLoopStartIndex = null;
      abLoopEndIndex = null;
    }
    notifyListeners();
  }

  @override
  void cycleAbLoop() {
    if (subtitles.isEmpty) return;
    if (abLoopStartIndex == null) {
      abLoopStartIndex = activeSentenceIndex;
      abLoopEndIndex = null;
    } else if (abLoopEndIndex == null) {
      final a = abLoopStartIndex!;
      abLoopStartIndex = a <= activeSentenceIndex ? a : activeSentenceIndex;
      abLoopEndIndex = a <= activeSentenceIndex ? activeSentenceIndex : a;
      singleSentenceLoop = false;
      pauseAfterEachSentence = false;
    } else {
      abLoopStartIndex = null;
      abLoopEndIndex = null;
    }
    notifyListeners();
  }

  @override
  void clearAbLoop() {
    abLoopStartIndex = null;
    abLoopEndIndex = null;
    notifyListeners();
  }

  @override
  void setOnlyStarredPlayback(bool enabled) {
    onlyStarredPlayback = enabled;
    notifyListeners();
  }

  @override
  void setSleepTimer(Duration? duration, {bool stopAtEpisodeEnd = false}) {
    sleepTimerRemaining = duration;
    _sleepTimerNotifier.value = duration;
    sleepAtEpisodeEnd = stopAtEpisodeEnd;
    notifyListeners();
  }

  @override
  Future<void> toggleStar(int sentenceIndex) async {
    if (starredIndices.contains(sentenceIndex)) {
      starredIndices.remove(sentenceIndex);
    } else {
      starredIndices.add(sentenceIndex);
    }
    notifyListeners();
  }

  @override
  Future<void> stopAndClear() async {
    isPlaying = false;
    currentEpisode = null;
    subtitles = const [];
    sleepTimerRemaining = null;
    sleepAtEpisodeEnd = false;
    notifyListeners();
  }
}

class _CancellableAudioCloudClient extends MobileCloudClient {
  MobileDownloadCancelToken? capturedToken;
  final Completer<void> downloadStarted = Completer<void>();

  @override
  Future<({MobileListeningEpisode episode, List<MobileSubtitleItem> sentences})>
      fetchEpisodeDetail({
    required String serverUrl,
    required String token,
    required String episodeId,
  }) async {
    return (
      episode: MobileListeningEpisode(
        id: episodeId,
        series: 'S',
        title: 'Slow Ep',
        duration: 10,
        sentenceCount: 1,
        audioFile: 'audio.mp3',
        audioExt: '.mp3',
        audioSizeBytes: 1024,
        audioSha256: '',
      ),
      sentences: const [
        MobileSubtitleItem(index: 1, start: 0, end: 5, text: 'Hello'),
      ],
    );
  }

  @override
  Future<void> downloadEpisodeAudio({
    required String serverUrl,
    required String token,
    required String episodeId,
    required File destinationFile,
    void Function(int received, int total)? onProgress,
    MobileDownloadCancelToken? cancelToken,
  }) async {
    capturedToken = cancelToken;
    final done = Completer<void>();
    cancelToken?.onCancel(() {
      if (!done.isCompleted) {
        done.completeError(const MobileDownloadCancelledException());
      }
    });
    onProgress?.call(256, 1024);
    if (!downloadStarted.isCompleted) downloadStarted.complete();
    await done.future;
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('subtitle index resolution and single-sentence loop boundary rewind', () {
    const subs = [
      MobileSubtitleItem(index: 1, start: 0.0, end: 4.5, text: 'Line one', zh: '第一句'),
      MobileSubtitleItem(index: 2, start: 4.8, end: 9.0, text: 'Line two', zh: '第二句'),
      MobileSubtitleItem(index: 3, start: 9.5, end: 14.0, text: 'Line three', zh: '第三句'),
    ];
    expect(resolveActiveSubtitleIndex(subs, 0.2), 0);
    expect(resolveActiveSubtitleIndex(subs, 5.0), 1);
    expect(resolveActiveSubtitleIndex(subs, 12.0), 2);
    expect(shouldRewindForSingleLoop(subs, activeIndex: 1, currentSeconds: 8.5), isFalse);
    expect(shouldRewindForSingleLoop(subs, activeIndex: 1, currentSeconds: 9.05), isTrue);
  });

  testWidgets('ListeningTab renders demo badge, progress, and cached indicator', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_listen_tab_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u1');
      final cache = MobileAudioCache(tempDir);
      final playback = FakePlaybackController();

      const demoEp = MobileListeningEpisode(
        id: 'demo-welcome',
        series: '精选示例',
        title: 'Welcome to English Learn',
        duration: 44.0,
        sentenceCount: 7,
        audioFile: 'audio.mp3',
        audioExt: '.mp3',
        audioSizeBytes: 350000,
        audioSha256: 'abc12345',
        isDemo: true,
      );
      await store.upsertEpisodes(const [demoEp]);
      await store.upsertEpisodeProgress(
        const MobileEpisodeProgress(
          episodeId: 'demo-welcome',
          positionMs: 12000,
          durationMs: 44000,
          activeSentenceIndex: 2,
          totalSentences: 7,
          maxReachedIndex: 3,
          starredIndices: [1],
          listenedSeconds: 60,
          completed: false,
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );

      state = MobileAppState.forTesting(
        store: store,
        audioCache: cache,
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: playback,
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(
          home: Scaffold(body: ListeningTab()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Welcome to English Learn'), findsOneWidget);
    expect(find.text('公共示例'), findsOneWidget);
    expect(find.text('精选示例'), findsOneWidget);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ListeningPlayerScreen switches modes, toggles loop/star, hides delete for demo', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late FakePlaybackController playback;
    late MobileAppState state;

    const demoEp = MobileListeningEpisode(
      id: 'demo-welcome',
      series: '精选示例',
      title: 'Welcome Demo',
      duration: 20.0,
      sentenceCount: 2,
      audioFile: 'audio.mp3',
      audioExt: '.mp3',
      audioSizeBytes: 1000,
      audioSha256: 'abc12345',
      isDemo: true,
    );
    const subs = [
      MobileSubtitleItem(index: 1, start: 0.0, end: 5.0, text: 'Welcome to study', zh: '欢迎来学习'),
      MobileSubtitleItem(index: 2, start: 5.5, end: 10.0, text: 'Listen carefully now', zh: '请仔细聆听'),
    ];

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_listen_player_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u1');
      final cache = MobileAudioCache(tempDir);
      playback = FakePlaybackController();
      final dummyFile = File('${tempDir.path}/dummy.mp3')..writeAsBytesSync([1, 2, 3]);
      await playback.loadEpisode(
        episode: demoEp,
        localAudioFile: dummyFile,
        subtitles: subs,
      );

      state = MobileAppState.forTesting(
        store: store,
        audioCache: cache,
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: playback,
      );
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(
          home: ListeningPlayerScreen(episode: demoEp, autoPrepare: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Bilingual shows both English and Chinese
    expect(find.text('欢迎来学习'), findsOneWidget);
    // Delete button MUST be hidden for demo episode
    expect(find.byTooltip('删除云端剧集'), findsNothing);

    // Switch mode: 双语 -> 纯英 -> 盲听
    await tester.tap(find.text('双语'));
    await tester.pumpAndSettle();
    expect(find.text('纯英'), findsOneWidget);
    expect(find.text('欢迎来学习'), findsNothing);

    await tester.tap(find.text('纯英'));
    await tester.pumpAndSettle();
    expect(find.text('盲听'), findsOneWidget);

    // Toggle single sentence loop
    await tester.tap(find.byTooltip('单句循环'));
    await tester.pumpAndSettle();
    expect(playback.singleSentenceLoop, isTrue);

    // Star first sentence
    await tester.tap(find.byIcon(Icons.star_border).first);
    await tester.pumpAndSettle();
    expect(playback.starredIndices.contains(0), isTrue);

    // Blind mode allows single-sentence peek without leaving blind mode
    expect(find.text('偷看本句'), findsWidgets);
    await tester.tap(find.text('偷看本句').first);
    await tester.pumpAndSettle();
    expect(find.text('欢迎来学习'), findsOneWidget);

    // Rewind 5s and replay current sentence buttons exist
    expect(find.byTooltip('后退 5 秒'), findsOneWidget);
    expect(find.byTooltip('重播本句'), findsOneWidget);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  test('MobileAppState decouples 5Hz playback position ticks from global listeners', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_decouple_');
    try {
      final store = await MobileLocalStore.openForUser(tempDir.path, 'u-dec');
      final playback = FakePlaybackController();
      final state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: playback,
      );
      var appNotifyCount = 0;
      state.addListener(() => appNotifyCount++);

      const ep = MobileListeningEpisode(
        id: 'ep-1',
        series: 'S1',
        title: 'Episode 1',
        duration: 20,
        sentenceCount: 1,
        audioFile: 'a.mp3',
        audioExt: '.mp3',
        audioSizeBytes: 100,
        audioSha256: 'abc',
      );
      final f = File('${tempDir.path}/a.mp3')..writeAsBytesSync([1, 2]);
      await playback.loadEpisode(
        episode: ep,
        localAudioFile: f,
        subtitles: const [
          MobileSubtitleItem(index: 1, start: 0, end: 5, text: 'Hello'),
        ],
      );
      expect(appNotifyCount, 1); // Episode change notifies once

      // 20 rapid position ticks must NOT trigger MobileAppState rebuilds
      for (var i = 1; i <= 20; i++) {
        playback.emitPositionTick(Duration(milliseconds: i * 200));
      }
      expect(appNotifyCount, 1);

      await store.close();
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets('ListeningPlayerScreen fits 360dp narrow screen at 1.3x text scale without overflow and preserves title space', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late Directory tempDir;
    late MobileLocalStore store;
    late FakePlaybackController playback;
    late MobileAppState state;

    const ep = MobileListeningEpisode(
      id: 'ep-narrow-1',
      series: 'BBC 6 Minute English',
      title: 'How Deep Sleep Consolidates Long-Term Memory',
      duration: 60.0,
      sentenceCount: 2,
      audioFile: 'audio.mp3',
      audioExt: '.mp3',
      audioSizeBytes: 2048,
      audioSha256: 'deadbeef',
      isDemo: false,
    );

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_listen_narrow_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-narrow');
      playback = FakePlaybackController();
      final dummyFile = File('${tempDir.path}/dummy.mp3')..writeAsBytesSync([1, 2]);
      await playback.loadEpisode(
        episode: ep,
        localAudioFile: dummyFile,
        subtitles: const [
          MobileSubtitleItem(index: 1, start: 0, end: 5, text: 'First sentence', zh: '第一句'),
          MobileSubtitleItem(index: 2, start: 5.5, end: 10, text: 'Second sentence', zh: '第二句'),
        ],
      );
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: playback,
      );
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(360, 740),
              textScaler: TextScaler.linear(1.3),
            ),
            child: ListeningPlayerScreen(episode: ep, autoPrepare: false),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final titleWidth = tester.getSize(find.text(ep.title)).width;
    expect(titleWidth, greaterThanOrEqualTo(125.0));

    // All primary and secondary controls remain reachable
    expect(find.byTooltip('单句循环'), findsOneWidget);
    expect(find.byTooltip('后退 5 秒'), findsOneWidget);
    expect(find.byTooltip('重播本句'), findsOneWidget);
    expect(find.byTooltip('更多操作'), findsOneWidget);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('MiniPlayerBar shows slim progress bar and preserves >=135dp title width on 360dp screen', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late Directory tempDir;
    late MobileLocalStore store;
    late FakePlaybackController playback;
    late MobileAppState state;

    const ep = MobileListeningEpisode(
      id: 'ep-mini-1',
      series: 'Series',
      title: 'Long Episode Title For Narrow Phone Display',
      duration: 60.0,
      sentenceCount: 2,
      audioFile: 'audio.mp3',
      audioExt: '.mp3',
      audioSizeBytes: 1024,
      audioSha256: 'abc12345',
    );

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_mini_narrow_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-mini');
      playback = FakePlaybackController();
      final dummyFile = File('${tempDir.path}/dummy.mp3')..writeAsBytesSync([1, 2]);
      await playback.loadEpisode(
        episode: ep,
        localAudioFile: dummyFile,
        subtitles: const [
          MobileSubtitleItem(index: 1, start: 0, end: 5, text: 'Active subtitle line here'),
        ],
      );
      playback.emitPositionTick(const Duration(seconds: 30));
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: playback,
      );
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(
          home: Scaffold(
            bottomNavigationBar: MiniPlayerBar(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final progressFinder = find.descendant(
      of: find.byType(MiniPlayerBar),
      matching: find.byType(LinearProgressIndicator),
    );
    expect(progressFinder, findsOneWidget);
    final indicator = tester.widget<LinearProgressIndicator>(progressFinder);
    expect(indicator.value, closeTo(0.5, 0.02));

    final titleWidth = tester.getSize(find.text(ep.title)).width;
    expect(titleWidth, greaterThanOrEqualTo(135.0));
    expect(find.byTooltip('上一句'), findsNothing);
    expect(find.byTooltip('下一句'), findsOneWidget);
    expect(find.byTooltip('关闭播放器'), findsOneWidget);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ListeningPlayerScreen syncs only-starred filter to playback controller', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late FakePlaybackController playback;
    late MobileAppState state;

    const ep = MobileListeningEpisode(
      id: 'ep-star-sync',
      series: 'Series',
      title: 'Star Sync Episode',
      duration: 20.0,
      sentenceCount: 3,
      audioFile: 'audio.mp3',
      audioExt: '.mp3',
      audioSizeBytes: 1024,
      audioSha256: 'abc12345',
    );
    const subs = [
      MobileSubtitleItem(index: 1, start: 0.0, end: 4.0, text: 'Starred one', zh: '难句一'),
      MobileSubtitleItem(index: 2, start: 4.5, end: 8.0, text: 'Normal middle', zh: '普通二'),
      MobileSubtitleItem(index: 3, start: 8.5, end: 12.0, text: 'Starred three', zh: '难句三'),
    ];

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_star_sync_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-star');
      playback = FakePlaybackController();
      final dummyFile = File('${tempDir.path}/dummy.mp3')..writeAsBytesSync([1, 2]);
      await playback.loadEpisode(
        episode: ep,
        localAudioFile: dummyFile,
        subtitles: subs,
        initialProgress: const MobileEpisodeProgress(
          episodeId: 'ep-star-sync',
          starredIndices: [0, 2],
          updatedAt: '2026-12-24T00:00:00Z',
        ),
      );
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: playback,
      );
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(
          home: ListeningPlayerScreen(episode: ep, autoPrepare: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(playback.onlyStarredPlayback, isFalse);
    expect(find.text('普通二'), findsOneWidget);

    // Enable only-starred filter
    await tester.tap(find.byTooltip('仅看难句'));
    await tester.pumpAndSettle();

    expect(playback.onlyStarredPlayback, isTrue);
    expect(find.text('普通二'), findsNothing);
    expect(find.text('难句一'), findsOneWidget);
    expect(find.text('难句三'), findsOneWidget);

    // Next sentence skips unstarred sentence 1 and lands on sentence 2
    await tester.tap(find.byTooltip('下一句'));
    await tester.pumpAndSettle();
    expect(playback.activeSentenceIndex, 2);

    // Disable only-starred filter
    await tester.tap(find.byTooltip('显示全部句子'));
    await tester.pumpAndSettle();
    expect(playback.onlyStarredPlayback, isFalse);
    expect(find.text('普通二'), findsOneWidget);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ListeningPlayerScreen offers cancel download button and cancels active download on back', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;
    final cloud = _CancellableAudioCloudClient();

    const ep = MobileListeningEpisode(
      id: 'ep-cancel-ui',
      series: 'Series',
      title: 'Cancellable Episode',
      duration: 60.0,
      sentenceCount: 1,
      audioFile: 'audio.mp3',
      audioExt: '.mp3',
      audioSizeBytes: 1024,
      audioSha256: '',
    );

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_cancel_ui_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-cui');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: cloud,
        dictionary: MobileOfflineDictionary(),
        playback: FakePlaybackController(),
      );
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  Navigator.of(ctx).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ListeningPlayerScreen(
                        episode: ep,
                        autoPrepare: true,
                      ),
                    ),
                  );
                },
                child: const Text('Open Slow Episode'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Slow Episode'));
    await tester.pump();
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!cloud.downloadStarted.isCompleted &&
        DateTime.now().isBefore(deadline)) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }

    expect(cloud.downloadStarted.isCompleted, isTrue);
    expect(find.text('取消下载'), findsOneWidget);
    expect(cloud.capturedToken, isNotNull);
    expect(cloud.capturedToken!.isCancelled, isFalse);

    // Popping screen (back navigation) cancels the active audio download
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(cloud.capturedToken!.isCancelled, isTrue);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ListeningPlayerScreen honors initialSentenceIndex when jumping from Vocab', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late FakePlaybackController playback;
    late MobileAppState state;

    const ep = MobileListeningEpisode(
      id: 'ep-jump-1',
      series: 'Series',
      title: 'Jump Back Episode',
      duration: 20.0,
      sentenceCount: 3,
      audioFile: 'audio.mp3',
      audioExt: '.mp3',
      audioSizeBytes: 1024,
      audioSha256: 'abc12345',
    );
    const subs = [
      MobileSubtitleItem(index: 1, start: 0.0, end: 4.0, text: 'Alpha sentence', zh: '第一句'),
      MobileSubtitleItem(index: 2, start: 4.5, end: 8.0, text: 'Beta sentence', zh: '第二句'),
      MobileSubtitleItem(index: 3, start: 8.5, end: 12.0, text: 'Gamma target sentence', zh: '第三句'),
    ];

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_listen_jump_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-jump');
      playback = FakePlaybackController();
      final dummyFile = File('${tempDir.path}/dummy.mp3')..writeAsBytesSync([1, 2]);
      await playback.loadEpisode(
        episode: ep,
        localAudioFile: dummyFile,
        subtitles: subs,
      );
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: playback,
      );
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(
          home: ListeningPlayerScreen(
            episode: ep,
            autoPrepare: false,
            initialSentenceIndex: 2,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(playback.activeSentenceIndex, 2);
    expect(playback.isPlaying, isFalse);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ListeningPlayerScreen supports shadowing pause, A-B loop, extended speeds, subtitle search, and transcript export', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late FakePlaybackController playback;
    late MobileAppState state;

    const ep = MobileListeningEpisode(
      id: 'ep-parity-1',
      series: 'Tech Talks',
      title: 'Memory Consolidation Basics',
      duration: 20.0,
      sentenceCount: 3,
      audioFile: 'audio.mp3',
      audioExt: '.mp3',
      audioSizeBytes: 1024,
      audioSha256: 'abc12345',
    );
    const subs = [
      MobileSubtitleItem(index: 1, start: 0.0, end: 4.0, text: 'Sleep shapes human memory.', zh: '睡眠塑造人类记忆。'),
      MobileSubtitleItem(index: 2, start: 4.5, end: 8.0, text: 'Neural synapses grow stronger.', zh: '神经突触变得更强。'),
      MobileSubtitleItem(index: 3, start: 8.5, end: 12.0, text: 'Practice reinforces recall.', zh: '练习会巩固回忆。'),
    ];

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_listen_parity_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-par');
      playback = FakePlaybackController();
      final dummyFile = File('${tempDir.path}/dummy.mp3')..writeAsBytesSync([1, 2]);
      await playback.loadEpisode(
        episode: ep,
        localAudioFile: dummyFile,
        subtitles: subs,
      );
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: playback,
      );
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(
          home: ListeningPlayerScreen(episode: ep, autoPrepare: false),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Shadowing pause toggle works
    await tester.tap(find.byTooltip('逐句停顿跟读'));
    await tester.pumpAndSettle();
    expect(playback.pauseAfterEachSentence, isTrue);

    // A-B loop cycling: first tap sets A=0, jump to 2, second tap sets B=2, third clears
    await tester.tap(find.byTooltip('A-B 区间循环'));
    await tester.pumpAndSettle();
    expect(playback.abLoopStartIndex, 0);
    expect(playback.abLoopEndIndex, isNull);
    await playback.jumpToSentence(2, autoPlay: false);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('A-B 区间循环'));
    await tester.pumpAndSettle();
    expect(playback.abLoopStartIndex, 0);
    expect(playback.abLoopEndIndex, 2);

    // Extended speed menu includes 0.5x and 2.0x
    await tester.tap(find.text('1.0x'));
    await tester.pumpAndSettle();
    expect(find.text('0.5x 语速'), findsOneWidget);
    expect(find.text('2.0x 语速'), findsOneWidget);
    await tester.tap(find.text('2.0x 语速'));
    await tester.pumpAndSettle();
    expect(playback.speed, 2.0);

    // Subtitle search via More menu
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('搜索字幕'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('listening_search_subtitle_field')),
      'synapses',
    );
    await tester.pumpAndSettle();
    expect(find.text('1/1'), findsOneWidget);
    await tester.tap(find.byTooltip('关闭字幕搜索'));
    await tester.pumpAndSettle();

    // Convert episode transcript to reading article
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await _tapAndWaitForNotify(
      tester,
      find.text('转为精读文章'),
      state,
      () => state.articles.any(
        (a) =>
            a.title == ep.title &&
            a.sourceType == 'transcript' &&
            a.content.contains('Neural synapses grow stronger.'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      state.articles.any(
        (a) =>
            a.title == ep.title &&
            a.sourceType == 'transcript' &&
            a.content.contains('Neural synapses grow stronger.'),
      ),
      isTrue,
    );

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ListeningTab shows continue banner, listened duration stats, and cellular download confirmation', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_ltab_parity_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-ltp');
      await store.upsertEpisodes(const [
        MobileListeningEpisode(
          id: 'ep-a',
          series: 'Daily News',
          title: 'Morning Briefing',
          duration: 180.0,
          sentenceCount: 20,
          audioFile: 'audio.mp3',
          audioExt: '.mp3',
          audioSizeBytes: 2 * 1024 * 1024,
          audioSha256: 'aaaa1111',
        ),
        MobileListeningEpisode(
          id: 'ep-b',
          series: 'Daily News',
          title: 'Evening Recap',
          duration: 120.0,
          sentenceCount: 12,
          audioFile: 'audio.mp3',
          audioExt: '.mp3',
          audioSizeBytes: 1500000,
          audioSha256: 'bbbb2222',
        ),
      ]);
      await store.upsertEpisodeProgress(
        const MobileEpisodeProgress(
          episodeId: 'ep-a',
          positionMs: 45000,
          durationMs: 180000,
          activeSentenceIndex: 5,
          totalSentences: 20,
          maxReachedIndex: 6,
          listenedSeconds: 780, // 13 minutes
          completed: false,
          lastStudiedAt: '2026-12-24T10:00:00Z',
          updatedAt: '2026-12-24T10:00:00Z',
        ),
      );
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: FakePlaybackController(),
        cellularCheckOverride: () async => true,
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: ListeningTab()),
      ),
    );
    await tester.pumpAndSettle();

    // Overview stats show total listened minutes and continue-listening CTA
    expect(find.text('13 分钟'), findsOneWidget);
    expect(find.text('继续精听'), findsOneWidget);

    // Triggering pre-cache on cellular network opens confirmation dialog
    await tester.tap(find.byTooltip('更多操作').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('预先缓存音频'));
    await tester.pumpAndSettle();
    expect(find.text('移动数据下载提醒'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });
}
