import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:english_learn_mobile/data/mobile_local_store.dart';
import 'package:english_learn_mobile/main.dart';
import 'package:english_learn_mobile/models/models.dart';
import 'package:english_learn_mobile/screens/article_reader_screen.dart';
import 'package:english_learn_mobile/screens/auth_screen.dart';
import 'package:english_learn_mobile/screens/import_article_sheet.dart';
import 'package:english_learn_mobile/screens/mobile_shell_screen.dart';
import 'package:english_learn_mobile/screens/profile_tab.dart';
import 'package:english_learn_mobile/screens/reading_tab.dart';
import 'package:english_learn_mobile/screens/vocab_tab.dart';
import 'package:english_learn_mobile/services/listening_audio_handler.dart';
import 'package:english_learn_mobile/services/mobile_audio_cache.dart';
import 'package:english_learn_mobile/services/mobile_cloud_client.dart';
import 'package:english_learn_mobile/services/mobile_offline_dictionary.dart';
import 'package:english_learn_mobile/services/mobile_url_article_fetcher.dart';
import 'package:english_learn_mobile/state/mobile_app_state.dart';
import 'package:english_learn_mobile/theme/mobile_theme.dart';
import 'package:english_learn_mobile/widgets/reader_annotation_dialogs.dart';
import 'package:english_learn_mobile/widgets/reader_markdown_text.dart';
import 'package:english_learn_mobile/widgets/word_lookup_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _StubPlayback extends ChangeNotifier implements ListeningPlaybackController {
  @override
  int activeSentenceIndex = 0;
  @override
  MobileListeningEpisode? currentEpisode;
  @override
  Duration duration = Duration.zero;
  @override
  bool isPlaying = false;
  @override
  Duration position = Duration.zero;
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
  double speed = 1.0;
  @override
  Set<int> starredIndices = {};
  @override
  List<MobileSubtitleItem> subtitles = const [];
  @override
  Duration? sleepTimerRemaining;
  final ValueNotifier<Duration?> _sleepTimerNotifier =
      ValueNotifier<Duration?>(null);
  @override
  ValueListenable<Duration?> get sleepTimerListenable => _sleepTimerNotifier;
  @override
  bool sleepAtEpisodeEnd = false;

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
  Future<void> seek(Duration position) async {}
  @override
  Future<void> seekRelative(Duration delta) async {}
  @override
  void setSleepTimer(Duration? duration, {bool stopAtEpisodeEnd = false}) {}
  @override
  Future<void> setSpeed(double speed) async {}
  @override
  Future<void> stopAndClear() async {}
  @override
  Future<void> togglePlayPause() async {}
  @override
  void toggleSingleLoop() {}
  @override
  void togglePauseAfterEachSentence() {}
  @override
  void cycleAbLoop() {}
  @override
  void clearAbLoop() {}
  @override
  void setOnlyStarredPlayback(bool enabled) {}
  @override
  Future<void> toggleStar(int sentenceIndex) async {}
}

class _FakeUrlFetcher extends MobileUrlArticleFetcher {
  @override
  Future<FetchedMobileArticle> fetchArticle(String rawUrl) async {
    return FetchedMobileArticle(
      title: 'Fetched Remote Article',
      content: 'Paragraph one from remote webpage.\n\nParagraph two for study.',
      sourceUrl: rawUrl,
      siteName: 'Example News',
      author: 'Alex',
    );
  }
}

class _FakeHealthCloudClient extends MobileCloudClient {
  _FakeHealthCloudClient({this.fail = false});

  bool fail;

  @override
  Future<CloudServerHealth> checkHealth(String serverUrl) async {
    if (fail) {
      throw const MobileCloudException('无法连接服务器');
    }
    return const CloudServerHealth(
      status: 'ok',
      version: '2.1.0',
      allowRegister: true,
      inviteCodeRequired: false,
    );
  }
}

class _SlowPasswordCloudClient extends MobileCloudClient {
  _SlowPasswordCloudClient(this._completer);

  final Completer<void> _completer;
  int calls = 0;

  @override
  Future<void> changePassword({
    required String serverUrl,
    required String token,
    required String oldPassword,
    required String newPassword,
  }) async {
    calls++;
    await _completer.future;
  }
}

class _FakeExtractingDictionary extends MobileOfflineDictionary {
  _FakeExtractingDictionary(
    this._completer, {
    this.entriesByWord = const {},
    this.prefixSuggestions = const [],
  });

  final Completer<MobileDictionaryEntry?> _completer;
  final Map<String, MobileDictionaryEntry> entriesByWord;
  final List<MobileDictionarySuggestion> prefixSuggestions;
  final ValueNotifier<DictionaryInitState> _fakeStatus =
      ValueNotifier<DictionaryInitState>(DictionaryInitState.extracting);

  @override
  DictionaryInitState get status => _fakeStatus.value;

  @override
  ValueListenable<DictionaryInitState> get statusListenable => _fakeStatus;

  void markReady() => _fakeStatus.value = DictionaryInitState.ready;

  @override
  Future<MobileDictionaryEntry?> lookup(String rawWord) {
    final key = rawWord.trim().toLowerCase();
    if (entriesByWord.containsKey(key)) {
      return Future.value(entriesByWord[key]);
    }
    return _completer.future;
  }

