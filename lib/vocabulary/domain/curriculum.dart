import 'dart:math' as math;

import 'local_date.dart';
import 'models.dart';
import 'scheduler/review_scheduler.dart';

/// 基础学习要求的连续正确次数：
/// 3 个差异化认知关卡（释义辨析 → 反向提取/例句/拼写 → 无提示终测），
/// 避免无例句词书下连续 3 次重复点同一张空白词卡。
const int kRequiredConsecutiveCorrect = 3;

/// 学习阶段的一次成功提取。
///
/// 只累计连对与学习日期，不涉及排期——排期在学完的那一刻由
/// [completeBaseLearning] 经 FSRS-6 一次性写入，避免每答对一次就改一次到期日。
WordProgress applyCorrectAnswer(
  WordProgress progress, {
  required LocalDate today,
  required DateTime nowUtc,
  required bool countStreak,
}) {
  if (!countStreak) {
    return progress.copyWith(updatedAt: nowUtc.toUtc());
  }

  final nextCorrect = math.min(
    kRequiredConsecutiveCorrect,
    progress.consecutiveCorrect + 1,
  );
  final days = <LocalDate>[];
  for (final day in progress.streakDays) {
    if (!days.contains(day)) days.add(day);
  }
  if (!days.contains(today)) days.add(today);
  final trimmed = days.length > 8 ? days.sublist(days.length - 8) : days;

  final completed = nextCorrect >= kRequiredConsecutiveCorrect;

  return progress.copyWith(
    consecutiveCorrect: nextCorrect,
    streakDays: List<LocalDate>.unmodifiable(trimmed),
    curriculumState: completed
        ? CurriculumState.learned
        : CurriculumState.learning,
    baseLearningCompleteAt:
        completed && progress.baseLearningCompleteAt == null
        ? nowUtc.toUtc()
        : progress.baseLearningCompleteAt,
    updatedAt: nowUtc.toUtc(),
  );
}

WordProgress applyWrongAnswer(
  WordProgress progress, {
  required DateTime nowUtc,
}) {
  return progress.copyWith(
    consecutiveCorrect: 0,
    curriculumState: CurriculumState.learning,
    updatedAt: nowUtc.toUtc(),
  );
}

/// 把一次评分应用到课程状态。Again 总是重置；带提示的正确评分不增加连对，
/// 也不重置；Hard/Good 在无提示时视为一次成功提取。
WordProgress applyRating(
  WordProgress progress, {
  required Rating rating,
  required LocalDate today,
  required DateTime nowUtc,
  required bool hintUsed,
}) {
  if (rating == Rating.again) {
    return applyWrongAnswer(progress, nowUtc: nowUtc);
  }
  return applyCorrectAnswer(
    progress,
    today: today,
    nowUtc: nowUtc,
    countStreak: !hintUsed,
  );
}

/// 学完一个词：用 FSRS-6 写入初始记忆状态与首次复习排期。
///
/// [failCount] 是本次学习里该词的答错次数，[hintUsed] 表示是否看过提示，
/// [lastAnswerMs] 是最后一关（无提示终测）的作答耗时（超过 8 秒视为犹豫）。
WordProgress completeBaseLearning(
  WordProgress progress, {
  required LocalDate today,
  required DateTime nowUtc,
  required int failCount,
  required bool hintUsed,
  required int lastAnswerMs,
  double desiredRetention = 0.90,
  bool enableFuzz = true,
  Map<LocalDate, int>? dailyLoadCounts,
}) {
  final initialRating = ReviewScheduler.initialLearningRating(
    failCount: failCount,
    hintUsed: hintUsed,
    slowAnswer: lastAnswerMs > ReviewScheduler.slowAnswerThresholdMs,
  );
  final outcome = ReviewScheduler.scheduleFirstReview(
    wordId: progress.wordId,
    failCount: failCount,
    hintUsed: hintUsed,
    slowAnswer: lastAnswerMs > ReviewScheduler.slowAnswerThresholdMs,
    today: today,
    nowUtc: nowUtc,
    desiredRetention: desiredRetention,
    enableFuzz: enableFuzz,
    dailyLoadCounts: dailyLoadCounts,
  );
  return progress.copyWith(
    curriculumState: CurriculumState.learned,
    consecutiveCorrect: kRequiredConsecutiveCorrect,
    baseLearningCompleteAt: progress.baseLearningCompleteAt ?? nowUtc.toUtc(),
    intervalDays: outcome.intervalDays,
    dueDate: outcome.dueDate,
    dueAt: outcome.dueAt,
    lastReviewedAt: nowUtc.toUtc(),
    lastRating: initialRating,
    fsrsStability: outcome.stability,
    fsrsDifficulty: outcome.difficulty,
    fsrsState: outcome.fsrsState,
    fsrsStep: 0,
    fsrsReps: math.max(1, progress.fsrsReps + 1),
    desiredRetention: desiredRetention,
    elapsedDaysAtReview: 0,
    updatedAt: nowUtc.toUtc(),
  );
}

