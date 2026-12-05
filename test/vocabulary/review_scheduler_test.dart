import 'package:bilisub_studio/vocabulary/domain/local_date.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:bilisub_studio/vocabulary/domain/scheduler/review_scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final today = const LocalDate(2026, 11, 21);
  final now = DateTime.utc(2026, 11, 21, 9);

  group('initialLearningRating', () {
    test('maps fails, hint/slow, and clean fast answers accurately', () {
      expect(
        ReviewScheduler.initialLearningRating(
          failCount: 0,
          hintUsed: false,
          slowAnswer: false,
        ),
        Rating.good,
      );
      expect(
        ReviewScheduler.initialLearningRating(
          failCount: 0,
          hintUsed: true,
          slowAnswer: false,
        ),
        Rating.hard,
      );
      expect(
        ReviewScheduler.initialLearningRating(
          failCount: 0,
          hintUsed: false,
          slowAnswer: true,
        ),
        Rating.hard,
      );
      expect(
        ReviewScheduler.initialLearningRating(
          failCount: 1,
          hintUsed: false,
          slowAnswer: false,
        ),
        Rating.again,
      );
    });
  });

  group('scheduleFirstReview (FSRS-6)', () {
    test('clean fast answer sets valid memory state and moderate first interval', () {
      final outcome = ReviewScheduler.scheduleFirstReview(
        wordId: 'w1',
        failCount: 0,
        hintUsed: false,
        slowAnswer: false,
        today: today,
        nowUtc: now,
        enableFuzz: false,
      );
      expect(outcome.stability, greaterThan(0));
      expect(outcome.difficulty, inInclusiveRange(1.0, 10.0));
      expect(outcome.intervalDays, greaterThanOrEqualTo(1));
      expect(outcome.intervalDays, lessThanOrEqualTo(4));
      expect(outcome.dueDate, today.addDays(outcome.intervalDays));
      expect(outcome.mastered, isFalse);
    });

    test('any wrong answer forces tomorrow with higher difficulty', () {
      final clean = ReviewScheduler.scheduleFirstReview(
        wordId: 'w1',
        failCount: 0,
        hintUsed: false,
        slowAnswer: false,
        today: today,
        nowUtc: now,
        enableFuzz: false,
      );
      final failed = ReviewScheduler.scheduleFirstReview(
        wordId: 'w1',
        failCount: 2,
        hintUsed: false,
        slowAnswer: false,
        today: today,
        nowUtc: now,
        enableFuzz: false,
      );
      expect(failed.intervalDays, 1);
      expect(failed.dueDate, today.addDays(1));
      expect(failed.difficulty, greaterThan(clean.difficulty));
      expect(failed.stability, lessThan(clean.stability));
    });

    test('higher desiredRetention produces shorter or equal intervals', () {
      final relaxed = ReviewScheduler.scheduleFirstReview(
        wordId: 'w1',
        failCount: 0,
        hintUsed: false,
        slowAnswer: false,
        today: today,
        nowUtc: now,
        desiredRetention: 0.85,
        enableFuzz: false,
      );
      final strict = ReviewScheduler.scheduleFirstReview(
        wordId: 'w1',
        failCount: 0,
        hintUsed: false,
        slowAnswer: false,
        today: today,
        nowUtc: now,
        desiredRetention: 0.95,
        enableFuzz: false,
      );
      expect(strict.intervalDays, lessThanOrEqualTo(relaxed.intervalDays));
    });
  });

  group('scheduleReview (FSRS-6)', () {
    WordProgress progress({
      double? stability,
      double? difficulty,
      int intervalDays = 5,
      DateTime? lastReviewedAt,
      CurriculumState state = CurriculumState.learned,
    }) {
      return WordProgress(
        wordId: 'w1',
        curriculumState: state,
        consecutiveCorrect: 3,
        intervalDays: intervalDays,
        fsrsStability: stability,
        fsrsDifficulty: difficulty,
        lastReviewedAt: lastReviewedAt,
        firstIntroducedAt: DateTime.utc(2026, 11, 1),
        updatedAt: DateTime.utc(2026, 11, 16),
      );
    }

    test('good grows interval and stability; again drops back to 1 day', () {
      final first = ReviewScheduler.scheduleFirstReview(
        wordId: 'w1',
        failCount: 0,
        hintUsed: false,
        slowAnswer: false,
        today: const LocalDate(2026, 11, 18),
        nowUtc: DateTime.utc(2026, 11, 18, 9),
        enableFuzz: false,
      );
      final card = progress(
        stability: first.stability,
        difficulty: first.difficulty,
        intervalDays: first.intervalDays,
        lastReviewedAt: DateTime.utc(2026, 11, 18, 9),
      );

      final good = ReviewScheduler.scheduleReview(
        progress: card,
        rating: Rating.good,
        today: today,
        nowUtc: now,
        enableFuzz: false,
      );
      final hard = ReviewScheduler.scheduleReview(
        progress: card,
        rating: Rating.hard,
        today: today,
        nowUtc: now,
        enableFuzz: false,
      );
      final again = ReviewScheduler.scheduleReview(
        progress: card,
        rating: Rating.again,
        today: today,
        nowUtc: now,
        enableFuzz: false,
      );

      expect(good.intervalDays, greaterThan(first.intervalDays));
      expect(good.stability, greaterThan(first.stability));
      expect(hard.intervalDays, lessThanOrEqualTo(good.intervalDays));
      expect(again.intervalDays, 1);
      expect(again.stability, lessThan(first.stability));
      expect(again.difficulty, greaterThan(first.difficulty));
      expect(again.fsrsState, FsrsState.relearning);
    });

    test('overdue review success produces a longer interval than on-time review', () {
      final cardOnTime = progress(
        stability: 3.0,
        difficulty: 5.0,
        intervalDays: 3,
        lastReviewedAt: DateTime.utc(2026, 11, 18, 9), // 3 days elapsed
      );
      final cardOverdue = progress(
        stability: 3.0,
        difficulty: 5.0,
        intervalDays: 3,
        lastReviewedAt: DateTime.utc(2026, 11, 1, 9), // 20 days elapsed
      );

      final onTime = ReviewScheduler.scheduleReview(
        progress: cardOnTime,
        rating: Rating.good,
        today: today,
        nowUtc: now,
        enableFuzz: false,
      );
      final overdue = ReviewScheduler.scheduleReview(
        progress: cardOverdue,
        rating: Rating.good,
        today: today,
        nowUtc: now,
        enableFuzz: false,
      );

      expect(overdue.elapsedDays, 20);
      expect(overdue.stability, greaterThan(onTime.stability));
      expect(overdue.intervalDays, greaterThan(onTime.intervalDays));
    });

    test('load-balanced fuzz chooses the lightest day inside fuzz window', () {
      final card = progress(
        stability: 10.0,
        difficulty: 5.0,
        intervalDays: 10,
        lastReviewedAt: DateTime.utc(2026, 11, 11, 9),
      );
      final baseline = ReviewScheduler.scheduleReview(
        progress: card,
        rating: Rating.good,
        today: today,
        nowUtc: now,
        enableFuzz: false,
      );
      // 把基线那一天填满，应该自动避开到相邻较轻的一天。
      final loads = <LocalDate, int>{
        baseline.dueDate: 50,
      };
      final balanced = ReviewScheduler.scheduleReview(
        progress: card,
        rating: Rating.good,
        today: today,
        nowUtc: now,
        enableFuzz: true,
        dailyLoadCounts: loads,
      );
      expect(balanced.dueDate, isNot(baseline.dueDate));
    });

    test('legacy progress without fsrsStability falls back gracefully', () {
      final legacy = progress(
        stability: null,
        difficulty: null,
        intervalDays: 10,
        lastReviewedAt: DateTime.utc(2026, 11, 11, 9),
      );
      final outcome = ReviewScheduler.scheduleReview(
        progress: legacy,
        rating: Rating.good,
        today: today,
        nowUtc: now,
        enableFuzz: false,
      );
      expect(outcome.stability, greaterThan(10.0));
      expect(outcome.intervalDays, greaterThan(10));
    });

    test('retrievability decays over elapsed days', () {
      final fresh = progress(
        stability: 5.0,
        difficulty: 5.0,
        lastReviewedAt: now,
      );
      final stale = progress(
        stability: 5.0,
        difficulty: 5.0,
        lastReviewedAt: DateTime.utc(2026, 11, 11, 9),
      );
      expect(
        ReviewScheduler.retrievability(stale, today),
        lessThan(ReviewScheduler.retrievability(fresh, today)),
      );
    });

    test('previewForProgress matches un-fuzzed scheduleReview', () {
      final card = progress(
        stability: 8.0,
        difficulty: 4.5,
        intervalDays: 8,
        lastReviewedAt: DateTime.utc(2026, 11, 13, 9),
      );
      for (final rating in Rating.values) {
        expect(
          ReviewScheduler.previewForProgress(
            progress: card,
            rating: rating,
            today: today,
            nowUtc: now,
          ),
          ReviewScheduler.scheduleReview(
            progress: card,
            rating: rating,
            today: today,
            nowUtc: now,
            enableFuzz: false,
          ).intervalDays,
        );
      }
    });
  });

  test('mastery is reached at ninety days', () {
    expect(ReviewScheduler.isMastered(89), isFalse);
    expect(ReviewScheduler.isMastered(90), isTrue);
    expect(ReviewScheduler.isMastered(120), isTrue);
  });
}
