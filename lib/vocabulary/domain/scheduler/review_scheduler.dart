import 'dart:math' as math;

import 'package:fsrs_dart/fsrs_dart.dart';

import '../local_date.dart';
import '../models.dart';

/// FSRS-6 单次排期结果。
class FsrsScheduleOutcome {
  const FsrsScheduleOutcome({
    required this.stability,
    required this.difficulty,
    required this.intervalDays,
    required this.rawIntervalDays,
    required this.elapsedDays,
    required this.dueDate,
    required this.dueAt,
    required this.fsrsState,
    required this.mastered,
  });

  final double stability;
  final double difficulty;
  final int intervalDays;
  final double rawIntervalDays;
  final int elapsedDays;
  final LocalDate dueDate;
  final DateTime dueAt;
  final FsrsState fsrsState;
  final bool mastered;
}

/// 基于 FSRS-6（`fsrs_dart`）的跨天复习排期器。
///
/// 核心原则：
/// * 词条的记忆状态由真实的 `(stability, difficulty)` 建模，随每次复习与
///   **实际经过天数**（`elapsedDays`）动态更新，不再使用固定倍率；
/// * 会话内的短时重考已由 `LearningEngine` / `ReviewEngine` 队列负责，因此
///   FSRS 只负责跨天排期（最小 1 天），并与本地日历日对齐；
/// * 支持按目标记忆保留率（`desiredRetention`）调整复习密度；
/// * 写库时支持带负载平滑的间隔抖动（Fuzz），自动把到期日分散到较轻的日子，
///   避免同批新词总在同一天集中爆发；按钮预览使用无抖动的原始 FSRS 天数。
abstract final class ReviewScheduler {
  /// 达到该间隔天数（且本次非遗忘）判定为「已掌握」，退出复习队列。
  static const int masteryIntervalDays = 90;

  /// 兼容旧测试和界面的别名。
  static const int maxIntervalDays = masteryIntervalDays;

  /// 单次新词学习最后一关判定「犹豫」的耗时阈值（毫秒）。
  static const int slowAnswerThresholdMs = 8000;

  static Fsrs? _sharedFsrs;

  static Fsrs get _engine => _sharedFsrs ??= Fsrs(
    enableShortTerm: false,
    enableFuzz: false,
  );

  /// 释放底层原生 FSRS 模型（通常不需要手动调用，GC 会通过 NativeFinalizer 回收）。
  static void disposeEngine() {
    _sharedFsrs?.close();
    _sharedFsrs = null;
  }

  /// 是否已经达到「掌握」标准。
  static bool isMastered(int intervalDays) =>
      intervalDays >= masteryIntervalDays;

  /// 把基础学习期间的综合表现映射为 FSRS 首评。
  ///
  /// * 学习过程中答错过 → `again`（明天复习，初始难度偏高）；
  /// * 依赖过提示或终测明显犹豫（> 8 秒）→ `hard`（明天复习，难度略高）；
  /// * 全程独立且干脆 → `good`（FSRS 初始约 2–3 天，不跳过 48 小时巩固期）。
  static Rating initialLearningRating({
    required int failCount,
    required bool hintUsed,
    required bool slowAnswer,
  }) {
    if (failCount > 0) return Rating.again;
    if (hintUsed || slowAnswer) return Rating.hard;
    return Rating.good;
  }

  /// 学完一个新词：用 FSRS-6 计算初始稳定性、难度与首次到期日。
  static FsrsScheduleOutcome scheduleFirstReview({
    required String wordId,
    required int failCount,
    required bool hintUsed,
    required bool slowAnswer,
    required LocalDate today,
    required DateTime nowUtc,
    double desiredRetention = 0.90,
    bool enableFuzz = true,
    Map<LocalDate, int>? dailyLoadCounts,
  }) {
    final rating = initialLearningRating(
      failCount: failCount,
      hintUsed: hintUsed,
      slowAnswer: slowAnswer,
    );
    final retention = _clampRetention(desiredRetention);
    final itemState = _engine.nextState(
      rating: _toFsrsRating(rating),
      memoryState: null,
      desiredRetention: retention,
      daysElapsed: 0,
    );

    final interval = _resolveInterval(
      rawInterval: itemState.interval,
      rating: rating,
      elapsedDays: 0,
      today: today,
      wordId: wordId,
      salt: 0,
      enableFuzz: enableFuzz,
      dailyLoadCounts: dailyLoadCounts,
    );
    final dueDate = today.addDays(interval);
    return FsrsScheduleOutcome(
      stability: itemState.memory.stability,
      difficulty: itemState.memory.difficulty,
      intervalDays: interval,
      rawIntervalDays: itemState.interval,
      elapsedDays: 0,
      dueDate: dueDate,
      dueAt: nowUtc.toUtc().add(Duration(days: interval)),
      fsrsState: FsrsState.review,
      mastered: false,
    );
  }

