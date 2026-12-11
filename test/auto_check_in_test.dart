import 'dart:async';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/practice/application/practice_controller.dart';
import 'package:bilisub_studio/practice/data/database.dart';
import 'package:bilisub_studio/practice/data/kaoyan_asset_repository.dart';
import 'package:bilisub_studio/practice/domain/clock.dart';
import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:bilisub_studio/practice/services/pdf_launcher_service.dart';
import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart';
import 'package:bilisub_studio/reading/data/reading_repository.dart';
import 'package:bilisub_studio/services/check_in_store.dart';
import 'package:bilisub_studio/services/listening_progress_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/stats_card.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _InMemoryCheckInStore extends CheckInStore {
  _InMemoryCheckInStore([Map<DateTime, Set<CheckInSource>>? initial])
    : records = {
        for (final entry
            in (initial ?? const <DateTime, Set<CheckInSource>>{}).entries)
          normalizeCheckInDate(entry.key): Set<CheckInSource>.from(entry.value),
      };

  Map<DateTime, Set<CheckInSource>> records;
  int saveCalls = 0;
  Completer<void>? loadGate;
  bool failSaves = false;

  @override
  Future<Map<DateTime, Set<CheckInSource>>> loadRecords() async {
    if (loadGate != null) {
      await loadGate!.future;
    }
    return {
      for (final entry in records.entries)
        entry.key: Set<CheckInSource>.from(entry.value),
    };
  }

  @override
  Future<void> saveRecords(Map<DateTime, Set<CheckInSource>> next) async {
    saveCalls += 1;
    if (failSaves) {
      throw Exception('disk full');
    }
    records = {
      for (final entry in next.entries)
        normalizeCheckInDate(entry.key): Set<CheckInSource>.from(entry.value),
    };
  }
}

class _InMemoryListeningProgressService extends ListeningProgressService {
  _InMemoryListeningProgressService([
    this.stored = const ListeningProgressData(),
  ]);

  ListeningProgressData stored;

  @override
  Future<ListeningProgressData> load() async => stored;

  @override
  Future<void> save(ListeningProgressData data) async {
    stored = data;
  }
}

AppState _createAppState({
  _InMemoryCheckInStore? checkInStore,
  _InMemoryListeningProgressService? listeningProgressService,
}) {
  const config = AppConfig(
    bilisubRoot: AppConfig.defaultRoot,
    outputDir: r'D:\BiliSub\output',
    whisperModel: 'large-v3',
    chatModel: 'deepseek-chat',
  );
  final state = AppState(
    config,
    checkInStore: checkInStore ?? _InMemoryCheckInStore(),
    listeningProgressService:
        listeningProgressService ?? _InMemoryListeningProgressService(),
  );
  state.checkInsLoading = false;
  return state;
}

class _FakePracticeAssets implements KaoyanAssetRepository {
  @override
  Future<KaoyanManifest> loadManifest() async => KaoyanManifest(
    schemaVersion: 1,
    generatedAt: DateTime.utc(2026, 12, 1),
    papers: const [
      ExamPaperSummary(
        paperId: 'english1_2024',
        examType: ExamType.english1,
        year: 2024,
        title: '2024 英语一',
        paperAssetPath: 'assets/practice/kaoyan/papers/english1_2024.json',
        sourcePdfRelPath: r'英语一\2024.pdf',
        analysisPdfRelPath: null,
        hasAnalysisPdf: false,
        sourceQuality: 'digital',
        qualityNote: 'ok',
        objectiveCount: 1,
        objectiveMaxScore: 2.0,
        subjectiveMaxScore: 0.0,
        units: [
          UnitSummary(
            unitId: 'reading_1',
            sectionKind: SectionKind.reading,
            title: 'Text 1',
            questionCount: 1,
            maxScore: 2.0,
            isObjective: true,
          ),
        ],
      ),
    ],
  );

