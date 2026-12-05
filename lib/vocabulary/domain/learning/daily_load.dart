import 'dart:math' as math;

class DailyLoadHistory {
  const DailyLoadHistory({
    required this.dueCount,
    required this.reviewResponseSeconds,
    required this.newWordSessionSeconds,
  });

  final int dueCount;
  final List<int> reviewResponseSeconds;
  final List<int> newWordSessionSeconds;
}

abstract final class DailyLoadEstimator {
  static const defaultReviewSeconds = 45;
  static const defaultNewWordSeconds = 90;

  static int medianSeconds(
    List<int> values, {
    required int fallback,
    int minimumSamples = 3,
  }) {
    if (values.length < minimumSamples) return fallback;
    final sorted = [...values]..sort();
    final middle = sorted.length ~/ 2;
    if (sorted.length.isOdd) return sorted[middle];
    return ((sorted[middle - 1] + sorted[middle]) / 2).round();
  }

  static int allowedNewWords({
    required int budgetMinutes,
    required int dueCount,
    required int reviewSeconds,
    required int newWordSeconds,
    required int remainingGoal,
  }) {
    if (remainingGoal <= 0 || newWordSeconds <= 0) return 0;
    final dueSeconds = dueCount * reviewSeconds;
    final available = budgetMinutes * 60 - dueSeconds;
    if (available <= 0) return 0;
    final byBudget = available ~/ newWordSeconds;
    return math.max(0, math.min(remainingGoal, byBudget));
  }
}