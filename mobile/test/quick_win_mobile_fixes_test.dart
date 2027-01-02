import 'dart:convert';
import 'dart:io';

import 'package:english_learn_mobile/data/mobile_local_store.dart';
import 'package:english_learn_mobile/models/models.dart';
import 'package:english_learn_mobile/screens/reading_tab.dart';
import 'package:english_learn_mobile/screens/wrong_book_screen.dart';
import 'package:english_learn_mobile/services/listening_audio_handler.dart';
import 'package:english_learn_mobile/services/mobile_audio_cache.dart';
import 'package:english_learn_mobile/services/mobile_cloud_client.dart';
import 'package:english_learn_mobile/services/mobile_offline_dictionary.dart';
import 'package:english_learn_mobile/state/mobile_app_state.dart';
import 'package:english_learn_mobile/theme/mobile_theme.dart';
import 'package:english_learn_mobile/widgets/reader_annotation_dialogs.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _RecordingWrongBookCloudClient extends MobileCloudClient {
  final List<({String status, String examType})> calls = [];

  @override
  Future<WrongBookResponse> fetchWrongBook({
    required String serverUrl,
    required String token,
    String status = 'active',
    String examType = 'all',
  }) async {
    calls.add((status: status, examType: examType));
    return const WrongBookResponse(
      totalCount: 2,
      activeCount: 1,
      items: [
        WrongBookItem(
          questionKey: 'english1_2025:41',
          paperId: 'english1_2025',
          unitId: 'part_b',
          examType: 'english1',
          year: 2025,
          sectionKind: 'partB',
          questionNumber: 41,
          wrongCount: 2,
          lastWrongAnswer: 'C',
          lastWrongAt: 1700000000000,
          status: 'active',
          userNote: '',
        ),
        WrongBookItem(
          questionKey: 'english2_2024:51',
          paperId: 'english2_2024',
          unitId: 'writing_a',
          examType: 'english2',
          year: 2024,
          sectionKind: 'writingA',
          questionNumber: 51,
          wrongCount: 1,
          lastWrongAnswer: '',
          lastWrongAt: 1700000000000,
          status: 'mastered',
          userNote: '',
        ),
      ],
    );
  }
}

class _StubPlayback extends ChangeNotifier
    implements ListeningPlaybackController {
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

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('parseMobileArticleTags 与 encodeMobileArticleTags 兼容桌面 JSON 数组和逗号文本', () {
    expect(parseMobileArticleTags('["BBC","精听"]'), ['BBC', '精听']);
    expect(parseMobileArticleTags('BBC, 精听，BBC'), ['BBC', '精听']);
    expect(parseMobileArticleTags(''), isEmpty);
    expect(
      jsonDecode(encodeMobileArticleTags('BBC， 精听, BBC')),
      ['BBC', '精听'],
    );
    expect(encodeMobileArticleTags('   '), '');
  });

  testWidgets('ReadingTab 正确渲染桌面同步的 JSON 数组标签，编辑对话框以逗号展示并存回 JSON 数组', (
    tester,
  ) async {
    late Directory tmpDir;
    late MobileLocalStore store;
    late MobileAppState appState;

    const art = MobileReadingArticle(
      id: 'art-json-tags',
      title: 'Synced Tag Article',
      content: 'Paragraph one.',
      tags: '["BBC","精听"]',
      createdAt: '2026-12-20T00:00:00Z',
      updatedAt: '2026-12-20T00:00:00Z',
    );

    await tester.runAsync(() async {
      tmpDir = await Directory.systemTemp.createTemp('mobile_tags_test_');
      store = await MobileLocalStore.openForUser(tmpDir.path, 'u-tags');
      await store.upsertArticle(art);
      appState = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tmpDir),
        cloudClient: MobileCloudClient(),
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
      );
      await appState.reloadLocalData();
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: appState,
        child: MaterialApp(
          theme: buildMobileAppTheme(),
          home: const ReadingTab(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('#BBC'), findsOneWidget);
    expect(find.text('#精听'), findsOneWidget);
    expect(find.textContaining('["'), findsNothing);

    // 验证编辑对话框预填为逗号分隔并保存回 JSON 数组
    EditArticleDialogResult? edited;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildMobileAppTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                edited = await showEditArticleDialog(
                  context: context,
                  article: art,
                );
              },
              child: const Text('OpenEdit'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('OpenEdit'));
    await tester.pumpAndSettle();
    expect(find.text('BBC, 精听'), findsOneWidget);
    await tester.tap(find.text('保存修改'));
    await tester.pumpAndSettle();
    expect(edited?.tags, '["BBC","精听"]');

    await tester.runAsync(() async {
      appState.dispose();
      await store.close();
      await tmpDir.delete(recursive: true);
    });
  });

  testWidgets('WrongBookScreen 发送 mastered / english1 / english2 并正确映射题型标签', (
    tester,
  ) async {
    late Directory tmpDir;
    late MobileLocalStore store;
    late MobileAppState appState;
    final cloud = _RecordingWrongBookCloudClient();

    await tester.runAsync(() async {
      tmpDir = await Directory.systemTemp.createTemp('mobile_wrong_test_');
      store = await MobileLocalStore.openForUser(tmpDir.path, 'u-wrong');
      appState = MobileAppState.forTesting(
        store: store,
        audioCache: MobileAudioCache(tmpDir),
        cloudClient: cloud,
        dictionary: MobileOfflineDictionary(),
        playback: _StubPlayback(),
        session: const AuthSession(
          serverUrl: 'http://127.0.0.1:8000',
          accessToken: 'tok',
          expiresAt: '2028-01-01T00:00:00Z',
          user: MobileUser(
            id: 'u1',
            username: 'tester',
            displayName: 'Tester',
            role: 'user',
            storageQuotaBytes: 1024,
            maxBackups: 3,
            createdAt: '2026-01-01T00:00:00Z',
          ),
        ),
      );
    });

    await tester.pumpWidget(
      ChangeNotifierProvider<MobileAppState>.value(
        value: appState,
        child: MaterialApp(
          theme: buildMobileAppTheme(),
          home: const WrongBookScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2025 · 英语一 · 新题型 · 第 41 题'), findsOneWidget);
    expect(find.text('2024 · 英语二 · 小作文 · 第 51 题'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, '已掌握'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, '英语一'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilterChip, '英语二'));
    await tester.pumpAndSettle();

    expect(cloud.calls[0], (status: 'active', examType: 'all'));
    expect(cloud.calls[1], (status: 'mastered', examType: 'all'));
    expect(cloud.calls[2], (status: 'mastered', examType: 'english1'));
    expect(cloud.calls[3], (status: 'mastered', examType: 'english2'));

    await tester.runAsync(() async {
      appState.dispose();
      await store.close();
      await tmpDir.delete(recursive: true);
    });
  });
}
