import 'package:bilisub_studio/vocabulary/domain/learning/learning_engine.dart';
import 'package:bilisub_studio/vocabulary/domain/learning/learning_models.dart';
import 'package:bilisub_studio/vocabulary/domain/local_date.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

LearningCandidate _candidate(String id, {int position = 0}) {
  return LearningCandidate(
    word: Word(
      id: id,
      lemma: id,
      normalizedLemma: id,
      partOfSpeech: 'v.',
      frequencyRank: 1000,
      sourceId: 'test',
      contentLicense: 'original',
    ),
    sense: Sense(id: 's-$id', wordId: id, definition: '释义-$id'),
    deckPosition: position,
  );
}

LearningQueueItem _item(String wordId, int level, int answers) {
  return LearningQueueItem(
    id: LearningEngine.itemId(wordId, level, answers),
    wordId: wordId,
    kind: LearningStepKindX.forLevel(level, spelling: false, hasExample: false),
    round: level + 1,
  );
}

WordProgress _fresh(String wordId) {
  return WordProgress(
    wordId: wordId,
    firstIntroducedAt: DateTime.utc(2026, 11, 21, 1),
    updatedAt: DateTime.utc(2026, 11, 21, 1),
  );
}

final _today = const LocalDate(2026, 11, 21);
final _now = DateTime.utc(2026, 11, 21, 9);

LearningSessionPlan _planFor(List<LearningCandidate> words) {
  return LearningEngine.buildPlan(
    sessionId: 's1',
    deckId: 'd1',
    startedAt: _now,
    batchSize: words.length,
    selection: LearningSelection(continuation: const [], newWords: words),
    questionBuilder: (candidate) => [_item(candidate.word.id, 0, 0)],
  );
}

LearningAnswerResult _apply(
  LearningSessionPlan plan,
  WordProgress progress, {
  required bool correct,
  bool hintUsed = false,
  int elapsedMs = 3000,
}) {
  return LearningEngine.apply(
    plan: plan,
    progress: progress,
    wasCorrect: correct,
    hintUsed: hintUsed,
    elapsedMs: elapsedMs,
    nowUtc: _now,
    today: _today,
    spelling: false,
    enableFuzz: false,
    itemBuilder: _item,
  );
}