  @override
  Future<List<MobileDictionarySuggestion>> suggestPrefix(
    String prefix, {
    int limit = 12,
  }) async {
    final p = prefix.trim().toLowerCase();
    if (p.isEmpty) return const [];
    return prefixSuggestions
        .where((s) => s.word.toLowerCase().startsWith(p))
        .take(limit)
        .toList();
  }
}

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

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() predicate, {
  Listenable? afterNotify,
  Duration timeout = const Duration(seconds: 5),
  Duration step = const Duration(milliseconds: 20),
}) async {
  var notified = afterNotify == null;
  void onNotify() => notified = true;
  afterNotify?.addListener(onNotify);
  try {
    final deadline = DateTime.now().add(timeout);
    while (!(notified && predicate())) {
      if (DateTime.now().isAfter(deadline)) {
        throw TestFailure('Timed out waiting for condition after $timeout');
      }
      await tester.runAsync(() => Future<void>.delayed(step));
      await tester.pump();
    }
  } finally {
    afterNotify?.removeListener(onNotify);
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  testWidgets('AuthScreen toggles login/register and reveals collapsible server URL', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_auth_ui_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-auth');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: AuthScreen(autoCheckHealth: false)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('登录'), findsWidgets);
    expect(find.text('注册新账号'), findsOneWidget);

    // Switch to register mode
    await tester.tap(find.text('注册新账号'));
    await tester.pumpAndSettle();
    expect(find.text('确认密码'), findsOneWidget);

    // Expand server URL settings
    await tester.ensureVisible(find.text('服务器地址设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('服务器地址设置'));
    await tester.pumpAndSettle();
    expect(find.text(defaultCloudServerUrl), findsAtLeastNWidgets(1));

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ImportArticleSheet supports paste text and URL fetch preview', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_import_ui_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-imp');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        urlFetcher: _FakeUrlFetcher(),
        playback: _StubPlayback(),
      );
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(
          home: Scaffold(body: ImportArticleSheet()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Switch to URL tab and fetch
    await tester.tap(find.text('粘贴网址'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('import_url_field')),
      'https://example.com/news/1',
    );
    await tester.tap(find.text('抓取预览'));
    await tester.pumpAndSettle();

    expect(find.text('Fetched Remote Article'), findsOneWidget);

    await _tapAndWaitForNotify(
      tester,
      find.text('保存并开始阅读'),
      state,
      () => state.articles.any((a) => a.title == 'Fetched Remote Article'),
    );
    await tester.pumpAndSettle();

    expect(state.articles.any((a) => a.title == 'Fetched Remote Article'), isTrue);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ArticleReaderScreen switches theme and persists paragraph note', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    const article = MobileReadingArticle(
      id: 'art-read-1',
      title: 'Sleep and Learning',
      content: 'Sleep strengthens neural memories across the night.\n\nRest is part of the work.',
      sourceType: 'sample',
      wordCount: 13,
      createdAt: '2026-12-24T00:00:00Z',
      updatedAt: '2026-12-24T00:00:00Z',
    );

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_reader_ui_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-read');
      await store.upsertArticle(article);
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(
          home: ArticleReaderScreen(article: article),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sleep and Learning'), findsAtLeastNWidgets(1));

    // Open display settings and switch to Sepia
    await tester.tap(find.byTooltip('排版与护眼主题'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('护眼'));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.text('护眼'))).pop();
    await tester.pumpAndSettle();

    // Mark article completed
    await _tapAndWaitForNotify(
      tester,
      find.text('标记已读'),
      state,
      () => state.readingProgress['art-read-1']?.isCompleted == true,
    );
    await tester.pumpAndSettle();

    expect(state.readingProgress['art-read-1']?.isCompleted, isTrue);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('VocabTab filters by source and toggles flashcard reveal', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_vocab_ui_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-vocab');
      await store.upsertSavedWord(
        const MobileSavedWord(
          id: 'w1',
          sourceType: 'reading',
          lemma: 'consolidation',
          definition: 'n. 巩固；合并',
          sentence: 'Sleep supports memory consolidation.',
          createdAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );
      await store.upsertSavedWord(
        const MobileSavedWord(
          id: 'w2',
          sourceType: 'listening',
          lemma: 'fluency',
          definition: 'n. 流利；流畅',
          sentence: 'Daily practice builds fluency.',
          createdAt: '2026-12-24T02:00:00Z',
          updatedAt: '2026-12-24T02:00:00Z',
        ),
      );
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: VocabTab()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('consolidation'), findsOneWidget);
    expect(find.text('fluency'), findsOneWidget);

    // Filter to listening only
    await tester.tap(find.widgetWithText(FilterChip, '精听'));
    await tester.pumpAndSettle();
    expect(find.text('fluency'), findsOneWidget);
    expect(find.text('consolidation'), findsNothing);

    // Switch to flashcard mode and flip card
    await tester.tap(find.text('闪卡'));
    await tester.pumpAndSettle();
    expect(find.text('点击卡片显示释义与语境'), findsOneWidget);
    await tester.tap(find.text('fluency'));
    await tester.pumpAndSettle();
    expect(find.text('n. 流利；流畅'), findsOneWidget);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ProfileTab displays account info and clears audio cache', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_prof_ui_');
      final epDir = Directory('${tempDir.path}/episodes')..createSync(recursive: true);
      File('${epDir.path}/demo_12345678.mp3').writeAsBytesSync(List.filled(2048, 1));
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-prof');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: ProfileTab()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Test User'), findsOneWidget);
    expect(find.text('@tester'), findsOneWidget);
    expect(state.audioCacheBytes, 2048);

    // Switch theme style matching desktop options
    await tester.tap(find.text('松纸亮色'));
    await tester.pumpAndSettle();
    expect(state.themeStyle.code, 'pinePaper');

    await tester.scrollUntilVisible(
      find.text('清理音频缓存'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('清理音频缓存'));
    await tester.pumpAndSettle();
    await _tapAndWaitForNotify(
      tester,
      find.text('确认清理'),
      state,
      () => state.audioCacheBytes == 0,
    );
    await tester.pumpAndSettle();

    expect(state.audioCacheBytes, 0);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ReadingTab matches desktop sourceTypes paste and web under mobile filters', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_read_src_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-src');
      await store.upsertArticle(
        const MobileReadingArticle(
          id: 'desk-paste',
          title: 'Desktop Pasted Article',
          content: 'Pasted on Windows.',
          sourceType: 'paste',
          wordCount: 3,
          createdAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );
      await store.upsertArticle(
        const MobileReadingArticle(
          id: 'desk-web',
          title: 'Desktop Web Article',
          content: 'Fetched on Windows.',
          sourceType: 'web',
          wordCount: 3,
          createdAt: '2026-12-24T02:00:00Z',
          updatedAt: '2026-12-24T02:00:00Z',
        ),
      );
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: ReadingTab()),
      ),
    );
    await tester.pumpAndSettle();

    // Filter by 手动粘贴 should include desktop sourceType='paste'
    await tester.tap(find.widgetWithText(FilterChip, '手动粘贴'));
    await tester.pumpAndSettle();
    expect(find.text('Desktop Pasted Article'), findsOneWidget);
    expect(find.text('Desktop Web Article'), findsNothing);

    // Filter by 网页导入 should include desktop sourceType='web'
    await tester.tap(find.widgetWithText(FilterChip, '网页导入'));
    await tester.pumpAndSettle();
    expect(find.text('Desktop Web Article'), findsOneWidget);
    expect(find.text('Desktop Pasted Article'), findsNothing);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ArticleReaderScreen supports in-article search, TOC, and tools sheet', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    const article = MobileReadingArticle(
      id: 'art-rich-1',
      title: 'Deep Sleep Guide',
      content: '# Introduction\n\nSleep consolidates existing knowledge across neural networks.\n\n## Brain Cycles\n\nRest builds stronger memories every night.',
      sourceType: 'sample',
      wordCount: 20,
      createdAt: '2026-12-24T00:00:00Z',
      updatedAt: '2026-12-24T00:00:00Z',
    );

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_rich_reader_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-rich');
      await store.upsertArticle(article);
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(
          home: ArticleReaderScreen(article: article),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // TOC button appears because markdown headings exist
    expect(find.byTooltip('文章目录'), findsOneWidget);
    await tester.tap(find.byTooltip('文章目录'));
    await tester.pumpAndSettle();
    expect(find.text('文章目录 (2)'), findsOneWidget);
    // Track state notifications so any fire-and-forget updateReadingProgress
    // triggered by the TOC scroll jump finishes before store.close().
    var stateNotified = false;
    void onStateNotify() => stateNotified = true;
    state.addListener(onStateNotify);
    try {
      await tester.tap(find.text('Brain Cycles').last);
      await tester.pumpAndSettle();

      // In-article search highlights and reports count
      await tester.tap(find.byTooltip('搜索本篇'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('reader_search_field')),
        'knowledge',
      );
      await tester.pumpAndSettle();
      expect(find.text('1/1'), findsOneWidget);

      // Open notes/words/AI tools sheet
      await tester.tap(find.byTooltip('本篇笔记与生词'));
      await tester.pumpAndSettle();
      expect(find.text('笔记与书签 (0)'), findsOneWidget);
      expect(find.text('本篇生词 (0)'), findsOneWidget);

      // Wait for the TOC-triggered progress write to finish before closing
      // the database so neither upsertProgress nor countPendingDirtyItems races.
      final scrolled = tester
          .stateList<ScrollableState>(find.byType(Scrollable))
          .any((s) => s.position.pixels > 0);
      if (scrolled || state.readingProgress['art-rich-1'] != null || stateNotified) {
        await _pumpUntil(
          tester,
          () => stateNotified && state.readingProgress['art-rich-1'] != null,
        );
      }
    } finally {
      state.removeListener(onStateNotify);
    }

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ReadingTab continueArticle picks most recently read article by progress updatedAt', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_read_cont_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-cont');
      // Article A imported earlier, read MOST recently (10:00)
      await store.upsertArticle(
        const MobileReadingArticle(
          id: 'art-older',
          title: 'Actually Recent Read',
          content: 'Paragraph one for reading test.',
          sourceType: 'manual',
          wordCount: 5,
          createdAt: '2026-12-20T01:00:00Z',
          updatedAt: '2026-12-20T01:00:00Z',
        ),
      );
      // Article B imported later (12-24), read EARLIER (08:00)
      await store.upsertArticle(
        const MobileReadingArticle(
          id: 'art-newer',
          title: 'Newer Imported Older Read',
          content: 'Paragraph two for reading test.',
          sourceType: 'manual',
          wordCount: 5,
          createdAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );
      await store.upsertProgress(
        const MobileReadingProgress(
          articleId: 'art-older',
          paragraphIndex: 0,
          percent: 0.45,
          updatedAt: '2026-12-24T10:00:00Z',
        ),
      );
      await store.upsertProgress(
        const MobileReadingProgress(
          articleId: 'art-newer',
          paragraphIndex: 0,
          percent: 0.2,
          updatedAt: '2026-12-24T08:00:00Z',
        ),
      );
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: ReadingTab()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('继续阅读'));
    await tester.pumpAndSettle();
    // Should open 'Actually Recent Read', NOT 'Newer Imported Older Read'
    expect(find.text('Actually Recent Read'), findsAtLeastNWidgets(1));

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('VocabTab supports undo delete, standalone dictionary trigger, and flashcard mastery', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_vocab_p1_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-vp1');
      await store.upsertSavedWord(
        const MobileSavedWord(
          id: 'w-undo',
          sourceType: 'reading',
          sourceTitle: 'Sleep Guide',
          lemma: 'resilient',
          definition: 'adj. 有韧性的',
          sentence: 'Humans are remarkably resilient.',
          sentenceTranslation: '人类具有惊人的韧性。',
          createdAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: VocabTab()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('人类具有惊人的韧性。'), findsOneWidget);
    expect(find.text('Sleep Guide'), findsOneWidget);
    expect(find.byTooltip('查词典'), findsOneWidget);

    // Delete word and tap 撤销 (Undo)
    await _tapAndWaitForNotify(
      tester,
      find.byTooltip('删除生词'),
      state,
      () => find.text('撤销').evaluate().isNotEmpty,
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('撤销'), findsOneWidget);
    await _tapAndWaitForNotify(
      tester,
      find.text('撤销'),
      state,
      () => find.text('resilient').evaluate().isNotEmpty,
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('resilient'), findsOneWidget);

    // Flashcard mode hides search bar and offers mastery buttons after reveal
    await tester.tap(find.text('闪卡'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('vocab_search_field')), findsNothing);
    expect(find.text('打乱'), findsOneWidget);
    await tester.tap(find.text('resilient'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('再练一次'), findsOneWidget);
    expect(find.text('已掌握'), findsOneWidget);
    await _tapAndWaitForNotify(
      tester,
      find.text('已掌握'),
      state,
      () => state.vocabReviewStates.containsKey('w-undo'),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('已掌握 1'), findsOneWidget);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ProfileTab shows local sync time and confirms before logout', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_prof_logout_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-logout');
      await store.setSyncCursor('last_sync_at', '2026-12-24T04:30:00Z');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: ProfileTab()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('立即双向同步'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    // Never shows raw "UTC" suffix
    expect(find.textContaining('UTC'), findsNothing);
    expect(find.textContaining('上次同步：'), findsOneWidget);

    // Tapping logout opens confirmation dialog rather than immediately logging out
    await tester.scrollUntilVisible(
      find.text('退出登录'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('退出登录'));
    await tester.pumpAndSettle();
    expect(find.textContaining('确定退出当前账号吗'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(state.isAuthenticated, isTrue);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ArticleReaderScreen tools sheet stays open after deleting one annotation', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    const article = MobileReadingArticle(
      id: 'art-ann-stay',
      title: 'Annotation Persistence Test',
      content: 'First paragraph about deliberate practice.\n\nSecond paragraph about retention.',
      sourceType: 'manual',
      wordCount: 10,
      createdAt: '2026-12-24T00:00:00Z',
      updatedAt: '2026-12-24T00:00:00Z',
    );

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_reader_stay_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-stay');
      await store.upsertArticle(article);
      await store.upsertAnnotation(
        const MobileReadingAnnotation(
          id: 'ann-1',
          articleId: 'art-ann-stay',
          paragraphIndex: 0,
          kind: 'note',
          selectedText: 'deliberate practice',
          note: 'First note',
          color: 'green',
          createdAt: '2026-12-24T00:00:00Z',
          updatedAt: '2026-12-24T00:00:00Z',
        ),
      );
      await store.upsertAnnotation(
        const MobileReadingAnnotation(
          id: 'ann-2',
          articleId: 'art-ann-stay',
          paragraphIndex: 1,
          kind: 'note',
          selectedText: 'retention',
          note: 'Second note',
          color: 'blue',
          createdAt: '2026-12-24T00:01:00Z',
          updatedAt: '2026-12-24T00:01:00Z',
        ),
      );
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: ArticleReaderScreen(article: article)),
      ),
    );
    await _pumpUntil(
      tester,
      () => find.byTooltip('本篇笔记与生词').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('本篇笔记与生词'));
    await _pumpUntil(
      tester,
      () => find.text('笔记与书签 (2)').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    expect(find.text('笔记与书签 (2)'), findsOneWidget);

    await _tapAndWaitForNotify(
      tester,
      find.byTooltip('删除标注').first,
      state,
      () => find.text('笔记与书签 (1)').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();

    // Sheet remains open and reflects the updated count (1)
    expect(find.text('笔记与书签 (1)'), findsOneWidget);
    expect(find.text('First note'), findsNothing);
    expect(find.text('Second note'), findsAtLeastNWidgets(1));

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('MobileBootstrapApp renders splash immediately before async init completes', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;
    final bootCompleter = Completer<MobileAppState>();

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_boot_ui_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-boot');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
    });

    await tester.pumpWidget(
      MobileBootstrapApp(initializer: () => bootCompleter.future),
    );
    await tester.pump();

    expect(find.text('English Learn'), findsOneWidget);
    expect(find.text('正在准备学习环境…'), findsOneWidget);

    bootCompleter.complete(state);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.byType(MobileShellScreen), findsOneWidget);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('AuthScreen wraps credentials in AutofillGroup and tests server connection', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;
    final cloud = _FakeHealthCloudClient(fail: false);

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_auth_p2_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-ap2');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: cloud,
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: AuthScreen(autoCheckHealth: false)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AutofillGroup), findsOneWidget);

    await tester.ensureVisible(find.text('服务器地址设置'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('服务器地址设置'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('测试连接'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('测试连接'));
    await tester.pumpAndSettle();
    expect(find.textContaining('连接正常 · 服务版本 2.1.0'), findsOneWidget);

    cloud.fail = true;
    await tester.tap(find.text('测试连接'));
    await tester.pumpAndSettle();
    expect(find.textContaining('连接失败'), findsOneWidget);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('MobileShellScreen guards back press: returns to tab 0 then prompts before exit', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_shell_back_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-back');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: MobileShellScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Switch to 精读 tab (index 1)
    await tester.tap(find.text('精读'));
    await tester.pumpAndSettle();
    final navBefore = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(navBefore.selectedIndex, 1);

    // Back press on tab 1 returns to tab 0 without popping
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final navAfter = tester.widget<NavigationBar>(find.byType(NavigationBar));
    expect(navAfter.selectedIndex, 0);

    // First back press on tab 0 shows double-press hint
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('再按一次返回键退出应用'), findsOneWidget);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ProfileTab supports follow-system theme and large text scale without overflow', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_prof_p2_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-pp2');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(360, 740),
              textScaler: TextScaler.linear(1.6),
            ),
            child: ProfileTab(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('跟随系统深浅色'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('跟随系统深浅色'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('跟随系统深浅色'));
    await tester.pumpAndSettle();
    expect(state.followSystemTheme, isTrue);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('WordLookupSheet shows extraction status and enforces >=48dp touch targets', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;
    final lookupCompleter = Completer<MobileDictionaryEntry?>();
    final fakeDict = _FakeExtractingDictionary(lookupCompleter);

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_dict_p2_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-dp2');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: fakeDict,
        playback: _StubPlayback(),
      );
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(
          home: Scaffold(
            body: WordLookupSheet(
              rawWord: 'resilient',
              sourceType: 'reading',
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('首次启动正在解压离线词典'), findsOneWidget);

    fakeDict.markReady();
    lookupCompleter.complete(
      const MobileDictionaryEntry(
        lemma: 'resilient',
        definition: 'adj. 有弹性的；有韧性的',
        pronunciationUs: '/rɪˈzɪljənt/',
        examples: [
          MobileDictionaryExample(
            en: 'Children are often remarkably resilient.',
            zh: '孩子们往往非常有韧性。',
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    final usSpeakSize = tester.getSize(
      find.ancestor(
        of: find.text('美音'),
        matching: find.byType(InkWell),
      ).first,
    );
    expect(usSpeakSize.width, greaterThanOrEqualTo(48.0));
    expect(usSpeakSize.height, greaterThanOrEqualTo(48.0));

    final exAudioSize = tester.getSize(find.byTooltip('朗读例句'));
    expect(exAudioSize.width, greaterThanOrEqualTo(48.0));
    expect(exAudioSize.height, greaterThanOrEqualTo(48.0));

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ArticleReaderScreen AI cache tab renders structured desktop guide and paragraph study without raw JSON', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    const para0 = 'Sleep consolidates memories into lasting neural networks.';
    const para1 = 'Deliberate practice builds resilient habits over time.';
    const article = MobileReadingArticle(
      id: 'art-ai-ui',
      title: 'Memory Science',
      content: '$para0\n\n$para1',
      sourceType: 'manual',
      wordCount: 15,
      createdAt: '2026-12-24T00:00:00Z',
      updatedAt: '2026-12-24T00:00:00Z',
    );

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_ai_ui_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-ai-ui');
      await store.upsertArticle(article);
      await store.applyRemoteReadingSync({
        'articles': [],
        'progress': [],
        'annotations': [],
        'savedWords': [],
        'aiCache': [
          {
            'key': 'guide|art-ai-ui|2026-12-24T00:00:00Z',
            'kind': 'guide',
            'content': '''{
              "paragraph_summaries": [
                {"paragraph_index": 0, "main_idea": "说明睡眠巩固记忆的核心机制", "structure_role": "提出论点"}
              ],
              "collocations": [
                {"phrase": "consolidate memories", "meaning": "巩固记忆", "example": "Sleep consolidates memories."}
              ],
              "questions": [
                {
                  "question": "What does sleep strengthen?",
                  "options": ["Neural networks", "Muscle mass"],
                  "correct_option_index": 0,
                  "answer": "A",
                  "explanation": "Paragraph 1 states sleep forms lasting neural networks."
                }
              ]
            }''',
            'createdAt': '2026-12-24T01:00:00Z',
          },
          {
            'key': 'paragraph-study-v1|$para1',
            'kind': 'paragraph-study-v1',
            'content': '''{
              "discourse_role": "总结延伸",
              "logic_summary": "点明刻意练习与韧性习惯的长期关系",
              "difficult_sentences": [
                {
                  "sentence": "$para1",
                  "clause_tags": ["主谓宾"],
                  "backbone": "Practice builds habits",
                  "modifiers": ["over time 时间状语"],
                  "translation": "刻意练习随时间推移建立有韧性的习惯。",
                  "exam_point": "resilient 常考熟词僻义"
                }
              ],
              "key_expressions": [
                {"phrase": "deliberate practice", "meaning": "刻意练习", "tag": "高频词块"}
              ]
            }''',
            'createdAt': '2026-12-24T01:01:00Z',
          },
          {
            'key': 'translate|$para0',
            'kind': 'translate',
            'content': '睡眠会将记忆巩固为持久的神经网络。',
            'createdAt': '2026-12-24T01:02:00Z',
          },
          {
            'key': 'context-v2|resilient|$para1',
            'kind': 'context-v2',
            'content': '语境义：有韧性的、能持续恢复的。',
            'createdAt': '2026-12-24T01:03:00Z',
          },
        ],
        'serverTime': '2026-12-24T01:05:00Z',
      });
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: ArticleReaderScreen(article: article)),
      ),
    );
    await tester.tap(find.byTooltip('本篇笔记与生词'));
    await _pumpUntil(
      tester,
      () => find.text('AI 精读 (4)').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();

    expect(find.text('AI 精读 (4)'), findsOneWidget);
    await tester.tap(find.text('AI 精读 (4)'));
    await tester.pumpAndSettle();

    // Must render structured content, NOT raw JSON keys
    expect(find.textContaining('"paragraph_summaries"'), findsNothing);
    expect(find.textContaining('"logic_summary"'), findsNothing);
    expect(find.text('全文导读'), findsOneWidget);
    expect(find.text('说明睡眠巩固记忆的核心机制'), findsOneWidget);
    expect(find.text('consolidate memories'), findsOneWidget);

    // Comprehension question hides explanation until revealed
    final aiListScrollable = find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first;
    await tester.scrollUntilVisible(
      find.textContaining('What does sleep strengthen?'),
      160,
      scrollable: aiListScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Paragraph 1 states'), findsNothing);
    await tester.tap(find.text('查看答案与解析'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Paragraph 1 states'), findsOneWidget);

    // Paragraph study & translation & context word render cleanly
    await tester.scrollUntilVisible(
      find.text('睡眠会将记忆巩固为持久的神经网络。'),
      200,
      scrollable: aiListScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('睡眠会将记忆巩固为持久的神经网络。'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('点明刻意练习与韧性习惯的长期关系'),
      200,
      scrollable: aiListScrollable,
    );
    await tester.pumpAndSettle();
    expect(find.text('点明刻意练习与韧性习惯的长期关系'), findsOneWidget);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('VocabTab fits 360dp narrow screen at 1.4x text scale without cramming SegmentedButton into AppBar', (tester) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_vocab_narrow_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-vn');
      await store.upsertSavedWord(
        const MobileSavedWord(
          id: 'w-n1',
          sourceType: 'reading',
          lemma: 'consolidate',
          definition: 'vt. 巩固',
          createdAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );
      await store.upsertSavedWord(
        const MobileSavedWord(
          id: 'w-n2',
          sourceType: 'listening',
          lemma: 'resilient',
          definition: 'adj. 有韧性的',
          createdAt: '2026-12-24T02:00:00Z',
          updatedAt: '2026-12-24T02:00:00Z',
        ),
      );
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(360, 740),
              textScaler: TextScaler.linear(1.4),
            ),
            child: VocabTab(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(SegmentedButton<bool>),
      ),
      findsNothing,
    );
    expect(find.byType(SegmentedButton<bool>), findsOneWidget);
    final titleWidth = tester.getSize(find.text('生词本 (2)')).width;
    expect(titleWidth, greaterThanOrEqualTo(110.0));

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ArticleReaderScreen dark mode themes modal sheets dark under light global app theme', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    const article = MobileReadingArticle(
      id: 'art-dark-sheet',
      title: 'Dark Mode Sheet Test',
      content: 'Sleep strengthens neural memories every night.',
      sourceType: 'manual',
      wordCount: 6,
      createdAt: '2026-12-24T00:00:00Z',
      updatedAt: '2026-12-24T00:00:00Z',
    );

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_dark_sheet_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-dark');
      await store.upsertArticle(article);
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.updateReaderSettings(
        state.readerSettings.copyWith(themeMode: ReaderThemeMode.dark),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: MaterialApp(
          theme: buildMobileAppTheme(MobileAppThemeStyle.classic),
          home: const ArticleReaderScreen(article: article),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open tools sheet under light global theme + dark reader theme
    await tester.tap(find.byTooltip('本篇笔记与生词'));
    await tester.pumpAndSettle();
    final toolsCtx = tester.element(find.text('笔记与书签 (0)'));
    expect(Theme.of(toolsCtx).brightness, Brightness.dark);
    Navigator.of(toolsCtx).pop();
    await tester.pumpAndSettle();

    // Open display settings sheet -> must also be dark
    await tester.tap(find.byTooltip('排版与护眼主题'));
    await tester.pumpAndSettle();
    final settingsCtx = tester.element(find.text('页面阅读设置'));
    expect(Theme.of(settingsCtx).brightness, Brightness.dark);
    Navigator.of(settingsCtx).pop();
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ArticleReaderScreen focus mode avoids body doubleTap, exits on Back first, and does not persist across sessions', (tester) async {
    // Persisted JSON must never trap next session in focus mode
    expect(
      MobileReaderSettings.fromJson(const {'focusMode': true}).focusMode,
      isFalse,
    );

    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    const article = MobileReadingArticle(
      id: 'art-focus-1',
      title: 'Focus Mode Article',
      content: 'Paragraph one for focus mode testing.\n\nParagraph two here.',
      sourceType: 'manual',
      wordCount: 9,
      createdAt: '2026-12-24T00:00:00Z',
      updatedAt: '2026-12-24T00:00:00Z',
    );

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_focus_mode_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-focus');
      await store.upsertArticle(article);
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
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
                      builder: (_) => const ArticleReaderScreen(article: article),
                    ),
                  );
                },
                child: const Text('Open Reader'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Reader'));
    await tester.pumpAndSettle();
    expect(find.byType(AppBar), findsOneWidget);

    // Enter focus mode via AppBar overflow menu
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('进入专注模式'));
    await tester.pumpAndSettle();

    expect(find.byType(AppBar), findsNothing);
    expect(find.text('退出专注'), findsOneWidget);

    // Body must NOT have an onDoubleTap GestureDetector that conflicts with word taps
    final doubleTapDetectors = tester
        .widgetList<GestureDetector>(find.byType(GestureDetector))
        .where((g) => g.onDoubleTap != null);
    expect(doubleTapDetectors, isEmpty);

    // System Back exits focus mode first instead of popping ArticleReaderScreen
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ArticleReaderScreen), findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text('退出专注'), findsNothing);

    // Second Back pops the reader screen normally
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(ArticleReaderScreen), findsNothing);
    expect(find.text('Open Reader'), findsOneWidget);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('MobileReaderMarkdownText highlights annotation spans across inline bold/italic/code boundaries', (tester) async {
    final colors = MobileReaderColors.resolve(
      ReaderThemeMode.paper,
      MobileAppPalette.classic,
    );
    final expectedBg = resolveAnnotationHighlightColor('yellow', false);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MobileReaderMarkdownText(
            text: 'This is **very important** `neural` knowledge.',
            style: const TextStyle(fontSize: 16),
            colors: colors,
            lookupEnabled: true,
            annotations: const [
              MobileReadingAnnotation(
                id: 'ann-cross',
                articleId: 'a1',
                paragraphIndex: 0,
                kind: 'highlight',
                selectedText: 'is **very important** `neural`',
                color: 'yellow',
                createdAt: '2026-12-24T00:00:00Z',
                updatedAt: '2026-12-24T00:00:00Z',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final richText = tester.widget<RichText>(find.byType(RichText).first);
    final rootSpan = richText.text as TextSpan;
    final leafSpans = <TextSpan>[];
    void collect(InlineSpan span) {
      if (span is TextSpan) {
        if (span.text != null && span.text!.isNotEmpty) leafSpans.add(span);
        if (span.children != null) {
          for (final c in span.children!) {
            collect(c);
          }
        }
      }
    }
    collect(rootSpan);

    final isSpan = leafSpans.firstWhere((s) => s.text == 'is');
    final verySpan = leafSpans.firstWhere((s) => s.text == 'very');
    final importantSpan = leafSpans.firstWhere((s) => s.text == 'important');
    final neuralSpan = leafSpans.firstWhere((s) => s.text == 'neural');
    final thisSpan = leafSpans.firstWhere((s) => s.text == 'This');

    expect(isSpan.style?.backgroundColor, expectedBg);
    expect(verySpan.style?.backgroundColor, expectedBg);
    expect(verySpan.style?.fontWeight, FontWeight.w700);
    expect(importantSpan.style?.backgroundColor, expectedBg);
    expect(importantSpan.style?.fontWeight, FontWeight.w700);
    expect(neuralSpan.style?.backgroundColor, expectedBg);
    expect(thisSpan.style?.backgroundColor, isNull);
  });

  testWidgets('ArticleReaderScreen position restore does not overwrite saved reading progress', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    final longParagraphs = [
      for (var i = 0; i < 20; i++)
        'Paragraph ${i + 1}: ${List.filled(i < 5 ? 25 : 6, 'deliberate practice strengthens memory').join(' ')}',
    ];
    final article = MobileReadingArticle(
      id: 'art-scroll-guard',
      title: 'Uneven Paragraph Heights',
      content: longParagraphs.join('\n\n'),
      sourceType: 'manual',
      wordCount: 800,
      createdAt: '2026-12-24T00:00:00Z',
      updatedAt: '2026-12-24T00:00:00Z',
    );

    const savedTimestamp = '2026-12-24T01:00:00Z';

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_scroll_guard_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-scroll');
      await store.upsertArticle(article);
      await store.upsertProgress(
        const MobileReadingProgress(
          articleId: 'art-scroll-guard',
          paragraphIndex: 8,
          percent: 0.72,
          updatedAt: savedTimestamp,
        ),
      );
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: MaterialApp(
          home: ArticleReaderScreen(
            article: article,
            initialParagraphIndex: 10,
          ),
        ),
      ),
    );
    // Let _loadExtras SQLite queries finish, then pump frame so postFrameCallback jumps
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await tester.pumpAndSettle();
    // Allow any accidental async updateReadingProgress triggered by _onScroll to flush
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );

    final progAfterOpen = await tester.runAsync(
      () => store.getProgress('art-scroll-guard'),
    );
    expect(progAfterOpen, isNotNull);
    expect(progAfterOpen!.percent, closeTo(0.72, 0.001));
    expect(progAfterOpen.updatedAt, savedTimestamp);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ProfileTab change password dialog toggles visibility and prevents duplicate submit', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;
    final completer = Completer<void>();
    final slowCloud = _SlowPasswordCloudClient(completer);

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_pwd_dlg_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-pwd');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: slowCloud,
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: ProfileTab()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('修改密码'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('修改密码'));
    await tester.pumpAndSettle();

    // Password fields should offer visibility toggles
    final visButtons = find.byIcon(Icons.visibility_outlined);
    expect(visButtons, findsNWidgets(3));

    final oldFieldFinder = find.widgetWithText(TextField, '当前密码');
    expect(tester.widget<TextField>(oldFieldFinder).obscureText, isTrue);
    await tester.tap(visButtons.first);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(oldFieldFinder).obscureText, isFalse);

    // Empty current password rejected locally before calling server
    await tester.enterText(find.widgetWithText(TextField, '新密码（至少 6 位）'), 'newpass123');
    await tester.enterText(find.widgetWithText(TextField, '确认新密码'), 'newpass123');
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('请输入当前密码。'), findsOneWidget);
    expect(slowCloud.calls, 0);

    // Valid submit disables button and blocks duplicate clicks while in flight
    await tester.enterText(oldFieldFinder, 'oldpass123');
    await tester.tap(find.text('保存'));
    await tester.pump();
    expect(slowCloud.calls, 1);

    final saveBtn = tester.widget<FilledButton>(find.byType(FilledButton).last);
    expect(saveBtn.onPressed, isNull);
    final cancelBtn = tester.widget<TextButton>(find.widgetWithText(TextButton, '取消'));
    expect(cancelBtn.onPressed, isNull);

    completer.complete();
    await tester.pumpAndSettle();
    expect(find.text('密码修改成功，其他设备已自动退出登录'), findsOneWidget);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('VocabTab supports manual chip, flashcard source filter, SRS persistence, completion card, and tap-to-lookup', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;
    final dictCompleter = Completer<MobileDictionaryEntry?>()
      ..complete(
        const MobileDictionaryEntry(
          lemma: 'ephemeral',
          definition: 'adj. 短暂的；瞬息的',
          pronunciationUs: '/ɪˈfemərəl/',
        ),
      );
    final fakeDict = _FakeExtractingDictionary(dictCompleter)..markReady();

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_vocab_stageb_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-vsb');
      await store.upsertSavedWord(
        const MobileSavedWord(
          id: 'w-manual-1',
          sourceType: 'manual',
          sourceTitle: '离线词典查询',
          lemma: 'ephemeral',
          definition: 'adj. 短暂的；瞬息的',
          sentence: 'Fame can be ephemeral.',
          createdAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );
      await store.upsertSavedWord(
        const MobileSavedWord(
          id: 'w-read-1',
          sourceType: 'reading',
          sourceTitle: 'Deep Reading',
          lemma: 'lucid',
          definition: 'adj. 清晰的；明了的',
          sentence: 'She gave a lucid explanation.',
          createdAt: '2026-12-24T02:00:00Z',
          updatedAt: '2026-12-24T02:00:00Z',
        ),
      );
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: fakeDict,
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: VocabTab()),
      ),
    );
    await tester.pumpAndSettle();

    // '词典' (manual) filter chip is available and filters manual words
    expect(find.widgetWithText(FilterChip, '词典'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, '词典'));
    await tester.pumpAndSettle();
    expect(find.text('ephemeral'), findsOneWidget);
    expect(find.text('lucid'), findsNothing);

    // Tapping a saved word card opens WordLookupSheet details
    await tester.tap(find.text('ephemeral'));
    await tester.pumpAndSettle();
    expect(find.byType(WordLookupSheet), findsOneWidget);
    Navigator.of(tester.element(find.byType(WordLookupSheet))).pop();
    await tester.pumpAndSettle();

    // Switch to flashcard mode: source filter chips stay usable
    await tester.tap(find.text('闪卡'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilterChip, '词典'), findsOneWidget);
    expect(find.text('ephemeral'), findsOneWidget);

    // Reveal and mark mastered -> persists to SQLite SRS and shows round completion card
    await tester.tap(find.text('ephemeral'));
    await tester.pumpAndSettle();
    await _tapAndWaitForNotify(
      tester,
      find.text('已掌握'),
      state,
      () =>
          state.vocabReviewStates['w-manual-1']?.repetitions == 1 &&
          find.text('本轮复习完成').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();

    expect(find.text('本轮复习完成'), findsOneWidget);
    expect(find.text('再来一轮'), findsOneWidget);
    expect(state.vocabReviewStates['w-manual-1']?.repetitions, 1);
    expect(state.dueVocabCount, 1); // w-read-1 still due, w-manual-1 scheduled for tomorrow

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('MobileShellScreen displays due review badge on Vocab navigation destination', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_shell_badge_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-badge');
      await store.upsertSavedWord(
        const MobileSavedWord(
          id: 'w-due-1',
          sourceType: 'reading',
          lemma: 'tenacious',
          definition: 'adj. 顽强的',
          createdAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );
      await store.upsertSavedWord(
        const MobileSavedWord(
          id: 'w-due-2',
          sourceType: 'listening',
          lemma: 'cadence',
          definition: 'n. 节奏',
          createdAt: '2026-12-24T02:00:00Z',
          updatedAt: '2026-12-24T02:00:00Z',
        ),
      );
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: MobileShellScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(Badge), findsWidgets);
    expect(find.descendant(of: find.byType(NavigationBar), matching: find.text('2')), findsOneWidget);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('WordLookupSheet supports note/context editing, deduplicated save, unsave, copy, and chained example lookup', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    final fakeDict = _FakeExtractingDictionary(
      Completer<MobileDictionaryEntry?>()..complete(null),
      entriesByWord: const {
        'resilient': MobileDictionaryEntry(
          lemma: 'resilient',
          definition: 'adj. 有韧性的；能迅速恢复的',
          pronunciationUs: '/rɪˈzɪljənt/',
          examples: [
            MobileDictionaryExample(
              en: 'Children remain resilient under pressure.',
              zh: '孩子们在压力下依然有韧性。',
            ),
          ],
        ),
        'pressure': MobileDictionaryEntry(
          lemma: 'pressure',
          definition: 'n. 压力；压迫',
          pronunciationUs: '/ˈpreʃər/',
        ),
      },
    )..markReady();

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_lookup_stageb_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-lkp');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: fakeDict,
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(
          home: Scaffold(
            body: WordLookupSheet(
              rawWord: 'resilient',
              sourceType: 'reading',
              sentence: 'Children remain resilient under pressure.',
              articleId: 'art-1',
              sourceTitle: 'Test Article',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Copy definition button exists
    expect(find.byTooltip('复制释义'), findsOneWidget);

    // Inline context meaning and note fields work and save deduplicated
    await tester.enterText(
      find.byKey(const ValueKey('lookup_context_meaning_field')),
      '有弹性的、抗压的',
    );
    await tester.enterText(
      find.byKey(const ValueKey('lookup_note_field')),
      '记忆词根 re + sil',
    );
    await _tapAndWaitForNotify(
      tester,
      find.text('加入生词本'),
      state,
      () => state.savedWords.length == 1,
    );
    await tester.pumpAndSettle();

    expect(state.savedWords.length, 1);
    expect(state.savedWords.first.contextMeaning, '有弹性的、抗压的');
    expect(state.savedWords.first.note, '记忆词根 re + sil');

    // Editing note & saving again updates existing row instead of duplicating
    final unsaveFinder = find.byTooltip('移出生词本');
    final unsaveButtonFinder =
        find.ancestor(of: unsaveFinder, matching: find.byType(IconButton));
    await _pumpUntil(
      tester,
      () =>
          unsaveButtonFinder.evaluate().isNotEmpty &&
          tester.widget<IconButton>(unsaveButtonFinder).onPressed != null,
    );

    await tester.enterText(
      find.byKey(const ValueKey('lookup_note_field')),
      '更新后的笔记',
    );
    await _tapAndWaitForNotify(
      tester,
      find.text('更新生词'),
      state,
      () =>
          state.savedWords.length == 1 &&
          state.savedWords.first.note == '更新后的笔记',
    );
    await tester.pumpAndSettle();
    expect(state.savedWords.length, 1);
    expect(state.savedWords.first.note, '更新后的笔记');

    // Wait for WordLookupSheet._saveToVocab() to clear _saving and re-enable
    // the unsave IconButton after state.saveWord() finishes notifying.
    await _pumpUntil(
      tester,
      () =>
          unsaveButtonFinder.evaluate().isNotEmpty &&
          tester.widget<IconButton>(unsaveButtonFinder).onPressed != null,
    );

    // Unsave removes the saved word cleanly
    await _tapAndWaitForNotify(
      tester,
      unsaveFinder,
      state,
      () => state.savedWords.isEmpty,
    );
    await tester.pumpAndSettle();
    expect(state.savedWords, isEmpty);

    // Chained lookup: tapping 'pressure' inside example switches entry and offers back navigation
    List<TextSpan> flattenSpans(InlineSpan span) {
      final out = <TextSpan>[];
      if (span is TextSpan) {
        out.add(span);
        for (final child in span.children ?? const <InlineSpan>[]) {
          out.addAll(flattenSpans(child));
        }
      }
      return out;
    }

    final exRich = tester.widget<RichText>(
      find.descendant(
        of: find.byKey(const ValueKey('lookup_example_0')),
        matching: find.byType(RichText),
      ).first,
    );
    final pressureSpan = flattenSpans(exRich.text)
        .firstWhere((s) => s.text == 'pressure');
    expect(pressureSpan.recognizer, isNotNull);
    (pressureSpan.recognizer as dynamic).onTap();
    await tester.pumpAndSettle();
    expect(find.text('n. 压力；压迫'), findsOneWidget);
    expect(find.text('返回 resilient'), findsOneWidget);

    await tester.tap(find.text('返回 resilient'));
    await tester.pumpAndSettle();
    expect(find.text('adj. 有韧性的；能迅速恢复的'), findsOneWidget);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('VocabTab standalone dictionary dialog shows prefix suggestions and recent lookup history', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    final fakeDict = _FakeExtractingDictionary(
      Completer<MobileDictionaryEntry?>()..complete(null),
      entriesByWord: const {
        'consolidate': MobileDictionaryEntry(
          lemma: 'consolidate',
          definition: 'vt. 巩固；合并',
        ),
      },
      prefixSuggestions: const [
        MobileDictionarySuggestion(word: 'consolidate', translation: 'vt. 巩固；合并'),
        MobileDictionarySuggestion(word: 'consistent', translation: 'adj. 一致的'),
      ],
    )..markReady();

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_dict_dlg_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-ddlg');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: fakeDict,
        playback: _StubPlayback(),
      );
      await state.recordLookupHistory('ephemeral');
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: VocabTab()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('查词典'));
    await tester.pumpAndSettle();

    // Recent lookup history chip is visible when input is empty
    expect(find.text('最近查词'), findsOneWidget);
    expect(find.text('ephemeral'), findsOneWidget);

    // Typing prefix shows autocomplete suggestions
    await tester.enterText(find.byKey(const ValueKey('standalone_dict_field')), 'cons');
    await tester.pumpAndSettle();
    expect(find.text('consolidate'), findsOneWidget);
    expect(find.text('consistent'), findsOneWidget);

    // Tapping a suggestion closes dialog and opens WordLookupSheet for that word
    await tester.tap(find.text('consolidate'));
    await tester.pumpAndSettle();
    expect(find.byType(WordLookupSheet), findsOneWidget);
    expect(find.text('vt. 巩固；合并'), findsOneWidget);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('MobileReaderMarkdownText highlights active tapped word', (tester) async {
    final colors = MobileReaderColors.resolve(
      ReaderThemeMode.paper,
      MobileAppPalette.classic,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MobileReaderMarkdownText(
            text: 'Sleep consolidates fragile memories.',
            style: const TextStyle(fontSize: 16),
            colors: colors,
            lookupEnabled: true,
            activeHighlightWord: 'consolidates',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    List<TextSpan> flattenSpans(InlineSpan span) {
      final out = <TextSpan>[];
      if (span is TextSpan) {
        out.add(span);
        for (final child in span.children ?? const <InlineSpan>[]) {
          out.addAll(flattenSpans(child));
        }
      }
      return out;
    }

    final rich = tester.widget<RichText>(find.byType(RichText).first);
    final matched = flattenSpans(rich.text)
        .where((s) => s.text == 'consolidates' && s.style?.backgroundColor != null)
        .toList();
    expect(matched, isNotEmpty);
  });

  test('splitParagraphSentences splits multi-sentence paragraphs cleanly', () {
    final sentences = splitParagraphSentences(
      'Sleep strengthens memory. It also clears metabolic waste! Why does rest matter?',
    );
    expect(sentences.length, 3);
    expect(sentences[0], 'Sleep strengthens memory.');
    expect(sentences[1], 'It also clears metabolic waste!');
    expect(sentences[2], 'Why does rest matter?');
  });

  testWidgets('ReadingTab supports file/transcript filters, folder/tags badges, and card delete with undo', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_read_stageb_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-rsb');
      await store.upsertArticle(
        const MobileReadingArticle(
          id: 'art-file-1',
          title: 'Markdown Notes',
          content: 'Imported from desktop markdown file.',
          sourceType: 'markdown',
          folder: 'Science',
          tags: 'neuroscience, sleep',
          wordCount: 5,
          createdAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );
      await store.upsertArticle(
        const MobileReadingArticle(
          id: 'art-tr-1',
          title: 'Podcast Transcript',
          content: 'Converted from listening episode.',
          sourceType: 'transcript',
          folder: 'Podcasts',
          tags: 'listening',
          wordCount: 4,
          createdAt: '2026-12-24T02:00:00Z',
          updatedAt: '2026-12-24T02:00:00Z',
        ),
      );
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: ReadingTab()),
      ),
    );
    await tester.pumpAndSettle();

    // Folder and tags badges appear on cards
    expect(find.text('Science'), findsWidgets);
    expect(find.text('#neuroscience'), findsOneWidget);

    // Filter by '文档' matches desktop 'markdown' sourceType
    await tester.tap(find.widgetWithText(FilterChip, '文档'));
    await tester.pumpAndSettle();
    expect(find.text('Markdown Notes'), findsOneWidget);
    expect(find.text('Podcast Transcript'), findsNothing);

    // Filter by '精听文稿' matches 'transcript'
    await tester.tap(find.widgetWithText(FilterChip, '精听文稿'));
    await tester.pumpAndSettle();
    expect(find.text('Podcast Transcript'), findsOneWidget);
    expect(find.text('Markdown Notes'), findsNothing);

    // Card quick menu deletes article with Undo SnackBar
    await tester.tap(find.byTooltip('文章操作').first);
    await tester.pumpAndSettle();
    await _tapAndWaitForNotify(
      tester,
      find.text('删除文章'),
      state,
      () =>
          !state.articles.any((a) => a.id == 'art-tr-1') &&
          find.text('撤销').evaluate().isNotEmpty,
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(state.articles.any((a) => a.id == 'art-tr-1'), isFalse);
    expect(find.text('撤销'), findsOneWidget);

    await _tapAndWaitForNotify(
      tester,
      find.text('撤销'),
      state,
      () => state.articles.any((a) => a.id == 'art-tr-1'),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(state.articles.any((a) => a.id == 'art-tr-1'), isTrue);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ArticleReaderScreen toggles completed back to unread, edits article, and offers sentence chips in note dialog', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    const article = MobileReadingArticle(
      id: 'art-toggle-1',
      title: 'Original Title',
      content: 'First sentence here. Second sentence follows cleanly.\n\nThird paragraph.',
      sourceType: 'manual',
      wordCount: 9,
      createdAt: '2026-12-24T00:00:00Z',
      updatedAt: '2026-12-24T00:00:00Z',
    );

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_read_tog_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-rtog');
      await store.upsertArticle(article);
      await store.upsertProgress(
        const MobileReadingProgress(
          articleId: 'art-toggle-1',
          paragraphIndex: 1,
          percent: 1.0,
          updatedAt: '2026-12-24T01:00:00Z',
          completedAt: '2026-12-24T01:00:00Z',
        ),
      );
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: ArticleReaderScreen(article: article)),
      ),
    );
    await tester.pumpAndSettle();

    // Tapping '已读完' toggles article back to unread
    expect(state.readingProgress['art-toggle-1']?.isCompleted, isTrue);
    await _tapAndWaitForNotify(
      tester,
      find.text('已读完'),
      state,
      () => state.readingProgress['art-toggle-1']?.isCompleted == false,
    );
    await tester.pumpAndSettle();
    expect(state.readingProgress['art-toggle-1']?.isCompleted, isFalse);
    expect(find.text('标记已读'), findsOneWidget);

    // Edit article title from AppBar menu
    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑文章'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('edit_article_title_field')),
      'Revised Title',
    );
    await _tapAndWaitForNotify(
      tester,
      find.text('保存修改'),
      state,
      () =>
          state.articles.firstWhere((a) => a.id == 'art-toggle-1').title ==
              'Revised Title' &&
          find.text('Revised Title').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    expect(find.text('Revised Title'), findsAtLeastNWidgets(1));
    expect(
      state.articles.firstWhere((a) => a.id == 'art-toggle-1').title,
      'Revised Title',
    );

    // Paragraph note dialog displays sentence chips
    await tester.longPress(find.textContaining('First sentence here.').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('添加高亮与笔记'));
    await tester.pumpAndSettle();
    expect(find.text('句 1'), findsOneWidget);
    expect(find.text('句 2'), findsOneWidget);
    await tester.tap(find.text('句 2'));
    await tester.pumpAndSettle();
    expect(find.text('Second sentence follows cleanly.'), findsWidgets);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ImportArticleSheet imports local txt/md file, guards unsaved draft, and buffers pre-login share intents', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_imp_stageb_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-isb');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
        filePickerOverride: () async => (
          name: 'habit_loop.md',
          content: '# Habit Loop\n\nCue, routine, and reward shape daily behavior.',
        ),
      );
      await state.reloadLocalData();
    });

    // 1. Pre-login share intent buffered on MobileAppState is consumed by MobileShellScreen
    state.enqueueSharedPayload(
      'https://example.com/shared-before-login',
      subject: 'Shared Link',
    );
    expect(state.pendingShare?.text, 'https://example.com/shared-before-login');
    final consumed = state.consumePendingShare();
    expect(consumed?.subject, 'Shared Link');
    expect(state.pendingShare, isNull);

    // 2. Import local .md file + unsaved draft pop guard
    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: MaterialApp(
          home: Builder(
            builder: (ctx) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  showModalBottomSheet<void>(
                    context: ctx,
                    isScrollControlled: true,
                    builder: (_) => const ImportArticleSheet(),
                  );
                },
                child: const Text('Open Import'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open Import'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('导入 .txt / .md 文件'));
    await tester.pumpAndSettle();
    expect(find.text('habit_loop'), findsOneWidget);

    // Back press with unsaved draft asks confirmation instead of silently discarding
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('放弃草稿？'), findsOneWidget);
    await tester.tap(find.text('继续编辑'));
    await tester.pumpAndSettle();

    // Save imported file -> persists with sourceType='file'
    await _tapAndWaitForNotify(
      tester,
      find.text('保存并开始阅读'),
      state,
      () => state.articles.any(
        (a) => a.title == 'habit_loop' && a.sourceType == 'file',
      ),
    );
    await tester.pumpAndSettle();
    expect(
      state.articles.any(
        (a) => a.title == 'habit_loop' && a.sourceType == 'file',
      ),
      isTrue,
    );

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ProfileTab shows expanded stats, offline quota bar, pending dirty badge, follow-system pairing, server ping, and unsynced logout warning', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_prof_stageb_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-psb');
      await store.upsertArticle(
        const MobileReadingArticle(
          id: 'p-art-1',
          title: 'Completed Article',
          content: 'Finished body.',
          wordCount: 2,
          createdAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );
      await store.upsertProgress(
        const MobileReadingProgress(
          articleId: 'p-art-1',
          paragraphIndex: 0,
          percent: 1.0,
          updatedAt: '2026-12-24T02:00:00Z',
          completedAt: '2026-12-24T02:00:00Z',
        ),
      );
      await store.upsertAnnotation(
        const MobileReadingAnnotation(
          id: 'p-ann-1',
          articleId: 'p-art-1',
          paragraphIndex: 0,
          note: 'Key idea',
          createdAt: '2026-12-24T02:00:00Z',
          updatedAt: '2026-12-24T02:00:00Z',
        ),
      );
      await store.upsertEpisodeProgress(
        const MobileEpisodeProgress(
          episodeId: 'ep-p1',
          positionMs: 10000,
          starredIndices: [0, 2],
          listenedSeconds: 900, // 15 minutes
          updatedAt: '2026-12-24T02:00:00Z',
        ),
      );
      // Seed cached offline account status (50% quota usage)
      await store.setSyncCursor(
        'cached_account_status_json',
        '{"episodeCount":2,"storageUsageBytes":157286400,"storageQuotaBytes":314572800,"articleCount":1,"savedWordCount":0}',
      );

      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: _FakeHealthCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: ProfileTab()),
      ),
    );
    await tester.pumpAndSettle();

    // Expanded stats: 15 分钟 listened, 1 completed article, 3 starred+notes
    expect(find.text('15 分钟'), findsOneWidget);
    expect(find.text('已读完'), findsOneWidget);
    expect(find.text('难句与笔记'), findsOneWidget);
    expect(find.text('3'), findsAtLeastNWidgets(1));

    // Follow-system theme: tapping a swatch updates preferred light/dark WITHOUT disabling followSystemTheme
    await state.setFollowSystemTheme(true);
    await tester.pumpAndSettle();
    await tester.tap(find.text('松纸亮色'));
    await tester.pumpAndSettle();
    expect(state.followSystemTheme, isTrue);
    expect(state.preferredLightTheme, MobileAppThemeStyle.pinePaper);

    // Pending dirty count badge + offline cached quota bar
    await tester.scrollUntilVisible(
      find.text('云端空间配额'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('待上传 4 项'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsAtLeastNWidgets(1));
    expect(find.textContaining('50%'), findsOneWidget);

    // Server connectivity check
    await tester.scrollUntilVisible(
      find.text('服务器连通性检测'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('服务器连通性检测'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2.1.0'), findsOneWidget);

    // Unsynced warning before logout
    await tester.scrollUntilVisible(
      find.text('退出登录'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('v1.0.0'), findsOneWidget);

    await tester.tap(find.text('退出登录'));
    await tester.pumpAndSettle();
    expect(find.textContaining('尚未同步到云端'), findsOneWidget);
    expect(find.text('先同步再退出'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('ReadingTab omits import FAB and directs users to desktop import', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_read_no_fab_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-no-fab');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: ReadingTab()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.text('导入文章'), findsNothing);
    expect(find.text('请在电脑端导入文章后，下拉同步最新书架。'), findsOneWidget);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('MobileShellScreen isolates tabs with RepaintBoundary and TickerMode', (tester) async {
    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_shell_iso_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-iso');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const MaterialApp(home: MobileShellScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final stack = tester.widget<IndexedStack>(find.byType(IndexedStack));
    expect(stack.children, hasLength(4));
    for (var i = 0; i < stack.children.length; i++) {
      expect(stack.children[i], isA<RepaintBoundary>());
      final tm = (stack.children[i] as RepaintBoundary).child as TickerMode;
      expect(tm.enabled, i == 0);
    }

    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();

    final stackAfter = tester.widget<IndexedStack>(find.byType(IndexedStack));
    for (var i = 0; i < stackAfter.children.length; i++) {
      final tm = (stackAfter.children[i] as RepaintBoundary).child as TickerMode;
      expect(tm.enabled, i == 3);
    }

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });

  testWidgets('showWordLookupSheet caps initial height, keeps phonetics on one row, and supports expand/collapse and drag dismiss', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    late Directory tempDir;
    late MobileLocalStore store;
    late MobileAppState state;
    final fakeDict = _FakeExtractingDictionary(
      Completer<MobileDictionaryEntry?>()..complete(null),
      entriesByWord: const {
        'like': MobileDictionaryEntry(
          lemma: 'like',
          definition:
              'adj. 相似的，同样的\nvt. 喜欢，愿意，想\nvi. 喜欢，希望\nn. 爱好，同样的人(或物)\nprep. 象，如同\nadv. 可能',
          pronunciationUs: '/laɪk/',
          englishDefinition: 'similar to; having the same qualities as',
          examTags: ['中考', '高考'],
          isOxford3000: true,
          collinsStars: 5,
          wordForms: ['复数 likes', '三单 likes', '过去式/分词 liked', '现在分词 liking'],
          examples: [
            MobileDictionaryExample(
              en: 'I like listening to music while cooking dinner.',
              zh: '我喜欢做晚饭时听音乐。',
            ),
            MobileDictionaryExample(
              en: 'She looks like her mother in many ways.',
              zh: '她在很多方面都很像她母亲。',
            ),
            MobileDictionaryExample(
              en: 'What is the weather like today?',
              zh: '今天天气怎么样？',
            ),
          ],
        ),
      },
    )..markReady();

    await tester.runAsync(() async {
      tempDir = await Directory.systemTemp.createTemp('el_lookup_height_');
      store = await MobileLocalStore.openForUser(tempDir.path, 'u-ht');
      state = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tempDir),
        cloudClient: MobileCloudClient(),
        dictionary: fakeDict,
        playback: _StubPlayback(),
      );
      await state.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: MaterialApp(
          theme: buildMobileAppTheme(),
          home: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showWordLookupSheet(
                    context: context,
                    word: 'like',
                    sourceType: 'reading',
                    sentence:
                        'Sleep may look like an absence of activity, but the brain remains highly productive while we rest.',
                  ),
                  child: const Text('查词'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('查词'));
    await tester.pumpAndSettle();

    final sheetContainer = find.byKey(const ValueKey('word_lookup_sheet_container'));
    final initialHeight = tester.getSize(sheetContainer).height;
    // Initial height should be capped around 54% of 915px (~494px), leaving reading context visible.
    expect(initialHeight, lessThanOrEqualTo(915 * 0.56));
    expect(initialHeight, greaterThan(300));

    // Phonetic and both US/UK pills should stay on the same horizontal row.
    final phoneticCenterY = tester.getCenter(find.text('/laɪk/')).dy;
    final usCenterY = tester.getCenter(find.text('美音')).dy;
    final ukCenterY = tester.getCenter(find.text('英音')).dy;
    expect((phoneticCenterY - usCenterY).abs(), lessThan(4.0));
    expect((usCenterY - ukCenterY).abs(), lessThan(4.0));

    // Tapping drag handle expands the sheet significantly.
    final handle = find.byKey(const ValueKey('word_lookup_drag_handle'));
    await tester.tap(handle);
    await tester.pumpAndSettle();
    final expandedHeight = tester.getSize(sheetContainer).height;
    expect(expandedHeight, greaterThan(initialHeight + 120));

    // Tapping drag handle again collapses back to compact height.
    await tester.tap(handle);
    await tester.pumpAndSettle();
    expect(
      tester.getSize(sheetContainer).height,
      closeTo(initialHeight, 2.0),
    );

    // Dragging down from compact dismisses the sheet.
    await tester.drag(handle, const Offset(0, 160));
    await tester.pumpAndSettle();
    expect(find.byType(WordLookupSheet), findsNothing);

    await tester.runAsync(() async {
      await store.close();
      await tempDir.delete(recursive: true);
    });
  });
}
