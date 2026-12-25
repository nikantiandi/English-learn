import 'dart:io';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/data/daily_quotes.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/practice/application/practice_controller.dart';
import 'package:bilisub_studio/practice/data/database.dart';
import 'package:bilisub_studio/practice/data/kaoyan_asset_repository.dart';
import 'package:bilisub_studio/practice/domain/clock.dart';
import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:bilisub_studio/practice/services/pdf_launcher_service.dart';
import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart';
import 'package:bilisub_studio/screens/shell_screen.dart';
import 'package:bilisub_studio/services/check_in_store.dart';
import 'package:bilisub_studio/services/file_drop_service.dart';
import 'package:bilisub_studio/services/listening_progress_service.dart';
import 'package:bilisub_studio/services/preferences_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/composer.dart';
import 'package:bilisub_studio/widgets/dialogs.dart';
import 'package:bilisub_studio/widgets/hero_banner.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _MemCheckInStore extends CheckInStore {
  @override
  Future<Map<DateTime, Set<CheckInSource>>> loadRecords() async => {};

  @override
  Future<void> saveRecords(Map<DateTime, Set<CheckInSource>> next) async {}
}

class _MemPreferencesService extends PreferencesService {
  StudyPreferences stored = const StudyPreferences();

  @override
  Future<StudyPreferences> load() async => stored;

  @override
  Future<void> save(StudyPreferences preferences) async {
    stored = preferences;
  }
}

class _EmptyPracticeAssets implements KaoyanAssetRepository {
  @override
  Future<KaoyanManifest> loadManifest() async => KaoyanManifest(
    schemaVersion: 1,
    generatedAt: DateTime.utc(2026, 12, 1),
    papers: const [],
  );

  @override
  Future<ExamPaper> loadPaper(String paperAssetPath) =>
      Future.error(UnimplementedError());
}

class _DummyPracticeAi implements PracticeAiService {
  @override
  Future<String> activeModelName() async => 'mock';

  @override
  Future<PracticeAiResponse> explainObjective(
    ObjectiveExplainRequest r, {
    void Function(String partial)? onPartial,
  }) => Future.error(UnimplementedError());

  @override
  Future<PracticeAiResponse> gradeSubjective(SubjectiveGradeRequest r) =>
      Future.error(UnimplementedError());

  @override
  void dispose() {}
}

class _DummyPdfLauncher implements PdfLauncherService {
  @override
  bool existsPdf({
    required String sourceRootDir,
    required String relativePath,
  }) => false;

  @override
  Future<PdfLaunchResult> openPdf({
    required String sourceRootDir,
    required String relativePath,
  }) async => const PdfLaunchResult(opened: false);
}

AppState _createState({PreferencesService? preferencesService}) {
  const config = AppConfig(
    bilisubRoot: r'D:\__nonexistent__',
    outputDir: r'D:\__nonexistent__\output',
    whisperModel: 'large-v3',
    chatModel: 'deepseek-chat',
  );
  final state = AppState(
    config,
    preferencesService: preferencesService ?? _MemPreferencesService(),
    checkInStore: _MemCheckInStore(),
  );
  state.libraryLoading = false;
  state.checkInsLoading = false;
  state.aiModels = const AiModelSettings(
    whisperModel: 'large-v3',
    providers: [
      AiProvider(
        id: 'deepseek',
        name: 'DeepSeek',
        baseUrl: 'https://api.deepseek.com',
        model: 'deepseek-chat',
        hasKey: true,
      ),
    ],
    activeProviderId: 'deepseek',
  );
  state.episodes = [
    Episode(
      dirPath: r'D:\__nonexistent__\output\BBC\Episode 1',
      series: 'BBC Learning English',
      folder: 'Episode 1',
      sentencesPath: '',
      translatedPath: '',
      audioPath: null,
      updatedAt: DateTime.now().subtract(const Duration(hours: 2)),
    ),
  ];
  return state;
}