  @override
  Future<ExamPaper> loadPaper(String paperAssetPath) async => const ExamPaper(
    schemaVersion: 1,
    paperId: 'english1_2024',
    examType: ExamType.english1,
    year: 2024,
    title: '2024 英语一',
    sourceQuality: 'digital',
    units: [
      PracticeUnit(
        unitId: 'reading_1',
        sectionKind: SectionKind.reading,
        title: 'Text 1',
        directions: 'Read.',
        paragraphs: ['Sample paragraph.'],
        questions: [
          ObjectiveQuestion(
            number: 21,
            stem: 'Q21?',
            options: [
              OptionItem(label: 'A', text: 'Opt A'),
              OptionItem(label: 'B', text: 'Opt B'),
            ],
            correctOption: 'A',
            points: 2.0,
          ),
        ],
      ),
    ],
  );
}

class _FakePracticeAi implements PracticeAiService {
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

class _FakePdfLauncher implements PdfLauncherService {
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

void main() {
  group('听力精听自动打卡（10 分钟门槛）', () {
    test('当日累计满 599 秒不触发，达到 600 秒自动点亮并落盘', () async {
      final store = _InMemoryCheckInStore();
      final state = _createAppState(checkInStore: store);
      addTearDown(state.dispose);
      final day = DateTime(2026, 12, 1, 20, 0);

      await state.saveEpisodeProgress(
        r'D:\BiliSub\output\Series\Ep1',
        const EpisodeProgress(positionMs: 1000, listenedSeconds: 300),
        addListenedSeconds: 300,
        now: day,
      );
      await state.saveEpisodeProgress(
        r'D:\BiliSub\output\Series\Ep2',
        const EpisodeProgress(positionMs: 2000, listenedSeconds: 299),
        addListenedSeconds: 299,
        now: day,
      );

      expect(state.isCheckedIn(day), isFalse);
      expect(store.saveCalls, 0);

      await state.saveEpisodeProgress(
        r'D:\BiliSub\output\Series\Ep2',
        const EpisodeProgress(positionMs: 3000, listenedSeconds: 300),
        addListenedSeconds: 1,
        now: day,
      );

      expect(state.isCheckedIn(day), isTrue);
      expect(state.checkInSourcesFor(day), {CheckInSource.listening});
      expect(store.records[DateTime(2026, 12, 1)], {CheckInSource.listening});
      expect(store.saveCalls, 1);

      // 再次累加精听时长不应重复落盘打卡。
      await state.saveEpisodeProgress(
        r'D:\BiliSub\output\Series\Ep2',
        const EpisodeProgress(positionMs: 5000, listenedSeconds: 360),
        addListenedSeconds: 60,
        now: day,
      );
      expect(store.saveCalls, 1);
    });

    test('初始化时若当日已有 >= 10 分钟精听记录则自动同步打卡', () async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final store = _InMemoryCheckInStore();
      final progressService = _InMemoryListeningProgressService(
        ListeningProgressData(
          dailySeconds: {listeningDayKey(today): autoCheckInListeningSeconds},
        ),
      );
      final state = _createAppState(
        checkInStore: store,
        listeningProgressService: progressService,
      );
      addTearDown(state.dispose);

      await state.init();

      expect(state.isCheckedIn(today), isTrue);
      expect(state.checkInSourcesFor(today), {CheckInSource.listening});
    });
  });

