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
  double speed = 1.0;
  @override
  Set<int> starredIndices = {};
  @override
  List<MobileSubtitleItem> subtitles = const [];
  @override
  Duration? sleepTimerRemaining;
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

class _FakeExtractingDictionary extends MobileOfflineDictionary {
  _FakeExtractingDictionary(this._completer);

  final Completer<MobileDictionaryEntry?> _completer;
  final ValueNotifier<DictionaryInitState> _fakeStatus =
      ValueNotifier<DictionaryInitState>(DictionaryInitState.extracting);

  @override
  DictionaryInitState get status => _fakeStatus.value;

  @override
  ValueListenable<DictionaryInitState> get statusListenable => _fakeStatus;

  void markReady() => _fakeStatus.value = DictionaryInitState.ready;

  @override
  Future<MobileDictionaryEntry?> lookup(String rawWord) => _completer.future;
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

    await tester.tap(find.text('保存并开始阅读'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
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
    await tester.tap(find.text('标记已读'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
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
    await tester.tap(find.text('确认清理'));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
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

    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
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
    await tester.tap(find.byTooltip('删除生词'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('撤销'), findsOneWidget);
    await tester.tap(find.text('撤销'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 120)),
    );
    await tester.pump();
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
    await tester.tap(find.text('已掌握'));
    await tester.pump();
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
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('本篇笔记与生词'));
    await tester.pumpAndSettle();
    expect(find.text('笔记与书签 (2)'), findsOneWidget);

    await tester.tap(find.byTooltip('删除标注').first);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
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
}
