import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/practice/application/practice_controller.dart';
import 'package:bilisub_studio/practice/data/database.dart';
import 'package:bilisub_studio/practice/data/kaoyan_asset_repository.dart';
import 'package:bilisub_studio/practice/data/practice_repository.dart';
import 'package:bilisub_studio/practice/domain/clock.dart';
import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:bilisub_studio/practice/presentation/practice_review_view.dart';
import 'package:bilisub_studio/practice/presentation/practice_view.dart';
import 'package:bilisub_studio/practice/presentation/widgets/practice_passage_pane.dart';
import 'package:bilisub_studio/practice/services/pdf_launcher_service.dart';
import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart' as reading_db;
import 'package:bilisub_studio/reading/domain/models.dart'
    show ReadingSourceType;
import 'package:bilisub_studio/services/word_lookup_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/study_word_popover.dart';
import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _TestAssets implements KaoyanAssetRepository {
  final KaoyanManifest manifest = KaoyanManifest(
    schemaVersion: 1,
    generatedAt: DateTime.utc(2026, 12, 1),
    papers: const [
      ExamPaperSummary(
        paperId: 'english1_2026',
        examType: ExamType.english1,
        year: 2026,
        title: '2026 年考研英语一',
        paperAssetPath: 'assets/practice/kaoyan/papers/english1_2026.json',
        sourcePdfRelPath: r'英语一\2026年考研英语一真题.pdf',
        analysisPdfRelPath: null,
        hasAnalysisPdf: false,
        sourceQuality: 'digital',
        qualityNote: '原生电子排版',
        objectiveCount: 2,
        objectiveMaxScore: 2.5,
        subjectiveMaxScore: 10.0,
        units: [
          UnitSummary(
            unitId: 'cloze',
            sectionKind: SectionKind.cloze,
            title: 'Section I Use of English',
            questionCount: 1,
            maxScore: 0.5,
            isObjective: true,
          ),
          UnitSummary(
            unitId: 'reading_1',
            sectionKind: SectionKind.reading,
            title: 'Text 1',
            questionCount: 1,
            maxScore: 2.0,
            isObjective: true,
          ),
          UnitSummary(
            unitId: 'writing_a',
            sectionKind: SectionKind.writingA,
            title: 'Writing Part A',
            questionCount: 1,
            maxScore: 10.0,
            isObjective: false,
          ),
        ],
      ),
    ],
  );

  final ExamPaper paper = const ExamPaper(
    schemaVersion: 1,
    paperId: 'english1_2026',
    examType: ExamType.english1,
    year: 2026,
    title: '2026 年考研英语一',
    sourceQuality: 'digital',
    units: [
      PracticeUnit(
        unitId: 'cloze',
        sectionKind: SectionKind.cloze,
        title: 'Section I Use of English',
        directions: 'Choose the best word.',
        paragraphs: ['This is a cloze [[1]] test sentence.'],
        questions: [
          ObjectiveQuestion(
            number: 1,
            stem: '',
            options: [
              OptionItem(label: 'A', text: 'simple'),
              OptionItem(label: 'B', text: 'hard'),
            ],
            correctOption: 'A',
            points: 0.5,
          ),
        ],
      ),
      PracticeUnit(
        unitId: 'reading_1',
        sectionKind: SectionKind.reading,
        title: 'Text 1',
        directions: 'Read and answer.',
        paragraphs: [
          'Reading paragraph text for testing lookup and selection.',
        ],
        questions: [
          ObjectiveQuestion(
            number: 21,
            stem: 'What is this test for?',
            options: [
              OptionItem(label: 'A', text: 'Verifying UI'),
              OptionItem(label: 'B', text: 'Nothing'),
            ],
            correctOption: 'A',
            points: 2.0,
          ),
        ],
      ),
      PracticeUnit(
        unitId: 'writing_a',
        sectionKind: SectionKind.writingA,
        title: 'Writing Part A',
        directions: 'Write an email.',
        paragraphs: ['51. Write a short reply.'],
        subjectiveItems: [
          SubjectiveItem(
            number: 51,
            promptText: 'Write a short reply.',
            wordTargetMin: 90,
            wordTargetMax: 120,
            maxScore: 10.0,
          ),
        ],
      ),
    ],
  );

  @override
  Future<KaoyanManifest> loadManifest() async => manifest;

  @override
  Future<ExamPaper> loadPaper(String paperAssetPath) async => paper;
}

