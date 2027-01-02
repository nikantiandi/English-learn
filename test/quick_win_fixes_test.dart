import 'dart:async';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/practice/application/practice_controller.dart';
import 'package:bilisub_studio/practice/data/database.dart';
import 'package:bilisub_studio/practice/data/kaoyan_asset_repository.dart';
import 'package:bilisub_studio/practice/domain/clock.dart';
import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:bilisub_studio/practice/presentation/practice_view.dart';
import 'package:bilisub_studio/practice/services/pdf_launcher_service.dart';
import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart' as reading_db;
import 'package:bilisub_studio/reading/data/reading_repository.dart';
import 'package:bilisub_studio/reading/domain/article_organization.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/domain/paragraph_study.dart';
import 'package:bilisub_studio/reading/domain/reading_guide.dart';
import 'package:bilisub_studio/reading/domain/vocab_review.dart';
import 'package:bilisub_studio/reading/presentation/reading_screen.dart';
import 'package:bilisub_studio/reading/presentation/vocab_flashcard_dialog.dart';
import 'package:bilisub_studio/reading/services/reading_ai_service.dart';
import 'package:bilisub_studio/reading/services/reading_tts_service.dart';
import 'package:bilisub_studio/screens/overview_view.dart';
import 'package:bilisub_studio/screens/settings_view.dart';
import 'package:bilisub_studio/services/listening_progress_service.dart';
import 'package:bilisub_studio/services/pronunciation_service.dart';
import 'package:bilisub_studio/services/word_lookup_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/stats_card.dart';
import 'package:bilisub_studio/widgets/study_word_popover.dart';
import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _PartBTestAssets implements KaoyanAssetRepository {
  final KaoyanManifest manifest = KaoyanManifest(
    schemaVersion: 1,
    generatedAt: DateTime.utc(2026, 12, 1),
    papers: const [
      ExamPaperSummary(
        paperId: 'english1_2025',
        examType: ExamType.english1,
        year: 2025,
        title: '2025 年考研英语一',
        paperAssetPath: 'assets/practice/kaoyan/papers/english1_2025.json',
        sourcePdfRelPath: r'英语一\2025.pdf',
        analysisPdfRelPath: null,
        hasAnalysisPdf: false,
        sourceQuality: 'digital',
        qualityNote: '',
        objectiveCount: 4,
        objectiveMaxScore: 8.0,
        subjectiveMaxScore: 0,
        units: [
          UnitSummary(
            unitId: 'part_b_gap',
            sectionKind: SectionKind.partB,
            title: 'Part B Gap Filling',
            questionCount: 2,
            maxScore: 4.0,
            isObjective: true,
          ),
          UnitSummary(
            unitId: 'part_b_tf',
            sectionKind: SectionKind.partB,
            title: 'Part B True/False',
            questionCount: 2,
            maxScore: 4.0,
            isObjective: true,
          ),
        ],
      ),
    ],
  );

  final ExamPaper paper = const ExamPaper(
    schemaVersion: 1,
    paperId: 'english1_2025',
    examType: ExamType.english1,
    year: 2025,
    title: '2025 年考研英语一',
    sourceQuality: 'digital',
    units: [
      PracticeUnit(
        unitId: 'part_b_gap',
        sectionKind: SectionKind.partB,
        partBSubtype: PartBSubtype.gapFilling,
        title: 'Part B Gap Filling',
        directions: 'Match sentences.',
        paragraphs: ['Intro [[41]] middle [[42]] end.'],
        optionPool: [
          OptionItem(label: 'A', text: 'Option A'),
          OptionItem(label: 'B', text: 'Option B'),
          OptionItem(label: 'C', text: 'Option C'),
        ],
        questions: [
          ObjectiveQuestion(
            number: 41,
            stem: '',
            options: [],
            correctOption: 'A',
            points: 2.0,
          ),
          ObjectiveQuestion(
            number: 42,
            stem: '',
            options: [],
            correctOption: 'B',
            points: 2.0,
          ),
        ],
      ),
      PracticeUnit(
        unitId: 'part_b_tf',
        sectionKind: SectionKind.partB,
        partBSubtype: PartBSubtype.trueFalse,
        title: 'Part B True/False',
        directions: 'True or False.',
        paragraphs: ['Statement text.'],
        optionPool: [
          OptionItem(label: 'T', text: 'True'),
          OptionItem(label: 'F', text: 'False'),
        ],
        questions: [
          ObjectiveQuestion(
            number: 43,
            stem: 'First statement',
            options: [],
            correctOption: 'T',
            points: 2.0,
          ),
          ObjectiveQuestion(
            number: 44,
            stem: 'Second statement',
            options: [],
            correctOption: 'T',
            points: 2.0,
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

class _StubPracticeAi implements PracticeAiService {
  @override
  Future<String> activeModelName() async => 'test';

  @override
  Future<PracticeAiResponse> explainObjective(
    ObjectiveExplainRequest request, {
    void Function(String partial)? onPartial,
  }) async => const PracticeAiResponse(modelName: 'test', contentMarkdown: '');

  @override
  Future<PracticeAiResponse> gradeSubjective(
    SubjectiveGradeRequest request,
  ) async => const PracticeAiResponse(modelName: 'test', contentMarkdown: '');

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

class _StubPronunciation implements PronunciationService {
  @override
  Future<void> speak(String text) async {}

  @override
  Future<void> stop() async {}

  @override
  void dispose() {}
}

class _ControllableTtsService implements ReadingTtsService {
  final List<Completer<ReadingTtsPlaybackResult>> pending = [];

  @override
  Future<ReadingTtsPlaybackResult> speak(String text, {required double rate}) {
    final c = Completer<ReadingTtsPlaybackResult>();
    pending.add(c);
    return c.future;
  }

  @override
  Future<void> stop() async {
    for (final c in pending) {
      if (!c.isCompleted) c.complete(ReadingTtsPlaybackResult.stopped);
    }
    pending.clear();
  }

  @override
  void dispose() {}
}

class _DelayedReadingAiService implements ReadingAiService {
  final List<String> translatedTexts = [];
  Completer<String>? firstCallGate;

  @override
  Future<ReadingAiAvailability> checkAvailability() async =>
      const ReadingAiAvailability(available: true, modelName: 'stub-model');

  @override
  Future<String> translate(
    String text, {
    String? articleTitle,
    String? previousContext,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async {
    translatedTexts.add(text);
    final gate = firstCallGate;
    if (gate != null && !gate.isCompleted) {
      return gate.future;
    }
    return '译文：$text';
  }

  @override
  Future<String> organizeArticle(
    String text, {
    ArticleOrganizationMode mode = ArticleOrganizationMode.standard,
    ReadingSourceType sourceType = ReadingSourceType.web,
    bool manual = false,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async => text;

  @override
  Future<String> analyzeSentence(
    String text, {
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async => '';

  @override
  Future<ParagraphStudyReport> analyzeParagraph({
    required String paragraph,
    String? articleTitle,
    String? previousContext,
    AiCancelToken? cancelToken,
  }) => Future.error(UnimplementedError());

  @override
  Future<String> askAboutParagraph({
    required String paragraph,
    required String question,
    String? articleTitle,
    String? previousContext,
    List<({String question, String answer})> history = const [],
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async => '';

  @override
  Future<String> explainWordInContext({
    required String word,
    required String sentence,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async => '';

  @override
  Future<ReadingArticleGuide> generateArticleGuide({
    required String title,
    required List<String> paragraphs,
  }) => Future.error(UnimplementedError());

  @override
  void dispose() {}
}

AppState _makeAppState({List<Episode> episodes = const []}) {
  const config = AppConfig(
    bilisubRoot: r'D:\__nonexistent_bilisub_for_test__',
    outputDir: r'D:\__nonexistent_bilisub_for_test__\output',
    whisperModel: 'large-v3',
    chatModel: 'deepseek-chat',
  );
  final state = AppState(config);
  state.episodes = episodes;
  state.libraryLoading = false;
  state.checkInsLoading = false;
  return state;
}

SavedWordEntry _wordEntry({
  required String id,
  required String lemma,
  String definition = 'n. 释义',
  String sentence = 'Example sentence.',
  String articleId = 'art-1',
}) {
  final now = DateTime.utc(2026, 12, 20);
  return SavedWordEntry(
    word: SavedWordContext(
      id: id,
      articleId: articleId,
      sourceType: SavedWordSourceType.reading,
      sourceId: articleId,
      sourceTitle: 'Article $articleId',
      lemma: lemma,
      definition: definition,
      sentence: sentence,
      paragraphIndex: 0,
      createdAt: now,
    ),
    article: null,
    occurrenceCount: 1,
  );
}

void main() {
  test('Part B 新题型改选已用字母时自动清空原题，正误判断题保留共享选项', () async {
    final db = PracticeDatabase(NativeDatabase.memory());
    final controller = PracticeController(
      db: db,
      assets: _PartBTestAssets(),
      aiService: _StubPracticeAi(),
      pdfLauncher: _StubPdfLauncher(),
      clock: FixedPracticeClock(DateTime.utc(2026, 12, 20, 10)),
    );
    addTearDown(() async {
      controller.dispose();
      await db.close();
    });
    await controller.init();

    await controller.startSingleUnit('english1_2025', 'part_b_gap');
    await controller.selectObjectiveOption('english1_2025:41', 'part_b_gap', 'A');
    expect(controller.activeSession!.answers['english1_2025:41']?.answerText, 'A');

    await controller.selectObjectiveOption('english1_2025:42', 'part_b_gap', 'A');
    expect(controller.activeSession!.answers['english1_2025:42']?.answerText, 'A');
    expect(controller.activeSession!.answers['english1_2025:41']?.answerText, '');

    await controller.startSingleUnit('english1_2025', 'part_b_tf');
    await controller.selectObjectiveOption('english1_2025:43', 'part_b_tf', 'T');
    await controller.selectObjectiveOption('english1_2025:44', 'part_b_tf', 'T');
    expect(controller.activeSession!.answers['english1_2025:43']?.answerText, 'T');
    expect(controller.activeSession!.answers['english1_2025:44']?.answerText, 'T');
  });

  testWidgets('PracticeView 切走标签页再切回时保留复盘筛选与未保存错题笔记', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = PracticeDatabase(NativeDatabase.memory());
    final controller = PracticeController(
      db: db,
      assets: _PartBTestAssets(),
      aiService: _StubPracticeAi(),
      pdfLauncher: _StubPdfLauncher(),
      clock: FixedPracticeClock(DateTime.utc(2026, 12, 20, 10)),
    );
    addTearDown(() async {
      controller.dispose();
      await db.close();
    });
    await controller.init();
    await controller.startSingleUnit('english1_2025', 'part_b_gap');
    // 第 41 题选错（正确答案 A），第 42 题选对（正确答案 B）
    await controller.selectObjectiveOption('english1_2025:41', 'part_b_gap', 'C');
    await controller.selectObjectiveOption('english1_2025:42', 'part_b_gap', 'B');
    await controller.submitActiveAttempt();

    final activeNotifier = ValueNotifier<bool>(true);
    addTearDown(activeNotifier.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<PracticeController>.value(
        value: controller,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: ValueListenableBuilder<bool>(
              valueListenable: activeNotifier,
              builder: (_, active, _) => PracticeView(active: active),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 在错题笔记输入框中输入未保存的草稿
    final noteField = find.byType(TextField).first;
    await tester.enterText(noteField, '尚未点击保存的复盘笔记');
    await tester.pump();

    // 切走标签页再切回
    activeNotifier.value = false;
    await tester.pumpAndSettle();
    activeNotifier.value = true;
    await tester.pumpAndSettle();

    final fieldWidget = tester.widget<TextField>(find.byType(TextField).first);
    expect(fieldWidget.controller?.text, '尚未点击保存的复盘笔记');
  });

  testWidgets('VocabFlashcardDialog 同词去重、防回退重复记分，且末张点记不清切到其它未掌握词', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1100, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final recorded = <({String id, bool mastered})>[];
    final words = [
      _wordEntry(id: 'w1', lemma: 'alpha', articleId: 'art-1'),
      _wordEntry(id: 'w1_dup', lemma: 'Alpha', articleId: 'art-2'),
      _wordEntry(id: 'w2', lemma: 'beta', articleId: 'art-1'),
      _wordEntry(id: 'w3', lemma: 'gamma', articleId: 'art-1'),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: VocabFlashcardDialog(
            words: words,
            initialReviewStates: const {},
            pronunciation: _StubPronunciation(),
            onRecordReview: (wordId, {required mastered}) async {
              recorded.add((id: wordId, mastered: mastered));
              return computeNextVocabReview(
                null,
                wordId: wordId,
                mastered: mastered,
                now: DateTime.utc(2026, 12, 20),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 去重后总共 3 张卡（alpha / beta / gamma）
    expect(find.text('全部 (3)'), findsOneWidget);
    expect(find.text('alpha'), findsOneWidget);

    // 翻面并标记已掌握（记录 1 次）
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pumpAndSettle();
    expect(recorded, hasLength(1));
    expect(find.text('beta'), findsOneWidget);

    // 按 ← 回到 alpha，再翻面按 2，不应重复调用 onRecordReview
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(find.text('alpha'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.pumpAndSettle();
    expect(recorded, hasLength(1));
    expect(find.text('beta'), findsOneWidget);

    // 跳到最后一张 gamma（此时 beta 仍未掌握），翻面后按 1「记不清」应切到 beta 而非原地重出 gamma
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(find.text('gamma'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pumpAndSettle();
    expect(find.text('beta'), findsOneWidget);
  });

  testWidgets('阅读双语关闭再重开后重新翻译此前被取消的段落', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = reading_db.ReadingDatabase(NativeDatabase.memory());
    final ai = _DelayedReadingAiService();
    final gate = Completer<String>();
    ai.firstCallGate = gate;
    final controller = ReadingController(db: db, readingAiService: ai);
    addTearDown(() async {
      if (!gate.isCompleted) gate.complete('译文：late');
      controller.dispose();
      await db.close();
    });
    await controller.init();
    final article = await controller.importText(
      title: 'Bilingual Test',
      content:
          'First paragraph text.\n\nSecond paragraph text.\n\nThird paragraph text.',
    );
    await controller.openArticle(article.id);

    await tester.pumpWidget(
      ChangeNotifierProvider<ReadingController>.value(
        value: controller,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: ReadingScreen(
              article: article,
              ttsService: _ControllableTtsService(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 第一次打开双语：并发上限为 2，第 0/1 段在途（被 gate 挂起），第 2 段进入等待队列
    await tester.tap(find.byKey(const ValueKey('reading-toggle-bilingual')));
    await tester.pump(const Duration(milliseconds: 450));
    expect(ai.translatedTexts, hasLength(2));
    expect(ai.translatedTexts, isNot(contains('Third paragraph text.')));

    // 立刻关闭双语，清空等待队列中的第 2 段
    await tester.tap(find.byKey(const ValueKey('reading-toggle-bilingual')));
    await tester.pumpAndSettle();

    // 放开延迟并再次开启双语，此前被取消的第 2 段必须重新进入翻译队列并展示译文
    gate.complete('译文：in-flight');
    ai.firstCallGate = null;
    await tester.tap(find.byKey(const ValueKey('reading-toggle-bilingual')));
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();

    expect(ai.translatedTexts, contains('Third paragraph text.'));
    expect(find.text('译文：Third paragraph text.'), findsOneWidget);
  });

  testWidgets('阅读 TTS 自动滚段时不会关闭已打开的查词浮层', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = reading_db.ReadingDatabase(NativeDatabase.memory());
    final tts = _ControllableTtsService();
    final controller = ReadingController(db: db);
    addTearDown(() async {
      controller.dispose();
      await db.close();
    });
    await controller.init();
    final paragraphs = [
      'Resilient teams adapt quickly to change.',
      for (var i = 1; i <= 12; i++)
        'Paragraph $i adds enough vertical content to require scrolling during TTS playback.',
    ];
    final article = await controller.importText(
      title: 'TTS Scroll Test',
      content: paragraphs.join('\n\n'),
    );
    await controller.openArticle(article.id);
    await controller.saveLookupWord(
      result: const WordLookupResult(
        query: 'resilient',
        lemma: 'resilient',
        definition: 'adj. 有韧性的',
        source: WordLookupSource.localWordbook,
      ),
      sentence: paragraphs.first,
      paragraphIndex: 0,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<ReadingController>.value(
        value: controller,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: ReadingScreen(
              article: article,
              ttsService: tts,
              lookupService: WordLookupService(
                localLookup: controller.lookupSavedWordByCandidates,
                localLookupSync: controller.lookupSavedWordByCandidatesSync,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 启动全文朗读（进入第 0 段）并等待朗读条与首段滚动完成
    await tester.tap(find.byKey(const ValueKey('reading-read-all')));
    await tester.pumpAndSettle();
    expect(tts.pending, hasLength(1));

    // 点击第 0 段的词触发查词浮层
    final sentenceFinder = find.byWidgetPredicate(
      (w) => w is InteractiveSentenceText && w.text.contains('Resilient'),
    );
    expect(sentenceFinder, findsOneWidget);
    final textFinder = find.descendant(
      of: sentenceFinder,
      matching: find.byType(Text),
    );
    final textWidget = tester.widget<Text>(textFinder);
    final richTextFinder = find.descendant(
      of: textFinder,
      matching: find.byType(RichText),
    );
    final paragraph = tester.renderObject<RenderParagraph>(richTextFinder);
    final plainText = textWidget.textSpan!.toPlainText();
    final start = plainText.indexOf('Resilient');
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: start, extentOffset: start + 'Resilient'.length),
    );
    await tester.tapAt(paragraph.localToGlobal(boxes.first.toRect().center));
    await tester.pumpAndSettle();
    expect(find.byType(StudyWordPopover), findsOneWidget);
    expect(find.textContaining('有韧性的'), findsOneWidget);

    // TTS 完成第 0 段自动跳到第 1 段并触发 _scrollToParagraph（alignment: 0 会产生实际滚动）
    tts.pending.removeAt(0).complete(ReadingTtsPlaybackResult.completed);
    await tester.pumpAndSettle();

    // 查词浮层应保持打开
    expect(find.byType(StudyWordPopover), findsOneWidget);
    expect(find.textContaining('有韧性的'), findsOneWidget);
  });

  testWidgets('StatsCard 窄屏仍展示精听趋势图', (tester) async {
    await tester.binding.setSurfaceSize(const Size(680, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final app = _makeAppState();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: SingleChildScrollView(child: StatsCard()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('精听趋势'), findsOneWidget);
  });

  testWidgets('OverviewView 继续精听优先推荐未听完分集而非刚完成的旧分集', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1200, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final unfinished = Episode(
      series: 'Podcast',
      folder: 'In Progress Episode',
      dirPath: r'D:\audio\unfinished',
      sentencesPath: r'D:\audio\unfinished\sentences.json',
      translatedPath: r'D:\audio\unfinished\translated.json',
      audioPath: r'D:\audio\unfinished\audio.m4a',
      updatedAt: DateTime(2026, 12, 18),
    );
    final completed = Episode(
      series: 'Podcast',
      folder: 'Already Completed Episode',
      dirPath: r'D:\audio\completed',
      sentencesPath: r'D:\audio\completed\sentences.json',
      translatedPath: r'D:\audio\completed\translated.json',
      audioPath: r'D:\audio\completed\audio.m4a',
      updatedAt: DateTime(2026, 12, 20),
    );
    final app = _makeAppState(episodes: [unfinished, completed]);
    app.listeningProgress = ListeningProgressData(
      episodes: {
        unfinished.dirPath: EpisodeProgress(
          positionMs: 12000,
          activeSentenceIndex: 3,
          maxReachedIndex: 3,
          totalSentences: 10,
          completed: false,
          lastStudiedAt: DateTime(2026, 12, 19, 10),
        ),
        completed.dirPath: EpisodeProgress(
          positionMs: 60000,
          activeSentenceIndex: 9,
          maxReachedIndex: 9,
          totalSentences: 10,
          completed: true,
          lastStudiedAt: DateTime(2026, 12, 20, 10),
        ),
      },
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(body: OverviewView()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final card = find.byKey(const ValueKey('overview-continue-listening'));
    expect(
      find.descendant(of: card, matching: find.text('In Progress Episode')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: card,
        matching: find.text('Already Completed Episode'),
      ),
      findsNothing,
    );
  });

  testWidgets('SettingsView 搜索「发音」可命中听力精听分组，且快捷键页包含 P/F/D/Home', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1100, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final app = _makeAppState();
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(body: SettingsView()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final searchField = find.byType(TextField).first;
    await tester.enterText(searchField, '发音');
    await tester.pumpAndSettle();
    expect(find.text('未找到与「发音」相关的设置'), findsNothing);
    expect(find.text('听力精听'), findsWidgets);

    await tester.enterText(searchField, '');
    await tester.pumpAndSettle();
    await tester.tap(find.text('快捷键'));
    await tester.pumpAndSettle();
    expect(find.text('切换逐句停顿模式'), findsOneWidget);
    expect(find.text('切换字幕自动跟随'), findsOneWidget);
    expect(find.text('切换点词查词'), findsOneWidget);
    expect(find.text('回到本集开头重听'), findsOneWidget);
  });

  test('ReadingRepository 兼容解析 JSON 数组与逗号分隔标签', () async {
    final db = reading_db.ReadingDatabase(NativeDatabase.memory());
    final repo = ReadingRepository(db);
    addTearDown(db.close);

    final now = DateTime.utc(2026, 12, 20).toIso8601String();
    await db.customStatement(
      '''
      INSERT INTO reading_articles
        (id, title, content, source_type, word_count, tags, created_at, updated_at)
      VALUES
        ('a1', 'JSON tags', 'Hello world', 'manual', 2, '["BBC","精听"]', ?, ?),
        ('a2', 'CSV tags', 'Hello world', 'manual', 2, '经济学人，考研,精读', ?, ?)
      ''',
      [now, now, now, now],
    );

    final a1 = await repo.getArticle('a1');
    final a2 = await repo.getArticle('a2');
    expect(a1?.tags, ['BBC', '精听']);
    expect(a2?.tags, ['经济学人', '考研', '精读']);
  });
}
