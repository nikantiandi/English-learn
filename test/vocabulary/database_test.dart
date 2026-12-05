import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late VocabularyDatabase db;

  setUp(() {
    db = VocabularyDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('creates words, senses, decks and reads them back', () async {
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
            senseRank: const Value(1),
          ),
        );
    await db
        .into(db.decks)
        .insert(
          DecksCompanion.insert(
            id: 'd1',
            name: '测试词书',
            isBuiltin: const Value(false),
            createdAt: '2026-11-21T00:00:00.000Z',
          ),
        );
    await db
        .into(db.deckWords)
        .insert(
          DeckWordsCompanion.insert(deckId: 'd1', wordId: 'w1', position: 0),
        );

    final words = await db.select(db.words).get();
    final senses = await db.select(db.senses).get();
    final deckWords = await db.select(db.deckWords).get();

    expect(words.single.lemma, 'abandon');
    expect(senses.single.definition, '放弃；抛弃');
    expect(deckWords.single.position, 0);
  });

  test(
    'creates composite indexes used by wordbook and statistics queries',
    () async {
      final rows = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
          .get();
      final names = rows.map((row) => row.read<String>('name')).toSet();
      expect(names, contains('idx_deck_words_deck_position'));
      expect(names, contains('idx_word_progress_user_due'));
      expect(names, contains('idx_study_events_user_type_created'));
      expect(names, contains('idx_study_events_user_created'));
      expect(names, contains('idx_word_relations_type_from_to'));
    },
  );

  test('event ids are unique (idempotency foundation)', () async {
    Future<void> insertEvent(String id) {
      return db
          .into(db.studyEvents)
          .insert(
            StudyEventsCompanion.insert(
              id: id,
              userId: const Value('local'),
              wordId: const Value('w1'),
              eventType: 'learn_answer',
              createdAt: '2026-11-21T00:00:00.000Z',
            ),
          );
    }

    await insertEvent('e1');
    await expectLater(insertEvent('e1'), throwsA(isA<SqliteException>()));
  });

  test('transaction rollback leaves no partial writes', () async {
    await expectLater(
      db.transaction(() async {
        await db
            .into(db.words)
            .insert(
              WordsCompanion.insert(
                id: 'w2',
                lemma: 'avoid',
                normalizedLemma: 'avoid',
                partOfSpeech: 'v.',
                sourceId: 'test',
                contentLicense: 'original',
                createdAt: '2026-11-21T00:00:00.000Z',
              ),
            );
        throw StateError('boom');
      }),
      throwsA(isA<StateError>()),
    );

    final words = await db.select(db.words).get();
    expect(words, isEmpty);
  });
}
