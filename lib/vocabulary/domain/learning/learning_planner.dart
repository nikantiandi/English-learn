import 'dart:math' as math;

import '../models.dart';
import 'learning_models.dart';

abstract final class LearningPlanner {
  /// 选出本次会话要处理的词：先补上次没学完的，再按所选顺序策略补新词。
  ///
  /// * [maxNewByBudget]：开启时长预算限制时由估算器传入；未开启时传入 [batchSize]；
  /// * [ignoreDailyGoal]：用户在今日目标完成后主动点「加学一组」时为 true，
  ///   允许再引入一批新词而不必去修改每日目标设置；
  /// * [wordOrder]：支持词书顺序、乱序学习（按 [shuffleSeed] 可复现打散）、词频优先。
  static LearningSelection select({
    required List<LearningCandidate> continuationPool,
    required List<LearningCandidate> newWordPool,
    required int introducedToday,
    required int dailyNewGoal,
    required int batchSize,
    required int maxNewByBudget,
    WordOrderMode wordOrder = WordOrderMode.sequential,
    int? shuffleSeed,
    bool ignoreDailyGoal = false,
  }) {
    if (batchSize <= 0) {
      return const LearningSelection(continuation: [], newWords: []);
    }

    final continuation = [...continuationPool]
      ..sort((a, b) {
        final byDue = _continuationKey(a).compareTo(_continuationKey(b));
        if (byDue != 0) return byDue;
        return a.word.id.compareTo(b.word.id);
      });
    final selectedContinuation = continuation
        .take(batchSize)
        .toList(growable: false);

    final remainingGoal = ignoreDailyGoal
        ? batchSize
        : math.max(0, dailyNewGoal - introducedToday);
    final remainingBatch = math.max(
      0,
      batchSize - selectedContinuation.length,
    );
    final capacity = math.max(
      0,
      math.min(remainingGoal, math.min(maxNewByBudget, remainingBatch)),
    );

    final newWords = _orderNewWords(
      newWordPool,
      mode: wordOrder,
      shuffleSeed: shuffleSeed,
    );

    // 同一个词族最多连着放两个，避免整批词都长得很像导致混淆项失去意义。
    final selectedNew = <LearningCandidate>[];
    final deferred = <LearningCandidate>[];
    String? runFamily;
    var runLength = 0;

    for (final candidate in newWords) {
      if (selectedNew.length >= capacity) break;
      final family = candidate.familyId;
      if (family != null && family == runFamily && runLength >= 2) {
        deferred.add(candidate);
        continue;
      }
      selectedNew.add(candidate);
      if (family == null) {
        runFamily = null;
        runLength = 0;
      } else if (family == runFamily) {
        runLength++;
      } else {
        runFamily = family;
        runLength = 1;
      }
    }

    if (selectedNew.length < capacity) {
      for (final candidate in deferred) {
        if (selectedNew.length >= capacity) break;
        selectedNew.add(candidate);
      }
    }

    return LearningSelection(
      continuation: List<LearningCandidate>.unmodifiable(
        selectedContinuation,
      ),
      newWords: List<LearningCandidate>.unmodifiable(selectedNew),
    );
  }

  static List<LearningCandidate> _orderNewWords(
    List<LearningCandidate> pool, {
    required WordOrderMode mode,
    int? shuffleSeed,
  }) {
    final list = [...pool];
    switch (mode) {
      case WordOrderMode.sequential:
        list.sort((a, b) {
          final byPosition = a.deckPosition.compareTo(b.deckPosition);
          if (byPosition != 0) return byPosition;
          return a.word.id.compareTo(b.word.id);
        });
      case WordOrderMode.frequency:
        list.sort((a, b) {
          final aRank = a.word.frequencyRank ?? (1 << 30);
          final bRank = b.word.frequencyRank ?? (1 << 30);
          final byRank = aRank.compareTo(bRank);
          if (byRank != 0) return byRank;
          final byPosition = a.deckPosition.compareTo(b.deckPosition);
          if (byPosition != 0) return byPosition;
          return a.word.id.compareTo(b.word.id);
        });
      case WordOrderMode.shuffled:
        // 先按确定性主键排序，再按种子打散，保证同一种子产出稳定顺序。
        list.sort((a, b) {
          final byPosition = a.deckPosition.compareTo(b.deckPosition);
          if (byPosition != 0) return byPosition;
          return a.word.id.compareTo(b.word.id);
        });
        list.shuffle(math.Random(shuffleSeed ?? 0));
    }
    return list;
  }

  static DateTime _continuationKey(LearningCandidate candidate) {
    return candidate.progress?.firstIntroducedAt ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }
}
