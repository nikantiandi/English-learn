import 'package:bilisub_studio/practice/application/practice_controller.dart';
import 'package:bilisub_studio/practice/data/database.dart';
import 'package:bilisub_studio/practice/data/kaoyan_asset_repository.dart';
import 'package:bilisub_studio/practice/data/practice_repository.dart';
import 'package:bilisub_studio/practice/domain/clock.dart';
import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:bilisub_studio/practice/services/pdf_launcher_service.dart';
import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAssets implements KaoyanAssetRepository {
  int loadManifestCalls = 0;

  final KaoyanManifest manifest = KaoyanManifest(
    schemaVersion: 1,
    generatedAt: DateTime.utc(2026, 12, 1),
    papers: const [
      ExamPaperSummary(
        paperId: 'english1_2024',
        examType: ExamType.english1,
        year: 2024,
        title: '2024 年全国硕士研究生招生考试英语（一）',
        paperAssetPath: 'assets/practice/kaoyan/papers/english1_2024.json',
        sourcePdfRelPath: r'英语一\2024年考研英语一真题.pdf',
        analysisPdfRelPath: r'英语一答案\逐年解析\2024年英语一真题解析.pdf',
        hasAnalysisPdf: true,
        sourceQuality: 'digital',
        qualityNote: '原生电子排版',
        objectiveCount: 2,
        objectiveMaxScore: 4.0,
        subjectiveMaxScore: 20.0,
        units: [
          UnitSummary(
            unitId: 'reading_1',
            sectionKind: SectionKind.reading,
            title: 'Text 1',
            questionCount: 2,
            maxScore: 4.0,
            isObjective: true,
          ),
          UnitSummary(
            unitId: 'writing_b',
            sectionKind: SectionKind.writingB,
            title: 'Writing Part B',
            questionCount: 1,
            maxScore: 20.0,
            isObjective: false,
          ),
        ],
      ),
    ],
  );

  final ExamPaper paper = const ExamPaper(
    schemaVersion: 1,
    paperId: 'english1_2024',
    examType: ExamType.english1,
    year: 2024,
    title: '2024 年全国硕士研究生招生考试英语（一）',
    sourceQuality: 'digital',
    units: [
      PracticeUnit(
        unitId: 'reading_1',
        sectionKind: SectionKind.reading,
        title: 'Text 1',
        directions: 'Read and answer.',
        paragraphs: ['Sample passage paragraph.'],
        questions: [
          ObjectiveQuestion(
            number: 21,
            stem: 'Question 21?',
            options: [
              OptionItem(label: 'A', text: 'Opt A'),
              OptionItem(label: 'B', text: 'Opt B'),
            ],
            correctOption: 'B',
            points: 2.0,
          ),
          ObjectiveQuestion(
            number: 22,
            stem: 'Question 22?',
            options: [
              OptionItem(label: 'A', text: 'Opt A'),
              OptionItem(label: 'B', text: 'Opt B'),
            ],
            correctOption: 'A',
            points: 2.0,
          ),
        ],
      ),
      PracticeUnit(
        unitId: 'writing_b',
        sectionKind: SectionKind.writingB,
        title: 'Writing Part B',
        directions: 'Write an essay.',
        paragraphs: ['52. Directions...'],
        subjectiveItems: [
          SubjectiveItem(
            number: 52,
            promptText: 'Write an essay.',
            wordTargetMin: 160,
            wordTargetMax: 200,
            maxScore: 20.0,
          ),
        ],
      ),
    ],
  );

  @override
  Future<KaoyanManifest> loadManifest() async {
    loadManifestCalls++;
    return manifest;
  }

  @override
  Future<ExamPaper> loadPaper(String paperAssetPath) async => paper;
}

class _FakeAiService implements PracticeAiService {
  int explainCalls = 0;
  int gradeCalls = 0;
  List<String> streamingChunks = const [];

  @override
  Future<String> activeModelName() async => 'fake-model';

  @override
  Future<PracticeAiResponse> explainObjective(
    ObjectiveExplainRequest request, {
    void Function(String partial)? onPartial,
  }) async {
    explainCalls++;
    if (onPartial != null && streamingChunks.isNotEmpty) {
      final buffer = StringBuffer();
      for (final chunk in streamingChunks) {
        buffer.write(chunk);
        onPartial(buffer.toString());
      }
    }
    return PracticeAiResponse(
      modelName: 'fake-model',
      contentMarkdown: 'Explain #${request.questionNumber} (call $explainCalls)',
    );
  }

