import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:bilisub_studio/vocabulary/data/repositories/word_repository.dart';
import 'package:bilisub_studio/vocabulary/domain/local_date.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late VocabularyDatabase db;
  late WordRepository repo;

  setUp(() async {
    db = VocabularyDatabase(NativeDatabase.memory());
    repo = WordRepository(db);
    await db
        .into(db.words)
        .insert(
          WordsCompanion.insert(
            id: 'w1',
            lemma: 'abandon',
            normalizedLemma: 'abandon',
            partOfSpeech: 'v.',
            sourceId: 'test',
            contentLicense: 'original',
            createdAt: '2026-11-21T00:00:00.000Z',
          ),
        );
    await db
        .into(db.senses)
        .insert(
          SensesCompanion.insert(
            id: 's1',
            wordId: 'w1',
            definition: '放弃；抛弃',
            partOfSpeech: const Value('v.'),
            example: const Value('They had to abandon the plan.'),
            exampleTranslation: const Value('他们不得不放弃这个计划。'),
            senseRank: const Value(1),
          ),
        );
    await db
        .into(db.words)
        .insert(
          WordsCompanion.insert(
            id: 'w2',
            lemma: 'ability',
            normalizedLemma: 'ability',
            partOfSpeech: 'n.',
            sourceId: 'test',
            contentLicense: 'original',
            createdAt: '2026-11-21T00:00:01.000Z',
          ),
        );
    await db
        .into(db.senses)
        .insert(
          SensesCompanion.insert(
            id: 's2',
            wordId: 'w2',
            definition: '能力',
            senseRank: const Value(1),
          ),
        );
    await db
        .into(db.decks)
        .insert(
          DecksCompanion.insert(
            id: 'd1',
            name: '测试词书',
            isBuiltin: const Value(true),
            createdAt: '2026-11-21T00:00:00.000Z',
          ),
        );
    await db
        .into(db.deckWords)
        .insert(
          DeckWordsCompanion.insert(deckId: 'd1', wordId: 'w1', position: 0),
        );
    await db
        .into(db.deckWords)
        .insert(
          DeckWordsCompanion.insert(deckId: 'd1', wordId: 'w2', position: 1),
        );
  });

  tearDown(() async {
    await db.close();
  });

  test('lists decks', () async {
    final decks = await repo.listDecks();
    expect(decks.single.name, '测试词书');
    expect(decks.single.isBuiltin, isTrue);
  });

  test(
    'lists words with primary definition, defaults and pagination',
    () async {
      final page1 = await repo.listWords('d1', limit: 1, offset: 0);
      expect(page1.single.lemma, 'abandon');
      expect(page1.single.primaryDefinition, '放弃；抛弃');
      expect(page1.single.state, CurriculumState.unseen);

      final page2 = await repo.listWords('d1', limit: 1, offset: 1);
      expect(page2.single.lemma, 'ability');
    },
  );

  test('searches by lemma and definition', () async {
    expect((await repo.listWords('d1', query: 'aban')).single.id, 'w1');
    expect((await repo.listWords('d1', query: '能力')).single.id, 'w2');
    expect(await repo.listWords('d1', query: 'zzz'), isEmpty);
  });

  test('filters by state and part of speech', () async {
    await db
        .into(db.wordProgressRows)
        .insert(
          WordProgressRowsCompanion.insert(
            wordId: 'w1',
            curriculumState: const Value('learned'),
            updatedAt: '2026-11-21T00:00:00.000Z',
          ),
        );
    final learned = await repo.listWords(
      'd1',
      stateFilter: CurriculumState.learned,
    );
    expect(learned.single.id, 'w1');
    final nouns = await repo.listWords('d1', partOfSpeech: 'n.');
    expect(nouns.single.id, 'w2');

    await db
        .into(db.senses)
        .insert(
          SensesCompanion.insert(
            id: 's2:2',
            wordId: 'w2',
            definition: 'v. 有能力做',
            partOfSpeech: const Value('v.'),
            senseRank: const Value(2),
          ),
        );
    final verbs = await repo.listWords('d1', partOfSpeech: 'v.');
    expect(verbs.map((word) => word.id), containsAll(['w1', 'w2']));
  });

  test('returns deck counts and word detail', () async {
    final counts = await repo.deckCounts('d1');
    expect(counts.total, 2);
    expect(counts.unseen, 2);

    final detail = await repo.getWordDetail('w1');
    expect(detail, isNotNull);
    expect(detail!.senses.single.definition, '放弃；抛弃');
    expect(detail.senses.single.partOfSpeech, 'v.');
    expect(detail.progress, isNull);
  });

  test(
    'today summary uses local calendar day and computes 7d forecast',
    () async {
      final localEarly = DateTime(2026, 11, 21, 0, 30).toUtc();
      final localMorning = DateTime(2026, 11, 21, 9, 0).toUtc();
      await db
          .into(db.wordProgressRows)
          .insert(
            WordProgressRowsCompanion.insert(
              wordId: 'w1',
              curriculumState: const Value('learning'),
              firstIntroducedAt: Value(localEarly.toIso8601String()),
              updatedAt: localEarly.toIso8601String(),
            ),
          );
      await db
          .into(db.wordProgressRows)
          .insert(
            WordProgressRowsCompanion.insert(
              wordId: 'w2',
              curriculumState: const Value('learned'),
              dueDate: const Value('2026-11-23'),
              baseLearningCompleteAt: Value(localMorning.toIso8601String()),
              updatedAt: localMorning.toIso8601String(),
            ),
          );
      final summary = await repo.todaySummary(
        today: const LocalDate(2026, 11, 21),
        dailyNewGoal: 10,
        nowUtc: localMorning,
        deckId: 'd1',
        dailyReviewLimit: 30,
      );
      expect(summary.introducedToday, 1);
      expect(summary.completedToday, 1);
      expect(summary.dailyNewGoal, 10);
      expect(summary.dueCount, 0);
      expect(summary.learnedCount, 1);
      expect(summary.dailyReviewLimit, 30);
      expect(summary.accuracy7dSamples, 0);
      expect(summary.hasAccuracy7d, isFalse);
      expect(summary.forecast7d, hasLength(7));
      expect(summary.forecast7d[2].count, 1);
    },
  );
}
