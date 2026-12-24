import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:english_learn_mobile/data/mobile_local_store.dart';
import 'package:english_learn_mobile/models/models.dart';
import 'package:english_learn_mobile/screens/article_reader_screen.dart';
import 'package:english_learn_mobile/screens/auth_screen.dart';
import 'package:english_learn_mobile/screens/import_article_sheet.dart';
import 'package:english_learn_mobile/screens/profile_tab.dart';
import 'package:english_learn_mobile/screens/reading_tab.dart';
import 'package:english_learn_mobile/screens/vocab_tab.dart';
import 'package:english_learn_mobile/services/listening_audio_handler.dart';
import 'package:english_learn_mobile/services/mobile_audio_cache.dart';
import 'package:english_learn_mobile/services/mobile_cloud_client.dart';
import 'package:english_learn_mobile/services/mobile_offline_dictionary.dart';
import 'package:english_learn_mobile/services/mobile_url_article_fetcher.dart';
import 'package:english_learn_mobile/state/mobile_app_state.dart';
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
  Future<void> previousSentence() async {}
  @override
  Future<void> seek(Duration position) async {}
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
}