  /// 复习作答：根据真实 `(stability, difficulty)` 与实际经过天数计算 FSRS 下次排期。
  static FsrsScheduleOutcome scheduleReview({
    required WordProgress progress,
    required Rating rating,
    required LocalDate today,
    required DateTime nowUtc,
    double? desiredRetention,
    bool enableFuzz = true,
    Map<LocalDate, int>? dailyLoadCounts,
  }) {
    final retention = _clampRetention(
      desiredRetention ?? progress.desiredRetention,
    );
    final memoryState = _memoryStateFrom(progress);
    final elapsedDays = _elapsedDays(progress, today);

    final itemState = _engine.nextState(
      rating: _toFsrsRating(rating),
      memoryState: memoryState,
      desiredRetention: retention,
      daysElapsed: elapsedDays,
    );

    final interval = _resolveInterval(
      rawInterval: itemState.interval,
      rating: rating,
      elapsedDays: elapsedDays,
      today: today,
      wordId: progress.wordId,
      salt: progress.reviewCount + 1,
      enableFuzz: enableFuzz,
      dailyLoadCounts: dailyLoadCounts,
    );
    final mastered = rating != Rating.again && isMastered(interval);
    final dueDate = today.addDays(interval);
    return FsrsScheduleOutcome(
      stability: itemState.memory.stability,
      difficulty: itemState.memory.difficulty,
      intervalDays: interval,
      rawIntervalDays: itemState.interval,
      elapsedDays: elapsedDays,
      dueDate: dueDate,
      dueAt: nowUtc.toUtc().add(Duration(days: interval)),
      fsrsState: rating == Rating.again
          ? FsrsState.relearning
          : FsrsState.review,
      mastered: mastered,
    );
  }

  /// 供 UI 预览「如果现在选某一档，FSRS 计算的下一次间隔天数」（不加抖动，保证按钮数值稳定）。
  static int previewForProgress({
    required WordProgress progress,
    required Rating rating,
    required LocalDate today,
    required DateTime nowUtc,
    double? desiredRetention,
  }) {
    return scheduleReview(
      progress: progress,
      rating: rating,
      today: today,
      nowUtc: nowUtc,
      desiredRetention: desiredRetention,
      enableFuzz: false,
    ).intervalDays;
  }

  /// 计算一个词在 [today] 的 FSRS 当前提取概率（Retrievability，0.0–1.0）。
  ///
  /// 用于在复习列表排序时优先照顾即将遗忘的词，以及在词条详情页展示记忆状态。
  static double retrievability(WordProgress progress, LocalDate today) {
    final memoryState = _memoryStateFrom(progress);
    if (memoryState == null) return 0;
    final elapsed = _elapsedDays(progress, today).toDouble();
    return _engine.currentRetrievability(
      memoryState: memoryState,
      daysElapsed: elapsed,
    );
  }

  /// 从 [WordProgress] 恢复 FSRS 记忆状态；兼容旧版没有 FSRS 字段的已学词条。
  static FsrsMemoryState? _memoryStateFrom(WordProgress progress) {
    final stability = progress.fsrsStability;
    final difficulty = progress.fsrsDifficulty;
    if (stability != null &&
        difficulty != null &&
        stability.isFinite &&
        difficulty.isFinite &&
        stability > 0 &&
        difficulty > 0) {
      return FsrsMemoryState(
        stability: stability,
        difficulty: difficulty.clamp(1.0, 10.0),
      );
    }
    // 兼容从旧版乘性排期升级上来的已学词条：用既有间隔天数近似初始稳定性，难度取中值 5.0。
    if (progress.intervalDays > 0 &&
        (progress.curriculumState == CurriculumState.learned ||
            progress.curriculumState == CurriculumState.relearning ||
            progress.curriculumState == CurriculumState.mastered)) {
      return FsrsMemoryState(
        stability: math.max(1.0, progress.intervalDays.toDouble()),
        difficulty: 5.0,
      );
    }
    return null;
  }