void main() {
  test('buildPlan seeds one level-0 choice per word in deck order', () {
    final plan = _planFor([_candidate('w1'), _candidate('w2', position: 1)]);
    expect(plan.targetCount, 2);
    expect(plan.queue.map((item) => item.wordId), ['w1', 'w2']);
    expect(
      plan.queue.every((item) => item.kind == LearningStepKind.meaningChoice),
      isTrue,
    );
    expect(plan.words.every((word) => word.isNew), isTrue);
    expect(plan.stats, isEmpty);
    expect(plan.finishedWordIds, isEmpty);
  });

  test('forLevel selects differentiated step kinds with and without examples', () {
    expect(
      LearningStepKindX.forLevel(0, spelling: false, hasExample: false),
      LearningStepKind.meaningChoice,
    );
    expect(
      LearningStepKindX.forLevel(1, spelling: false, hasExample: false),
      LearningStepKind.lemmaRecall,
    );
    expect(
      LearningStepKindX.forLevel(1, spelling: false, hasExample: true),
      LearningStepKind.delayedRecall,
    );
    expect(
      LearningStepKindX.forLevel(1, spelling: true, hasExample: true),
      LearningStepKind.spelling,
    );
    expect(
      LearningStepKindX.forLevel(2, spelling: false, hasExample: false),
      LearningStepKind.finalTest,
    );
  });

  test('a correct answer marks the head and appends lemmaRecall to the tail',
      () {
    final plan = _planFor([_candidate('w1'), _candidate('w2', position: 1)]);
    final result = _apply(plan, _fresh('w1'), correct: true);
    final next = LearningEngine.advance(result.plan);

    expect(result.consecutiveCorrect, 1);
    expect(result.completed, isFalse);
    expect(result.nextDueLabel, isNull);
    expect(next.queue.map((item) => item.wordId), ['w2', 'w1']);
    final appended = next.queue.last;
    expect(appended.kind, LearningStepKind.lemmaRecall);
    expect(appended.round, 2);
    expect(next.statsFor('w1').answers, 1);
    expect(next.statsFor('w1').correct, 1);
  });

  test('a wrong answer resets to level 0 and requeues behind the other word',
      () {
    final plan = _planFor([_candidate('w1'), _candidate('w2', position: 1)]);
    var current = plan;
    var w1 = _fresh('w1');
    var w2 = _fresh('w2');

    final first = _apply(current, w1, correct: true);
    current = LearningEngine.advance(first.plan);
    w1 = first.progress;

    final second = _apply(current, w2, correct: true);
    current = LearningEngine.advance(second.plan);
    w2 = second.progress;
    expect(w2.consecutiveCorrect, 1);

    expect(current.queue.first.wordId, 'w1');
    expect(current.queue.first.kind, LearningStepKind.lemmaRecall);

    final wrong = _apply(current, w1, correct: false);
    expect(wrong.consecutiveCorrect, 0);
    expect(wrong.plan.statsFor('w1').fails, 1);
    final next = LearningEngine.advance(wrong.plan);
    expect(next.queue.map((item) => item.wordId), ['w2', 'w1']);
    final retry = next.queue.last;
    expect(retry.kind, LearningStepKind.meaningChoice);
    expect(retry.round, 1);
  });

  test('three correct answers complete the word and write FSRS schedule', () {
    final plan = _planFor([_candidate('w1')]);
    var current = plan;
    var word = _fresh('w1');
    LearningAnswerResult? last;
    for (var i = 0; i < 3; i++) {
      final step = _apply(current, word, correct: true);
      current = LearningEngine.advance(step.plan);
      word = step.progress;
      last = step;
    }

    expect(last!.completed, isTrue);
    expect(word.curriculumState, CurriculumState.learned);
    expect(word.fsrsStability, greaterThan(0));
    expect(word.fsrsDifficulty, inInclusiveRange(1.0, 10.0));
    expect(word.intervalDays, greaterThanOrEqualTo(1));
    expect(word.dueDate, _today.addDays(word.intervalDays));
    expect(current.finishedWordIds, ['w1']);
    expect(current.queue, isEmpty);
  });

  test('a word that was answered wrong comes back tomorrow', () {
    final plan = _planFor([_candidate('w1')]);
    var current = plan;
    var word = _fresh('w1');

    final wrong = _apply(current, word, correct: false);
    current = LearningEngine.advance(wrong.plan);
    word = wrong.progress;
    expect(word.consecutiveCorrect, 0);

    for (var i = 0; i < 3; i++) {
      final step = _apply(current, word, correct: true);
      current = LearningEngine.advance(step.plan);
      word = step.progress;
    }
    expect(word.curriculumState, CurriculumState.learned);
    expect(word.intervalDays, 1);
    expect(word.dueDate, const LocalDate(2026, 11, 22));
  });

  test('a hinted answer does not count toward the streak', () {
    final plan = _planFor([_candidate('w1')]);
    var current = plan;
    var word = _fresh('w1');
    for (var i = 0; i < 3; i++) {
      final step = _apply(current, word, correct: true, hintUsed: i == 0);
      current = LearningEngine.advance(step.plan);
      word = step.progress;
    }
    expect(word.consecutiveCorrect, 2);
    expect(word.curriculumState, CurriculumState.learning);
    expect(current.finishedWordIds, isEmpty);
    expect(current.queue, isNotEmpty);
  });

  test('a slow final answer downgrades initial rating to hard', () {
    final plan = _planFor([_candidate('w1')]);
    var current = plan;
    var word = _fresh('w1');
    for (var i = 0; i < 3; i++) {
      final step = _apply(
        current,
        word,
        correct: true,
        elapsedMs: i == 2 ? 12000 : 2000,
      );
      current = LearningEngine.advance(step.plan);
      word = step.progress;
    }
    expect(word.lastRating, Rating.hard);
  });

  test('inserts a non-scored filler card when only one struggling word remains',
      () {
    var plan = _planFor([_candidate('w1'), _candidate('w2', position: 1)]);
    var w1 = _fresh('w1');
    var w2 = _fresh('w2');

    // 把 w1 直接完成，w2 答错留在最后。
    plan = plan.copyWith(finishedWordIds: ['w1']);
    final remainingOnlyW2 = plan.copyWith(
      queue: [plan.queue.last],
    );
    final wrong = _apply(remainingOnlyW2, w2, correct: false);
    final next = LearningEngine.advance(wrong.plan);

    expect(next.queue.length, 2);
    expect(next.queue.first.isFiller, isTrue);
    expect(next.queue.first.wordId, 'w1');
    expect(next.queue.last.wordId, 'w2');

    // 答完穿插卡不会改写 w1 的进度，也不会额外入队。
    final fillerStep = _apply(next, w1, correct: true);
    expect(fillerStep.isFiller, isTrue);
    expect(fillerStep.progress, w1);
    final afterFiller = LearningEngine.advance(fillerStep.plan);
    expect(afterFiller.queue.single.wordId, 'w2');
  });

  test('markKnown drops remaining cards and records knownWordIds', () {
    final plan = _planFor([_candidate('w1'), _candidate('w2', position: 1)]);
    final next = LearningEngine.markKnown(plan, 'w1');
    expect(next.queue.map((e) => e.wordId), ['w2']);
    expect(next.knownWordIds, ['w1']);
    expect(next.finishedCount, 1);
  });

  group('sliding window & expanding retrieval', () {
    List<LearningCandidate> tenWords() => [
      for (var i = 1; i <= 10; i++) _candidate('w$i', position: i - 1),
    ];

    test('seeds only the initial 4-word window and keeps rest in pendingWordIds',
        () {
      final plan = _planFor(tenWords());
      expect(plan.targetCount, 10);
      expect(plan.windowSize, LearningEngine.defaultWindowSize);
      expect(plan.queue.map((item) => item.wordId), ['w1', 'w2', 'w3', 'w4']);
      expect(plan.queue.map((item) => item.dueTurn), [0, 1, 2, 3]);
      expect(plan.pendingWordIds, ['w5', 'w6', 'w7', 'w8', 'w9', 'w10']);
      expect(plan.inFlightCount, 4);
      expect(plan.activeLearningCount, 4);
    });

    test('failing a word at L0 brings it back within 2-3 cards instead of tail',
        () {
      var plan = _planFor(tenWords());
      final progress = {for (var i = 1; i <= 10; i++) 'w$i': _fresh('w$i')};

      // Turn 0: w1 答错 → 应插在 2 张卡之后（w2, w3 之后立刻重现）。
      final firstFail = _apply(plan, progress['w1']!, correct: false);
      progress['w1'] = firstFail.progress;
      expect(firstFail.nextGapCards, 2);
      plan = LearningEngine.advance(firstFail.plan);

      // 走 2 张卡（w2, w3）后，第 3 张必须就是 w1。
      final seenBeforeW1 = <String>[];
      for (var step = 0; step < 5; step++) {
        final head = plan.queue.first;
        if (head.wordId == 'w1') break;
        seenBeforeW1.add(head.wordId);
        final res = _apply(plan, progress[head.wordId]!, correct: true);
        progress[head.wordId] = res.progress;
        plan = LearningEngine.advance(res.plan);
      }
      expect(seenBeforeW1.length, inInclusiveRange(2, 3));
      expect(plan.queue.first.wordId, 'w1');
      expect(plan.queue.first.round, 1);

      // 再次答错 w1 → 回炉间隔调整为 3 张卡（仍落在 2–3 区间）。
      final secondFail = _apply(plan, progress['w1']!, correct: false);
      expect(secondFail.nextGapCards, inInclusiveRange(2, 3));
    });

    test(
      'clean 10-word session enforces strict <=5 in-flight window, fast first '
      'graduation, expanding intervals, and zero back-to-back repeats',
      () {
        var plan = _planFor(tenWords());
        final progress = {for (var i = 1; i <= 10; i++) 'w$i': _fresh('w$i')};
        final lastSeenTurn = <String, int>{};
        final lastLevel = <String, int>{};
        final seenWords = <String>{};
        final l1Gaps = <int>[];
        final l2Gaps = <int>[];
        var maxActiveL01 = 0;
        var maxInFlight = 0;
        int? firstGradStep;
        int? wordsSeenBeforeFirstGrad;
        String? previousWordId;

        var step = 0;
        while (!plan.isFinished && step < 100) {
          final head = plan.queue.first;
          expect(head.wordId, isNot(previousWordId));
          previousWordId = head.wordId;
          seenWords.add(head.wordId);

          if (lastSeenTurn.containsKey(head.wordId)) {
            final gap = step - lastSeenTurn[head.wordId]! - 1;
            if (lastLevel[head.wordId] == 0 && head.round == 2) {
              l1Gaps.add(gap);
            } else if (lastLevel[head.wordId] == 1 && head.round == 3) {
              l2Gaps.add(gap);
            }
          }
          lastSeenTurn[head.wordId] = step;
          lastLevel[head.wordId] = head.round - 1;

          final res = _apply(plan, progress[head.wordId]!, correct: true);
          progress[head.wordId] = res.progress;
          if (res.completed && firstGradStep == null) {
            firstGradStep = step;
            wordsSeenBeforeFirstGrad = seenWords.length;
          }
          plan = LearningEngine.advance(res.plan);

          if (plan.activeLearningCount > maxActiveL01) {
            maxActiveL01 = plan.activeLearningCount;
          }
          if (plan.inFlightCount > maxInFlight) {
            maxInFlight = plan.inFlightCount;
          }
          step++;
        }

        expect(plan.isFinished, isTrue);
        expect(plan.finishedWordIds.length, 10);
        expect(step, 30);
        // 严守 Cowan 4±1 窗口上限：同时在途绝不超过 5 词；第 1 词只需见过 5 词即毕业！
        expect(maxActiveL01, inInclusiveRange(4, 5));
        expect(maxInFlight, lessThanOrEqualTo(LearningEngine.maxInFlightWords));
        expect(firstGradStep, lessThanOrEqualTo(11));
        expect(wordsSeenBeforeFirstGrad, lessThanOrEqualTo(5));
        // 非收尾的前 8 个词的 L1 间隔全部落在 4–6 区间；L2 在流水线运转后拉长到 7+。
        expect(l1Gaps.length, 10);
        for (final gap in l1Gaps.take(8)) {
          expect(gap, inInclusiveRange(4, 6));
        }
        expect(l2Gaps.length, 10);
        expect(l2Gaps.reduce((a, b) => a > b ? a : b), greaterThanOrEqualTo(7));
      },
    );

    test('mixed errors on 20-word session complete cleanly without back-to-back',
        () {
      final twenty = [
        for (var i = 1; i <= 20; i++) _candidate('w$i', position: i - 1),
      ];
      var plan = _planFor(twenty);
      final progress = {for (var i = 1; i <= 20; i++) 'w$i': _fresh('w$i')};
      final failedOnce = <String>{};
      String? prevWordId;
      var steps = 0;

      while (!plan.isFinished && steps < 250) {
        final head = plan.queue.first;
        if (!head.isFiller) {
          expect(head.wordId, isNot(prevWordId));
          prevWordId = head.wordId;
        } else {
          prevWordId = null;
        }
        // 让每个偶数词在第 1 次遇到时答错 1 次，验证混合错题下的滑动窗口稳定性。
        final shouldFail =
            !head.isFiller &&
            int.parse(head.wordId.substring(1)).isEven &&
            failedOnce.add(head.wordId);
        final res = _apply(plan, progress[head.wordId]!, correct: !shouldFail);
        progress[head.wordId] = res.progress;
        plan = LearningEngine.advance(res.plan);
        expect(
          plan.inFlightCount,
          lessThanOrEqualTo(LearningEngine.maxInFlightWords),
        );
        steps++;
      }

      expect(plan.isFinished, isTrue);
      expect(plan.finishedWordIds.length, 20);
      expect(progress.values.every((p) => p.curriculumState == CurriculumState.learned), isTrue);
    });

    test('markKnown immediately refills the sliding window from pendingWordIds',
        () {
      final plan = _planFor(tenWords());
      final next = LearningEngine.markKnown(
        plan,
        'w1',
        itemBuilder: _item,
      );
      expect(next.knownWordIds, ['w1']);
      expect(next.queue.map((e) => e.wordId), contains('w5'));
      expect(next.queue.length, 4);
      expect(next.pendingWordIds, ['w6', 'w7', 'w8', 'w9', 'w10']);
    });

    test('continuation words waiting in pendingWordIds preserve initialLevel',
        () {
      final continuations = [
        for (var i = 1; i <= 5; i++)
          LearningCandidate(
            word: _candidate('c$i', position: i - 1).word,
            sense: _candidate('c$i', position: i - 1).sense,
            deckPosition: i - 1,
            progress: WordProgress(
              wordId: 'c$i',
              curriculumState: CurriculumState.learning,
              consecutiveCorrect: i == 5 ? 2 : 0,
              updatedAt: _now,
            ),
          ),
      ];
      final plan = LearningEngine.buildPlan(
        sessionId: 's-cont',
        deckId: 'd1',
        startedAt: _now,
        batchSize: 5,
        selection: LearningSelection(
          continuation: continuations,
          newWords: const [],
        ),
        questionBuilder: (c) => [_item(c.word.id, c.progress?.consecutiveCorrect ?? 0, 0)],
      );

      expect(plan.pendingWordIds, ['c5']);
      expect(plan.wordFor('c5')!.initialLevel, 2);

      final refilled = LearningEngine.markKnown(plan, 'c1', itemBuilder: _item);
      final c5Item = refilled.queue.firstWhere((item) => item.wordId == 'c5');
      expect(c5Item.round, 3);
      expect(c5Item.kind, LearningStepKind.finalTest);
    });

    test('appendWords extends targetCount and refills window seamlessly', () {
      final plan = _planFor([_candidate('w1'), _candidate('w2', position: 1)]);
      final expanded = LearningEngine.appendWords(
        plan,
        additions: const [
          LearningWordSnapshot(
            wordId: 'w3',
            lemma: 'w3',
            partOfSpeech: 'n.',
            definition: '释义-w3',
            isNew: true,
          ),
          LearningWordSnapshot(
            wordId: 'w4',
            lemma: 'w4',
            partOfSpeech: 'n.',
            definition: '释义-w4',
            isNew: true,
          ),
          LearningWordSnapshot(
            wordId: 'w5',
            lemma: 'w5',
            partOfSpeech: 'n.',
            definition: '释义-w5',
            isNew: true,
          ),
        ],
        itemBuilder: _item,
      );

      expect(expanded.targetCount, 5);
      expect(expanded.queue.map((e) => e.wordId), ['w1', 'w2', 'w3', 'w4']);
      expect(expanded.pendingWordIds, ['w5']);
    });
  });
}
