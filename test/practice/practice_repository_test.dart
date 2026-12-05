import 'package:bilisub_studio/practice/data/database.dart';
import 'package:bilisub_studio/practice/data/practice_repository.dart';
import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late PracticeDatabase db;
  late PracticeRepository repo;

  setUp(() {
    db = PracticeDatabase(NativeDatabase.memory());
    repo = PracticeRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('creates attempt, saves answers, submits scores, and summarizes progress', () async {
    final now = DateTime.utc(2026, 12, 1, 10, 0);
    final attempt = await repo.createAttempt(
      mode: AttemptMode.fullPaper,
      paperId: 'english1_2024',
      timerMode: TimerMode.countdown,
      timeLimitSeconds: 180 * 60,
      objectiveMaxScore: 60.0,
      subjectiveMaxScore: 40.0,
      totalObjectiveCount: 45,
      nowUtc: now,
    );

    await repo.upsertAnswer(
      attemptId: attempt.id,
      questionKey: 'english1_2024:21',
      unitId: 'reading_1',
      answerText: 'B',
      isFlagged: true,
      nowUtc: now.add(const Duration(seconds: 5)),
    );

    final loadedDraft = await repo.loadAttemptWithAnswers(attempt.id);
    expect(loadedDraft, isNotNull);
    expect(loadedDraft!.answers['english1_2024:21']?.answerText, 'B');
    expect(loadedDraft.answers['english1_2024:21']?.isFlagged, isTrue);

    await repo.submitAttempt(
      attemptId: attempt.id,
      elapsedSeconds: 1200,
      objectiveScore: 48.0,
      subjectiveScore: 26.5,
      correctObjectiveCount: 36,
      gradedAnswers: [
        AttemptAnswer(
          attemptId: attempt.id,
          questionKey: 'english1_2024:21',
          unitId: 'reading_1',
          answerText: 'B',
          isFlagged: true,
          isCorrect: true,
          awardedScore: 2.0,
          scoreSource: ScoreSource.auto,
          updatedAtUtc: now.add(const Duration(minutes: 20)),
        ),
      ],
      nowUtc: now.add(const Duration(minutes: 20)),
    );

    final submitted = await repo.loadAttemptWithAnswers(attempt.id);
    expect(submitted!.attempt.status, AttemptStatus.submitted);
    expect(submitted.attempt.objectiveScore, 48.0);
    expect(submitted.attempt.subjectiveScore, 26.5);
    expect(submitted.attempt.totalScore, 74.5);

    final summaries = await repo.loadPaperProgressSummaries();
    expect(summaries['english1_2024']?.bestObjectiveScore, 48.0);
    expect(summaries['english1_2024']?.bestTotalScore, 74.5);
  });

  test('persists wrong book entries, notes, status toggles, AI cache, and settings', () async {
    final now = DateTime.utc(2026, 12, 1, 11, 0);
    final entry = WrongBookEntry(
      questionKey: 'english1_2024:24',
      paperId: 'english1_2024',
      unitId: 'reading_1',
      examType: ExamType.english1,
      year: 2024,
      sectionKind: SectionKind.reading,
      questionNumber: 24,
      wrongCount: 1,
      lastWrongAnswer: 'A',
      lastWrongAtUtc: now,
      status: WrongEntryStatus.active,
      userNote: '',
    );

    await repo.upsertWrongBookEntries([entry]);
    await repo.updateWrongBookNote('english1_2024:24', '混淆了转折词');
    await repo.setWrongBookStatus('english1_2024:24', WrongEntryStatus.mastered, now);

    final allWrong = await repo.loadWrongBookEntries();
    expect(allWrong.length, 1);
    expect(allWrong.first.userNote, '混淆了转折词');
    expect(allWrong.first.status, WrongEntryStatus.mastered);

    final aiRecord = AiExplanationRecord(
      cacheKey: 'explain:english1_2024:24:deepseek-chat',
      kind: 'objectiveExplain',
      questionKey: 'english1_2024:24',
      modelName: 'deepseek-chat',
      contentMarkdown: '详细解析',
      createdAtUtc: now,
    );
    await repo.saveAiExplanation(aiRecord);
    expect(
      (await repo.loadAiExplanation(aiRecord.cacheKey))?.contentMarkdown,
      '详细解析',
    );
    await repo.clearAiCache();
    expect(await repo.loadAiExplanation(aiRecord.cacheKey), isNull);

    final custom = const PracticeSettings(
      sourcePdfDir: r'E:\Kaoyan',
      defaultExamType: ExamType.english2,
      defaultTimerMode: TimerMode.stopwatch,
      readingFontSize: 17.0,
      lookupInUnitMode: true,
      lookupInReviewMode: true,
    );
    await repo.saveSettings(custom);
    final loadedSettings = await repo.loadSettings();
    expect(loadedSettings.sourcePdfDir, r'E:\Kaoyan');
    expect(loadedSettings.defaultExamType, ExamType.english2);
    expect(loadedSettings.defaultTimerMode, TimerMode.stopwatch);
    expect(loadedSettings.readingFontSize, 17.0);
    expect(loadedSettings.lookupInUnitMode, isTrue);
  });
}