  group('多模块来源合并与手动兜底', () {
    test('先手动补打，再完成其他模块时追加模块来源；已自动打卡后再手动补打不重复写入', () async {
      final store = _InMemoryCheckInStore();
      final state = _createAppState(checkInStore: store);
      addTearDown(state.dispose);
      final day1 = DateTime(2026, 12, 1, 10, 0);
      final day2 = DateTime(2026, 12, 2, 10, 0);

      // Day 1: 先手动，再精听 + 单词
      expect(
        await state.recordCheckIn(CheckInSource.manual, now: day1),
        isTrue,
      );
      expect(state.checkInSourcesFor(day1), {CheckInSource.manual});

      expect(
        await state.recordCheckIn(CheckInSource.listening, now: day1),
        isFalse,
      );
      expect(
        await state.recordCheckIn(CheckInSource.vocabulary, now: day1),
        isFalse,
      );
      expect(state.checkInSourcesFor(day1), {
        CheckInSource.manual,
        CheckInSource.listening,
        CheckInSource.vocabulary,
      });

      // Day 2: 先自动刷题，再手动补打应被忽略
      expect(
        await state.recordCheckIn(CheckInSource.practice, now: day2),
        isTrue,
      );
      final callsAfterAuto = store.saveCalls;
      expect(
        await state.recordCheckIn(CheckInSource.manual, now: day2),
        isFalse,
      );
      expect(state.checkInSourcesFor(day2), {CheckInSource.practice});
      expect(store.saveCalls, callsAfterAuto);
    });

    test('初始化读盘期间触发自动打卡不会覆盖磁盘历史记录', () async {
      final historyDay = DateTime(2026, 11, 30);
      final today = DateTime(2026, 12, 1, 9, 0);
      final store = _InMemoryCheckInStore({
        historyDay: {CheckInSource.listening},
      })..loadGate = Completer<void>();
      final state = AppState(
        const AppConfig(
          bilisubRoot: AppConfig.defaultRoot,
          outputDir: r'D:\BiliSub\output',
          whisperModel: 'large-v3',
          chatModel: 'deepseek-chat',
        ),
        checkInStore: store,
        listeningProgressService: _InMemoryListeningProgressService(),
      );
      addTearDown(state.dispose);

      final initFuture = state.init();
      // 模拟启动读盘尚未完成时，其他模块触发了自动打卡。
      final autoFuture = state.recordCheckIn(CheckInSource.reading, now: today);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(store.saveCalls, 0);

      store.loadGate!.complete();
      await Future.wait([initFuture, autoFuture]);

      expect(state.isCheckedIn(historyDay), isTrue);
      expect(state.isCheckedIn(today), isTrue);
      expect(store.records[historyDay], {CheckInSource.listening});
      expect(store.records[DateTime(2026, 12, 1)], {CheckInSource.reading});
    });

    test('连续两次并发打卡均保存失败时完整回滚到上次已落盘状态', () async {
      final historyDay = DateTime(2026, 11, 30);
      final day1 = DateTime(2026, 12, 1);
      final day2 = DateTime(2026, 12, 2);
      final store = _InMemoryCheckInStore({
        historyDay: {CheckInSource.listening},
      });
      final state = _createAppState(checkInStore: store);
      addTearDown(state.dispose);
      await state.init();

      store.failSaves = true;
      final results = await Future.wait([
        state.recordCheckIn(CheckInSource.reading, now: day1),
        state.recordCheckIn(CheckInSource.practice, now: day2),
      ]);

      expect(results, [false, false]);
      expect(state.isCheckedIn(historyDay), isTrue);
      expect(state.isCheckedIn(day1), isFalse);
      expect(state.isCheckedIn(day2), isFalse);
    });
  });

  group('题目练习自动触发打卡', () {
    test('提交一次题目练习自动触发题目练习打卡', () async {
      final store = _InMemoryCheckInStore();
      final state = _createAppState(checkInStore: store);
      addTearDown(state.dispose);

      final submitUtc = DateTime.utc(2026, 12, 1, 12, 0);
      final practice = PracticeController(
        db: PracticeDatabase(NativeDatabase.memory()),
        assets: _FakePracticeAssets(),
        aiService: _FakePracticeAi(),
        pdfLauncher: _FakePdfLauncher(),
        clock: FixedPracticeClock(submitUtc),
        onAttemptSubmitted: (when) =>
            state.recordCheckIn(CheckInSource.practice, now: when),
      );
      addTearDown(practice.dispose);
      await practice.init();
      await practice.startSingleUnit('english1_2024', 'reading_1');
      await practice.selectObjectiveOption(
        'english1_2024:21',
        'reading_1',
        'A',
      );
      await practice.submitActiveAttempt();

      final localDay = submitUtc.toLocal();
      expect(state.isCheckedIn(localDay), isTrue);
      expect(state.checkInSourcesFor(localDay), {CheckInSource.practice});
    });
  });