class _TestAi implements PracticeAiService {
  @override
  Future<String> activeModelName() async => 'test-model';

  @override
  Future<PracticeAiResponse> explainObjective(
    ObjectiveExplainRequest request, {
    void Function(String partial)? onPartial,
  }) async {
    onPartial?.call('测试解析：');
    return const PracticeAiResponse(
      modelName: 'test-model',
      contentMarkdown: '测试解析：A 为正确答案。',
    );
  }

  @override
  Future<PracticeAiResponse> gradeSubjective(
    SubjectiveGradeRequest request,
  ) async {
    return const PracticeAiResponse(
      modelName: 'test-model',
      contentMarkdown: '作文结构清晰。',
      suggestedScore: 8.5,
    );
  }

  @override
  void dispose() {}
}

class _TestPdf implements PdfLauncherService {
  @override
  bool existsPdf({
    required String sourceRootDir,
    required String relativePath,
  }) => true;

  @override
  Future<PdfLaunchResult> openPdf({
    required String sourceRootDir,
    required String relativePath,
  }) async => const PdfLaunchResult(opened: true);
}

void main() {
  Future<PracticeController> makeController() async {
    final db = PracticeDatabase(NativeDatabase.memory());
    final controller = PracticeController(
      db: db,
      repository: PracticeRepository(db),
      assets: _TestAssets(),
      aiService: _TestAi(),
      pdfLauncher: _TestPdf(),
      clock: FixedPracticeClock(DateTime.utc(2026, 12, 1, 10, 0)),
    );
    await controller.init();
    return controller;
  }

  Widget wrap(
    PracticeController controller, {
    ReadingController? reading,
    AppState? app,
  }) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<PracticeController>.value(value: controller),
        if (reading != null)
          ChangeNotifierProvider<ReadingController>.value(value: reading),
        if (app != null) ChangeNotifierProvider<AppState>.value(value: app),
      ],
      child: MaterialApp(
        theme: buildAppTheme(),
        home: const Scaffold(body: PracticeView()),
      ),
    );
  }

  testWidgets(
    'renders all 4 workspace tabs cleanly at 1024x680 without overflow',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 680));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = await makeController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(wrap(controller));
      await tester.pumpAndSettle();

      expect(find.text('题目练习 · 考研真题'), findsOneWidget);
      expect(find.text('2026 年考研英语一真题'), findsOneWidget);
      expect(find.text('原卷 PDF'), findsNothing);

      await tester.tap(find.text('专项'));
      await tester.pumpAndSettle();
      expect(find.text('2026 英语一 · Text 1'), findsOneWidget);

      await tester.tap(find.text('错题本'));
      await tester.pumpAndSettle();
      expect(find.text('当前筛选下暂无错题'), findsOneWidget);

      await tester.tap(find.text('记录'));
      await tester.pumpAndSettle();
      expect(find.text('各题型历史客观题正确率'), findsOneWidget);
    },
  );

  testWidgets(
    'completes session, cloze selection, submission, review, and AI explanation at 1280x800',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = await makeController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(wrap(controller));
      await tester.pumpAndSettle();

      await tester.tap(find.text('开始模考'));
      await tester.pumpAndSettle();

      // Cloze blank [1] and option B (wrong)
      expect(find.text('[1]'), findsOneWidget);
      await tester.tap(find.text('hard'));
      await tester.pumpAndSettle();
      expect(find.text('[1] hard'), findsOneWidget);

      // Switch to Writing A and type text
      await tester.tap(find.text('小作文'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Dear Paul, hello there.');
      await tester.pumpAndSettle();
      expect(find.textContaining('已输入 4 词'), findsOneWidget);

      // Submit
      await tester.tap(find.text('交卷'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认交卷'));
      await tester.pumpAndSettle();

      // Now in ReviewView
      expect(find.textContaining('复盘 · 2026 英语一'), findsOneWidget);
      expect(find.text('逐年解析 PDF'), findsOneWidget);

      // Switch to Cloze in review and trigger AI 讲题
      await tester.tap(find.text('Section I Use of English'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('AI 讲题'));
      await tester.pumpAndSettle();
      expect(find.textContaining('测试解析：A 为正确答案'), findsOneWidget);
    },
  );

  testWidgets('真题复盘可转入文本阅读并记录来源', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final controller = await makeController();
    addTearDown(controller.dispose);
    final readingDb = reading_db.ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(db: readingDb);
    addTearDown(readingDb.close);
    addTearDown(reading.dispose);
    await reading.init();
    final app = AppState(
      const AppConfig(
        bilisubRoot: r'D:\BiliSub',
        outputDir: '.',
        whisperModel: 'large-v3',
        chatModel: 'deepseek-chat',
      ),
    )..view = AppView.practice;
    addTearDown(app.dispose);

    await tester.pumpWidget(wrap(controller, reading: reading, app: app));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始模考'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('交卷'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('确认交卷'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('practice-import-reading')));
    await tester.pumpAndSettle();

    expect(app.view, AppView.reading);
    expect(reading.activeArticle?.sourceType, ReadingSourceType.practice);
    expect(reading.activeArticle?.sourceName, 'practice:english1_2026:cloze');
    expect(reading.activeArticle?.content, contains('cloze'));
    expect(reading.articles, hasLength(1));
  });

  testWidgets(
    'cloze passage supports word lookup tap while preserving blank chip tap',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final lookupService =
          WordLookupService(
            localLookup: (_) async => null,
            disableNetwork: true,
          )..putCache(
            const WordLookupResult(
              query: 'sentence',
              lemma: 'sentence',
              definition: 'n. 句子',
              source: WordLookupSource.onlineDictionary,
            ),
          );

      int? tappedBlank;
      final assets = _TestAssets();
      final slice = SessionUnitSlice(
        summary: assets.manifest.papers.first,
        paper: assets.paper,
        unit: assets.paper.units.first,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: SizedBox(
              width: 600,
              height: 700,
              child: PracticePassagePane(
                slice: slice,
                answers: const {},
                activeQuestionKey: 'obj:1',
                fontSize: 15,
                lookupEnabled: true,
                isSubmitted: false,
                wordLookupService: lookupService,
                onTapBlank: (number) => tappedBlank = number,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final richTextFinder = find.byWidgetPredicate(
        (w) => w is RichText && w.text.toPlainText().contains('sentence'),
      );
      expect(richTextFinder, findsOneWidget);
      final renderParagraph = tester.renderObject<RenderParagraph>(
        richTextFinder,
      );
      final plainText = renderParagraph.text.toPlainText();
      final start = plainText.indexOf('sentence');
      final boxes = renderParagraph.getBoxesForSelection(
        TextSelection(
          baseOffset: start,
          extentOffset: start + 'sentence'.length,
        ),
      );
      expect(boxes, isNotEmpty);

      await tester.tapAt(
        renderParagraph.localToGlobal(boxes.first.toRect().center),
      );
      await tester.pumpAndSettle();

      expect(find.byType(StudyWordPopover), findsOneWidget);
      final popoverRect = tester.getRect(find.byType(StudyWordPopover));
      final closeRect = tester.getRect(
        find.byKey(const ValueKey('study-word-close')),
      );
      expect(popoverRect.right - closeRect.right, lessThanOrEqualTo(16));
      expect(find.text('句子'), findsOneWidget);

      await tester.tap(find.text('[1]'));
      await tester.pumpAndSettle();
      expect(tappedBlank, 1);
    },
  );

  testWidgets('Part B 键盘支持 E/F/G 选答案且 F 优先选 F、M 标星不冲突', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final partBPaper = const ExamPaper(
      schemaVersion: 1,
      paperId: 'english1_partb',
      examType: ExamType.english1,
      year: 2026,
      title: '2026 英语一 Part B',
      sourceQuality: 'digital',
      units: [
        PracticeUnit(
          unitId: 'part_b',
          sectionKind: SectionKind.partB,
          title: 'Part B',
          directions: 'Choose from A-G.',
          paragraphs: ['Intro paragraph [[41]] end.'],
          partBSubtype: PartBSubtype.gapFilling,
          optionPool: [
            OptionItem(label: 'A', text: 'Opt A'),
            OptionItem(label: 'B', text: 'Opt B'),
            OptionItem(label: 'C', text: 'Opt C'),
            OptionItem(label: 'D', text: 'Opt D'),
            OptionItem(label: 'E', text: 'Opt E'),
            OptionItem(label: 'F', text: 'Opt F'),
            OptionItem(label: 'G', text: 'Opt G'),
          ],
          questions: [
            ObjectiveQuestion(
              number: 41,
              stem: 'Blank 41',
              options: [],
              correctOption: 'F',
              points: 2.0,
            ),
          ],
        ),
      ],
    );

    final db = PracticeDatabase(NativeDatabase.memory());
    final controller = PracticeController(
      db: db,
      repository: PracticeRepository(db),
      assets: _SinglePaperAssets(partBPaper),
      aiService: _TestAi(),
      pdfLauncher: _TestPdf(),
      clock: FixedPracticeClock(DateTime.utc(2026, 12, 1, 10, 0)),
    );
    addTearDown(controller.dispose);
    await controller.init();
    await controller.startSingleUnit('english1_partb', 'part_b');

    await tester.pumpWidget(wrap(controller));
    await tester.pumpAndSettle();

    // 按 F 应选择选项 F，而不是触发标星
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.pumpAndSettle();
    expect(
      controller.activeSession!.answers['english1_partb:41']?.answerText,
      'F',
    );
    expect(
      controller.activeSession!.answers['english1_partb:41']?.isFlagged,
      isFalse,
    );

    // 按 G 应选择选项 G
    await tester.sendKeyEvent(LogicalKeyboardKey.keyG);
    await tester.pumpAndSettle();
    expect(
      controller.activeSession!.answers['english1_partb:41']?.answerText,
      'G',
    );

    // 按 M 应触发标星
    await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
    await tester.pumpAndSettle();
    expect(
      controller.activeSession!.answers['english1_partb:41']?.isFlagged,
      isTrue,
    );
  });

  test('buildPracticeReadingContent 正确导出排序、小标题、完形与七选五正文', () {
    const ordering = PracticeUnit(
      unitId: 'part_b',
      sectionKind: SectionKind.partB,
      partBSubtype: PartBSubtype.paragraphOrdering,
      title: 'Part B',
      directions: 'Order paragraphs.',
      paragraphs: ['已固定基准段落：A、E'],
      optionPool: [
        OptionItem(label: 'A', text: 'First English paragraph.'),
        OptionItem(label: 'B', text: 'Second English paragraph.'),
      ],
    );
    final orderingText = buildPracticeReadingContent(ordering);
    expect(orderingText, contains('[A] First English paragraph.'));
    expect(orderingText, contains('[B] Second English paragraph.'));
    expect(orderingText, isNot(contains('已固定基准段落')));

    const headings = PracticeUnit(
      unitId: 'part_b',
      sectionKind: SectionKind.partB,
      partBSubtype: PartBSubtype.headingMatching,
      title: 'Part B',
      directions: 'Match headings.',
      paragraphs: ['Short intro paragraph.'],
      optionPool: [OptionItem(label: 'A', text: 'Focus on sleep')],
      questions: [
        ObjectiveQuestion(
          number: 41,
          stem: 'Main body paragraph for section 41.',
          options: [],
          correctOption: 'A',
          points: 2.0,
        ),
      ],
    );
    final headingText = buildPracticeReadingContent(headings);
    expect(headingText, contains('Short intro paragraph.'));
    expect(headingText, contains('### 41. Focus on sleep'));
    expect(headingText, contains('Main body paragraph for section 41.'));

    const cloze = PracticeUnit(
      unitId: 'cloze',
      sectionKind: SectionKind.cloze,
      title: 'Use of English',
      directions: 'Fill blanks.',
      paragraphs: ['This is a [[1]] example.'],
      questions: [
        ObjectiveQuestion(
          number: 1,
          stem: '',
          options: [
            OptionItem(label: 'A', text: 'clear'),
            OptionItem(label: 'B', text: 'dark'),
          ],
          correctOption: 'A',
          points: 0.5,
        ),
      ],
    );
    expect(buildPracticeReadingContent(cloze), 'This is a clear example.');
  });

  testWidgets('复盘页支持打开已判分答题卡并调节文章字号', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = PracticeDatabase(NativeDatabase.memory());
    final controller = PracticeController(
      db: db,
      repository: PracticeRepository(db),
      assets: _TestAssets(),
      aiService: _TestAi(),
      pdfLauncher: _TestPdf(),
      clock: FixedPracticeClock(DateTime.utc(2026, 12, 1, 10, 0)),
    );
    addTearDown(controller.dispose);
    await controller.init();
    await controller.startFullPaper('english1_2026', timerMode: TimerMode.none);
    await controller.selectObjectiveOption('english1_2026:1', 'cloze', 'A');
    await controller.submitActiveAttempt();

    await tester.pumpWidget(wrap(controller));
    await tester.pumpAndSettle();

    // 复盘页顶栏应有字号调节与答题卡按钮
    final fontBtn = find.byKey(const ValueKey('practice-review-font-size'));
    expect(fontBtn, findsOneWidget);
    expect(controller.settings.readingFontSize, 15.5);
    await tester.tap(fontBtn);
    await tester.pumpAndSettle();
    expect(controller.settings.readingFontSize, 17.0);

    final sheetBtn = find.byKey(const ValueKey('practice-review-answer-sheet'));
    expect(sheetBtn, findsOneWidget);
    await tester.tap(sheetBtn);
    await tester.pumpAndSettle();
    expect(find.textContaining('答题卡'), findsWidgets);
    expect(find.text('21'), findsOneWidget);

    await tester.tap(
      find.ancestor(of: find.text('21'), matching: find.byType(InkWell)),
    );
    await tester.pumpAndSettle();
    expect(controller.activeSession!.activeQuestionKey, 'english1_2026:21');
    expect(controller.activeSession!.currentSlice.unit.unitId, 'reading_1');
  });
}

class _SinglePaperAssets implements KaoyanAssetRepository {
  _SinglePaperAssets(this.paper);

  final ExamPaper paper;

  @override
  Future<KaoyanManifest> loadManifest() async => KaoyanManifest(
    schemaVersion: 1,
    generatedAt: DateTime.utc(2026, 12, 1),
    papers: [
      ExamPaperSummary(
        paperId: paper.paperId,
        examType: paper.examType,
        year: paper.year,
        title: paper.title,
        paperAssetPath: 'fake/${paper.paperId}.json',
        sourcePdfRelPath: '',
        analysisPdfRelPath: null,
        hasAnalysisPdf: false,
        sourceQuality: 'digital',
        qualityNote: 'ok',
        objectiveCount: 1,
        objectiveMaxScore: 2.0,
        subjectiveMaxScore: 0.0,
        units: [
          UnitSummary(
            unitId: paper.units.first.unitId,
            sectionKind: paper.units.first.sectionKind,
            title: paper.units.first.title,
            questionCount: paper.units.first.questions.length,
            maxScore: 2.0,
            isObjective: true,
          ),
        ],
      ),
    ],
  );

  @override
  Future<ExamPaper> loadPaper(String paperAssetPath) async => paper;
}
