import 'dart:io';
import 'dart:math' as math;

import 'package:english_learn_mobile/data/mobile_local_store.dart';
import 'package:english_learn_mobile/models/models.dart';
import 'package:english_learn_mobile/screens/article_reader_screen.dart';
import 'package:english_learn_mobile/screens/import_article_sheet.dart';
import 'package:english_learn_mobile/screens/listening_player_screen.dart';
import 'package:english_learn_mobile/screens/listening_tab.dart';
import 'package:english_learn_mobile/screens/mobile_shell_screen.dart';
import 'package:english_learn_mobile/screens/reading_tab.dart';
import 'package:english_learn_mobile/screens/vocab_tab.dart';
import 'package:english_learn_mobile/services/listening_audio_handler.dart';
import 'package:english_learn_mobile/services/mobile_audio_cache.dart';
import 'package:english_learn_mobile/services/mobile_cloud_client.dart';
import 'package:english_learn_mobile/services/mobile_offline_dictionary.dart';
import 'package:english_learn_mobile/state/mobile_app_state.dart';
import 'package:english_learn_mobile/theme/mobile_theme.dart';
import 'package:english_learn_mobile/widgets/sync_error_banner.dart';
import 'package:english_learn_mobile/widgets/word_lookup_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

double _relativeLuminance(Color c) {
  double channel(double v) {
    return v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
}

double _contrastRatio(Color a, Color b) {
  final la = _relativeLuminance(a);
  final lb = _relativeLuminance(b);
  final lighter = math.max(la, lb);
  final darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}

class _StageCPlayback extends ChangeNotifier
    implements ListeningPlaybackController {
  @override
  MobileListeningEpisode? currentEpisode;
  @override
  List<MobileSubtitleItem> subtitles = const [];
  @override
  bool isPlaying = false;
  @override
  Duration position = const Duration(seconds: 12);
  @override
  Duration duration = const Duration(seconds: 120);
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
  Set<int> starredIndices = {};
  @override
  Duration? sleepTimerRemaining;
  final ValueNotifier<Duration?> _sleepTimerNotifier =
      ValueNotifier<Duration?>(null);
  @override
  ValueNotifier<Duration?> get sleepTimerListenable => _sleepTimerNotifier;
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

class _QuickDict extends MobileOfflineDictionary {
  @override
  Future<MobileDictionaryEntry?> lookup(String word) async {
    return MobileDictionaryEntry(
      lemma: word.toLowerCase(),
      pronunciation: '/test/',
      definition: 'v. 测试释义',
    );
  }
}

class _FailingSyncCloudClient extends MobileCloudClient {
  @override
  Future<Map<String, dynamic>> syncListening({
    required String serverUrl,
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    throw const MobileCloudException('模拟同步失败', statusCode: 503);
  }

  @override
  Future<Map<String, dynamic>> syncReading({
    required String serverUrl,
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    throw const MobileCloudException('模拟同步失败', statusCode: 503);
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Item 11: WCAG AA contrast', () {
    test('all app palettes and readerDark meet >= 4.5:1 text contrast', () {
      final palettes = <String, MobileAppPalette>{
        for (final s in MobileAppThemeStyle.values) s.code: s.palette,
        'readerDark': MobileAppPalette.readerDark,
      };
      final violations = <String>[];
      for (final entry in palettes.entries) {
        final p = entry.value;
        final pairs = <(String, Color, Color)>[
          ('ink on bg', p.ink, p.bg),
          ('ink on panel', p.ink, p.panel),
          ('inkSoft on bg', p.inkSoft, p.bg),
          ('inkSoft on panel', p.inkSoft, p.panel),
          ('muted on bg', p.muted, p.bg),
          ('muted on panel', p.muted, p.panel),
          ('greenDeep on greenSoft', p.greenDeep, p.greenSoft),
          ('greenDeep on panel', p.greenDeep, p.panel),
          ('greenDeep on bg', p.greenDeep, p.bg),
          ('starActive on highlight', p.starActive, p.highlight),
          ('starActive on panel', p.starActive, p.panel),
          ('danger on dangerSoft', p.danger, p.dangerSoft),
          ('danger on panel', p.danger, p.panel),
        ];
        for (final (label, fg, bg) in pairs) {
          final ratio = _contrastRatio(fg, bg);
          if (ratio < 4.5) {
            violations.add('${entry.key}: $label = ${ratio.toStringAsFixed(2)}:1');
          }
        }
      }
      expect(violations, isEmpty, reason: violations.join('\n'));
    });
  });

  group('Item 11: 48dp touch targets', () {
    testWidgets('SyncErrorBanner retry and close buttons are >= 48x48', (tester) async {
      late Directory tempDir;
      late MobileLocalStore store;
      late MobileAppState state;
      await tester.runAsync(() async {
        tempDir = await Directory.systemTemp.createTemp('stage_c_banner_');
        store = await MobileLocalStore.openForUser(tempDir.path, 'u1');
        state = MobileAppState.forTesting(
          store: store,
          audioCache: MobileAudioCache(tempDir),
          cloudClient: _FailingSyncCloudClient(),
          dictionary: _QuickDict(),
          playback: _StageCPlayback(),
        );
        try {
          await state.syncNow();
        } catch (_) {}
      });

      await tester.pumpWidget(
        ChangeNotifierProvider<MobileAppState>.value(
          value: state,
          child: MaterialApp(
            theme: buildMobileAppTheme(),
            home: const Scaffold(body: SyncErrorBanner()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final retrySize = tester.getSize(find.widgetWithText(TextButton, '重试'));
      final closeSize = tester.getSize(find.byTooltip('关闭提示'));
      expect(retrySize.height, greaterThanOrEqualTo(48));
      expect(retrySize.width, greaterThanOrEqualTo(48));
      expect(closeSize.height, greaterThanOrEqualTo(48));
      expect(closeSize.width, greaterThanOrEqualTo(48));

      await tester.runAsync(() async {
        await store.close();
        await tempDir.delete(recursive: true);
      });
    });

    testWidgets(
      'ListeningPlayerScreen mode button and blind peek pill are >= 48dp',
      (tester) async {
        late Directory tempDir;
        late MobileLocalStore store;
        late MobileAppState state;
        const ep = MobileListeningEpisode(
          id: 'ep-t1',
          series: 'News',
          title: 'Touch Target Episode',
          duration: 60.0,
          sentenceCount: 1,
          audioFile: 'a.mp3',
          audioExt: '.mp3',
          audioSizeBytes: 1000,
          audioSha256: 'abc',
        );
        final playback = _StageCPlayback()
          ..currentEpisode = ep
          ..duration = const Duration(seconds: 60)
          ..position = const Duration(seconds: 12)
          ..subtitles = const [
            MobileSubtitleItem(
              index: 1,
              start: 0,
              end: 10,
              text: 'Testing touch target size.',
              zh: '测试触控目标尺寸。',
            ),
          ];

        await tester.runAsync(() async {
          tempDir = await Directory.systemTemp.createTemp('stage_c_player_');
          store = await MobileLocalStore.openForUser(tempDir.path, 'u1');
          state = MobileAppState.forTesting(
            store: store,
            audioCache: MobileAudioCache(tempDir),
            cloudClient: MobileCloudClient(),
            dictionary: _QuickDict(),
            playback: playback,
          );
          await state.setListeningDisplayMode('blind');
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

        final modeBtnSize = tester.getSize(
          find.widgetWithText(OutlinedButton, '盲听'),
        );
        expect(modeBtnSize.height, greaterThanOrEqualTo(48));
        expect(modeBtnSize.width, greaterThanOrEqualTo(48));

        final peekInkWell = find.ancestor(
          of: find.text('偷看本句'),
          matching: find.byType(InkWell),
        ).first;
        final peekSize = tester.getSize(peekInkWell);
        expect(peekSize.height, greaterThanOrEqualTo(48));
        expect(peekSize.width, greaterThanOrEqualTo(48));

        // Tabular figures on playback clock text
        final clockWidget = tester.widget<Text>(find.text('00:12'));
        expect(
          clockWidget.style?.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );

        await tester.runAsync(() async {
          await store.close();
          await tempDir.delete(recursive: true);
        });
      },
    );

    testWidgets(
      'ReadingTab & ListeningTab continue CTAs and card menus are >= 48dp',
      (tester) async {
        late Directory tempDir;
        late MobileLocalStore store;
        late MobileAppState state;
        await tester.runAsync(() async {
          tempDir = await Directory.systemTemp.createTemp('stage_c_tabs_');
          store = await MobileLocalStore.openForUser(tempDir.path, 'u1');
          await store.upsertArticle(
            const MobileReadingArticle(
              id: 'a1',
              title: 'Alpha Article',
              content: 'Hello world paragraph one.',
              sourceType: 'manual',
              wordCount: 4,
              createdAt: '2026-12-24T00:00:00Z',
              updatedAt: '2026-12-24T00:00:00Z',
            ),
          );
          await store.upsertProgress(
            const MobileReadingProgress(
              articleId: 'a1',
              paragraphIndex: 0,
              percent: 0.4,
              updatedAt: '2026-12-24T01:00:00Z',
            ),
          );
          await store.upsertEpisodes(const [
            MobileListeningEpisode(
              id: 'e1',
              series: 'Series A',
              title: 'Beta Episode',
              duration: 90,
              sentenceCount: 5,
              audioFile: 'b.mp3',
              audioExt: '.mp3',
              audioSizeBytes: 5000,
              audioSha256: 'def',
            ),
          ]);
          await store.upsertEpisodeProgress(
            const MobileEpisodeProgress(
              episodeId: 'e1',
              positionMs: 15000,
              durationMs: 90000,
              activeSentenceIndex: 1,
              totalSentences: 5,
              listenedSeconds: 120,
              completed: false,
              updatedAt: '2026-12-24T01:00:00Z',
            ),
          );
          state = MobileAppState.forTesting(
            store: store,
            audioCache: MobileAudioCache(tempDir),
            cloudClient: MobileCloudClient(),
            dictionary: _QuickDict(),
            playback: _StageCPlayback(),
          );
          await state.reloadLocalData();
        });

        await tester.pumpWidget(
          ChangeNotifierProvider<MobileAppState>.value(
            value: state,
            child: MaterialApp(
              theme: buildMobileAppTheme(),
              home: const ReadingTab(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          tester.getSize(find.widgetWithText(OutlinedButton, '继续阅读')).height,
          greaterThanOrEqualTo(48),
        );
        expect(
          tester.getSize(find.byTooltip('文章操作')).height,
          greaterThanOrEqualTo(48),
        );

        await tester.pumpWidget(
          ChangeNotifierProvider<MobileAppState>.value(
            value: state,
            child: MaterialApp(
              theme: buildMobileAppTheme(),
              home: const ListeningTab(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          tester.getSize(find.widgetWithText(OutlinedButton, '继续精听')).height,
          greaterThanOrEqualTo(48),
        );
        expect(
          tester.getSize(find.byTooltip('更多操作').first).height,
          greaterThanOrEqualTo(48),
        );

        await tester.runAsync(() async {
          await store.close();
          await tempDir.delete(recursive: true);
        });
      },
    );
  });

  group('Item 12: Search clear, debounce & reset filters', () {
    testWidgets(
      'ReadingTab, ListeningTab and VocabTab support clear button and reset CTA',
      (tester) async {
        late Directory tempDir;
        late MobileLocalStore store;
        late MobileAppState state;
        await tester.runAsync(() async {
          tempDir = await Directory.systemTemp.createTemp('stage_c_search_');
          store = await MobileLocalStore.openForUser(tempDir.path, 'u1');
          await store.upsertArticle(
            const MobileReadingArticle(
              id: 'r1',
              title: 'Climate Policy',
              content: 'Carbon emissions declined steadily.',
              sourceType: 'manual',
              wordCount: 4,
              createdAt: '2026-12-24T00:00:00Z',
              updatedAt: '2026-12-24T00:00:00Z',
            ),
          );
          await store.upsertEpisodes(const [
            MobileListeningEpisode(
              id: 'l1',
              series: 'BBC',
              title: 'Morning Headlines',
              duration: 60,
              sentenceCount: 4,
              audioFile: 'l1.mp3',
              audioExt: '.mp3',
              audioSizeBytes: 2000,
              audioSha256: '111',
            ),
          ]);
          await store.upsertSavedWord(
            const MobileSavedWord(
              id: 'w1',
              lemma: 'resilient',
              definition: 'adj. 有韧性的',
              sourceType: 'reading',
              createdAt: '2026-12-24T00:00:00Z',
              updatedAt: '2026-12-24T00:00:00Z',
            ),
          );
          state = MobileAppState.forTesting(
            store: store,
            audioCache: MobileAudioCache(tempDir),
            cloudClient: MobileCloudClient(),
            dictionary: _QuickDict(),
            playback: _StageCPlayback(),
          );
          await state.reloadLocalData();
        });

        // 1. ReadingTab
        await tester.pumpWidget(
          ChangeNotifierProvider<MobileAppState>.value(
            value: state,
            child: MaterialApp(
              theme: buildMobileAppTheme(),
              home: const ReadingTab(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'zzzz-nomatch');
        await tester.pump(const Duration(milliseconds: 220));
        expect(find.text('没有匹配的文章', skipOffstage: false), findsNothing);
        expect(find.text('还没有匹配的文章'), findsOneWidget);
        expect(find.byTooltip('清空搜索'), findsOneWidget);
        expect(find.text('重置筛选'), findsOneWidget);
        await tester.tap(find.text('重置筛选'));
        await tester.pumpAndSettle();
        expect(find.text('Climate Policy'), findsOneWidget);

        // 2. ListeningTab
        await tester.pumpWidget(
          ChangeNotifierProvider<MobileAppState>.value(
            value: state,
            child: MaterialApp(
              theme: buildMobileAppTheme(),
              home: const ListeningTab(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('listening_search_field')),
          'zzzz-nomatch',
        );
        await tester.pump(const Duration(milliseconds: 220));
        expect(find.text('没有匹配的精听剧集'), findsOneWidget);
        expect(find.byTooltip('清空搜索'), findsOneWidget);
        expect(find.text('重置筛选'), findsOneWidget);
        await tester.tap(find.text('重置筛选'));
        await tester.pumpAndSettle();
        expect(find.text('Morning Headlines'), findsOneWidget);

        // 3. VocabTab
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
          'zzzz-nomatch',
        );
        await tester.pump(const Duration(milliseconds: 220));
        expect(find.byTooltip('清空搜索'), findsOneWidget);
        expect(find.text('重置筛选'), findsOneWidget);
        await tester.tap(find.byTooltip('清空搜索'));
        await tester.pumpAndSettle();
        expect(find.text('resilient'), findsOneWidget);

        await tester.runAsync(() async {
          await store.close();
          await tempDir.delete(recursive: true);
        });
      },
    );

    testWidgets(
      'VocabTab flashcard uses AnimatedSwitcher with zero duration when reduced motion is on and tabular figures',
      (tester) async {
        late Directory tempDir;
        late MobileLocalStore store;
        late MobileAppState state;
        await tester.runAsync(() async {
          tempDir = await Directory.systemTemp.createTemp('stage_c_vocab_');
          store = await MobileLocalStore.openForUser(tempDir.path, 'u1');
          await store.upsertSavedWord(
            const MobileSavedWord(
              id: 'w1',
              lemma: 'ephemeral',
              definition: 'adj. 短暂的',
              sourceType: 'reading',
              createdAt: '2026-12-24T00:00:00Z',
              updatedAt: '2026-12-24T00:00:00Z',
            ),
          );
          state = MobileAppState.forTesting(
            store: store,
            audioCache: MobileAudioCache(tempDir),
            cloudClient: MobileCloudClient(),
            dictionary: _QuickDict(),
            playback: _StageCPlayback(),
          );
          await state.reloadLocalData();
        });

        await tester.pumpWidget(
          ChangeNotifierProvider<MobileAppState>.value(
            value: state,
            child: MaterialApp(
              theme: buildMobileAppTheme(),
              home: const MediaQuery(
                data: MediaQueryData(disableAnimations: true),
                child: VocabTab(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('闪卡'));
        await tester.pumpAndSettle();

        final counter = tester.widget<Text>(find.text('1 / 1'));
        expect(
          counter.style?.fontFeatures,
          contains(const FontFeature.tabularFigures()),
        );
        final switcher = tester.widget<AnimatedSwitcher>(
          find.byKey(const ValueKey('vocab_flashcard_switcher')),
        );
        expect(switcher.duration, Duration.zero);

        await tester.runAsync(() async {
          await store.close();
          await tempDir.delete(recursive: true);
        });
      },
    );
  });

  group('Item 12: Responsive layout', () {
    testWidgets('ArticleReaderScreen constrains reading width to <= 680dp on tablet', (tester) async {
      tester.view.physicalSize = const Size(1024, 768);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      late Directory tempDir;
      late MobileLocalStore store;
      late MobileAppState state;
      const article = MobileReadingArticle(
        id: 'tab-art',
        title: 'Tablet Reading Article',
        content: 'This is a long enough paragraph to fill the available width on a tablet screen so we can verify maximum readable line measure.',
        sourceType: 'manual',
        wordCount: 22,
        createdAt: '2026-12-24T00:00:00Z',
        updatedAt: '2026-12-24T00:00:00Z',
      );
      await tester.runAsync(() async {
        tempDir = await Directory.systemTemp.createTemp('stage_c_tablet_');
        store = await MobileLocalStore.openForUser(tempDir.path, 'u1');
        await store.upsertArticle(article);
        state = MobileAppState.forTesting(
          store: store,
          audioCache: MobileAudioCache(tempDir),
          cloudClient: MobileCloudClient(),
          dictionary: _QuickDict(),
          playback: _StageCPlayback(),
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
      await tester.pumpAndSettle();

      final headerWidth = tester
          .getSize(
            find.descendant(
              of: find.byType(ListView),
              matching: find.text('Tablet Reading Article'),
            ),
          )
          .width;
      expect(headerWidth, lessThanOrEqualTo(680));

      await tester.runAsync(() async {
        await store.close();
        await tempDir.delete(recursive: true);
      });
    });

    testWidgets('ImportArticleSheet scales above legacy 540dp cap on tall screen', (tester) async {
      tester.view.physicalSize = const Size(900, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      late Directory tempDir;
      late MobileLocalStore store;
      late MobileAppState state;
      await tester.runAsync(() async {
        tempDir = await Directory.systemTemp.createTemp('stage_c_sheet_');
        store = await MobileLocalStore.openForUser(tempDir.path, 'u1');
        state = MobileAppState.forTesting(
          store: store,
          audioCache: MobileAudioCache(tempDir),
          cloudClient: MobileCloudClient(),
          dictionary: _QuickDict(),
          playback: _StageCPlayback(),
        );
      });

      await tester.pumpWidget(
        ChangeNotifierProvider<MobileAppState>.value(
          value: state,
          child: MaterialApp(
            theme: buildMobileAppTheme(),
            home: const Scaffold(body: ImportArticleSheet()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final tabBarViewSize = tester.getSize(find.byType(TabBarView));
      // On 1200dp screen, old 540dp total height left < 470dp for TabBarView.
      expect(tabBarViewSize.height, greaterThan(600));

      await tester.runAsync(() async {
        await store.close();
        await tempDir.delete(recursive: true);
      });
    });
  });

  group('Item 12: Android PROCESS_TEXT lookup routing', () {
    testWidgets(
      'MobileShellScreen consumes buffered PROCESS_TEXT and opens WordLookupSheet',
      (tester) async {
        late Directory tempDir;
        late MobileLocalStore store;
        late MobileAppState state;
        await tester.runAsync(() async {
          tempDir = await Directory.systemTemp.createTemp('stage_c_proctext_');
          store = await MobileLocalStore.openForUser(tempDir.path, 'u1');
          state = MobileAppState.forTesting(
            store: store,
            audioCache: MobileAudioCache(tempDir),
            cloudClient: MobileCloudClient(),
            dictionary: _QuickDict(),
            playback: _StageCPlayback(),
          );
          state.enqueueProcessText('ephemeral');
        });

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

        expect(find.byType(WordLookupSheet), findsOneWidget);
        expect(find.text('ephemeral'), findsAtLeastNWidgets(1));
        expect(state.pendingProcessText, isNull);

        await tester.runAsync(() async {
          await store.close();
          await tempDir.delete(recursive: true);
        });
      },
    );
  });
}
