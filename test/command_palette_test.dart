import 'dart:io';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/practice/application/practice_controller.dart';
import 'package:bilisub_studio/practice/data/database.dart';
import 'package:bilisub_studio/practice/data/kaoyan_asset_repository.dart';
import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:bilisub_studio/practice/services/pdf_launcher_service.dart';
import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart' as reading_db;
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/presentation/saved_words_view.dart';
import 'package:bilisub_studio/reading/presentation/vocab_flashcard_dialog.dart';
import 'package:bilisub_studio/reading/services/vocab_review_store.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/command_palette_dialog.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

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
  _FakePracticeController(this._fakePapers, PracticeDatabase db)
    : super(
        db: db,
        assets: _StubPracticeAssets(),
        aiService: _StubPracticeAi(),
        pdfLauncher: _StubPdfLauncher(),
      );

  final List<ExamPaperSummary> _fakePapers;
  String? startedPaperId;

  @override
  List<ExamPaperSummary> get papers => _fakePapers;

  @override
  Future<void> startFullPaper(String paperId, {TimerMode? timerMode}) async {
    startedPaperId = paperId;
  }
}

class _FakeAppState extends AppState {
  _FakeAppState(this._fakeEpisodes)
    : super(
        const AppConfig(
          bilisubRoot: AppConfig.defaultRoot,
          outputDir: r'D:\BiliSub\output',
          whisperModel: 'large-v3',
          chatModel: 'deepseek-chat',
        ),
      ) {
    episodes = _fakeEpisodes;
  }

  final List<Episode> _fakeEpisodes;
  AppView? lastView;
  AppThemeStyle? lastThemeStyle;

  @override
  AppThemeStyle get themeStyle => lastThemeStyle ?? AppThemeStyle.classic;

  @override
  Future<void> setThemeStyle(AppThemeStyle style) async {
    lastThemeStyle = style;
  }

  @override
  void openOverview() => lastView = AppView.overview;

  @override
  void openHome() => lastView = AppView.home;

  @override
  void openReading() => lastView = AppView.reading;

  @override
  void openPractice() => lastView = AppView.practice;

  @override
  void openProfile() => lastView = AppView.profile;
}

