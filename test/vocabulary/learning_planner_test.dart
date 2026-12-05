import 'package:bilisub_studio/vocabulary/domain/learning/learning_models.dart';
import 'package:bilisub_studio/vocabulary/domain/learning/learning_planner.dart';
import 'package:bilisub_studio/vocabulary/domain/learning/learning_question_factory.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

LearningCandidate _candidate(
  String id, {
  String pos = 'v.',
  int? rank = 1000,
  String? family,
  int position = 0,
  WordProgress? progress,
}) {
  return LearningCandidate(
    word: Word(
      id: id,
      lemma: id,
      normalizedLemma: id,
      partOfSpeech: pos,
      frequencyRank: rank,
      sourceId: 'test',
      contentLicense: 'original',
    ),
    sense: Sense(
      id: 's-$id',
      wordId: id,
      definition: '释义-$id',
    ),
    deckPosition: position,
    familyId: family,
    progress: progress,
  );
}

void main() {
  test('continuation takes the batch first and new words fill the rest', () {
    final continuation = [_candidate('c1'), _candidate('c2')];
    final fresh = [
      _candidate('n1', position: 0),
      _candidate('n2', position: 1),
      _candidate('n3', position: 2),
    ];
    final selection = LearningPlanner.select(
      continuationPool: continuation,
      newWordPool: fresh,
      introducedToday: 2,
      dailyNewGoal: 10,
      batchSize: 3,
      maxNewByBudget: 10,
    );
    expect(selection.continuation.map((c) => c.word.id), ['c1', 'c2']);
    expect(selection.newWords.map((c) => c.word.id), ['n1']);
  });

  test('new words respect remaining goal and minute budget', () {
    final fresh = [
      _candidate('n1', position: 0),
      _candidate('n2', position: 1),
      _candidate('n3', position: 2),
    ];
    final selection = LearningPlanner.select(
      continuationPool: const [],
      newWordPool: fresh,
      introducedToday: 8,
      dailyNewGoal: 10,
      batchSize: 10,
      maxNewByBudget: 1,
    );
    expect(selection.newWords.length, 1);
    expect(selection.newWords.single.word.id, 'n1');
  });

  test('ignoreDailyGoal lets user add an extra batch after meeting goal', () {
    final fresh = [
      _candidate('n1', position: 0),
      _candidate('n2', position: 1),
    ];
    final blocked = LearningPlanner.select(
      continuationPool: const [],
      newWordPool: fresh,
      introducedToday: 10,
      dailyNewGoal: 10,
      batchSize: 2,
      maxNewByBudget: 2,
      ignoreDailyGoal: false,
    );
    expect(blocked.newWords, isEmpty);

    final extra = LearningPlanner.select(
      continuationPool: const [],
      newWordPool: fresh,
      introducedToday: 10,
      dailyNewGoal: 10,
      batchSize: 2,
      maxNewByBudget: 2,
      ignoreDailyGoal: true,
    );
    expect(extra.newWords.map((c) => c.word.id), ['n1', 'n2']);
  });

  test('frequency mode prioritizes smaller frequencyRank before deckPosition', () {
    final fresh = [
      _candidate('rare', rank: 5000, position: 0),
      _candidate('common', rank: 100, position: 1),
      _candidate('unranked', rank: null, position: 2),
    ];
    final selection = LearningPlanner.select(
      continuationPool: const [],
      newWordPool: fresh,
      introducedToday: 0,
      dailyNewGoal: 10,
      batchSize: 3,
      maxNewByBudget: 3,
      wordOrder: WordOrderMode.frequency,
    );
    expect(
      selection.newWords.map((c) => c.word.id),
      ['common', 'rare', 'unranked'],
    );
  });

  test('shuffled mode reorders deterministically for a given seed', () {
    final fresh = [
      for (var i = 0; i < 8; i++) _candidate('w$i', position: i),
    ];
    final a = LearningPlanner.select(
      continuationPool: const [],
      newWordPool: fresh,
      introducedToday: 0,
      dailyNewGoal: 10,
      batchSize: 8,
      maxNewByBudget: 8,
      wordOrder: WordOrderMode.shuffled,
      shuffleSeed: 42,
    );
    final b = LearningPlanner.select(
      continuationPool: const [],
      newWordPool: fresh,
      introducedToday: 0,
      dailyNewGoal: 10,
      batchSize: 8,
      maxNewByBudget: 8,
      wordOrder: WordOrderMode.shuffled,
      shuffleSeed: 42,
    );
    final idsA = a.newWords.map((c) => c.word.id).toList();
    expect(idsA, b.newWords.map((c) => c.word.id).toList());
    expect(idsA, isNot(['w0', 'w1', 'w2', 'w3', 'w4', 'w5', 'w6', 'w7']));
  });

  test('a family run stops at two and defers to another family', () {
    final family = [
      _candidate('f1', family: 'fam', position: 0),
      _candidate('f2', family: 'fam', position: 1),
      _candidate('f3', family: 'fam', position: 2),
      _candidate('a1', family: 'other', position: 3),
    ];
    final selection = LearningPlanner.select(
      continuationPool: const [],
      newWordPool: family,
      introducedToday: 0,
      dailyNewGoal: 10,
      batchSize: 3,
      maxNewByBudget: 10,
    );
    expect(selection.newWords.map((c) => c.word.id), ['f1', 'f2', 'a1']);
  });

  test('family may repeat only when no other family is available', () {
    final onlyFamily = [
      _candidate('f1', family: 'fam', position: 0),
      _candidate('f2', family: 'fam', position: 1),
      _candidate('f3', family: 'fam', position: 2),
    ];
    final selection = LearningPlanner.select(
      continuationPool: const [],
      newWordPool: onlyFamily,
      introducedToday: 0,
      dailyNewGoal: 10,
      batchSize: 3,
      maxNewByBudget: 10,
    );
    expect(selection.newWords.map((c) => c.word.id), ['f1', 'f2', 'f3']);
  });

  test('meaning choice is skipped when no credible distractor exists', () {
    final one = [_candidate('w1', position: 0)];
    final options = LearningQuestionFactory.choiceOptions(
      seed: 's1|w1',
      word: one.single,
      pool: one,
    );
    expect(options, isNull);
  });

  group('meaning choice', () {
    final word = _candidate('w1', pos: 'v.', rank: 900, position: 0);
    final pool = [
      word,
      _candidate('w2', pos: 'v.', rank: 950, position: 1),
      _candidate('w3', pos: 'v.', rank: 970, position: 2),
      _candidate('w4', pos: 'n.', rank: 2000, position: 3),
      _candidate('w5', pos: 'n.', rank: 2100, position: 4),
    ];

    test('options are unique and deterministic from session and word', () {
      final a = LearningQuestionFactory.meaningChoice(
        sessionId: 's1',
        itemId: 'i1',
        word: word,
        distractorPool: pool,
      );
      final b = LearningQuestionFactory.meaningChoice(
        sessionId: 's1',
        itemId: 'i1',
        word: word,
        distractorPool: pool,
      );
      final c = LearningQuestionFactory.meaningChoice(
        sessionId: 's2',
        itemId: 'i1',
        word: word,
        distractorPool: pool,
      );
      expect(a, isNotNull);
      expect(a!.options, b!.options);
      expect(a.options.toSet().length, a.options.length);
      expect(a.options[a.correctOptionIndex!], '释义-w1');
      expect(a.options, isNot(c!.options));
    });

    test('prefers same part of speech and degrades to fewer options', () {
      final item = LearningQuestionFactory.meaningChoice(
        sessionId: 's1',
        itemId: 'i1',
        word: word,
        distractorPool: pool.take(3).toList(),
      );
      expect(item, isNotNull);
      expect(item!.options.length, 3);
      expect(item.options, containsAll(['释义-w2', '释义-w3']));

      final degraded = LearningQuestionFactory.meaningChoice(
        sessionId: 's1',
        itemId: 'i1',
        word: word,
        distractorPool: [word, pool[1]],
      );
      expect(degraded!.options.length, 2);
    });
  });
}
