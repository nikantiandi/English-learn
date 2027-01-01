import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/practice/application/practice_controller.dart';
import 'package:bilisub_studio/practice/data/database.dart';
import 'package:bilisub_studio/practice/data/kaoyan_asset_repository.dart';
import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:bilisub_studio/practice/presentation/widgets/practice_passage_pane.dart';
import 'package:bilisub_studio/practice/services/pdf_launcher_service.dart';
import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart' as reading_db;
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/domain/vocab_review.dart';
import 'package:bilisub_studio/reading/presentation/reading_screen.dart';
import 'package:bilisub_studio/reading/presentation/reading_view.dart';
import 'package:bilisub_studio/reading/presentation/vocab_flashcard_dialog.dart';
import 'package:bilisub_studio/reading/presentation/widgets/reader_keyboard_controller.dart';
import 'package:bilisub_studio/reading/presentation/widgets/reader_navigation_controller.dart';
import 'package:bilisub_studio/reading/presentation/widgets/reader_overlay_coordinator.dart';
import 'package:bilisub_studio/reading/presentation/reader_colors.dart';
import 'package:bilisub_studio/reading/services/reading_speech_coordinator.dart';
import 'package:bilisub_studio/reading/services/reading_tts_service.dart';
import 'package:bilisub_studio/reading/application/reading_tts_controller.dart';
import 'package:bilisub_studio/screens/overview_view.dart';
import 'package:bilisub_studio/screens/study_screen.dart';
import 'package:bilisub_studio/services/file_drop_service.dart';
import 'package:bilisub_studio/services/listening_progress_service.dart';
import 'package:bilisub_studio/services/pronunciation_service.dart';
import 'package:bilisub_studio/services/word_lookup_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/command_palette_dialog.dart';
import 'package:bilisub_studio/widgets/composer.dart';
import 'package:bilisub_studio/widgets/learning_usage_stats_panel.dart';
import 'package:bilisub_studio/widgets/sidebar.dart';
import 'package:drift/native.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

AppState _makeAppState({List<Episode> episodes = const []}) {
  const config = AppConfig(
    bilisubRoot: r'D:\__nonexistent_bilisub_for_test__',
    outputDir: r'D:\__nonexistent_bilisub_for_test__\output',
    whisperModel: 'large-v3',
    chatModel: 'deepseek-chat',
  );
  final state = AppState(config);
  state.episodes = episodes;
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
  state.libraryLoading = false;
  state.checkInsLoading = false;
  return state;
}

class _StubPronunciationService implements PronunciationService {
  final List<String> spoken = <String>[];
  int stopCount = 0;

  @override
  Future<void> speak(String text) async {
    spoken.add(text);
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  void dispose() {}
}

class _StubTtsService implements ReadingTtsService {
  @override
  Future<ReadingTtsPlaybackResult> speak(
    String text, {
    required double rate,
  }) async => ReadingTtsPlaybackResult.completed;

  @override
  Future<void> stop() async {}

  @override
  void dispose() {}
}

class _StubPracticeAssets implements KaoyanAssetRepository {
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

class _StubPracticeAi implements PracticeAiService {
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

class _StubPdfLauncher implements PdfLauncherService {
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

class _FakePracticeController extends PracticeController {
  _FakePracticeController(PracticeDatabase db)
    : super(
        db: db,
        assets: _StubPracticeAssets(),
        aiService: _StubPracticeAi(),
        pdfLauncher: _StubPdfLauncher(),
      );

  List<ExamPaperSummary> fakePapers = const [];
  String? startedPaperId;

  @override
  List<ExamPaperSummary> get papers => fakePapers;