  /// 按本地日历日计算距上次复习（或完成基础学习）实际过去了多少天。
  static int _elapsedDays(WordProgress progress, LocalDate today) {
    final anchor = progress.lastReviewedAt ?? progress.baseLearningCompleteAt;
    if (anchor != null) {
      final anchorDay = LocalDate.fromDateTime(anchor.toLocal());
      return math.max(0, today.daysSince(anchorDay));
    }
    return math.max(0, progress.intervalDays);
  }

  static int _resolveInterval({
    required double rawInterval,
    required Rating rating,
    required int elapsedDays,
    required LocalDate today,
    required String wordId,
    required int salt,
    required bool enableFuzz,
    Map<LocalDate, int>? dailyLoadCounts,
  }) {
    // 遗忘后一律明天重学巩固，同时保留 FSRS 算出的 post-lapse stability 与提升后的 difficulty。
    if (rating == Rating.again) return 1;

    final base = rawInterval.round().clamp(1, masteryIntervalDays);
    if (!enableFuzz || rawInterval < 2.5 || base >= masteryIntervalDays) {
      return base;
    }

    final (minIvl, maxIvl) = _fuzzBounds(rawInterval, elapsedDays);
    if (minIvl >= maxIvl) return minIvl;

    if (dailyLoadCounts != null) {
      var bestDay = base.clamp(minIvl, maxIvl);
      var bestLoad = 1 << 30;
      var bestDist = 1 << 30;
      for (var ivl = minIvl; ivl <= maxIvl; ivl++) {
        final date = today.addDays(ivl);
        final load = dailyLoadCounts[date] ?? 0;
        final dist = (ivl - base).abs();
        if (load < bestLoad || (load == bestLoad && dist < bestDist)) {
          bestLoad = load;
          bestDist = dist;
          bestDay = ivl;
        }
      }
      return bestDay;
    }

    // 无日历负荷表时，用词 ID + 日期 + 复习次数做确定性哈希抖动，自然打散同日到期波峰。
    final hash = _fnv1a('$wordId:${today.toString()}:$salt') & 0x7fffffff;
    final range = maxIvl - minIvl + 1;
    return minIvl + (hash % range);
  }

  static (int, int) _fuzzBounds(double ivl, int elapsedDays) {
    final bounded = ivl.clamp(0.0, masteryIntervalDays.toDouble());
    var delta = 1.0;
    if (bounded > 2.5) {
      delta += 0.15 * (bounded.clamp(2.5, 7.0) - 2.5);
    }
    if (bounded > 7.0) {
      delta += 0.10 * (bounded.clamp(7.0, 20.0) - 7.0);
    }
    if (bounded > 20.0) {
      delta += 0.05 * (bounded - 20.0);
    }
    var minIvl = (bounded - delta).round().clamp(2, masteryIntervalDays);
    final maxIvl = (bounded + delta).round().clamp(2, masteryIntervalDays);
    if (bounded > elapsedDays) {
      minIvl = minIvl.clamp(elapsedDays + 1, masteryIntervalDays);
    }
    minIvl = minIvl.clamp(2, maxIvl);
    return (minIvl, maxIvl);
  }

  static FsrsRating _toFsrsRating(Rating rating) {
    return switch (rating) {
      Rating.again => FsrsRating.again,
      Rating.hard => FsrsRating.hard,
      Rating.good => FsrsRating.good,
    };
  }

  static double _clampRetention(double value) {
    if (!value.isFinite) return 0.90;
    return value.clamp(0.75, 0.97);
  }

  static int _fnv1a(String value) {
    var hash = 0x811c9dc5;
    for (final codeUnit in value.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash;
  }
}
