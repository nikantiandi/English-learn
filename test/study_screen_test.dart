import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart' as reading_db;
import 'package:bilisub_studio/reading/domain/models.dart'
    show ReadingSourceType, SavedWordSourceType;
import 'package:bilisub_studio/screens/shell_screen.dart';
import 'package:bilisub_studio/screens/study_screen.dart';
import 'package:bilisub_studio/services/ai_model_store.dart';
import 'package:bilisub_studio/services/check_in_store.dart';
import 'package:bilisub_studio/services/listening_progress_service.dart';
import 'package:bilisub_studio/services/offline_dictionary_service.dart';
import 'package:bilisub_studio/services/preferences_service.dart';
import 'package:bilisub_studio/services/word_lookup_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

class _MemoryCheckInStore extends CheckInStore {
  @override
  Future<Map<DateTime, Set<CheckInSource>>> loadRecords() async =>
      <DateTime, Set<CheckInSource>>{};

  @override
  Future<void> saveRecords(Map<DateTime, Set<CheckInSource>> records) async {}
}

class _MemoryAiModelStore implements AiModelStore {
  @override
  Future<AiModelSettings> load() async => const AiModelSettings(
    whisperModel: 'large-v3',
    providers: [],
    activeProviderId: null,
  );

  @override
  Future<AiModelSettings> setActiveProvider(String id) => load();

  @override
  Future<AiModelSettings> setWhisperModel(String model) => load();

  @override
  Future<AiModelSettings> saveProvider(AiProviderDraft draft) => load();

  @override
  Future<AiModelSettings> deleteProvider(String id) => load();

  @override
  Future<AiModelSettings> saveProviderApiKey(String id, String apiKey) => load();

  @override
  Future<AiModelSettings> clearProviderApiKey(String id) => load();

  @override
  Future<String?> loadProviderApiKey(String id) async => null;
}

class _MemoryPreferencesService extends PreferencesService {
  _MemoryPreferencesService([this.stored = const StudyPreferences()]);

  StudyPreferences stored;

  @override
  Future<StudyPreferences> load() async => stored;

  @override
  Future<void> save(StudyPreferences preferences) async {
    stored = preferences;
  }
}

class _MemoryListeningProgressService extends ListeningProgressService {
  _MemoryListeningProgressService([
    this.stored = const ListeningProgressData(),
  ]);

  ListeningProgressData stored;
  int saveCount = 0;

  @override
  Future<ListeningProgressData> load() async => stored;

  @override
  Future<void> save(ListeningProgressData data) async {
    saveCount++;
    stored = data;
  }
}

