import 'package:bilisub_studio/vocabulary/domain/learning/daily_load.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cold start uses 45 and 90 second defaults', () {
    expect(DailyLoadEstimator.medianSeconds(const [], fallback: 45), 45);
    expect(DailyLoadEstimator.medianSeconds([70, 80], fallback: 90), 90);
  });

  test('median uses middle value and averages an even sample', () {
    expect(
      DailyLoadEstimator.medianSeconds([40, 50, 60], fallback: 0),
      50,
    );
    expect(
      DailyLoadEstimator.medianSeconds([40, 50, 60, 70], fallback: 0),
      55,
    );
  });

  test('due work consumes the budget before new words', () {
    final allowed = DailyLoadEstimator.allowedNewWords(
      budgetMinutes: 15,
      dueCount: 20,
      reviewSeconds: 45,
      newWordSeconds: 90,
      remainingGoal: 10,
    );
    expect(allowed, 0);
  });

  test('new-word allowance never exceeds the remaining goal', () {
    final allowed = DailyLoadEstimator.allowedNewWords(
      budgetMinutes: 15,
      dueCount: 0,
      reviewSeconds: 45,
      newWordSeconds: 90,
      remainingGoal: 4,
    );
    expect(allowed, 4);
  });
}