/// 复习作答：按 FSRS-6 更新稳定性、难度与下次到期日。
///
/// * [rating] 应为本轮有效评级（由 `ReviewEngine` 按首答与最差评级综合决定，
///   防止「先忘后认」反而被当作认识推长间隔）；
/// * 达到 90 天判定为掌握，退出复习队列；
/// * 「忘记了」会增加遗忘次数、记录 FSRS post-lapse stability 与更高难度，
///   并安排明天（1 天后）进入重学巩固。
WordProgress applyReviewRating(
  WordProgress progress, {
  required Rating rating,
  required LocalDate today,
  required DateTime nowUtc,
  double? desiredRetention,
  bool enableFuzz = true,
  Map<LocalDate, int>? dailyLoadCounts,
}) {
  final retention = desiredRetention ?? progress.desiredRetention;
  final outcome = ReviewScheduler.scheduleReview(
    progress: progress,
    rating: rating,
    today: today,
    nowUtc: nowUtc,
    desiredRetention: retention,
    enableFuzz: enableFuzz,
    dailyLoadCounts: dailyLoadCounts,
  );
  final mastered = outcome.mastered;
  final isLapse = rating == Rating.again;

  return progress.copyWith(
    curriculumState: mastered
        ? CurriculumState.mastered
        : (isLapse ? CurriculumState.relearning : CurriculumState.learned),
    intervalDays: outcome.intervalDays,
    dueDate: mastered ? null : outcome.dueDate,
    dueAt: mastered ? null : outcome.dueAt,
    clearDueDate: mastered,
    clearDueAt: mastered,
    lastReviewedAt: nowUtc.toUtc(),
    reviewCount: progress.reviewCount + 1,
    lapseCount: isLapse ? progress.lapseCount + 1 : progress.lapseCount,
    lastRating: rating,
    elapsedDaysAtReview: outcome.elapsedDays.toDouble(),
    fsrsStability: outcome.stability,
    fsrsDifficulty: outcome.difficulty,
    fsrsState: outcome.fsrsState,
    fsrsStep: 0,
    fsrsReps: progress.fsrsReps + 1,
    fsrsLapses: isLapse ? progress.fsrsLapses + 1 : progress.fsrsLapses,
    desiredRetention: retention,
    masteredAt: mastered ? nowUtc.toUtc() : progress.masteredAt,
    consecutiveCorrect: isLapse ? 0 : progress.consecutiveCorrect,
    updatedAt: nowUtc.toUtc(),
  );
}

/// 将一个词标记为「标熟（斩词）」，立即退出学习与复习队列。
WordProgress markWordKnown(
  WordProgress progress, {
  required DateTime nowUtc,
}) {
  return progress.copyWith(
    curriculumState: CurriculumState.known,
    clearDueAt: true,
    clearDueDate: true,
    clearSuspendedAt: true,
    masteredAt: progress.masteredAt ?? nowUtc.toUtc(),
    updatedAt: nowUtc.toUtc(),
  );
}

/// 将一个词标记为「暂停」，暂时不出现在学习与复习队列中，保留已有记忆数据。
WordProgress suspendWord(
  WordProgress progress, {
  required DateTime nowUtc,
}) {
  return progress.copyWith(
    curriculumState: CurriculumState.suspended,
    suspendedAt: nowUtc.toUtc(),
    updatedAt: nowUtc.toUtc(),
  );
}

/// 重置词条进度为未学，允许重新进入新词学习流程。
WordProgress resetWordProgress(
  String wordId, {
  required DateTime nowUtc,
  double desiredRetention = 0.90,
}) {
  return WordProgress(
    wordId: wordId,
    curriculumState: CurriculumState.unseen,
    desiredRetention: desiredRetention,
    updatedAt: nowUtc.toUtc(),
  );
}

bool isBaseLearningComplete(WordProgress progress) {
  return progress.consecutiveCorrect >= kRequiredConsecutiveCorrect;
}

/// 是否进入复习队列（已学完或重学中，未掌握/标熟/暂停）。
bool isReviewable(WordProgress progress) {
  return progress.curriculumState == CurriculumState.learned ||
      progress.curriculumState == CurriculumState.relearning;
}

/// 到期判定：`dueDate` 早于或等于今天。
bool isDue(WordProgress progress, LocalDate today) {
  final due = progress.dueDate;
  if (due == null) return false;
  return !due.isAfter(today);
}