void main() {
  testWidgets('CommandPaletteDialog filters items and activates selection', (
    tester,
  ) async {
    String? activated;
    final items = [
      CommandPaletteItem(
        id: 'nav:home',
        group: '导航',
        title: '听力工作台',
        icon: Icons.headphones_outlined,
        keywords: 'listening podcast',
        onSelect: () => activated = 'home',
      ),
      CommandPaletteItem(
        id: 'nav:reading',
        group: '导航',
        title: '深度阅读',
        icon: Icons.menu_book_outlined,
        keywords: 'reading article',
        onSelect: () => activated = 'reading',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CommandPaletteDialog(items: items)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '阅读');
    await tester.pumpAndSettle();

    expect(find.text('深度阅读'), findsOneWidget);
    expect(find.text('听力工作台'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(activated, 'reading');
  });

  test('CommandPaletteItem precomputes searchText for matching', () {
    final item = CommandPaletteItem(
      id: 'item:1',
      group: '精听剧集',
      title: 'Deep Focus',
      subtitle: 'BBC Learning',
      icon: Icons.play_circle_outline,
      keywords: 'Episode42',
      onSelect: () {},
    );
    expect(item.searchText, contains('deep focus'));
    expect(item.searchText, contains('bbc learning'));
    expect(item.searchText, contains('episode42'));
    expect(item.matches('BBC episode42'), isTrue);
    expect(item.matches('missing'), isFalse);
  });

  testWidgets('buildCommandPaletteItems indexes beyond 60 episodes and jumps to paper', (
    tester,
  ) async {
    final episodes = List.generate(
      80,
      (i) => Episode(
        dirPath: 'C:/media/ep_$i',
        series: 'Series',
        folder: 'folder_$i',
        sentencesPath: '',
        translatedPath: '',
        audioPath: null,
        updatedAt: DateTime.utc(2026, 12, 1),
      ),
    );
    final papers = List.generate(
      45,
      (i) => ExamPaperSummary(
        paperId: 'paper_$i',
        year: 2020 + (i % 5),
        examType: ExamType.english1,
        title: 'Paper $i',
        paperAssetPath: 'assets/kaoyan/paper_$i.json',
        sourcePdfRelPath: 'paper_$i.pdf',
        hasAnalysisPdf: false,
        sourceQuality: 'high',
        qualityNote: '',
        objectiveCount: 40,
        objectiveMaxScore: 60,
        subjectiveMaxScore: 40,
        units: const [],
      ),
    );
    final practiceDb = PracticeDatabase(NativeDatabase.memory());
    final fakeApp = _FakeAppState(episodes);
    final fakePractice = _FakePracticeController(papers, practiceDb);
    addTearDown(() async {
      fakeApp.dispose();
      fakePractice.dispose();
      await practiceDb.close();
    });

    late List<CommandPaletteItem> builtItems;
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: fakeApp),
          ChangeNotifierProvider<PracticeController>.value(value: fakePractice),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              builtItems = buildCommandPaletteItems(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    // 79th episode (beyond old .take(60) limit) must be indexed
    expect(builtItems.any((i) => i.id == 'episode:C:/media/ep_79'), isTrue);
    // 44th paper (beyond old .take(40) limit) must be indexed and jump directly
    final paperItem = builtItems.firstWhere((i) => i.id == 'paper:paper_44');
    await paperItem.onSelect();
    expect(fakeApp.lastView, AppView.practice);
    expect(fakePractice.startedPaperId, 'paper_44');

    // Quick actions must be present
    final titles = builtItems.map((i) => i.title).toSet();
    expect(
      titles,
      containsAll([
        '导入本地音视频',
        '导入阅读文章',
        '打开生词本',
        '开始生词闪卡',
        '立即全量备份',
        '导出诊断日志',
        '检查更新',
        '切换主题',
      ]),
    );
  });

  testWidgets('CommandPaletteDialog caches filtered results across arrow navigation', (
    tester,
  ) async {
    var matchCalls = 0;
    final items = List.generate(
      10,
      (i) => _CountingCommandPaletteItem(
        id: 'id:$i',
        group: '导航',
        title: '条目 $i',
        icon: Icons.circle_outlined,
        onMatch: () => matchCalls++,
        onSelect: () {},
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CommandPaletteDialog(items: items)),
      ),
    );
    await tester.pumpAndSettle();

    final afterInitial = matchCalls;
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();

    expect(matchCalls, afterInitial);
  });

  testWidgets('CommandPaletteDialog preserves selection and cache on cursor-only move', (
    tester,
  ) async {
    var matchCalls = 0;
    final items = List.generate(
      5,
      (i) => _CountingCommandPaletteItem(
        id: 'id:$i',
        group: '导航',
        title: '条目 $i',
        icon: Icons.circle_outlined,
        onMatch: () => matchCalls++,
        onSelect: () {},
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: CommandPaletteDialog(items: items)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '条目');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pump();

    final textField = tester.widget<TextField>(find.byType(TextField));
    final afterArrow = matchCalls;

    // Simulate a cursor-only movement without changing query text.
    textField.controller!.selection = const TextSelection.collapsed(offset: 1);
    await tester.pump();

    expect(matchCalls, afterArrow);
  });

  testWidgets(
    'reading quick actions close active article and target import/vocab/flashcards',
    (tester) async {
      final readingDb = reading_db.ReadingDatabase(NativeDatabase.memory());
      final reading = ReadingController(db: readingDb);
      final fakeApp = _FakeAppState(const []);
      addTearDown(() async {
        fakeApp.dispose();
        reading.dispose();
        await readingDb.close();
      });

      await reading.init();
      reading.activeArticle = ReadingArticle(
        id: 'art-1',
        title: 'Sample Article',
        content: 'Paragraph one.',
        sourceType: ReadingSourceType.paste,
        createdAt: DateTime.utc(2026, 12, 1),
        updatedAt: DateTime.utc(2026, 12, 1),
      );

      late List<CommandPaletteItem> builtItems;
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(value: fakeApp),
            ChangeNotifierProvider<ReadingController>.value(value: reading),
          ],
          child: MaterialApp(
            home: Builder(
              builder: (context) {
                builtItems = buildCommandPaletteItems(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      final importAction = builtItems.firstWhere(
        (i) => i.id == 'action:import_article',
      );
      await importAction.onSelect();
      expect(fakeApp.lastView, AppView.reading);
      expect(reading.activeArticle, isNull);
      expect(reading.takePendingTabIndex(), 2);

      reading.activeArticle = ReadingArticle(
        id: 'art-2',
        title: 'Another Article',
        content: 'Paragraph two.',
        sourceType: ReadingSourceType.paste,
        createdAt: DateTime.utc(2026, 12, 1),
        updatedAt: DateTime.utc(2026, 12, 1),
      );
      final vocabAction = builtItems.firstWhere(
        (i) => i.id == 'action:open_vocab',
      );
      await vocabAction.onSelect();
      expect(fakeApp.lastView, AppView.reading);
      expect(reading.activeArticle, isNull);
      expect(reading.takePendingTabIndex(), 3);
      expect(reading.takePendingFlashcardReview(), isFalse);

      final flashcardAction = builtItems.firstWhere(
        (i) => i.id == 'action:start_flashcards',
      );
      await flashcardAction.onSelect();
      expect(fakeApp.lastView, AppView.reading);
      expect(reading.takePendingTabIndex(), 3);
      expect(reading.takePendingFlashcardReview(), isTrue);
    },
  );

  testWidgets(
    'SavedWordsView opens VocabFlashcardDialog when flashcard review is requested',
    (tester) async {
      final tempDir = Directory.systemTemp.createTempSync('palette_flashcard_');
      final readingDb = reading_db.ReadingDatabase(NativeDatabase.memory());
      final reading = ReadingController(db: readingDb);
      final reviewStore = VocabReviewStore(baseDir: tempDir.path);
      addTearDown(() async {
        reviewStore.dispose();
        reading.dispose();
        await readingDb.close();
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      });

      await reading.init();
      reading.savedWords = [
        SavedWordEntry(
          word: SavedWordContext(
            id: 'w-1',
            lemma: 'resilient',
            definition: '有韧性的',
            sentence: 'She remained resilient under pressure.',
            paragraphIndex: 0,
            createdAt: DateTime.utc(2026, 12, 1),
          ),
        ),
      ];
      reading.requestFlashcardReview();

      await tester.pumpWidget(
        ChangeNotifierProvider<ReadingController>.value(
          value: reading,
          child: MaterialApp(
            theme: buildAppTheme(AppThemeStyle.classic),
            home: Scaffold(
              body: SavedWordsView(
                onOpenContext: (_, _) {},
                reviewStore: reviewStore,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(VocabFlashcardDialog), findsOneWidget);
      expect(reading.takePendingFlashcardReview(), isFalse);
    },
  );
}

class _CountingCommandPaletteItem extends CommandPaletteItem {
  _CountingCommandPaletteItem({
    required super.id,
    required super.group,
    required super.title,
    required super.icon,
    required super.onSelect,
    required this.onMatch,
  });

  final VoidCallback onMatch;

  @override
  bool matches(String query) {
    onMatch();
    return super.matches(query);
  }
}