  @override
  Future<PracticeAiResponse> gradeSubjective(
    SubjectiveGradeRequest request,
  ) async {
    gradeCalls++;
    return PracticeAiResponse(
      modelName: 'fake-model',
      contentMarkdown: 'Graded call $gradeCalls',
      suggestedScore: 15.5,
    );
  }

  @override
  void dispose() {}
}

class _FakePdfLauncher implements PdfLauncherService {
  @override
  bool existsPdf({required String sourceRootDir, required String relativePath}) =>
      true;

  @override
  Future<PdfLaunchResult> openPdf({
    required String sourceRootDir,
    required String relativePath,
  }) async {
    return PdfLaunchResult(opened: true, resolvedPath: '$sourceRootDir/$relativePath');
  }
}

void main() {
  late PracticeDatabase db;
  late FixedPracticeClock clock;
  late _FakeAiService aiService;
  late PracticeController controller;

  setUp(() async {
    db = PracticeDatabase(NativeDatabase.memory());
    clock = FixedPracticeClock(DateTime.utc(2026, 12, 1, 9, 0));
    aiService = _FakeAiService();
    controller = PracticeController(
      db: db,
      repository: PracticeRepository(db),
      assets: _FakeAssets(),
      aiService: aiService,
      pdfLauncher: _FakePdfLauncher(),
      clock: clock,
    );
    await controller.init();
  });

  tearDown(() async {
    controller.dispose();
  });

  test('full paper flow: debounced subjective save, submit, wrong book, AI cache, and score adoption', () async {
    await controller.startFullPaper('english1_2024');
    expect(controller.activeSession, isNotNull);
    expect(controller.activeSession!.slices.length, 2);

    await controller.selectObjectiveOption('english1_2024:21', 'reading_1', 'B');
    await controller.selectObjectiveOption('english1_2024:22', 'reading_1', 'B'); // wrong

    controller.updateSubjectiveAnswer(
      'english1_2024:52',
      'writing_b',
      'My essay draft before exit.',
    );

    // Exit before 800ms debounce fires -> flushPendingSaves must persist draft!
    await controller.exitActiveView();
    expect(controller.activeSession, isNull);
    expect(controller.latestDraft, isNotNull);

    await controller.resumeAttempt(controller.latestDraft!.id);
    expect(
      controller.activeSession!.answers['english1_2024:52']?.answerText,
      'My essay draft before exit.',
    );

    await controller.submitActiveAttempt();
    final submitted = controller.activeSession!.attempt;
    expect(submitted.status, AttemptStatus.submitted);
    expect(submitted.objectiveScore, 2.0);
    expect(submitted.correctObjectiveCount, 1);

    // Wrong question 22 added to wrong book
    expect(controller.wrongEntries.length, 1);
    expect(controller.wrongEntries.first.questionNumber, 22);
    expect(controller.wrongEntries.first.status, WrongEntryStatus.active);

    // AI explanation caches after first call
    final req = const ObjectiveExplainRequest(
      questionKey: 'english1_2024:22',
      examTitle: '2024 英语一',
      sectionTitle: 'Text 1',
      contextParagraphs: ['Sample passage paragraph.'],
      questionNumber: 22,
      stem: 'Question 22?',
      options: [],
      correctOption: 'A',
      userOption: 'B',
    );
    await controller.requestObjectiveAiExplanation(req);
    await controller.requestObjectiveAiExplanation(req);
    expect(aiService.explainCalls, 1);

    await controller.requestObjectiveAiExplanation(req, forceRefresh: true);
    expect(aiService.explainCalls, 2);

    // Subjective AI grading + adopt suggested score
    final gradeReq = const SubjectiveGradeRequest(
      questionKey: 'english1_2024:52',
      examTitle: '2024 英语一',
      sectionTitle: 'Writing Part B',
      directions: 'Write an essay.',
      promptText: '52. Directions...',
      maxScore: 20.0,
      userAnswer: 'My essay draft before exit.',
    );
    await controller.requestSubjectiveAiGrading(gradeReq);
    expect(aiService.gradeCalls, 1);
    await controller.adoptAiSuggestedScore('english1_2024:52', 'writing_b', 15.5, 20.0);
    expect(controller.activeSession!.attempt.subjectiveScore, 15.5);
    expect(controller.activeSession!.attempt.totalScore, 17.5);
  });

  test('wrong retry marks answered-correct entry as mastered and supports countdown continuation', () async {
    await controller.startSingleUnit('english1_2024', 'reading_1');
    await controller.selectObjectiveOption('english1_2024:21', 'reading_1', 'A'); // wrong
    await controller.selectObjectiveOption('english1_2024:22', 'reading_1', 'B'); // wrong
    await controller.submitActiveAttempt();
    await controller.exitActiveView();

    expect(controller.wrongEntries.length, 2);
    await controller.startWrongRetry(controller.wrongEntries);
    // Answer only Q21 correctly, leave Q22 unanswered
    await controller.selectObjectiveOption('english1_2024:21', 'reading_1', 'B');
    await controller.continueAfterTimeout();
    expect(controller.activeSession!.attempt.timerMode, TimerMode.stopwatch);

    await controller.submitActiveAttempt();

    final byKey = {for (final e in controller.wrongEntries) e.questionKey: e};
    expect(byKey['english1_2024:21']?.status, WrongEntryStatus.mastered);
    expect(byKey['english1_2024:22']?.status, WrongEntryStatus.active);

    // 未作答的 Q22 在错题重刷中不应被记为答错污染历史正确率
    expect(controller.activeSession!.answers['english1_2024:22']?.isCorrect, isNull);
    final readingStat = controller.sectionStats.firstWhere(
      (s) => s.sectionKind == SectionKind.reading,
    );
    // 第一次单单元 2 题全错 + 第二次错题重刷仅作答 Q21 对（Q22 跳过不计）= 共 3 题、对 1 题
    expect(readingStat.totalAnswered, 3);
    expect(readingStat.correctCount, 1);

    // 错题重刷回看页点「再刷一次」应重新进入 wrongRetry 而非 fullPaper
    final reviewed = controller.activeSession!;
    await controller.retrySession(reviewed);
    expect(controller.activeSession?.attempt.mode, AttemptMode.wrongRetry);
    expect(controller.activeSession?.attempt.timeLimitSeconds, isNull);
  });

  test('objective AI explanation cache distinguishes userOption and navigation pause/resume preserves timer', () async {
    expect(PracticeSettings.defaultSourcePdfDir, isEmpty);

    await controller.startFullPaper('english1_2024');
    expect(controller.activeSession!.timerPaused, isFalse);

    controller.updateSubjectiveAnswer(
      'english1_2024:52',
      'writing_b',
      'Draft saved on tab switch.',
    );
    controller.pauseForNavigation();
    expect(controller.activeSession!.timerPaused, isTrue);

    controller.resumeFromNavigation();
    expect(controller.activeSession!.timerPaused, isFalse);

    // 用户手动暂停后，resumeFromNavigation 不应越权恢复计时
    controller.toggleTimerPause();
    expect(controller.activeSession!.timerPaused, isTrue);
    controller.resumeFromNavigation();
    expect(controller.activeSession!.timerPaused, isTrue);

    const reqWrongB = ObjectiveExplainRequest(
      questionKey: 'english1_2024:22',
      examTitle: '2024 英语一',
      sectionTitle: 'Text 1',
      contextParagraphs: ['Sample passage paragraph.'],
      questionNumber: 22,
      stem: 'Question 22?',
      options: [],
      correctOption: 'A',
      userOption: 'B',
    );
    const reqRightA = ObjectiveExplainRequest(
      questionKey: 'english1_2024:22',
      examTitle: '2024 英语一',
      sectionTitle: 'Text 1',
      contextParagraphs: ['Sample passage paragraph.'],
      questionNumber: 22,
      stem: 'Question 22?',
      options: [],
      correctOption: 'A',
      userOption: 'A',
    );
    await controller.requestObjectiveAiExplanation(reqWrongB);
    await controller.requestObjectiveAiExplanation(reqWrongB);
    expect(aiService.explainCalls, 1);

    // 换了不同用户选项，必须重新请求 AI 解析而不是命中旧错因缓存
    await controller.requestObjectiveAiExplanation(reqRightA);
    expect(aiService.explainCalls, 2);
    await controller.requestObjectiveAiExplanation(reqRightA);
    expect(aiService.explainCalls, 2);
  });

  test('streams objective AI partials and preloads cached AI after submit', () async {
    await controller.startSingleUnit('english1_2024', 'reading_1');
    controller.selectObjectiveOption('english1_2024:21', 'reading_1', 'A');
    await controller.submitActiveAttempt();

    aiService.streamingChunks = ['定位句：', 'Nearly 2,000 years ago.'];
    final observedStreams = <String>[];
    void listener() {
      final chunk = controller.aiStreamingByKey['english1_2024:21'];
      if (chunk != null &&
          (observedStreams.isEmpty || observedStreams.last != chunk)) {
        observedStreams.add(chunk);
      }
    }

    controller.addListener(listener);
    await controller.requestObjectiveAiExplanation(
      const ObjectiveExplainRequest(
        questionKey: 'english1_2024:21',
        examTitle: '2024 英语一',
        sectionTitle: 'Reading Text 1',
        sectionKind: SectionKind.reading,
        contextParagraphs: ['Nearly 2,000 years ago.'],
        questionNumber: 21,
        stem: 'Q21',
        options: [],
        correctOption: 'B',
        userOption: 'A',
      ),
    );
    controller.removeListener(listener);

    expect(observedStreams, ['定位句：', '定位句：Nearly 2,000 years ago.']);
    expect(controller.aiStreamingByKey, isEmpty);
    expect(controller.aiResultsByKey['english1_2024:21'], isNotNull);

    // 再刷一次同一单元并交卷，应自动预加载刚才的缓存解析，无需重新调 AI
    await controller.startSingleUnit('english1_2024', 'reading_1');
    expect(controller.aiResultsByKey, isEmpty);
    controller.selectObjectiveOption('english1_2024:21', 'reading_1', 'A');
    await controller.submitActiveAttempt();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(
      controller.aiResultsByKey['english1_2024:21']?.contentMarkdown,
      contains('Explain #21'),
    );
  });

  test('openPracticeUnitFromSourceId reuses full-paper draft and importAllData validates before clearing session', () async {
    await controller.startFullPaper('english1_2024');
    final fullPaperAttemptId = controller.activeSession!.attempt.id;

    // 校验非法导入不会破坏当前进行中的会话
    await expectLater(
      controller.importAllData('{not valid json'),
      throwsA(anything),
    );
    expect(controller.activeSession?.attempt.id, fullPaperAttemptId);

    // 退出后从积累本按 paperId:unitId 跳回，应复用整卷草稿并定位到目标单元，而非新建单单元草稿
    await controller.exitActiveView();
    final opened = await controller.openPracticeUnitFromSourceId(
      'english1_2024:writing_b',
    );
    expect(opened, isTrue);
    expect(controller.activeSession?.attempt.id, fullPaperAttemptId);
    expect(controller.activeSession?.currentSlice.unit.unitId, 'writing_b');
    expect(
      controller.attemptHistory.where((a) => a.unitId == 'writing_b'),
      isEmpty,
    );

    // 交卷后连续快速修改主观题自评分应按顺序串行落盘，最终值稳定保留最后一次点击
    await controller.submitActiveAttempt();
    final f1 = controller.setManualSubjectiveScore(
      'english1_2024:52',
      'writing_b',
      10.0,
      20.0,
    );
    final f2 = controller.setManualSubjectiveScore(
      'english1_2024:52',
      'writing_b',
      12.5,
      20.0,
    );
    final f3 = controller.setManualSubjectiveScore(
      'english1_2024:52',
      'writing_b',
      15.0,
      20.0,
    );
    await Future.wait([f1, f2, f3]);
    expect(controller.activeSession?.attempt.subjectiveScore, 15.0);
    expect(
      controller.activeSession?.answers['english1_2024:52']?.awardedScore,
      15.0,
    );
  });

  test('concurrent and repeated init calls coalesce to a single load', () async {
    final assets = _FakeAssets();
    final localDb = PracticeDatabase(NativeDatabase.memory());
    final localController = PracticeController(
      db: localDb,
      repository: PracticeRepository(localDb),
      assets: assets,
      aiService: _FakeAiService(),
      pdfLauncher: _FakePdfLauncher(),
      clock: clock,
    );
    addTearDown(() async {
      localController.dispose();
      await localDb.close();
    });

    await Future.wait([localController.init(), localController.init()]);
    await localController.init();

    expect(assets.loadManifestCalls, 1);
  });
}
