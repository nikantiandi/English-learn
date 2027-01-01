import 'dart:convert';
import 'dart:io';

import 'package:english_learn_mobile/data/mobile_local_store.dart';
import 'package:english_learn_mobile/models/models.dart';
import 'package:english_learn_mobile/screens/article_reader_screen.dart';
import 'package:english_learn_mobile/screens/listening_player_screen.dart';
import 'package:english_learn_mobile/screens/mobile_shell_screen.dart';
import 'package:english_learn_mobile/screens/vocab_tab.dart';
import 'package:english_learn_mobile/services/listening_audio_handler.dart';
import 'package:english_learn_mobile/services/mobile_audio_cache.dart';
import 'package:english_learn_mobile/services/mobile_cloud_client.dart';
import 'package:english_learn_mobile/services/mobile_offline_dictionary.dart';
import 'package:english_learn_mobile/services/mobile_vocab_exporter.dart';
import 'package:english_learn_mobile/state/mobile_app_state.dart';
import 'package:english_learn_mobile/theme/mobile_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _OptStubPlayback extends ChangeNotifier
    implements ListeningPlaybackController {
  @override
  int? get abLoopEndIndex => null;
  @override
  int? get abLoopStartIndex => null;
  @override
  int get activeSentenceIndex => 0;
  @override
  MobileListeningEpisode? get currentEpisode => null;
  @override
  Duration get duration => Duration.zero;
  @override
  bool get isPlaying => false;
  @override
  bool get onlyStarredPlayback => false;
  @override
  bool get pauseAfterEachSentence => false;
  @override
  Duration get position => Duration.zero;
  @override
  bool get singleSentenceLoop => false;
  @override
  bool get sleepAtEpisodeEnd => false;
  @override
  Duration? get sleepTimerRemaining => null;
  @override
  ValueNotifier<Duration?> get sleepTimerListenable => ValueNotifier(null);
  @override
  double get speed => 1.0;
  @override
  Set<int> get starredIndices => const {};
  @override
  List<MobileSubtitleItem> get subtitles => const [];

  @override
  void clearAbLoop() {}
  @override
  void cycleAbLoop() {}
  @override
  Future<void> jumpToSentence(int index, {bool autoPlay = true}) async {}
  @override
  Future<void> loadEpisode({
    required MobileListeningEpisode episode,
    required File localAudioFile,
    required List<MobileSubtitleItem> subtitles,
    MobileEpisodeProgress? initialProgress,
    ProgressPersistCallback? onPersistProgress,
    Uri? artUri,
  }) async {}
  @override
  Future<void> nextSentence() async {}
  @override
  Future<void> pausePlayback() async {}
  @override
  Future<void> previousSentence() async {}
  @override
  Future<void> replayCurrentSentence() async {}
  @override
  Future<void> seek(Duration target) async {}
  @override
  Future<void> seekRelative(Duration delta) async {}
  @override
  void setOnlyStarredPlayback(bool enabled) {}
  @override
  void setSleepTimer(Duration? duration, {bool stopAtEpisodeEnd = false}) {}
  @override
  Future<void> setSpeed(double rate) async {}
  @override
  Future<void> stopAndClear() async {}
  @override
  void togglePauseAfterEachSentence() {}
  @override
  Future<void> togglePlayPause() async {}
  @override
  void toggleSingleLoop() {}
  @override
  Future<void> toggleStar(int sentenceIndex) async {}
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('MobileVocabExporter builds Anki TSV, UTF-8 BOM CSV, and Markdown', () {
    const words = [
      MobileSavedWord(
        id: 'w1',
        lemma: 'ephemeral',
        definition: 'adj. 短暂的；瞬息的',
        pronunciation: '/ɪˈfem.ər.əl/',
        contextMeaning: '转瞬即逝的',
        sentence: 'Fame is often "ephemeral".',
        sentenceTranslation: '名声往往转瞬即逝。',
        note: '常用于作文',
        sourceType: 'reading',
        sourceTitle: 'Time Essay',
        createdAt: '2026-12-26T00:00:00Z',
        updatedAt: '2026-12-26T00:00:00Z',
      ),
    ];

    final tsv = MobileVocabExporter.buildAnkiTsv(words);
    expect(tsv, contains('#separator:tab'));
    expect(tsv, contains('ephemeral\t'));
    expect(tsv, contains('english-learn::reading'));

    final csv = MobileVocabExporter.buildCsv(words);
    expect(csv.startsWith('\uFEFF'), isTrue);
    expect(csv, contains('""ephemeral""'));
    expect(csv, contains('转瞬即逝的'));

    final md = MobileVocabExporter.buildMarkdown(words);
    expect(md, contains('## ephemeral `/ɪˈfem.ər.əl/`'));
    expect(md, contains('**语境义**：转瞬即逝的'));
  });

  test('MobileReaderSettings persists bilingualMode and MobileAppState persists accent, autoFollow, and reading duration', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_opt_prefs_');
    try {
      final store = await MobileLocalStore.openForUser(tempDir.path, 'u-opt');
      final state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _OptStubPlayback(),
        dbBaseDirOverride: tempDir.path,
      );
      await state.setPreferUkAccent(true);
      await state.setListeningAutoFollow(false);
      await state.updateReaderSettings(
        state.readerSettings.copyWith(bilingualMode: true),
      );
      await state.recordReadingDuration(45);

      expect(state.preferUkAccent, isTrue);
      expect(state.listeningAutoFollow, isFalse);
      expect(state.readerSettings.bilingualMode, isTrue);
      expect(state.todayReadingSeconds, 45);
      expect(state.isCheckedInToday, isTrue);

      final raw = jsonDecode(
        await File('${tempDir.path}/mobile_ui_prefs.json').readAsString(),
      ) as Map<String, dynamic>;
      expect(raw['preferUkAccent'], isTrue);
      expect(raw['listeningAutoFollow'], isFalse);
      expect((raw['readerSettings'] as Map)['bilingualMode'], isTrue);
      await store.close();
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets('MobileShellScreen uses NavigationRail on wide screens and NavigationBar on phones', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;
    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_opt_rail_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-rail');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _OptStubPlayback(),
      );
    });

    tester.view.physicalSize = const Size(1024, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: MaterialApp(
          theme: buildMobileAppTheme(),
          home: const MobileShellScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    tester.view.physicalSize = const Size(400, 820);
    await tester.pumpAndSettle();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ArticleReaderScreen toggles inline bilingual paragraph translation from synced ai_cache', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;
    const article = MobileReadingArticle(
      id: 'art-bi-1',
      title: 'Bilingual Test',
      content: 'First English sentence.',
      sourceType: 'sample',
      wordCount: 3,
      createdAt: '2026-12-26T00:00:00Z',
      updatedAt: '2026-12-26T00:00:00Z',
    );
    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_opt_bi_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-bi');
      await store.upsertArticle(article);
      await store.db.insert('ai_cache', {
        'cache_key': 'translate|First English sentence.',
        'kind': 'translate',
        'article_id': 'art-bi-1',
        'content': '第一句英文翻译。',
        'created_at': '2026-12-26T00:00:00Z',
      });
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _OptStubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: MaterialApp(
          theme: buildMobileAppTheme(),
          home: const ArticleReaderScreen(article: article),
        ),
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 80)));
    await tester.pumpAndSettle();

    expect(find.text('第一句英文翻译。'), findsNothing);
    await tester.tap(find.byTooltip('开启段落双语'));
    await tester.pumpAndSettle();
    expect(find.text('第一句英文翻译。'), findsOneWidget);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('VocabTab keeps search filter chip visible in flashcard mode and exports CSV', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;
    String? exportedFileName;
    String? exportedContent;
    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_opt_vocab_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-voc');
      await store.upsertSavedWord(
        const MobileSavedWord(
          id: 'vw1',
          lemma: 'resilient',
          definition: 'adj. 有韧性的',
          sourceType: 'reading',
          createdAt: '2026-12-26T01:00:00Z',
          updatedAt: '2026-12-26T01:00:00Z',
        ),
      );
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _OptStubPlayback(),
        shareFileOverride: (fileName, content, mimeType) async {
          exportedFileName = fileName;
          exportedContent = content;
          return true;
        },
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: MaterialApp(
          theme: buildMobileAppTheme(),
          home: const VocabTab(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('vocab_search_field')),
      'resil',
    );
    await tester.pump(const Duration(milliseconds: 220));
    await tester.pumpAndSettle();

    await tester.tap(find.text('闪卡'));
    await tester.pumpAndSettle();
    expect(find.text('搜索：resil'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('vocab_export_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('导出 CSV 表格 (.csv)'));
    await tester.pumpAndSettle();

    expect(exportedFileName, 'vocab_export.csv');
    expect(exportedContent, contains('resilient'));

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ListeningPlayerScreen exposes auto-follow toggle in menu', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;
    const ep = MobileListeningEpisode(
      id: 'ep-af-1',
      series: 'Test',
      title: 'Auto Follow Test',
      duration: 60,
      sentenceCount: 1,
      audioFile: 'a.mp3',
      audioExt: '.mp3',
      audioSizeBytes: 100,
      audioSha256: 'abc',
    );
    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_opt_af_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-af');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _OptStubPlayback(),
      );
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: MaterialApp(
          theme: buildMobileAppTheme(),
          home: const ListeningPlayerScreen(
            episode: ep,
            autoPrepare: false,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    expect(find.text('关闭自动跟随'), findsOneWidget);
    await tester.tap(find.text('关闭自动跟随'));
    await tester.pumpAndSettle();
    expect(state.listeningAutoFollow, isFalse);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  test('recordVocabReview and updateReadingProgress commit state atomically after dirty count query', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_opt_atomic_');
    final store = await MobileLocalStore.openForUser(tempDir.path, 'u-atomic');
    try {
      await store.upsertArticle(
        const MobileReadingArticle(
          id: 'art-atomic',
          title: 'Atomic Progress',
          content: 'Paragraph one.',
          sourceType: 'manual',
          wordCount: 2,
          createdAt: '2026-12-26T01:00:00Z',
          updatedAt: '2026-12-26T01:00:00Z',
        ),
      );
      await store.upsertSavedWord(
        const MobileSavedWord(
          id: 'w-atomic',
          lemma: 'atomic',
          definition: 'adj. 原子的',
          sourceType: 'reading',
          createdAt: '2026-12-26T01:00:00Z',
          updatedAt: '2026-12-26T01:00:00Z',
        ),
      );
      // Clear dirty flags so initial pendingSyncCount is 0.
      await store.db.execute('UPDATE articles SET sync_dirty = 0');
      await store.db.execute('UPDATE saved_words SET sync_dirty = 0');

      final state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _OptStubPlayback(),
      );
      await state.reloadLocalData();
      expect(state.pendingSyncCount, 0);

      // Observe state during recordVocabReview: the instant vocabReviewStates
      // contains 'w-atomic', pendingSyncCount must already be updated and no
      // further store queries should remain in flight.
      var reviewNotified = false;
      void onReviewNotify() {
        if (state.vocabReviewStates.containsKey('w-atomic')) {
          reviewNotified = true;
        }
      }
      state.addListener(onReviewNotify);
      final reviewFuture = state.recordVocabReview('w-atomic', mastered: true);
      while (!state.vocabReviewStates.containsKey('w-atomic')) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(state.pendingSyncCount, greaterThanOrEqualTo(1));
      expect(reviewNotified, isTrue);
      await reviewFuture;
      state.removeListener(onReviewNotify);

      // Now verify updateReadingProgress commits atomically and closing store
      // immediately once readingProgress becomes visible never throws.
      var progressNotified = false;
      void onProgressNotify() {
        if (state.readingProgress.containsKey('art-atomic')) {
          progressNotified = true;
        }
      }
      state.addListener(onProgressNotify);
      final progressFuture = state.updateReadingProgress(
        articleId: 'art-atomic',
        paragraphIndex: 0,
        percent: 0.5,
      );
      while (!state.readingProgress.containsKey('art-atomic')) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(progressNotified, isTrue);
      expect(state.pendingSyncCount, greaterThanOrEqualTo(2));
      await store.close();
      await progressFuture;
      state.removeListener(onProgressNotify);
    } finally {
      if (store.db.isOpen) {
        await store.close();
      }
      await tempDir.delete(recursive: true);
    }
  });
}