  group('StatsCard 自动打卡进度与来源展示', () {
    testWidgets('展示今日与近 7/30 天阅读时长和词数趋势', (tester) async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final readingDb = ReadingDatabase(NativeDatabase.memory());
      final repository = ReadingRepository(readingDb);
      await repository.addReadingActivity(
        date: today.subtract(const Duration(days: 1)),
        activeSeconds: 120,
        wordsRead: 80,
        articlesCompleted: 0,
      );
      await repository.addReadingActivity(
        date: today,
        activeSeconds: 180,
        wordsRead: 100,
        articlesCompleted: 1,
      );
      final reading = ReadingController(db: readingDb);
      addTearDown(readingDb.close);
      addTearDown(reading.dispose);
      await reading.init();
      final state = _createAppState();
      addTearDown(state.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(value: state),
            ChangeNotifierProvider<ReadingController>.value(value: reading),
          ],
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const Scaffold(
              body: SingleChildScrollView(
                child: Padding(padding: EdgeInsets.all(16), child: StatsCard()),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('reading-trend-card')), findsOneWidget);
      expect(find.text('今日 3 分钟 · 100 词'), findsOneWidget);
      expect(find.text('近 7 天 5 分钟 · 180 词'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('reading-trend-30')));
      await tester.pumpAndSettle();
      expect(find.text('近 30 天 5 分钟 · 180 词'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('reading-trend-words')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('reading-trend-chart-words')),
        findsOneWidget,
      );
    });

    testWidgets('未打卡时展示精听进度提示，达标后自动点亮日历并展示来源', (tester) async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final store = _InMemoryCheckInStore();
      final state = _createAppState(checkInStore: store);
      addTearDown(state.dispose);

      // 已有 4 分钟精听，尚未达到 10 分钟门槛。
      await state.saveEpisodeProgress(
        r'D:\BiliSub\output\Podcast\Ep1',
        const EpisodeProgress(positionMs: 1000, listenedSeconds: 240),
        addListenedSeconds: 240,
        now: today,
      );

      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const Scaffold(
              body: SingleChildScrollView(
                child: Padding(padding: EdgeInsets.all(16), child: StatsCard()),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('今日打卡'), findsOneWidget);
      expect(
        find.text('自动打卡：精听 4/10 分钟 · 或完成文本阅读 / 提交 1 次练习'),
        findsOneWidget,
      );

      // 再听 6 分钟，跨过 10 分钟自动打卡线。
      await state.saveEpisodeProgress(
        r'D:\BiliSub\output\Podcast\Ep1',
        const EpisodeProgress(positionMs: 5000, listenedSeconds: 600),
        addListenedSeconds: 360,
        now: today,
      );
      await tester.pumpAndSettle();

      expect(find.text('今日已打卡'), findsOneWidget);
      expect(find.text('今日已打卡 · 来源：听力精听'), findsOneWidget);

      // 同一天再完成阅读和刷题，来源自动累加展示。
      await state.recordCheckIn(CheckInSource.reading, now: today);
      await state.recordCheckIn(CheckInSource.practice, now: today);
      await tester.pumpAndSettle();

      expect(find.text('今日已打卡 · 来源：听力精听、文本阅读、题目练习'), findsOneWidget);

      final month = today.month.toString().padLeft(2, '0');
      final day = today.day.toString().padLeft(2, '0');
      final cellFinder = find.byKey(
        ValueKey('calendar-day-${today.year}-$month-$day'),
      );
      final tooltip = tester.widget<Tooltip>(
        find.ancestor(of: cellFinder, matching: find.byType(Tooltip)).first,
      );
      expect(tooltip.message, contains('已打卡（听力精听、文本阅读、题目练习）'));
    });
  });
}