  @override
  Future<void> startFullPaper(String paperId, {TimerMode? timerMode}) async {
    startedPaperId = paperId;
  }
}

ExamPaperSummary _samplePaperSummary(String id, {String title = '2024 英语一'}) {
  return ExamPaperSummary(
    paperId: id,
    examType: ExamType.english1,
    year: 2024,
    title: title,
    paperAssetPath: 'assets/kaoyan/$id.json',
    sourcePdfRelPath: '$id.pdf',
    hasAnalysisPdf: false,
    sourceQuality: 'high',
    qualityNote: '',
    objectiveCount: 40,
    objectiveMaxScore: 60,
    subjectiveMaxScore: 40,
    units: const [],
  );
}

void main() {
  test('FileDropService.onBatchDropped emits unified mixed batch', () async {
    final service = FileDropService.instance;
    final batches = <FileDropBatch>[];
    final sub = service.onBatchDropped.listen(batches.add);
    addTearDown(sub.cancel);

    service.injectDroppedFiles([
      r'C:\media\talk.mp3',
      r'C:\docs\essay.pdf',
      r'C:\other\archive.zip',
    ]);
    await pumpEventQueue();

    expect(batches, hasLength(1));
    expect(batches.single.isMixed, isTrue);
    expect(batches.single.mediaPaths, [r'C:\media\talk.mp3']);
    expect(batches.single.documentPaths, [r'C:\docs\essay.pdf']);
  });

  testWidgets('Composer clears single-file chip after generation is confirmed', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _makeAppState();
    addTearDown(state.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Center(
              child: ComposerArea(
                onPickLocalFile: () async => XFile(r'D:\Videos\clip_once.mp4'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('composer-pick-file-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('composer-local-file-chip')), findsOneWidget);

    await tester.tap(find.text('开始生成'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('generation-options-confirm')));
    await tester.pumpAndSettle();

    // Return task to idle so composer is visible again; chip must be cleared.
    state.phase = TaskPhase.idle;
    state.notifyListeners();
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('composer-local-file-chip')), findsNothing);
  });

  testWidgets('ReaderKeyboardController ignores j/k while any TextField is focused', (
    tester,
  ) async {
    final readingDb = reading_db.ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(db: readingDb);
    final pronunciation = _StubPronunciationService();
    final tts = ReadingTtsController(
      paragraphs: const ['Para 0', 'Para 1'],
      service: _StubTtsService(),
    );
    final speech = ReadingSpeechCoordinator(
      pronunciationService: pronunciation,
      ttsController: tts,
    );
    final lookup = WordLookupService();
    final overlay = ReaderOverlayCoordinator(
      controller: reading,
      lookupService: lookup,
      speechCoordinator: speech,
      articleId: 'a1',
      colors: () => ReaderColors.fromTheme(ReadingPageTheme.paper, AppColors.current),
    );
    final scrolledTo = <int>[];
    final nav = ReaderNavigationController(
      paragraphs: const ['Para 0', 'Para 1'],
      scrollToParagraph: scrolledTo.add,
      closeLookup: overlay.closeLookup,
      requestReaderFocus: () {},
    );
    final keyboardController = ReaderKeyboardController(
      navigation: nav,
      overlayCoordinator: overlay,
      currentParagraphIndex: () => 0,
      scrollToParagraph: scrolledTo.add,
      changeFontSize: (_) {},
    );
    final outerFocus = FocusNode();
    final qaFocus = FocusNode();
    addTearDown(() async {
      outerFocus.dispose();
      qaFocus.dispose();
      nav.dispose();
      overlay.dispose();
      lookup.dispose();
      tts.dispose();
      reading.dispose();
      await readingDb.close();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Focus(
            focusNode: outerFocus,
            onKeyEvent: keyboardController.handle,
            child: TextField(focusNode: qaFocus),
          ),
        ),
      ),
    );

    // Focused inside TextField -> j/k must NOT scroll article
    qaFocus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.pump();
    expect(scrolledTo, isEmpty);

    // Focused outside TextField -> j scrolls to paragraph 1
    outerFocus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.pump();
    expect(scrolledTo, [1]);
  });

  testWidgets(
    'VocabFlashcardDialog refocuses dialog after button click and guards rapid 2 presses',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final pronunciation = _StubPronunciationService();
      final reviewCalls = <String>[];
      Completer<VocabReviewState>? pendingReview;

      final words = [
        SavedWordEntry(
          word: SavedWordContext(
            id: 'w-1',
            lemma: 'candid',
            definition: '坦率的',
            sentence: 'He gave a candid reply.',
            paragraphIndex: 0,
            createdAt: DateTime.utc(2026, 12, 1),
          ),
        ),
        SavedWordEntry(
          word: SavedWordContext(
            id: 'w-2',
            lemma: 'lucid',
            definition: '清晰的',
            sentence: 'A lucid explanation.',
            paragraphIndex: 0,
            createdAt: DateTime.utc(2026, 12, 1),
          ),
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: VocabFlashcardDialog(
              words: words,
              initialReviewStates: const {},
              pronunciation: pronunciation,
              onRecordReview: (wordId, {required bool mastered}) {
                reviewCalls.add('$wordId:$mastered');
                pendingReview = Completer<VocabReviewState>();
                return pendingReview!.future;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Click "朗读 (R)", then press Space -> must flip card, NOT re-trigger speak
      await tester.tap(find.text('朗读 (R)'));
      await tester.pump();
      expect(pronunciation.spoken, ['candid']);

      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(pronunciation.spoken, ['candid']);
      expect(find.text('坦率的'), findsOneWidget);

      // Press 2 rapidly while review is still in-flight -> only ONE review call
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      await tester.pump();
      expect(reviewCalls, ['w-1:true']);

      pendingReview!.complete(
        VocabReviewState(
          wordId: 'w-1',
          repetitions: 1,
          intervalDays: 1,
          easeFactor: 2.5,
          nextReviewAt: DateTime.utc(2026, 12, 2).toIso8601String(),
          lastReviewedAt: DateTime.utc(2026, 12, 1).toIso8601String(),
          reviewCount: 1,
        ),
      );
      await tester.pumpAndSettle();

      // Must advance to w-2 (not skip past w-2)
      expect(find.text('lucid'), findsOneWidget);
    },
  );

  testWidgets(
    'CommandPaletteDialog ignores Enter during IME composing and confirms paper switch',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var activated = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: CommandPaletteDialog(
              items: [
                CommandPaletteItem(
                  id: 'x',
                  group: '导航',
                  title: '总览',
                  icon: Icons.dashboard_outlined,
                  onSelect: () => activated = true,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final textField = tester.widget<TextField>(find.byType(TextField));
      textField.controller!.value = const TextEditingValue(
        text: 'zl',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange(start: 0, end: 2),
      );
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(activated, isFalse);

      // Clear composing -> Enter activates item
      textField.controller!.value = const TextEditingValue(
        text: '总览',
        selection: TextSelection.collapsed(offset: 2),
        composing: TextRange.empty,
      );
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(activated, isTrue);

      // Confirm dialog when switching papers with an active unsubmitted session
      final practiceDb = PracticeDatabase(NativeDatabase.memory());
      final fakePractice = _FakePracticeController(practiceDb)
        ..fakePapers = [
          _samplePaperSummary('p1', title: '2024 英语一'),
          _samplePaperSummary('p2', title: '2023 英语一'),
        ];
      final dummyPaper = ExamPaper(
        schemaVersion: 1,
        paperId: 'p1',
        examType: ExamType.english1,
        year: 2024,
        title: '2024 英语一',
        sourceQuality: 'high',
        units: const [
          PracticeUnit(
            unitId: 'u1',
            sectionKind: SectionKind.reading,
            title: 'Text 1',
            directions: '',
            paragraphs: ['Sample'],
          ),
        ],
      );
      fakePractice.activeSession = ActivePracticeSession(
        attempt: PracticeAttempt(
          id: 1,
          mode: AttemptMode.fullPaper,
          paperId: 'p1',
          status: AttemptStatus.inProgress,
          timerMode: TimerMode.stopwatch,
          elapsedSeconds: 30,
          objectiveMaxScore: 60,
          subjectiveMaxScore: 40,
          totalObjectiveCount: 40,
          correctObjectiveCount: 0,
          startedAtUtc: DateTime.utc(2026, 12, 1),
          updatedAtUtc: DateTime.utc(2026, 12, 1),
        ),
        slices: [
          SessionUnitSlice(
            summary: fakePractice.fakePapers.first,
            paper: dummyPaper,
            unit: dummyPaper.units.first,
          ),
        ],
        answers: {},
        elapsedSeconds: 30,
        lookupEnabled: false,
      );
      final appState = _makeAppState();
      addTearDown(() async {
        appState.dispose();
        fakePractice.dispose();
        await practiceDb.close();
      });

      late List<CommandPaletteItem> items;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(value: appState),
            ChangeNotifierProvider<PracticeController>.value(
              value: fakePractice,
            ),
          ],
          child: MaterialApp(
            theme: buildAppTheme(),
            home: Builder(
              builder: (context) {
                items = buildCommandPaletteItems(context);
                return const Scaffold(body: SizedBox.shrink());
              },
            ),
          ),
        ),
      );

      final p2Item = items.firstWhere((i) => i.id == 'paper:p2');
      unawaited(Future.sync(p2Item.onSelect));
      await tester.pumpAndSettle();

      expect(find.text('切换真题练习？'), findsOneWidget);
      expect(fakePractice.startedPaperId, isNull);

      await tester.tap(find.text('切换练习'));
      await tester.pumpAndSettle();
      expect(fakePractice.startedPaperId, 'p2');
    },
  );

  testWidgets('Sidebar renders visible command palette button in expanded & collapsed modes', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final appState = _makeAppState();
    addTearDown(appState.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: appState,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(body: Row(children: [Sidebar()])),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('sidebar-command-palette-button')),
      findsOneWidget,
    );

    appState.preferences = appState.preferences.copyWith(
      sidebarCollapsed: true,
    );
    appState.notifyListeners();
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('sidebar-command-palette-button')),
      findsOneWidget,
    );
  });