void main() {
  late Directory tempDir;
  late Directory episodeDir;
  late Episode episode;
  late Episode longEpisode;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('english_learn_study_ui_');
    final outputRoot = Directory(p.join(tempDir.path, 'output'))..createSync();
    episodeDir = Directory(p.join(outputRoot.path, 'Podcast', 'Episode 1'))
      ..createSync(recursive: true);

    final sentencesFile = File(p.join(episodeDir.path, 'sentences.json'));
    final translatedFile = File(p.join(episodeDir.path, 'translated.json'));
    final payload = jsonEncode([
      {
        'index': 1,
        'start': 0.0,
        'end': 3.0,
        'text': 'First sentence here.',
        'zh': '第一句翻译。',
      },
      {
        'index': 2,
        'start': 3.0,
        'end': 6.0,
        'text': 'Second sentence without translation.',
        'zh': '',
      },
      {
        'index': 3,
        'start': 6.0,
        'end': 9.0,
        'text': 'Third sentence with notes.',
        'zh': '第三句翻译。',
      },
    ]);
    await sentencesFile.writeAsString(payload);
    await translatedFile.writeAsString(payload);

    episode = Episode(
      dirPath: episodeDir.path,
      series: 'Podcast',
      folder: 'Episode 1',
      sentencesPath: sentencesFile.path,
      translatedPath: translatedFile.path,
      audioPath: null,
      updatedAt: DateTime(2026, 11, 27),
    );
    // 提前加载并缓存句子，避免 testWidgets FakeAsync 等待磁盘 I/O 与加载圈死循环。
    await episode.loadSentences();

    final longEpisodeDir = Directory(p.join(outputRoot.path, 'Podcast', 'Long'))
      ..createSync(recursive: true);
    final longSentencesFile = File(
      p.join(longEpisodeDir.path, 'sentences.json'),
    );
    final longTranslatedFile = File(
      p.join(longEpisodeDir.path, 'translated.json'),
    );
    final longPayload = jsonEncode([
      for (var i = 0; i < 60; i++)
        {
          'index': i + 1,
          'start': i * 3.0,
          'end': (i + 1) * 3.0,
          'text': 'Sentence number ${i + 1} in the long episode.',
          'zh': '第 ${i + 1} 句中文翻译。',
        },
    ]);
    await longSentencesFile.writeAsString(longPayload);
    await longTranslatedFile.writeAsString(longPayload);

    longEpisode = Episode(
      dirPath: longEpisodeDir.path,
      series: 'Podcast',
      folder: 'Long',
      sentencesPath: longSentencesFile.path,
      translatedPath: longTranslatedFile.path,
      audioPath: null,
      updatedAt: DateTime(2026, 11, 27),
    );
    await longEpisode.loadSentences();
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  AppState createState({
    StudyPreferences preferences = const StudyPreferences(),
    ListeningProgressData initialProgress = const ListeningProgressData(),
    _MemoryListeningProgressService? progressService,
  }) {
    final state = AppState(
      AppConfig(
        bilisubRoot: AppConfig.defaultRoot,
        outputDir: p.join(tempDir.path, 'output'),
        whisperModel: 'large-v3',
        chatModel: 'deepseek-chat',
      ),
      preferencesService: _MemoryPreferencesService(preferences),
      listeningProgressService:
          progressService ?? _MemoryListeningProgressService(initialProgress),
      aiModelStore: _MemoryAiModelStore(),
      checkInStore: _MemoryCheckInStore(),
    );
    state.preferences = preferences;
    state.listeningProgress = initialProgress;
    state.aiModels = const AiModelSettings(
      whisperModel: 'large-v3',
      providers: [],
      activeProviderId: null,
    );
    state.libraryLoading = false;
    state.checkInsLoading = false;
    state.initialized = true;
    state.episodes = [episode];
    return state;
  }

  Widget wrap(AppState state, {ReadingController? reading}) {
    late final ReadingController readingController;
    if (reading != null) {
      readingController = reading;
    } else {
      final db = reading_db.ReadingDatabase(NativeDatabase.memory());
      readingController = ReadingController(db: db);
      addTearDown(readingController.dispose);
    }
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: state),
        ChangeNotifierProvider<ReadingController>.value(
          value: readingController,
        ),
      ],
      child: MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(disableAnimations: true),
            child: const ShellScreen(),
          ),
        ),
      ),
    );
  }

  testWidgets('盲听分层揭晓、无中文隐藏无效按钮、难句收藏与筛选、断点恢复与从头重听', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = createState(
      preferences: const StudyPreferences(mode: StudyMode.blind),
      initialProgress: ListeningProgressData(
        episodes: {
          episode.dirPath: const EpisodeProgress(
            positionMs: 4000,
            durationMs: 9000,
            activeSentenceIndex: 1,
            totalSentences: 3,
            maxReachedIndex: 1,
            starredIndices: {2},
            listenedSeconds: 40,
          ),
        },
      ),
    );
    state.openEpisode(episode);
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();

    // 侧边栏展示进度百分比与难句角标
    expect(find.textContaining('已听 67% · ★1'), findsWidgets);

    // 精听头部显示恢复的进度与难句计数
    expect(find.text('第 2 / 3 句'), findsOneWidget);
    expect(
      find.text('Podcast · 3 句 · 00:09 · 已听 67% · ★ 1 难句'),
      findsOneWidget,
    );

    // 盲听模式下默认全部隐藏
    expect(find.text('First sentence here.'), findsNothing);
    expect(find.text('第一句翻译。'), findsNothing);

    // 第一下点「英」只显英文，按钮变为「中」
    await tester.tap(find.byKey(const ValueKey('study-reveal-0')));
    await tester.pumpAndSettle();
    expect(find.text('First sentence here.'), findsOneWidget);
    expect(find.text('第一句翻译。'), findsNothing);
    expect(find.byKey(const ValueKey('study-reset-reveals')), findsOneWidget);

    // 第二下点「中」再显中文，按钮变为「隐」
    await tester.tap(find.byKey(const ValueKey('study-reveal-0')));
    await tester.pumpAndSettle();
    expect(find.text('First sentence here.'), findsOneWidget);
    expect(find.text('第一句翻译。'), findsOneWidget);

    // 第三下点「隐」重新隐藏
    await tester.tap(find.byKey(const ValueKey('study-reveal-0')));
    await tester.pumpAndSettle();
    expect(find.text('First sentence here.'), findsNothing);
    expect(find.text('第一句翻译。'), findsNothing);

    // 切到英文模式后，无中文的第二句不显示「中」按钮
    await tester.tap(find.text('英文'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('study-reveal-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('study-reveal-1')), findsNothing);

    // 收藏第一句为难句并开启「仅听难句」筛选
    await tester.tap(find.byKey(const ValueKey('study-star-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('study-star-filter')));
    await tester.pumpAndSettle();

    expect(find.text('First sentence here.'), findsOneWidget);
    expect(find.text('Second sentence without translation.'), findsNothing);
    expect(find.text('Third sentence with notes.'), findsOneWidget);

    // 点击「从头」重置进度但保留难句收藏
    await tester.tap(find.byKey(const ValueKey('study-restart')));
    await tester.pumpAndSettle();
    final resetProgress = state.progressForEpisode(episode.dirPath);
    expect(resetProgress?.positionMs, 0);
    expect(resetProgress?.maxReachedIndex, 0);
    expect(resetProgress?.starredIndices, {0, 2});
  });

  testWidgets('键盘支持 ↑↓ 切句、S 收藏、P/F 开关，且在搜索框输入时不劫持快捷键', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = createState();
    state.openEpisode(episode);
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();

    // 键盘切下一句、收藏、开关逐句停顿和自动跟随
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(find.text('第 2 / 3 句'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyS);
    await tester.pumpAndSettle();
    expect(state.progressForEpisode(episode.dirPath)?.starredIndices, {1});

    await tester.sendKeyEvent(LogicalKeyboardKey.keyP);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.pumpAndSettle();

    // 点击侧边栏搜索框后，按 3 / Esc / Space 不应切盲听或退出精听页
    await tester.tap(find.byKey(const ValueKey('library-search-field')));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(state.view, AppView.study);
    expect(find.text('First sentence here.'), findsOneWidget);
  });

  testWidgets('最小窗口 1024×680 下精听页完整操作栏无溢出', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = createState(
      preferences: const StudyPreferences(
        mode: StudyMode.blind,
        sentenceBySentence: true,
      ),
      initialProgress: ListeningProgressData(
        episodes: {
          episode.dirPath: const EpisodeProgress(
            positionMs: 4000,
            durationMs: 9000,
            activeSentenceIndex: 1,
            totalSentences: 3,
            maxReachedIndex: 1,
            starredIndices: {0, 2},
            listenedSeconds: 40,
          ),
        },
      ),
    );
    state.openEpisode(episode);
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('study-star-filter')), findsOneWidget);
    expect(find.byKey(const ValueKey('study-restart')), findsOneWidget);
    expect(find.byKey(const ValueKey('study-word-lookup')), findsOneWidget);
    expect(find.byKey(const ValueKey('study-sentence-pause')), findsOneWidget);
    expect(find.byKey(const ValueKey('study-auto-follow')), findsOneWidget);
  });

  testWidgets('单句循环时按 R 重听保留循环，切句后才退出循环', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = createState();
    state.openEpisode(episode);
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();

    Color? loopBg(int index) {
      final container = tester.widget<Container>(
        find.descendant(
          of: find.byKey(ValueKey('study-loop-$index')),
          matching: find.byType(Container),
        ),
      );
      return (container.decoration as BoxDecoration?)?.color;
    }

    // 开启第 1 句循环
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.pumpAndSettle();
    expect(loopBg(0), AppColors.accent);

    // 按 R 或点重播工具按钮重听同一句，循环应继续保持
    await tester.sendKeyEvent(LogicalKeyboardKey.keyR);
    await tester.pumpAndSettle();
    expect(loopBg(0), AppColors.accent);

    await tester.tap(find.byKey(const ValueKey('study-replay-line')));
    await tester.pumpAndSettle();
    expect(loopBg(0), AppColors.accent);

    // 切到下一句后，旧句循环退出
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(find.text('第 2 / 3 句'), findsOneWidget);
    expect(loopBg(0), Colors.transparent);
  });

  testWidgets('切入仅听难句同步跳转高亮与播放位置，从头重听清空盲听揭晓并对齐首条难句', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = createState(
      preferences: const StudyPreferences(mode: StudyMode.blind),
      initialProgress: ListeningProgressData(
        episodes: {
          episode.dirPath: const EpisodeProgress(
            positionMs: 1000,
            durationMs: 9000,
            activeSentenceIndex: 0,
            totalSentences: 3,
            maxReachedIndex: 1,
            starredIndices: {2},
          ),
        },
      ),
    );
    state.openEpisode(episode);
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();

    // 头部与播放器总时长一致为 00:09
    expect(
      find.text('Podcast · 3 句 · 00:09 · 已听 67% · ★ 1 难句'),
      findsOneWidget,
    );
    expect(find.text('00:09'), findsOneWidget);

    // 盲听模式下先揭晓第 3 句英文，再切入「仅听难句」筛选
    await tester.tap(find.byKey(const ValueKey('study-reveal-2')));
    await tester.pumpAndSettle();
    expect(find.text('Third sentence with notes.'), findsOneWidget);
    expect(find.byKey(const ValueKey('study-reset-reveals')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('study-star-filter')));
    await tester.pumpAndSettle();

    // 当前句原本是未收藏的第 1 句，切入筛选后应跳转到第 3 句且时间位置同步为 00:06
    expect(find.text('第 3 / 3 句'), findsOneWidget);
    expect(find.text('00:06'), findsWidgets);

    // 点击「从头」应清空盲听揭晓状态，并把位置与当前句保持在第 1 条难句（第 3 句，00:06）
    await tester.tap(find.byKey(const ValueKey('study-restart')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('study-reset-reveals')), findsNothing);
    expect(find.text('Third sentence with notes.'), findsNothing);
    expect(find.text('第 3 / 3 句'), findsOneWidget);
    expect(find.text('00:06'), findsWidgets);
  });

  testWidgets('精听设置栏在句子列表上方，播放进度条与切句栏在句子列表下方', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = createState();
    state.openEpisode(episode);
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();

    final toolbar = find.byKey(const ValueKey('study-toolbar'));
    final firstLine = find.byKey(const ValueKey('study-line-0'));
    final playerDock = find.byKey(const ValueKey('study-player-dock'));

    expect(toolbar, findsOneWidget);
    expect(firstLine, findsOneWidget);
    expect(playerDock, findsOneWidget);

    expect(
      find.descendant(
        of: toolbar,
        matching: find.byKey(const ValueKey('study-sentence-pause')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: playerDock, matching: find.byType(Slider)),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: playerDock,
        matching: find.byKey(const ValueKey('study-prev-line')),
      ),
      findsOneWidget,
    );

    final toolbarBottom = tester.getBottomLeft(toolbar).dy;
    final lineTop = tester.getTopLeft(firstLine).dy;
    final lineBottom = tester.getBottomLeft(firstLine).dy;
    final dockTop = tester.getTopLeft(playerDock).dy;

    expect(toolbarBottom, lessThanOrEqualTo(lineTop));
    expect(lineBottom, lessThanOrEqualTo(dockTop));
  });

  testWidgets('长列表滚动离开顶部后显示返回顶部按钮，点击或按 Home 返回顶部且不改变当前句', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = createState();
    state.episodes = [episode, longEpisode];
    state.openEpisode(longEpisode);
    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('study-line-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('study-scroll-to-top')), findsNothing);
    expect(find.text('第 1 / 60 句'), findsOneWidget);

    final listFinder = find.byType(ScrollablePositionedList);
    await tester.drag(listFinder, const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.drag(listFinder, const Offset(0, -600));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('study-line-0')), findsNothing);
    expect(find.byKey(const ValueKey('study-scroll-to-top')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('study-scroll-to-top')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('study-line-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('study-scroll-to-top')), findsNothing);
    expect(find.text('第 1 / 60 句'), findsOneWidget);
  });

  testWidgets('从断点打开长列表时显示返回顶部按钮，按 Home 返回顶部且保持当前句不变', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final resumedState = createState(
      initialProgress: ListeningProgressData(
        episodes: {
          longEpisode.dirPath: const EpisodeProgress(
            positionMs: 105000,
            durationMs: 180000,
            activeSentenceIndex: 35,
            totalSentences: 60,
            maxReachedIndex: 35,
          ),
        },
      ),
    );
    resumedState.episodes = [episode, longEpisode];
    resumedState.openEpisode(longEpisode);
    await tester.pumpWidget(wrap(resumedState));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('study-line-0')), findsNothing);
    expect(find.byKey(const ValueKey('study-scroll-to-top')), findsOneWidget);
    expect(find.text('第 36 / 60 句'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('study-line-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('study-scroll-to-top')), findsNothing);
    expect(find.text('第 36 / 60 句'), findsOneWidget);
  });

  testWidgets('点击句子中的积累本单词弹出释义卡，Esc 先关闭卡片再退出精听页', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = createState();
    state.openEpisode(episode);
    final reading = ReadingController(
      db: reading_db.ReadingDatabase(NativeDatabase.memory()),
    );
    addTearDown(reading.dispose);
    await reading.init();

    await reading.saveExternalWord(
      sourceType: SavedWordSourceType.listening,
      sourceId: episode.dirPath,
      sourceTitle: episode.title,
      lemma: 'First',
      definition: 'adv. 首先；第一',
      pronunciation: '/fɜːrst/',
      sentence: 'First sentence here.',
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: state),
          ChangeNotifierProvider<ReadingController>.value(value: reading),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: const ShellScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final sentenceFinder = find.text('First sentence here.');
    expect(sentenceFinder, findsOneWidget);

    await tester.tapAt(
      tester.getTopLeft(sentenceFinder) + const Offset(12, 10),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('study-word-popover')), findsOneWidget);
    expect(find.text('/fɜːrst/'), findsOneWidget);
    expect(find.text('首先；第一'), findsOneWidget);
    expect(find.text('积累本'), findsOneWidget);
    expect(find.text('✓ 已收藏'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('study-word-popover')), findsNothing);
    expect(state.view, AppView.study);
  });

  testWidgets('在线查词后可一键收藏到统一积累本并带入当前例句与译文', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = createState();
    state.openEpisode(episode);
    final reading = ReadingController(
      db: reading_db.ReadingDatabase(NativeDatabase.memory()),
    );
    addTearDown(reading.dispose);
    await reading.init();

    final lookupService = WordLookupService(
      localLookup: reading.lookupSavedWordByCandidates,
      httpGet: (uri) async {
        if (uri.host == 'dict.youdao.com' && uri.path == '/jsonapi') {
          return jsonEncode({
            'ec': {
              'word': [
                {
                  'return-phrase': {
                    'l': {'i': 'sentence'},
                  },
                  'usphone': "'sentəns",
                  'trs': [
                    {
                      'tr': [
                        {
                          'l': {
                            'i': ['n. 句子；判决'],
                          },
                        },
                      ],
                    },
                  ],
                },
              ],
            },
          });
        }
        return null;
      },
    );
    addTearDown(lookupService.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: state),
          ChangeNotifierProvider<ReadingController>.value(value: reading),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: Scaffold(
                body: StudyScreen(wordLookupService: lookupService),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 点击第二个单词 "sentence"
    final sentenceFinder = find.text('First sentence here.');
    await tester.tapAt(
      tester.getTopLeft(sentenceFinder) + const Offset(55, 10),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('study-word-popover')), findsOneWidget);
    expect(find.text('在线词典'), findsOneWidget);
    expect(find.text('句子；判决'), findsOneWidget);
    expect(find.text('+ 收藏到积累本'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('study-word-save')));
    await tester.pumpAndSettle();

    expect(find.text('✓ 已收藏'), findsOneWidget);
    final savedEntry = reading.savedWords
        .where((e) => e.word.lemma == 'sentence')
        .firstOrNull;
    expect(savedEntry, isNotNull);
    expect(savedEntry!.sourceType, SavedWordSourceType.listening);
    expect(savedEntry.word.sentence, 'First sentence here.');
    expect(savedEntry.word.sentenceTranslation, '第一句翻译。');
  });

  testWidgets('精听页收藏离线词典单词后与清空缓存重载后均同时展示收藏原句与词典多义项例句', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final dictDb = sqlite.sqlite3.openInMemory();
    dictDb.execute('''
      CREATE TABLE entries (
        key TEXT PRIMARY KEY,
        word TEXT NOT NULL,
        phonetic TEXT,
        phonetic_uk TEXT,
        phonetic_us TEXT,
        translation TEXT NOT NULL,
        en_definition TEXT,
        tags TEXT,
        collins INTEGER NOT NULL DEFAULT 0,
        oxford INTEGER NOT NULL DEFAULT 0,
        exchange TEXT,
        example TEXT,
        example_zh TEXT
      ) WITHOUT ROWID
    ''');
    dictDb.execute('''
      CREATE TABLE lemmas (
        inflected TEXT PRIMARY KEY,
        lemma TEXT NOT NULL
      ) WITHOUT ROWID
    ''');
    dictDb.execute('''
      CREATE TABLE examples (
        id INTEGER PRIMARY KEY,
        entry_key TEXT NOT NULL,
        pos TEXT,
        sense TEXT,
        en TEXT NOT NULL,
        zh TEXT,
        source TEXT NOT NULL DEFAULT 'curated',
        sort_order INTEGER NOT NULL DEFAULT 0
      )
    ''');
    dictDb.execute(
      'INSERT INTO entries (key, word, phonetic_uk, phonetic_us, translation, example, example_zh) '
      'VALUES (?, ?, ?, ?, ?, ?, ?)',
      [
        'sentence',
        'sentence',
        'ˈsentəns',
        'ˈsentəns',
        'n. 句子；判决',
        'Read the sentence aloud.',
        '大声朗读这个句子。',
      ],
    );
    dictDb.execute(
      'INSERT INTO examples (id, entry_key, pos, sense, en, zh, source, sort_order) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?), (?, ?, ?, ?, ?, ?, ?, ?)',
      [
        1,
        'sentence',
        'n.',
        '句子',
        'Read the sentence aloud.',
        '大声朗读这个句子。',
        'curated',
        0,
        2,
        'sentence',
        'n.',
        '判决',
        'He served a five-year sentence.',
        '他服了五年徒刑。',
        'curated',
        1,
      ],
    );
    final dict = OfflineDictionary.fromDatabase(dictDb);
    addTearDown(() {
      dict.dispose();
      dictDb.close();
    });

    final state = createState();
    state.openEpisode(episode);
    final reading = ReadingController(
      db: reading_db.ReadingDatabase(NativeDatabase.memory()),
    );
    addTearDown(reading.dispose);
    await reading.init();

    final lookupService = WordLookupService(
      localLookup: reading.lookupSavedWordByCandidates,
      localLookupSync: reading.lookupSavedWordByCandidatesSync,
      offlineDictionary: dict,
      disableNetwork: true,
    );
    addTearDown(lookupService.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: state),
          ChangeNotifierProvider<ReadingController>.value(value: reading),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: Scaffold(
                body: StudyScreen(wordLookupService: lookupService),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final sentenceFinder = find.text('First sentence here.');
    final richTextFinder = find.descendant(
      of: sentenceFinder,
      matching: find.byType(RichText),
    );
    final paragraph = tester.renderObject<RenderParagraph>(richTextFinder);
    const targetWord = 'sentence';
    final start = 'First sentence here.'.indexOf(targetWord);
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: start + targetWord.length),
    );
    expect(boxes, isNotEmpty);
    final wordTapPos = paragraph.localToGlobal(boxes.first.toRect().center);
    await tester.tapAt(wordTapPos);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('study-word-popover')), findsOneWidget);
    expect(find.text('Read the sentence aloud.'), findsOneWidget);
    expect(find.text('更多例句 (1) ▾'), findsOneWidget);

    // 收藏后：首条显示当前精听原句，同时保留 2 条离线词典多义项例句
    await tester.tap(find.byKey(const ValueKey('study-word-save')));
    await tester.pumpAndSettle();

    final popover = find.byKey(const ValueKey('study-word-popover'));
    expect(
      find.descendant(of: popover, matching: find.text('First sentence here.')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: popover, matching: find.text('第一句翻译。')),
      findsOneWidget,
    );
    expect(find.text('更多例句 (2) ▾'), findsOneWidget);

    final moreToggle = find.byKey(
      const ValueKey('study-word-toggle-more-examples'),
    );
    await tester.ensureVisible(moreToggle);
    await tester.pumpAndSettle();
    await tester.tap(moreToggle);
    await tester.pumpAndSettle();
    expect(find.text('Read the sentence aloud.'), findsOneWidget);
    expect(find.text('He served a five-year sentence.'), findsOneWidget);

    // 关闭浮层并清空内存缓存，模拟重启后重新点击已收藏单词，展示结果必须完全一致
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    lookupService.invalidateWords(['sentence']);

    await tester.tapAt(wordTapPos);
    await tester.pumpAndSettle();

    expect(
      find.descendant(of: popover, matching: find.text('First sentence here.')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: popover, matching: find.text('第一句翻译。')),
      findsOneWidget,
    );
    expect(find.text('更多例句 (2) ▾'), findsOneWidget);
    await tester.ensureVisible(moreToggle);
    await tester.pumpAndSettle();
    await tester.tap(moreToggle);
    await tester.pumpAndSettle();
    expect(find.text('Read the sentence aloud.'), findsOneWidget);
    expect(find.text('He served a five-year sentence.'), findsOneWidget);
  });

  testWidgets('鼠标悬停英文单词自动弹出释义卡，关闭实时查词后不再拦截点击', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = createState();
    state.openEpisode(episode);
    final reading = ReadingController(
      db: reading_db.ReadingDatabase(NativeDatabase.memory()),
    );
    addTearDown(reading.dispose);
    await reading.init();

    await reading.saveExternalWord(
      sourceType: SavedWordSourceType.listening,
      sourceId: episode.dirPath,
      sourceTitle: episode.title,
      lemma: 'Third',
      definition: 'num. 第三',
      pronunciation: '/θɜːrd/',
      sentence: 'Third sentence with notes.',
    );

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: state),
          ChangeNotifierProvider<ReadingController>.value(value: reading),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: const ShellScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final thirdFinder = find.text('Third sentence with notes.');
    final thirdWordPos = tester.getTopLeft(thirdFinder) + const Offset(12, 10);

    final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await gesture.addPointer(location: Offset.zero);
    addTearDown(gesture.removePointer);
    await tester.pump();

    await gesture.moveTo(thirdWordPos);
    await tester.pump(const Duration(milliseconds: 320));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('study-word-popover')), findsOneWidget);
    expect(find.text('第三'), findsOneWidget);

    // 关闭「实时查词」开关，卡片立即收起，再点击单词仅触发切句播放，不弹查词框
    await tester.tap(find.byKey(const ValueKey('study-word-lookup')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('study-word-popover')), findsNothing);

    await tester.tapAt(thirdWordPos);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('study-word-popover')), findsNothing);
    expect(find.text('第 3 / 3 句'), findsOneWidget);
  });

  testWidgets('侧边栏切换分集复用精听页状态、不触发树锁定异常且无进度变化时不落盘', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final progressService = _MemoryListeningProgressService(
      ListeningProgressData(
        episodes: {
          episode.dirPath: const EpisodeProgress(
            positionMs: 4000,
            durationMs: 9000,
            activeSentenceIndex: 1,
            totalSentences: 3,
            maxReachedIndex: 1,
            starredIndices: {2},
          ),
          longEpisode.dirPath: const EpisodeProgress(
            positionMs: 105000,
            durationMs: 180000,
            activeSentenceIndex: 35,
            totalSentences: 60,
            maxReachedIndex: 35,
          ),
        },
      ),
    );
    final state = createState(
      initialProgress: progressService.stored,
      progressService: progressService,
    );
    state.episodes = [episode, longEpisode];
    state.openEpisode(episode);

    await tester.pumpWidget(wrap(state));
    await tester.pumpAndSettle();

    final initialStudyState = tester.state(find.byType(StudyScreen));
    expect(find.text('First sentence here.'), findsOneWidget);
    expect(find.text('第 2 / 3 句'), findsOneWidget);

    // 重复点击当前已打开的分集不应触发多余通知
    var notifyCount = 0;
    state.addListener(() => notifyCount++);
    await tester.tap(find.byKey(ValueKey('episode-row-${episode.dirPath}')));
    await tester.pumpAndSettle();
    expect(notifyCount, 0);

    // 切换到另一集：复用同一个 StudyScreen State，且无额外进度落盘
    await tester.tap(
      find.byKey(ValueKey('episode-row-${longEpisode.dirPath}')),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(tester.state(find.byType(StudyScreen)), same(initialStudyState));
    expect(find.text('第 36 / 60 句'), findsOneWidget);
    expect(progressService.saveCount, 0);

    // 切回第一集，再点收藏触发真实进度变化，然后切走离开精听页，不应抛异常且应落盘
    await tester.tap(find.byKey(ValueKey('episode-row-${episode.dirPath}')));
    await tester.pumpAndSettle();
    expect(find.text('First sentence here.'), findsOneWidget);
    expect(find.text('第 2 / 3 句'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('study-star-0')));
    await tester.pumpAndSettle();
    expect(progressService.saveCount, 1);

    await tester.tap(find.byKey(const ValueKey('nav-overview')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(state.view, AppView.overview);
  });

  testWidgets('精听分集可一键转入文本阅读且重复导入不新增文章', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final readingDb = reading_db.ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(db: readingDb);
    addTearDown(readingDb.close);
    addTearDown(reading.dispose);
    await reading.init();
    final state = createState();
    state.openEpisode(episode);
    await tester.pumpWidget(wrap(state, reading: reading));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('study-import-reading')));
    await tester.pumpAndSettle();
    expect(state.view, AppView.reading);
    expect(reading.activeArticle?.sourceType, ReadingSourceType.transcript);
    expect(reading.activeArticle?.sourceName, 'transcript:${episode.dirPath}');
    expect(reading.activeArticle?.content, contains('First sentence here.'));
    expect(
      reading.activeArticle?.content,
      contains('Third sentence with notes.'),
    );
    expect(reading.articles, hasLength(1));

    await reading.importOrOpenText(
      sourceKey: 'transcript:${episode.dirPath}',
      title: episode.folder,
      content: 'First sentence here.',
      sourceType: ReadingSourceType.transcript,
    );
    expect(reading.articles, hasLength(1));
  });
}
