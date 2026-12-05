import 'package:bilisub_studio/vocabulary/domain/learning/learning_models.dart';
import 'package:bilisub_studio/vocabulary/domain/local_date.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

WordProgress _progress({
  int correct = 2,
  List<LocalDate> days = const [],
  CurriculumState state = CurriculumState.learning,
  int intervalDays = 0,
  LocalDate? dueDate,
}) {
  return WordProgress(
    wordId: 'w1',
    curriculumState: state,
    consecutiveCorrect: correct,
    streakDays: days,
    intervalDays: intervalDays,
    dueDate: dueDate,
    updatedAt: DateTime.utc(2026, 11, 21, 1),
  );
}

const _snapshots = [
  LearningWordSnapshot(
    wordId: 'w1',
    lemma: 'abandon',
    partOfSpeech: 'v.',
    definition: '放弃；抛弃',
    example: 'They abandon it.',
    exampleTranslation: '他们放弃它。',
    isNew: true,
  ),
  LearningWordSnapshot(
    wordId: 'w2',
    lemma: 'ability',
    partOfSpeech: 'n.',
    definition: '能力',
    isNew: true,
  ),
];

void main() {
  test('session plan round-trips queue items, stats, finished and known words',
      () {
    final plan = LearningSessionPlan(
      id: 's1',
      deckId: 'd1',
      startedAt: DateTime.utc(2026, 11, 21, 1),
      targetCount: 3,
      batchSize: 10,
      words: const [
        LearningWordSnapshot(
          wordId: 'w1',
          lemma: 'abandon',
          partOfSpeech: 'v.',
          definition: '放弃；抛弃',
          example: 'They abandon it.',
          exampleTranslation: '他们放弃它。',
          isNew: true,
          initialLevel: 1,
        ),
        LearningWordSnapshot(
          wordId: 'w2',
          lemma: 'ability',
          partOfSpeech: 'n.',
          definition: '能力',
          isNew: true,
        ),
      ],
      queue: const [
        LearningQueueItem(
          id: 'w1|L1|A0',
          wordId: 'w1',
          kind: LearningStepKind.meaningChoice,
          round: 2,
          options: ['放弃；抛弃', '能力'],
          correctOptionIndex: 0,
          hintUsed: true,
          submitted: true,
          selectedOptionIndex: 0,
          wasCorrect: true,
          dueTurn: 7,
        ),
      ],
      pendingWordIds: const ['w4', 'w5'],
      windowSize: 4,
      turn: 3,
      stats: const {
        'w1': LearningWordStats(
          answers: 2,
          correct: 1,
          fails: 1,
          hintUsed: true,
          lastAnswerMs: 5400,
        ),
      },
      finishedWordIds: const ['w2'],
      knownWordIds: const ['w3'],
    );

    final decoded = LearningSessionPlan.tryParse(plan.toJson());
    expect(decoded, isNotNull);
    expect(decoded!.id, 's1');
    expect(decoded.words, hasLength(2));
    expect(decoded.words.first.lemma, 'abandon');
    expect(decoded.words.first.initialLevel, 1);
    expect(decoded.queue.first.hintUsed, isTrue);
    expect(decoded.queue.first.selectedOptionIndex, 0);
    expect(decoded.queue.first.round, 2);
    expect(decoded.queue.first.dueTurn, 7);
    expect(decoded.pendingWordIds, ['w4', 'w5']);
    expect(decoded.windowSize, 4);
    expect(decoded.turn, 3);
    expect(decoded.statsFor('w1').fails, 1);
    expect(decoded.statsFor('w1').lastAnswerMs, 5400);
    expect(decoded.finishedWordIds, ['w2']);
    expect(decoded.knownWordIds, ['w3']);
    expect(decoded.finishedCount, 2);
    expect(decoded.targetCount, 3);
    expect(decoded.progress, closeTo(2 / 3, 0.001));
    expect(decoded.wordFor('w2')?.definition, '能力');
  });

  test('legacy version 2 flat 10-word queue auto-migrates into 4-word window',
      () {
    final words = [
      for (var i = 1; i <= 10; i++)
        '{"wordId":"w$i","lemma":"word$i","partOfSpeech":"v.","definition":"义$i","isNew":true}',
    ].join(',');
    final queue = [
      for (var i = 1; i <= 10; i++)
        '{"id":"w$i|L2|A2","wordId":"w$i","kind":"finalTest","round":3}',
    ].join(',');
    final legacyFlatV2 = '{"version":2,"id":"s-flat","deckId":"d1",'
        '"startedAt":"2026-11-21T01:00:00.000Z","targetCount":10,'
        '"batchSize":10,"words":[$words],"queue":[$queue]}';

    expect(LearningSessionPlan.isLegacyVersion2Json(legacyFlatV2), isTrue);
    final decoded = LearningSessionPlan.tryParse(legacyFlatV2);
    expect(decoded, isNotNull);
    expect(decoded!.queue.length, 4);
    expect(decoded.queue.map((e) => e.wordId), ['w1', 'w2', 'w3', 'w4']);
    expect(decoded.pendingWordIds, ['w5', 'w6', 'w7', 'w8', 'w9', 'w10']);
    // 退回待入队池的词保留了第 3 关（initialLevel = 2），滑入窗口时不会丢失进度。
    expect(decoded.wordFor('w5')!.initialLevel, 2);
    expect(decoded.wordFor('w10')!.initialLevel, 2);
    // 重新序列化升级为 version: 3。
    expect(LearningSessionPlan.isLegacyVersion2Json(decoded.toJson()), isFalse);
  });

  test('legacy version 2 sessions without sliding-window fields decode safely',
      () {
    const legacyV2 = '{"version":2,"id":"s-old","deckId":"d1",'
        '"startedAt":"2026-11-21T01:00:00.000Z","targetCount":1,'
        '"batchSize":10,"words":[{"wordId":"w1","lemma":"abandon",'
        '"partOfSpeech":"v.","definition":"放弃","isNew":true}],'
        '"queue":[{"id":"w1|L0|A0","wordId":"w1","kind":"meaningChoice","round":1}]}';
    final decoded = LearningSessionPlan.tryParse(legacyV2);
    expect(decoded, isNotNull);
    expect(decoded!.pendingWordIds, isEmpty);
    expect(decoded.windowSize, 4);
    expect(decoded.turn, 0);
    expect(decoded.queue.single.dueTurn, 0);
    expect(decoded.words.single.initialLevel, 0);
  });

  test('buildLearningSummary with onlyTouched excludes untouched pending words',
      () {
    final plan = LearningSessionPlan(
      id: 's1',
      deckId: 'd1',
      startedAt: DateTime.utc(2026, 11, 21, 1),
      targetCount: 2,
      batchSize: 2,
      words: _snapshots,
      queue: const [],
      pendingWordIds: const ['w2'],
      stats: const {'w1': LearningWordStats(answers: 3, correct: 3)},
      finishedWordIds: const ['w1'],
    );
    final summary = buildLearningSummary(
      plan: plan,
      progressByWordId: {
        'w1': _progress(
          correct: 3,
          state: CurriculumState.learned,
          intervalDays: 3,
          dueDate: const LocalDate(2026, 11, 24),
        ),
      },
      finishedAt: DateTime.utc(2026, 11, 21, 2),
      onlyTouched: true,
    );
    expect(summary.entries.map((e) => e.wordId), ['w1']);
  });

  test('version 1 sessions are rejected so stale static queues are dropped', () {
    const legacy = '{"version":1,"id":"s1","deckId":"d1",'
        '"startedAt":"2026-11-21T01:00:00.000Z","targetCount":1,'
        '"batchSize":1,"words":[],"queue":[]}';
    expect(LearningSessionPlan.tryParse(legacy), isNull);
  });

  test('summary uses recorded stats instead of rescanning the queue', () {
    final plan = LearningSessionPlan(
      id: 's1',
      deckId: 'd1',
      startedAt: DateTime.utc(2026, 11, 21, 1),
      targetCount: 2,
      batchSize: 10,
      words: _snapshots,
      queue: const [],
      stats: const {
        'w1': LearningWordStats(answers: 3, correct: 2, fails: 1),
        'w2': LearningWordStats(answers: 3, correct: 3, fails: 0),
      },
      finishedWordIds: const ['w2'],
    );
    final summary = buildLearningSummary(
      plan: plan,
      progressByWordId: {
        'w1': _progress(correct: 1),
        'w2': _progress(
          correct: 3,
          state: CurriculumState.learned,
          intervalDays: 3,
          dueDate: const LocalDate(2026, 11, 24),
        ),
      },
      finishedAt: DateTime.utc(2026, 11, 21, 2),
    );

    expect(summary.entries.length, 2);
    final learned = summary.entries.first;
    expect(learned.wordId, 'w2');
    expect(learned.baseLearningComplete, isTrue);
    expect(learned.intervalDays, 3);
    expect(learned.remainingCorrect, 0);

    final partial = summary.entries.last;
    expect(partial.scoredCount, 3);
    expect(partial.correctCount, 2);
    expect(partial.failCount, 1);
    expect(partial.remainingCorrect, 2);
    expect(partial.baseLearningComplete, isFalse);
    expect(partial.dueAt, isNull);

    expect(summary.correctCount, 5);
    expect(summary.scoredCount, 6);
    expect(summary.completedCount, 1);
    expect(LearningSummary.tryParse(summary.toJson())!.entries.length, 2);
  });

  test('dueLabel reports relative days from today', () {
    final today = const LocalDate(2026, 11, 21);
    expect(dueLabel(null, today), '尚未排期');
    expect(dueLabel(DateTime(2026, 11, 21, 20), today), '今天');
    expect(dueLabel(DateTime(2026, 11, 22, 9), today), '明天');
    expect(dueLabel(DateTime(2026, 11, 26, 9), today), '5 天后');
    expect(dueLabel(DateTime(2026, 11, 19, 9), today), '已逾期 2 天');
  });
}