Widget _mountShell(AppState state) {
  final practice = PracticeController(
    db: PracticeDatabase(NativeDatabase.memory()),
    assets: _EmptyPracticeAssets(),
    aiService: _DummyPracticeAi(),
    pdfLauncher: _DummyPdfLauncher(),
    clock: FixedPracticeClock(DateTime.utc(2026, 12, 1, 9)),
  )..init();
  addTearDown(practice.dispose);

  final readingDb = ReadingDatabase(NativeDatabase.memory());
  addTearDown(readingDb.close);
  final reading = ReadingController(db: readingDb)..init();
  addTearDown(reading.dispose);

  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AppState>.value(value: state),
      ChangeNotifierProvider<PracticeController>.value(value: practice),
      ChangeNotifierProvider<ReadingController>.value(value: reading),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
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

Future<void> _pressCtrlKey(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyDownEvent(key);
  await tester.sendKeyUpEvent(key);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => AppColors.apply(AppThemeStyle.classic));

  test('PreferencesService 持久化 sidebarCollapsed 且重置精听偏好时保留侧栏折叠态', () async {
    final dir = await Directory.systemTemp.createTemp('english_learn_sidebar_');
    addTearDown(() => dir.delete(recursive: true));
    final service = PreferencesService(baseDir: dir.path);
    final state = _createState(preferencesService: service);
    addTearDown(state.dispose);

    await state.setSidebarCollapsed(true);
    expect((await service.load()).sidebarCollapsed, isTrue);

    await state.resetPreferences();
    expect(state.preferences.sidebarCollapsed, isTrue);
    expect((await service.load()).sidebarCollapsed, isTrue);
  });

  test('暗色模式下五个时段拥有各自区分的 SkyPalette 且具备值相等性', () {
    AppColors.apply(AppThemeStyle.graphiteDark);
    final morning = skyPaletteOf(DayPhase.morning, dark: true);
    final noon = skyPaletteOf(DayPhase.noon, dark: true);
    final afternoon = skyPaletteOf(DayPhase.afternoon, dark: true);
    final evening = skyPaletteOf(DayPhase.evening, dark: true);
    final night = skyPaletteOf(DayPhase.night, dark: true);

    expect(morning, equals(skyPaletteOf(DayPhase.morning, dark: true)));
    expect({morning, noon, afternoon, evening, night}, hasLength(5));
  });

  test('FileDropService 过滤支持的本地音视频扩展名', () {
    expect(isSupportedMediaDropPath(r'D:\media\lesson.mp3'), isTrue);
    expect(isSupportedMediaDropPath(r'D:\media\video.MP4'), isTrue);
    expect(isSupportedMediaDropPath(r'D:\docs\notes.pdf'), isFalse);
    expect(isSupportedMediaDropPath(r'D:\docs\readme'), isFalse);
  });

  testWidgets('全局快捷键 Ctrl+1~4 切页、Ctrl+B 折叠侧栏、Ctrl+K 打开快速跳转', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final prefs = _MemPreferencesService();
    final state = _createState(preferencesService: prefs);
    addTearDown(state.dispose);

    await tester.pumpWidget(_mountShell(state));
    await tester.pumpAndSettle();

    expect(state.view, AppView.overview);
    expect(find.byKey(const ValueKey('listening-trend-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('reading-trend-card')), findsOneWidget);

    await _pressCtrlKey(tester, LogicalKeyboardKey.digit2);
    expect(state.view, AppView.home);

    await _pressCtrlKey(tester, LogicalKeyboardKey.digit3);
    expect(state.view, AppView.reading);

    await _pressCtrlKey(tester, LogicalKeyboardKey.digit4);
    expect(state.view, AppView.practice);

    await _pressCtrlKey(tester, LogicalKeyboardKey.digit1);
    expect(state.view, AppView.overview);

    await _pressCtrlKey(tester, LogicalKeyboardKey.keyB);
    expect(state.preferences.sidebarCollapsed, isTrue);
    expect(prefs.stored.sidebarCollapsed, isTrue);

    await _pressCtrlKey(tester, LogicalKeyboardKey.keyB);
    expect(state.preferences.sidebarCollapsed, isFalse);

    await _pressCtrlKey(tester, LogicalKeyboardKey.keyK);
    expect(find.byKey(const ValueKey('quick-jump-dialog')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('quick-jump-input')),
      'Episode 1',
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(
        const ValueKey(
          r'quick-jump-item-ep-D:\__nonexistent__\output\BBC\Episode 1',
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(state.view, AppView.study);
    expect(state.activeEpisode?.folder, 'Episode 1');
  });

  testWidgets('侧栏后台任务条在切离精听页时可见并可一键跳回，拖放本地媒体自动切到导入区', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _createState();
    addTearDown(state.dispose);
    state.phase = TaskPhase.running;
    state.stepIndex = 2;
    state.taskTitle = 'BBC News Clip';

    await tester.pumpWidget(_mountShell(state));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(state.view, AppView.overview);
    expect(
      find.byKey(const ValueKey('sidebar-background-task-banner')),
      findsOneWidget,
    );
    expect(find.text('生成中 3/5 · 转写'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('sidebar-background-task-banner')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(state.view, AppView.home);
    expect(
      find.byKey(const ValueKey('sidebar-background-task-banner')),
      findsNothing,
    );

    // 切回总览并模拟拖放本地音频文件。
    state.dismissTask();
    state.openOverview();
    await tester.pumpAndSettle();

    FileDropService.instance.injectDroppedFiles([
      r'D:\Audio\dropped_podcast.mp3',
    ]);
    await tester.pumpAndSettle();

    expect(state.view, AppView.home);
    expect(
      find.byKey(const ValueKey('composer-local-file-chip')),
      findsOneWidget,
    );
    expect(find.text('dropped_podcast.mp3'), findsOneWidget);
  });

  testWidgets('总览页继续学习卡片直达进行中精听，点击日历日期展示详情，金句支持显隐中文与换一句', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _createState();
    addTearDown(state.dispose);
    final ep = state.episodes.first;
    state.listeningProgress = ListeningProgressData(
      episodes: {
        ep.dirPath: EpisodeProgress(
          positionMs: 12000,
          durationMs: 60000,
          activeSentenceIndex: 3,
          totalSentences: 10,
          maxReachedIndex: 3,
          listenedSeconds: 180,
          lastStudiedAt: DateTime.now(),
        ),
      },
      dailySeconds: {listeningDayKey(DateTime.now()): 180},
    );

    await tester.pumpWidget(_mountShell(state));
    await tester.pumpAndSettle();

    // 金句隐藏中文与换一句交互
    final initialEnglish =
        tester
            .widget<Text>(find.byKey(const ValueKey('daily-quote-english')))
            .data;
    await tester.tap(find.byKey(const ValueKey('daily-quote-toggle-zh')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('daily-quote-chinese-hidden')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('daily-quote-toggle-zh')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('daily-quote-chinese')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('daily-quote-shuffle')));
    await tester.pumpAndSettle();
    final nextEnglish =
        tester
            .widget<Text>(find.byKey(const ValueKey('daily-quote-english')))
            .data;
    expect(nextEnglish, isNot(equals(initialEnglish)));
    expect(
      kDailyQuotes.any((q) => '“${q.english}”' == nextEnglish),
      isTrue,
    );

    // 点击今天日历格子显示日期详情条
    final now = DateTime.now();
    final dayKey =
        'calendar-day-${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    await tester.tap(find.byKey(ValueKey(dayKey)));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('calendar-selected-day-detail')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('calendar-selected-day-detail')),
        matching: find.textContaining('精听 3 分钟'),
      ),
      findsOneWidget,
    );

    // 继续精听卡片展示已学分集并可一键进入精听页
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('overview-continue-listening')),
        matching: find.text('Episode 1'),
      ),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('overview-continue-listening')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(state.view, AppView.study);
  });

  testWidgets('Composer 支持 Ctrl+Enter 打开生成设置，使用说明涵盖全模块与全局快捷键', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _createState();
    addTearDown(state.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Builder(
              builder: (context) => Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const ComposerArea(),
                  TextButton(
                    key: const ValueKey('open-help-btn'),
                    onPressed: () => showHelpDialog(context),
                    child: const Text('帮助'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const ValueKey('composer-url-field')),
      r'D:\Videos\clip.mp4',
    );
    await tester.pump();

    await _pressCtrlKey(tester, LogicalKeyboardKey.enter);
    expect(find.text('生成设置'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('open-help-btn')));
    await tester.pumpAndSettle();
    expect(find.text('使用说明'), findsOneWidget);
    expect(find.text('全局快捷键'), findsOneWidget);
    expect(find.text('快速跳转'), findsOneWidget);
    expect(find.textContaining('文本阅读与积累本'), findsOneWidget);
    expect(find.textContaining('题目练习'), findsOneWidget);
  });
}