  testWidgets('ReadingView preserves ReadingScreen state when active toggles false and back', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final readingDb = reading_db.ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(db: readingDb);
    final appState = _makeAppState();
    addTearDown(() async {
      appState.dispose();
      reading.dispose();
      await readingDb.close();
    });

    await reading.init();
    reading.activeArticle = ReadingArticle(
      id: 'keep-alive-art',
      title: 'Persistent Reader',
      content: 'First paragraph here.\n\nSecond paragraph here.',
      sourceType: ReadingSourceType.paste,
      createdAt: DateTime.utc(2026, 12, 1),
      updatedAt: DateTime.utc(2026, 12, 1),
    );

    Widget buildHost(bool active) => MultiProvider(
      providers: [
        ChangeNotifierProvider<AppState>.value(value: appState),
        ChangeNotifierProvider<ReadingController>.value(value: reading),
      ],
      child: MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(body: ReadingView(active: active)),
      ),
    );

    await tester.pumpWidget(buildHost(true));
    await tester.pumpAndSettle();
    final stateBefore = tester.state(find.byType(ReadingScreen));

    await tester.pumpWidget(buildHost(false));
    await tester.pumpAndSettle();
    expect(find.byType(ReadingScreen), findsOneWidget);

    await tester.pumpWidget(buildHost(true));
    await tester.pumpAndSettle();
    final stateAfter = tester.state(find.byType(ReadingScreen));
    expect(identical(stateBefore, stateAfter), isTrue);
  });

