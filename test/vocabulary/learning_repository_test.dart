import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:bilisub_studio/vocabulary/data/import/wordbook_draft.dart';
import 'package:bilisub_studio/vocabulary/data/import/wordbook_importer.dart';
import 'package:bilisub_studio/vocabulary/data/mappers/progress_mapper.dart';
import 'package:bilisub_studio/vocabulary/data/repositories/learning_repository.dart';
import 'package:bilisub_studio/vocabulary/domain/learning/learning_models.dart';
import 'package:bilisub_studio/vocabulary/domain/local_date.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const _seed = '''
{
  "version": 1,
  "name": "测试词书",
  "license": "original",
  "words": [
    {
      "lemma": "abandon",
      "part_of_speech": "v.",
      "frequency_rank": 1000,
      "senses": [{"definition": "放弃", "example": "They abandon it."}]
    },
    {
      "lemma": "ability",
      "part_of_speech": "n.",
      "frequency_rank": 800,
      "senses": [{"definition": "能力"}]
    },
    {
      "lemma": "adapt",
      "part_of_speech": "v.",
      "frequency_rank": 1200,
      "family": ["adaptation"],
      "senses": [{"definition": "适应"}]
    },
    {
      "lemma": "adaptation",
      "part_of_speech": "n.",
      "frequency_rank": 1500,
      "family": ["adapt"],
      "senses": [{"definition": "改编本"}]
    }
  ]
}
''';

void main() {
  late VocabularyDatabase db;
  late LearningRepository repo;
  late String deckId;
  final now = DateTime(2026, 11, 21, 9).toUtc();

  setUp(() async {
    db = VocabularyDatabase(NativeDatabase.memory());
    final outcome = await WordbookImporter(db).importDraft(
      parseWordbook(content: _seed, fileName: '测试词书.json'),
    );
    deckId = outcome.deckId;
    repo = LearningRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('loads candidates, primary senses, progress and family groups', () async {
    final candidates = await repo.loadCandidates(deckId);
    expect(candidates.length, 4);
    expect(candidates.first.word.lemma, 'abandon');
    expect(candidates.first.sense.definition, '放弃');
    expect(candidates.first.progress, isNull);

    final adapt = candidates.firstWhere((c) => c.word.lemma == 'adapt');
    final adaptation = candidates.firstWhere(
      (c) => c.word.lemma == 'adaptation',
    );
    expect(adapt.familyId, isNotNull);
    expect(adapt.familyId, adaptation.familyId);
  });

  test('countIntroducedOn uses local calendar boundaries instead of UTC prefix',
      () async {
    final word = (await repo.loadCandidates(deckId)).first;
    final snapshot = LearningWordSnapshot(
      wordId: word.word.id,
      lemma: word.word.lemma,
      partOfSpeech: word.word.partOfSpeech,
      definition: word.sense.definition,
      isNew: true,
    );

    // 本地凌晨 00:30 引入（在东八区对应前一天 16:30Z）。
    final earlyMorningLocal = DateTime(2026, 11, 21, 0, 30);
    await repo.introduceWord(
      sessionId: 's1',
      word: snapshot,
      eventId: 'learn:s1:introduced:${word.word.id}',
      nowUtc: earlyMorningLocal.toUtc(),
    );

    expect(
      await repo.countIntroducedOn(
        const LocalDate(2026, 11, 21),
        deckId: deckId,
      ),
      1,
    );
    expect(
      await repo.countIntroducedOn(
        const LocalDate(2026, 11, 20),
        deckId: deckId,
      ),
      0,
    );
  });

  test('answer transaction writes event, progress and undo reverts cleanly',
      () async {
    final word = (await repo.loadCandidates(deckId)).first;
    final snapshot = LearningWordSnapshot(
      wordId: word.word.id,
      lemma: word.word.lemma,
      partOfSpeech: word.word.partOfSpeech,
      definition: word.sense.definition,
      isNew: true,
    );
    await repo.introduceWord(
      sessionId: 's1',
      word: snapshot,
      eventId: 'learn:s1:introduced:${word.word.id}',
      nowUtc: now,
    );
    await repo.insertLearningSession(
      StudySessionRecord(
        id: 's1',
        kind: SessionKind.review,
        status: SessionStatus.active,
        startedAt: now,
        queueJson: '["initial"]',
        cursor: 0,
        deckId: deckId,
        targetCount: 1,
        batchSize: 10,
      ),
    );

    final before = (await repo.loadProgressFor({word.word.id}))[word.word.id]!;
    final today = const LocalDate(2026, 11, 21);
    final updated = before.copyWith(
      curriculumState: CurriculumState.learned,
      intervalDays: 10,
      dueDate: today.addDays(10),
      updatedAt: now.add(const Duration(seconds: 2)),
    );
    final event = StudyEventRecord(
      id: 'review:s1:q1',
      wordId: word.word.id,
      eventType: 'review_answer',
      createdAt: now.add(const Duration(seconds: 2)),
      sessionId: 's1',
      questionType: QuestionType.wordToMeaning,
      wasCorrect: true,
      rating: Rating.good,
      responseMs: 1200,
    );

    final inserted = await repo.submitAnswer(
      sessionId: 's1',
      queueJson: '["answered"]',
      event: event,
      progress: updated,
      updatedAt: event.createdAt,
    );
    expect(inserted, isTrue);

    // 撤回刚提交的作答。
    await repo.undoAnswer(
      sessionId: 's1',
      queueJson: '["initial"]',
      eventId: event.id,
      previousProgress: before,
      nowUtc: now.add(const Duration(seconds: 5)),
    );
    final restored =
        (await repo.loadProgressFor({word.word.id}))[word.word.id]!;
    expect(restored.intervalDays, 0);
    expect(
      (await repo.findActiveReviewSession(deckId: deckId))!.queueJson,
      '["initial"]',
    );

    // 撤回后重新提交同一题（同一 event.id），应该可以正常覆写并清除 voided_at。
    final reSubmitted = await repo.submitAnswer(
      sessionId: 's1',
      queueJson: '["re-answered"]',
      event: StudyEventRecord(
        id: event.id,
        wordId: word.word.id,
        eventType: 'review_answer',
        createdAt: now.add(const Duration(seconds: 8)),
        sessionId: 's1',
        questionType: QuestionType.wordToMeaning,
        wasCorrect: false,
        rating: Rating.again,
        responseMs: 1500,
      ),
      progress: before.copyWith(
        curriculumState: CurriculumState.relearning,
        intervalDays: 1,
        updatedAt: now.add(const Duration(seconds: 8)),
      ),
      updatedAt: now.add(const Duration(seconds: 8)),
    );
    expect(reSubmitted, isTrue);
    expect(
      await repo.countReviewedOn(today, deckId: deckId),
      1,
    );
  });

  test('pending learning matches curriculum_state=learning only', () async {
    final candidates = await repo.loadCandidates(deckId);
    final rows = <String, WordProgress>{
      candidates[0].word.id: WordProgress(
        wordId: candidates[0].word.id,
        curriculumState: CurriculumState.learning,
        firstIntroducedAt: now,
        updatedAt: now,
      ),
      candidates[1].word.id: WordProgress(
        wordId: candidates[1].word.id,
        curriculumState: CurriculumState.learned,
        firstIntroducedAt: now,
        updatedAt: now,
      ),
      candidates[2].word.id: WordProgress(
        wordId: candidates[2].word.id,
        curriculumState: CurriculumState.learning,
        lastReviewedAt: now,
        firstIntroducedAt: now,
        updatedAt: now,
      ),
      candidates[3].word.id: WordProgress(
        wordId: candidates[3].word.id,
        curriculumState: CurriculumState.relearning,
        firstIntroducedAt: now,
        updatedAt: now,
      ),
    };
    for (final progress in rows.values) {
      await db.into(db.wordProgressRows).insertOnConflictUpdate(
        progressToCompanion(progress),
      );
    }

    expect(await repo.countPendingLearning(deckId), 2);
  });

  test('loadUpcomingDueLoad groups due counts by date', () async {
    final candidates = await repo.loadCandidates(deckId);
    final today = const LocalDate(2026, 11, 21);
    await db.into(db.wordProgressRows).insertOnConflictUpdate(
      progressToCompanion(
        WordProgress(
          wordId: candidates[0].word.id,
          curriculumState: CurriculumState.learned,
          dueDate: today.addDays(2),
          updatedAt: now,
        ),
      ),
    );
    await db.into(db.wordProgressRows).insertOnConflictUpdate(
      progressToCompanion(
        WordProgress(
          wordId: candidates[1].word.id,
          curriculumState: CurriculumState.learned,
          dueDate: today.addDays(2),
          updatedAt: now,
        ),
      ),
    );
    final load = await repo.loadUpcomingDueLoad(today, deckId: deckId);
    expect(load[today.addDays(2)], 2);
  });

  test('load history returns due count and learns only first sessions', () async {
    final candidates = await repo.loadCandidates(deckId);
    final reviewProgress = WordProgress(
      wordId: candidates[0].word.id,
      curriculumState: CurriculumState.learned,
      fsrsState: FsrsState.review,
      dueDate: const LocalDate(2026, 11, 20),
      firstIntroducedAt: now,
      updatedAt: now,
    );
    final newProgress = WordProgress(
      wordId: candidates[1].word.id,
      curriculumState: CurriculumState.learning,
      firstIntroducedAt: now,
      updatedAt: now,
    );
    await db.into(db.wordProgressRows).insertOnConflictUpdate(
      progressToCompanion(reviewProgress),
    );
    await db.into(db.wordProgressRows).insertOnConflictUpdate(
      progressToCompanion(newProgress),
    );

    await db.into(db.studyEvents).insert(
      StudyEventsCompanion.insert(
        id: 'r1',
        eventType: 'review_answer',
        wordId: Value(candidates[0].word.id),
        responseMs: const Value(1000),
        createdAt: '2026-11-20T01:00:00.000Z',
      ),
    );
    await db.into(db.studyEvents).insert(
      StudyEventsCompanion.insert(
        id: 'r2',
        eventType: 'review_answer',
        wordId: Value(candidates[0].word.id),
        responseMs: const Value(2000),
        createdAt: '2026-11-20T01:01:00.000Z',
      ),
    );
    await db.into(db.studyEvents).insert(
      StudyEventsCompanion.insert(
        id: 'r3',
        eventType: 'review_answer',
        wordId: Value(candidates[0].word.id),
        responseMs: const Value(3000),
        createdAt: '2026-11-20T01:02:00.000Z',
      ),
    );

    await db.into(db.studyEvents).insert(
      StudyEventsCompanion.insert(
        id: 'l1',
        eventType: 'learn_answer',
        wordId: Value(candidates[0].word.id),
        sessionId: const Value('s1'),
        responseMs: const Value(1000),
        createdAt: '2026-11-20T02:00:00.000Z',
      ),
    );
    await db.into(db.studyEvents).insert(
      StudyEventsCompanion.insert(
        id: 'l2',
        eventType: 'learn_answer',
        wordId: Value(candidates[0].word.id),
        sessionId: const Value('s1'),
        responseMs: const Value(2000),
        createdAt: '2026-11-20T02:01:00.000Z',
      ),
    );
    await db.into(db.studyEvents).insert(
      StudyEventsCompanion.insert(
        id: 'l3',
        eventType: 'learn_answer',
        wordId: Value(candidates[0].word.id),
        sessionId: const Value('s2'),
        responseMs: const Value(60000),
        createdAt: '2026-11-20T03:00:00.000Z',
      ),
    );
    await db.into(db.studyEvents).insert(
      StudyEventsCompanion.insert(
        id: 'l4',
        eventType: 'learn_answer',
        wordId: Value(candidates[1].word.id),
        sessionId: const Value('s2'),
        responseMs: const Value(1000),
        createdAt: '2026-11-20T03:01:00.000Z',
      ),
    );

    final history = await repo.loadLoadHistory(
      today: const LocalDate(2026, 11, 21),
      nowUtc: now,
      deckId: deckId,
    );
    expect(history.dueCount, 1);
    expect(history.reviewResponseSeconds, [1, 2, 3]);
    expect(history.newWordSessionSeconds.toSet(), {3, 1});
  });
}
