import 'package:bilisub_studio/vocabulary/domain/local_date.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('settings expose the spec defaults', () {
    const settings = VocabularySettings.defaults();
    expect(settings.dailyNewGoal, 10);
    expect(settings.learnBatchSize, 10);
    expect(settings.reviewBatchSize, 20);
    expect(settings.desiredRetention, 0.90);
    expect(settings.dailyMinuteBudget, 15);
    expect(settings.learnSpellingEnabled, isFalse);
    expect(settings.reviewSpellingEnabled, isTrue);
    expect(settings.reviewMeaningChoiceEnabled, isTrue);
    expect(settings.autoMasterSuggestion, isTrue);
  });

  test('word progress copyWith keeps untouched fields', () {
    final progress = WordProgress(
      wordId: 'w1',
      curriculumState: CurriculumState.learning,
      consecutiveCorrect: 2,
      streakDays: const [LocalDate(2026, 11, 21)],
      firstIntroducedAt: DateTime.utc(2026, 11, 21, 8),
      dueAt: DateTime.utc(2026, 11, 21, 8, 10),
      dueDate: const LocalDate(2026, 11, 21),
      fsrsState: FsrsState.newCard,
      updatedAt: DateTime.utc(2026, 11, 21, 8),
    );
    final next = progress.copyWith(consecutiveCorrect: 3);
    expect(next.wordId, 'w1');
    expect(next.consecutiveCorrect, 3);
    expect(next.curriculumState, CurriculumState.learning);
    expect(next.streakDays.single, const LocalDate(2026, 11, 21));
  });

  test('word progress survives a JSON round trip', () {
    final progress = WordProgress(
      wordId: 'w1',
      curriculumState: CurriculumState.learned,
      consecutiveCorrect: 4,
      streakDays: const [
        LocalDate(2026, 11, 20),
        LocalDate(2026, 11, 21),
      ],
      baseLearningCompleteAt: DateTime.utc(2026, 11, 21, 9),
      firstIntroducedAt: DateTime.utc(2026, 11, 20, 8),
      lastReviewedAt: DateTime.utc(2026, 11, 21, 9),
      dueAt: DateTime.utc(2026, 11, 25, 9),
      dueDate: const LocalDate(2026, 11, 25),
      intervalDays: 4,
      fsrsStability: 3.2,
      fsrsDifficulty: 4.1,
      fsrsState: FsrsState.review,
      fsrsStep: 0,
      fsrsReps: 4,
      fsrsLapses: 0,
      reviewCount: 2,
      lapseCount: 0,
      lastRating: Rating.good,
      elapsedDaysAtReview: 1.0,
      desiredRetention: 0.9,
      updatedAt: DateTime.utc(2026, 11, 21, 9),
    );
    final restored = WordProgress.fromJson(progress.toJson());
    expect(restored.wordId, progress.wordId);
    expect(restored.curriculumState, progress.curriculumState);
    expect(restored.consecutiveCorrect, 4);
    expect(restored.streakDays, progress.streakDays);
    expect(restored.dueDate, progress.dueDate);
    expect(restored.fsrsState, progress.fsrsState);
    expect(restored.lastRating, Rating.good);
  });
}