  testWidgets(
    'Overview counts only active wrong entries, opens wrong-book tab, and closes article on Notebook pill',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final readingDb = reading_db.ReadingDatabase(NativeDatabase.memory());
      final reading = ReadingController(db: readingDb);
      final practiceDb = PracticeDatabase(NativeDatabase.memory());
      final practice = _FakePracticeController(practiceDb);
      final appState = _makeAppState();
      addTearDown(() async {
        appState.dispose();
        reading.dispose();
        practice.dispose();
        await readingDb.close();
        await practiceDb.close();
      });

      await reading.init();
      reading.activeArticle = ReadingArticle(
        id: 'open-art',
        title: 'Open Article',
        content: 'Body text',
        sourceType: ReadingSourceType.paste,
        createdAt: DateTime.utc(2026, 12, 1),
        updatedAt: DateTime.utc(2026, 12, 1),
      );
      practice.wrongEntries = [
        WrongBookEntry(
          questionKey: 'p1:1',
          paperId: 'p1',
          unitId: 'u1',
          examType: ExamType.english1,
          year: 2024,
          sectionKind: SectionKind.reading,
          questionNumber: 1,
          wrongCount: 2,
          lastWrongAnswer: 'A',
          lastWrongAtUtc: DateTime.utc(2026, 12, 1),
          status: WrongEntryStatus.active,
          userNote: '',
        ),
        WrongBookEntry(
          questionKey: 'p1:2',
          paperId: 'p1',
          unitId: 'u1',
          examType: ExamType.english1,
          year: 2024,
          sectionKind: SectionKind.reading,
          questionNumber: 2,
          wrongCount: 1,
          lastWrongAnswer: 'B',
          lastWrongAtUtc: DateTime.utc(2026, 12, 1),
          status: WrongEntryStatus.mastered,
          masteredAtUtc: DateTime.utc(2026, 12, 2),
          userNote: '',
        ),
      ];

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(value: appState),
            ChangeNotifierProvider<ReadingController>.value(value: reading),
            ChangeNotifierProvider<PracticeController>.value(value: practice),
          ],
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const Scaffold(body: OverviewView()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Only 1 active wrong entry (mastered entry excluded)
      expect(find.text('待巩固 1 道错题'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('overview-continue-practice')));
      await tester.pump();
      expect(appState.view, AppView.practice);
      expect(practice.takePendingTabIndex(), 2);

      // Tapping Notebook pill closes activeArticle and targets tab 3
      await tester.tap(find.byKey(const ValueKey('overview-open-notebook')));
      await tester.pump();
      expect(appState.view, AppView.reading);
      expect(reading.activeArticle, isNull);
      expect(reading.takePendingTabIndex(), 3);
    },
  );

