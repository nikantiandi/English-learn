import 'package:bilisub_studio/vocabulary/domain/learning/learning_models.dart';
import 'package:bilisub_studio/vocabulary/domain/learning/review_models.dart';
import 'package:bilisub_studio/vocabulary/domain/local_date.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

LearningCandidate _candidate(
  String id, {
  Rating? lastRating,
  int interval = 10,
  double stability = 10.0,
  double difficulty = 5.0,
}) {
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
    deckPosition: 0,
    progress: WordProgress(
      wordId: id,
      curriculumState: CurriculumState.learned,
      consecutiveCorrect: 3,
      intervalDays: interval,
      fsrsStability: stability,
      fsrsDifficulty: difficulty,
      dueDate: const LocalDate(2026, 11, 21),
      lastReviewedAt: DateTime.utc(2026, 11, 11),
      lastRating: lastRating,
      firstIntroducedAt: DateTime.utc(2026, 11, 1),
      updatedAt: DateTime.utc(2026, 11, 1),
    ),
  );
}

ReviewQueueItem _reviewItem(String wordId, QuestionType kind, int exposures) {
  return ReviewQueueItem(
    id: ReviewEngine.itemId(wordId, kind, exposures),
    wordId: wordId,
    kind: kind,
  );
}

final _today = const LocalDate(2026, 11, 21);
final _now = DateTime.utc(2026, 11, 21, 9);

ReviewSessionPlan _planFor(
  List<LearningCandidate> words, {
  bool meaningChoice = true,
  bool spelling = true,
}) {
  return ReviewEngine.buildPlan(
    id: 'r1',
    deckId: 'd1',
    startedAt: _now,
    candidates: words,
    meaningChoiceEnabled: meaningChoice,
    spellingEnabled: spelling,
    itemBuilder: (candidate, itemId, kind) => ReviewQueueItem(
      id: itemId,
      wordId: candidate.word.id,
      kind: kind,
    ),
  );
}

ReviewAnswerResult _apply(
  ReviewSessionPlan plan,
  WordProgress progress,
  Rating grade,
) {
  return ReviewEngine.apply(
    plan: plan,
    progress: progress,
    grade: grade,
    nowUtc: _now,
    today: _today,
    enableFuzz: false,
    itemBuilder: _reviewItem,
  );
}

