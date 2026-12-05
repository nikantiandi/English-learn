import 'package:bilisub_studio/vocabulary/application/vocabulary_controller.dart';
import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:bilisub_studio/vocabulary/data/import/wordbook_draft.dart';
import 'package:bilisub_studio/vocabulary/data/repositories/settings_repository.dart';
import 'package:bilisub_studio/vocabulary/domain/clock.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

const _seed = '''
{
  "version": 1,
  "name": "测试词书",
  "description": "test",
  "license": "original",
  "words": [
    {
      "lemma": "abandon",
      "pronunciation": "/əˈbændən/",
      "part_of_speech": "v.",
      "frequency_rank": 1200,
      "senses": [{"definition": "放弃", "example": "They abandon it.", "example_translation": "他们放弃它。"}]
    }
  ]
}
''';

const _secondSeed = '''
[
  {"word": "abandon", "meaning": "vt. 放弃；抛弃"},
  {"word": "ability", "meaning": "n. 能力"}
]
''';

void main() {
  late VocabularyDatabase db;
  late VocabularyController controller;

  setUp(() async {
    db = VocabularyDatabase(NativeDatabase.memory());
    controller = VocabularyController(
      db: db,
      clock: FixedClock(DateTime(2026, 11, 21, 9)),
    );
    await controller.init();
  });

  tearDown(() async {
    controller.dispose();
  });

  test('starts with an empty local word bank', () async {
    expect(controller.error, isNull);
    expect(controller.loading, isFalse);
    expect(controller.deckSummaries, isEmpty);
    expect(controller.selectedDeckId, isNull);
    expect(controller.hasDecks, isFalse);
    expect(controller.today, isNotNull);
    expect(controller.today!.introducedToday, 0);
    expect(controller.today!.dueCount, 0);
  });

  test('imports a wordbook and selects it', () async {
    final outcome = await controller.importWordbook(
      fileName: '测试词书.json',
      content: _seed,
    );

    expect(controller.error, isNull);
    expect(controller.deckSummaries.single.name, '测试词书');
    expect(controller.deckSummaries.single.total, 1);
    expect(controller.selectedDeckId, outcome.deckId);
    expect(controller.today, isNotNull);
    expect(controller.today!.dailyNewGoal, 10);
  });

  test('keeps the last selected deck in settings', () async {
    final first = await controller.importWordbook(
      fileName: '第一本.json',
      content: _seed,
    );
    final second = await controller.importWordbook(
      fileName: '第二本.json',
      content: _secondSeed,
    );
    expect(controller.selectedDeckId, second.deckId);

    await controller.selectDeck(first.deckId);
    expect(controller.selectedDeckId, first.deckId);
    expect(
      await SettingsRepository(db).read('selected_deck_id'),
      first.deckId,
    );
  });

  test(
    're-importing an existing word reuses the entry and its progress',
    () async {
      await controller.importWordbook(fileName: '第一本.json', content: _seed);
      final outcome = await controller.importWordbook(
        fileName: '第二本.json',
        content: _secondSeed,
      );

      expect(outcome.wordCount, 2);
      expect(outcome.reusedWords, 1);
      expect(outcome.newWords, 1);
      final words = await db.select(db.words).get();
      expect(words.length, 2);
    },
  );

  test('today metrics follow the selected deck', () async {
    final first = await controller.importWordbook(
      fileName: '第一本.json',
      content: _seed,
    );
    final second = await controller.importWordbook(
      fileName: '第二本.json',
      content: _secondSeed,
    );
    expect(controller.selectedDeckId, second.deckId);
    expect(controller.today!.learnedCount, 0);

    await controller.selectDeck(first.deckId);
    expect(controller.selectedDeck!.total, 1);
    expect(controller.today!.learnedCount, 0);
    expect(controller.deckSummaries.length, 2);
  });

  test(
    'deleting a deck removes its words and falls back to another deck',
    () async {
      final first = await controller.importWordbook(
        fileName: '第一本.json',
        content: _seed,
      );
      final second = await controller.importWordbook(
        fileName: '第二本.json',
        content: _secondSeed,
      );
      expect(controller.deckSummaries.length, 2);

      await controller.deleteDeck(second.deckId);
      expect(controller.deckSummaries.single.id, first.deckId);
      expect(controller.selectedDeckId, first.deckId);
      // 「ability」只属于被删掉的那本，词条本身也该消失。
      final words = await db.select(db.words).get();
      expect(words.map((word) => word.lemma), ['abandon']);

      await controller.deleteDeck(first.deckId);
      expect(controller.deckSummaries, isEmpty);
      expect(controller.selectedDeckId, isNull);
      expect(await db.select(db.words).get(), isEmpty);
    },
  );

  test('rejects a file that has no readable words', () async {
    await expectLater(
      controller.importWordbook(fileName: 'bad.json', content: 'not json'),
      throwsA(isA<WordbookParseException>()),
    );
    expect(controller.importing, isFalse);
    expect(controller.deckSummaries, isEmpty);
  });
}
