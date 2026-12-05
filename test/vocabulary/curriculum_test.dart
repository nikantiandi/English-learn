import 'package:bilisub_studio/vocabulary/domain/curriculum.dart';
import 'package:bilisub_studio/vocabulary/domain/local_date.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

WordProgress _progress({
  int correct = 0,
  List<LocalDate> days = const [],
  CurriculumState state = CurriculumState.learning,
  int intervalDays = 0,
  double? stability,
  double? difficulty,
  DateTime? lastReviewedAt,
}) {
  return WordProgress(
    wordId: 'w1',
    curriculumState: state,
    consecutiveCorrect: correct,
    streakDays: days,
    intervalDays: intervalDays,
    fsrsStability: stability,
    fsrsDifficulty: difficulty,
    lastReviewedAt: lastReviewedAt,
    firstIntroducedAt: DateTime.utc(2026, 11, 1, 8),
    updatedAt: DateTime.utc(2026, 11, 20, 8),
  );
}

void main() {
  test('correct answers increment to three and add the local day', () {
    final result = applyCorrectAnswer(
      _progress(),
      today: const LocalDate(2026, 11, 21),
      nowUtc: DateTime.utc(2026, 11, 21, 8),
      countStreak: true,
    );
    expect(result.consecutiveCorrect, 1);
    expect(result.streakDays, const [LocalDate(2026, 11, 21)]);
    expect(result.curriculumState, CurriculumState.learning);
  });

  test('three correct answers complete base learning on the same day', () {
    var progress = _progress();
    for (var i = 0; i < 3; i++) {
      progress = applyCorrectAnswer(
        progress,
        today: const LocalDate(2026, 11, 21),
        nowUtc: DateTime.utc(2026, 11, 21, 8 + i),
        countStreak: true,
      );
    }
    expect(progress.consecutiveCorrect, 3);
    expect(progress.streakDays, const [LocalDate(2026, 11, 21)]);
    expect(progress.curriculumState, CurriculumState.learned);
    expect(progress.baseLearningCompleteAt, DateTime.utc(2026, 11, 21, 10));
    expect(isBaseLearningComplete(progress), isTrue);
  });

  test('consecutive correct is capped at three', () {
    final progress = applyCorrectAnswer(
      _progress(correct: 3, state: CurriculumState.learned),
      today: const LocalDate(2026, 11, 22),
      nowUtc: DateTime.utc(2026, 11, 22, 8),
      countStreak: true,
    );
    expect(progress.consecutiveCorrect, 3);
    expect(progress.streakDays, const [LocalDate(2026, 11, 22)]);
  });

  test('wrong answer resets the streak but keeps the day log', () {
    final result = applyWrongAnswer(
      _progress(correct: 2, days: const [LocalDate(2026, 11, 21)]),
      nowUtc: DateTime.utc(2026, 11, 21, 9),
    );
    expect(result.consecutiveCorrect, 0);
    expect(result.streakDays, const [LocalDate(2026, 11, 21)]);
    expect(result.curriculumState, CurriculumState.learning);
  });

  test('hint-assisted correct does not increment the streak', () {
    final result = applyRating(
      _progress(correct: 2, days: const [LocalDate(2026, 11, 21)]),
      rating: Rating.good,
      today: const LocalDate(2026, 11, 21),
      nowUtc: DateTime.utc(2026, 11, 21, 9),
      hintUsed: true,
    );
    expect(result.consecutiveCorrect, 2);
    expect(result.streakDays, const [LocalDate(2026, 11, 21)]);
  });

  test('again resets even when a hint was used', () {
    final result = applyRating(
      _progress(correct: 2, days: const [LocalDate(2026, 11, 21)]),
      rating: Rating.again,
      today: const LocalDate(2026, 11, 21),
      nowUtc: DateTime.utc(2026, 11, 21, 9),
      hintUsed: true,
    );
    expect(result.consecutiveCorrect, 0);
  });

  test('hard without a hint counts as a successful extraction', () {
    final result = applyRating(
      _progress(),
      rating: Rating.hard,
      today: const LocalDate(2026, 11, 21),
      nowUtc: DateTime.utc(2026, 11, 21, 9),
      hintUsed: false,
    );
    expect(result.consecutiveCorrect, 1);
    expect(result.streakDays, const [LocalDate(2026, 11, 21)]);
  });

  group('completeBaseLearning (FSRS-6)', () {
    test('clean first pass schedules with FSRS memory state', () {
      final result = completeBaseLearning(
        _progress(correct: 3),
        today: const LocalDate(2026, 11, 21),
        nowUtc: DateTime.utc(2026, 11, 21, 9),
        failCount: 0,
        hintUsed: false,
        lastAnswerMs: 4000,
        enableFuzz: false,
      );
      expect(result.curriculumState, CurriculumState.learned);
      expect(result.fsrsState, FsrsState.review);
      expect(result.fsrsStability, greaterThan(0));
      expect(result.fsrsDifficulty, inInclusiveRange(1.0, 10.0));
      expect(result.intervalDays, greaterThanOrEqualTo(1));
      expect(result.dueDate, const LocalDate(2026, 11, 21).addDays(result.intervalDays));
      expect(result.lastRating, Rating.good);
    });

    test('a failed word comes back tomorrow with again rating', () {
      final result = completeBaseLearning(
        _progress(correct: 3),
        today: const LocalDate(2026, 11, 21),
        nowUtc: DateTime.utc(2026, 11, 21, 9),
        failCount: 2,
        hintUsed: false,
        lastAnswerMs: 4000,
        enableFuzz: false,
      );
      expect(result.intervalDays, 1);
      expect(result.dueDate, const LocalDate(2026, 11, 22));
      expect(result.lastRating, Rating.again);
    });

    test('hint usage or slow final answer maps to hard rating', () {
      final hinted = completeBaseLearning(
        _progress(correct: 3),
        today: const LocalDate(2026, 11, 21),
        nowUtc: DateTime.utc(2026, 11, 21, 9),
        failCount: 0,
        hintUsed: true,
        lastAnswerMs: 4000,
        enableFuzz: false,
      );
      final slow = completeBaseLearning(
        _progress(correct: 3),
        today: const LocalDate(2026, 11, 21),
        nowUtc: DateTime.utc(2026, 11, 21, 9),
        failCount: 0,
        hintUsed: false,
        lastAnswerMs: 12000,
        enableFuzz: false,
      );
      expect(hinted.lastRating, Rating.hard);
      expect(slow.lastRating, Rating.hard);
    });
  });

  group('applyReviewRating (FSRS-6)', () {
    WordProgress learned({
      int interval = 10,
      double stability = 10.0,
      double difficulty = 5.0,
      DateTime? lastReviewedAt,
    }) => _progress(
      correct: 3,
      state: CurriculumState.learned,
      intervalDays: interval,
      stability: stability,
      difficulty: difficulty,
      lastReviewedAt: lastReviewedAt ?? DateTime.utc(2026, 11, 11, 9),
    );

    test('good grows FSRS stability and due date', () {
      final result = applyReviewRating(
        learned(),
        rating: Rating.good,
        today: const LocalDate(2026, 11, 21),
        nowUtc: DateTime.utc(2026, 11, 21, 9),
        enableFuzz: false,
      );
      expect(result.intervalDays, greaterThan(10));
      expect(result.fsrsStability, greaterThan(10.0));
      expect(result.dueDate, const LocalDate(2026, 11, 21).addDays(result.intervalDays));
      expect(result.curriculumState, CurriculumState.learned);
      expect(result.reviewCount, 1);
      expect(result.fsrsReps, 1);
      expect(result.elapsedDaysAtReview, 10.0);
    });

    test('hard yields shorter interval than good and stays learned', () {
      final good = applyReviewRating(
        learned(),
        rating: Rating.good,
        today: const LocalDate(2026, 11, 21),
        nowUtc: DateTime.utc(2026, 11, 21, 9),
        enableFuzz: false,
      );
      final hard = applyReviewRating(
        learned(),
        rating: Rating.hard,
        today: const LocalDate(2026, 11, 21),
        nowUtc: DateTime.utc(2026, 11, 21, 9),
        enableFuzz: false,
      );
      expect(hard.intervalDays, lessThan(good.intervalDays));
      expect(hard.curriculumState, CurriculumState.learned);
    });

    test('again drops back to one day, increments lapses and enters relearning', () {
      final result = applyReviewRating(
        learned(interval: 30, stability: 30.0),
        rating: Rating.again,
        today: const LocalDate(2026, 11, 21),
        nowUtc: DateTime.utc(2026, 11, 21, 9),
        enableFuzz: false,
      );
      expect(result.intervalDays, 1);
      expect(result.dueDate, const LocalDate(2026, 11, 22));
      expect(result.curriculumState, CurriculumState.relearning);
      expect(result.fsrsState, FsrsState.relearning);
      expect(result.lapseCount, 1);
      expect(result.fsrsLapses, 1);
      expect(result.fsrsStability, lessThan(30.0));
      expect(result.consecutiveCorrect, 0);
      expect(isReviewable(result), isTrue);
    });

    test('hitting ninety days marks the word as mastered', () {
      final result = applyReviewRating(
        learned(
          interval: 60,
          stability: 60.0,
          difficulty: 3.0,
          lastReviewedAt: DateTime.utc(2026, 9, 22, 9),
        ),
        rating: Rating.good,
        today: const LocalDate(2026, 11, 21),
        nowUtc: DateTime.utc(2026, 11, 21, 9),
        enableFuzz: false,
      );
      expect(result.intervalDays, 90);
      expect(result.curriculumState, CurriculumState.mastered);
      expect(result.dueDate, isNull);
      expect(result.masteredAt, isNotNull);
      expect(isReviewable(result), isFalse);
      expect(isDue(result, const LocalDate(2027, 12, 31)), isFalse);
    });
  });

  group('known / suspend / reset helpers', () {
    test('markWordKnown clears schedule and excludes from review', () {
      final base = _progress(
        correct: 3,
        state: CurriculumState.learned,
        intervalDays: 10,
      );
      final known = markWordKnown(base, nowUtc: DateTime.utc(2026, 11, 21, 9));
      expect(known.curriculumState, CurriculumState.known);
      expect(known.dueDate, isNull);
      expect(known.dueAt, isNull);
      expect(isReviewable(known), isFalse);
    });

    test('suspendWord and resetWordProgress transition cleanly', () {
      final base = _progress(
        correct: 3,
        state: CurriculumState.learned,
        intervalDays: 10,
        stability: 10.0,
        difficulty: 4.5,
      );
      final suspended = suspendWord(
        base,
        nowUtc: DateTime.utc(2026, 11, 21, 9),
      );
      expect(suspended.curriculumState, CurriculumState.suspended);
      expect(suspended.suspendedAt, isNotNull);
      expect(isReviewable(suspended), isFalse);

      final reset = resetWordProgress(
        'w1',
        nowUtc: DateTime.utc(2026, 11, 21, 9),
      );
      expect(reset.curriculumState, CurriculumState.unseen);
      expect(reset.consecutiveCorrect, 0);
      expect(reset.fsrsStability, isNull);
    });
  });
}