void main() {
  test('question type escalates with previous rating and mature interval', () {
    expect(
      reviewQuestionFor(Rating.good, intervalDays: 5),
      QuestionType.lemmaRecall,
    );
    expect(
      reviewQuestionFor(Rating.good, intervalDays: 14),
      QuestionType.spelling,
    );
    expect(reviewQuestionFor(Rating.hard), QuestionType.meaningChoice);
    expect(reviewQuestionFor(Rating.again), QuestionType.wordToMeaning);
    expect(reviewQuestionFor(null), QuestionType.wordToMeaning);
  });

  test('the two toggles downgrade the harder question types', () {
    expect(
      reviewQuestionFor(Rating.good, intervalDays: 20, spelling: false),
      QuestionType.wordToMeaning,
    );
    expect(
      reviewQuestionFor(Rating.hard, meaningChoice: false),
      QuestionType.wordToMeaning,
    );
    expect(
      reviewQuestionFor(Rating.hard, spelling: false),
      QuestionType.meaningChoice,
    );
    expect(
      reviewQuestionFor(Rating.good, intervalDays: 5, meaningChoice: false),
      QuestionType.lemmaRecall,
    );
  });

  test('a plan built without the optional types only asks 看词想义', () {
    final plan = _planFor([
      _candidate('w1', lastRating: Rating.good, interval: 20),
      _candidate('w2', lastRating: Rating.hard),
      _candidate('w3'),
    ], meaningChoice: false, spelling: false);
    expect(
      plan.queue.map((item) => item.kind).toSet(),
      {QuestionType.wordToMeaning},
    );
  });

  test('buildPlan creates one card per candidate with the right type', () {
    final plan = _planFor([
      _candidate('w1', lastRating: Rating.good, interval: 5),
      _candidate('w2', lastRating: Rating.good, interval: 20),
      _candidate('w3', lastRating: Rating.hard),
      _candidate('w4'),
    ]);
    expect(plan.targetCount, 4);
    expect(plan.queue.map((item) => item.kind), [
      QuestionType.lemmaRecall,
      QuestionType.spelling,
      QuestionType.meaningChoice,
      QuestionType.wordToMeaning,
    ]);
  });

  test('good passes immediately and writes FSRS interval', () {
    final candidate = _candidate('w1');
    final plan = _planFor([candidate]);
    final result = _apply(plan, candidate.progress!, Rating.good);

    expect(result.passed, isTrue);
    expect(result.effectiveGrade, Rating.good);
    expect(result.intervalDays, greaterThan(10));
    expect(result.dueDate, _today.addDays(result.intervalDays!));
    expect(result.plan.done.single.wordId, 'w1');
    expect(result.plan.done.single.grade, Rating.good);

    final next = ReviewEngine.advance(result.plan);
    expect(next.isFinished, isTrue);
  });

  test('forgetting then passing later in the session still schedules as again',
      () {
    final words = [_candidate('w0'), _candidate('w1')];
    var plan = _planFor(words);
    var w0 = words.first.progress!;

    // 首次作答选「忘记了」。
    final first = _apply(plan, w0, Rating.again);
    expect(first.passed, isFalse);
    expect(first.effectiveGrade, Rating.again);
    plan = ReviewEngine.advance(first.plan);

    // 通过 w1。
    final passW1 = _apply(plan, words[1].progress!, Rating.good);
    plan = ReviewEngine.advance(passW1.plan);

    // w0 再次出现时点击「认识」，虽然本轮通过了，但 FSRS 排期必须按首次「忘记了」结算！
    final retry = _apply(plan, w0, Rating.good);
    expect(retry.passed, isTrue);
    expect(retry.grade, Rating.good);
    expect(retry.effectiveGrade, Rating.again);
    expect(retry.intervalDays, 1);
    expect(retry.progress.curriculumState, CurriculumState.relearning);
    expect(retry.progress.lapseCount, 1);
    expect(retry.plan.done.last.grade, Rating.again);
  });

  test('hard then passing later settles with hard effective grade', () {
    final words = [_candidate('w0'), _candidate('w1')];
    var plan = _planFor(words);
    final w0 = words.first.progress!;

    final first = _apply(plan, w0, Rating.hard);
    expect(first.passed, isFalse);
    plan = ReviewEngine.advance(first.plan);

    final passW1 = _apply(plan, words[1].progress!, Rating.good);
    plan = ReviewEngine.advance(passW1.plan);

    final retry = _apply(plan, w0, Rating.good);
    expect(retry.passed, isTrue);
    expect(retry.effectiveGrade, Rating.hard);
    expect(retry.plan.done.last.grade, Rating.hard);
  });

  test('again requeues ten cards later and hard requeues fifteen cards later', () {
    final words = [for (var i = 0; i < 20; i++) _candidate('w$i')];
    final plan = _planFor(words);

    final againResult = _apply(plan, words.first.progress!, Rating.again);
    final retryAgain = againResult.plan.queue[ReviewEngine.failInsertPos];
    expect(retryAgain.wordId, 'w0');
    expect(retryAgain.kind, QuestionType.wordToMeaning);

    final hardResult = _apply(plan, words.first.progress!, Rating.hard);
    final retryHard = hardResult.plan.queue[ReviewEngine.softInsertPos];
    expect(retryHard.wordId, 'w0');
    expect(retryHard.kind, QuestionType.meaningChoice);
  });

  test('tail consolidation inserts filler card when a lone word fails', () {
    final words = [_candidate('w0'), _candidate('w1')];
    var plan = _planFor(words);

    final pass0 = _apply(plan, words[0].progress!, Rating.good);
    plan = ReviewEngine.advance(pass0.plan);

    final fail1 = _apply(plan, words[1].progress!, Rating.again);
    final next = ReviewEngine.advance(fail1.plan);

    expect(next.queue.length, 2);
    expect(next.queue.first.isFiller, isTrue);
    expect(next.queue.first.wordId, 'w0');
    expect(next.queue.last.wordId, 'w1');
  });

  test('three consecutive fails release the word as relearning', () {
    final candidate = _candidate('w1');
    var current = _planFor([candidate]);
    var progress = candidate.progress!;

    for (var attempt = 1; attempt <= 3; attempt++) {
      final result = _apply(current, progress, Rating.again);
      progress = result.progress;
      if (attempt < 3) {
        expect(result.passed, isFalse);
        current = ReviewEngine.advance(result.plan);
      } else {
        expect(result.passed, isTrue);
        expect(progress.intervalDays, 1);
        expect(progress.curriculumState, CurriculumState.relearning);
      }
    }
  });

  test('markKnown drops remaining cards and adds markedKnown summary entry', () {
    final plan = _planFor([_candidate('w1'), _candidate('w2')]);
    final next = ReviewEngine.markKnown(plan, 'w1', _today);
    expect(next.queue.map((e) => e.wordId), ['w2']);
    expect(next.done.single.wordId, 'w1');
    expect(next.done.single.markedKnown, isTrue);

    final summary = buildReviewSummary(plan: next, finishedAt: _now);
    expect(summary.knownCount, 1);
    expect(summary.entryFor('w1')!.dueLabel, '已标熟');
  });
}