  testWidgets('LearningUsageStatsPanel includes practice time in all-study-time', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final practiceDb = PracticeDatabase(NativeDatabase.memory());
    final practice = _FakePracticeController(practiceDb);
    final now = DateTime.now();
    practice.attemptHistory = [
      PracticeAttempt(
        id: 2,
        mode: AttemptMode.singleUnit,
        paperId: 'p1',
        unitId: 'u1',
        status: AttemptStatus.submitted,
        timerMode: TimerMode.stopwatch,
        elapsedSeconds: 600, // 10 minutes
        objectiveMaxScore: 10,
        subjectiveMaxScore: 0,
        totalObjectiveCount: 5,
        correctObjectiveCount: 4,
        startedAtUtc: now.toUtc(),
        updatedAtUtc: now.toUtc(),
        submittedAtUtc: now.toUtc(),
      ),
    ];
    addTearDown(() async {
      practice.dispose();
      await practiceDb.close();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: LearningUsageStatsPanel(
              episodes: const [],
              listening: const ListeningProgressData(),
              checkInRecords: const {},
              practice: practice,
              onOpenListening: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('练习 10'), findsOneWidget);
    expect(find.text('10'), findsWidgets);
  });

  testWidgets('StudyScreen handles same-episode pending sentence jump', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final dir = Directory.systemTemp.createTempSync('study_same_ep_jump_');
    addTearDown(() {
      if (dir.existsSync()) dir.deleteSync(recursive: true);
    });
    final sentencesFile = File(p.join(dir.path, 'sentences.json'));
    sentencesFile.writeAsStringSync(
      jsonEncode([
        {'start': 0.0, 'end': 2.0, 'text': 'Sentence zero.'},
        {'start': 2.5, 'end': 5.0, 'text': 'Sentence one.'},
        {'start': 5.5, 'end': 8.0, 'text': 'Sentence two.'},
      ]),
    );
    final ep = Episode(
      dirPath: dir.path,
      series: 'TestSeries',
      folder: 'Ep1',
      sentencesPath: sentencesFile.path,
      translatedPath: '',
      audioPath: null,
      updatedAt: DateTime.utc(2026, 12, 1),
    );
    await tester.runAsync(() => ep.loadSentences());
    final appState = _makeAppState(episodes: [ep]);
    appState.openEpisode(ep);
    addTearDown(appState.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: appState,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(body: StudyScreen(episode: ep)),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    // Jump to sentence 2 inside the SAME episode
    appState.openEpisode(ep, sentenceIndex: 2);
    await tester.pump(const Duration(milliseconds: 200));

    // Pending jump must have been consumed by StudyScreen
    expect(appState.takePendingStudySentenceIndex(ep.dirPath), isNull);
  });

  testWidgets('PracticePassagePane word lookup dismisses on Escape', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final summary = _samplePaperSummary('p1');
    const unit = PracticeUnit(
      unitId: 'u1',
      sectionKind: SectionKind.reading,
      title: 'Text 1',
      directions: '',
      paragraphs: ['Resilient learners improve daily.'],
    );
    final paper = ExamPaper(
      schemaVersion: 1,
      paperId: 'p1',
      examType: ExamType.english1,
      year: 2024,
      title: '2024 英语一',
      sourceQuality: 'high',
      units: const [unit],
    );
    final lookup = WordLookupService(
      localLookupSync: (candidates) => const LocalWordEntry(
        id: 'lw-1',
        lemma: 'resilient',
        definition: '有韧性的',
      ),
    );
    addTearDown(lookup.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: PracticePassagePane(
            slice: SessionUnitSlice(summary: summary, paper: paper, unit: unit),
            answers: const {},
            activeQuestionKey: null,
            fontSize: 16,
            lookupEnabled: true,
            isSubmitted: false,
            wordLookupService: lookup,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap near the word "Resilient"
    final textFinder = find.byWidgetPredicate(
      (w) => w is RichText && w.text.toPlainText().contains('Resilient'),
    );
    final topLeft = tester.getTopLeft(textFinder);
    await tester.tapAt(topLeft + const Offset(20, 12));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('practice-word-popover')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('practice-word-popover')), findsNothing);
  });
}
