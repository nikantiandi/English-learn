import 'dart:math' as math;

import '../curriculum.dart';
import '../local_date.dart';
import '../models.dart';
import 'learning_models.dart';

/// 一次学习作答的结果。
class LearningAnswerResult {
  const LearningAnswerResult({
    required this.plan,
    required this.progress,
    required this.completed,
    required this.consecutiveCorrect,
    this.nextDueLabel,
    this.nextGapCards,
    this.isFiller = false,
  });

  final LearningSessionPlan plan;
  final WordProgress progress;

  /// 本次作答是否让这个词完成了基础学习。
  final bool completed;
  final int consecutiveCorrect;
  final String? nextDueLabel;

  /// 未学完时该词预计再隔多少张卡重新出现（供界面轻提示渐进间隔）。
  final int? nextGapCards;
  final bool isFiller;
}

/// 学习队列的推进逻辑（不背单词风格：4–5 词滑动工作窗口 + 渐进拉长间隔）。
///
/// 核心规则：
/// * **4–5 词滑动工作窗口**：无论本组目标设为 10、20 还是 30 词，队列中同时处于
///   L0/L1 陌生巩固阶段的词始终控制在 4–5 个（贴合工作记忆容量），其余候选词暂存
///   `pendingWordIds`，每当词升入 L2、学完或标熟释放名额时平滑滑入新词；
/// * **3 个差异化认知关卡**：释义辨析 → 反向提取/例句/拼写 → 无提示终测；
/// * **渐进拉长间隔（Expanding Retrieval）**：
///   - 答错 / 不认识（回炉 L0）：2–3 张卡后立刻抢救巩固；
///   - 看提示答对（留在原关）：3 张卡后再测；
///   - 通过第 1 关（L0 → L1）：4–6 张卡后进入反向/语境巩固（目标 5）；
///   - 通过第 2 关（L1 → L2）：8–12 张卡后跨词干扰终测（目标 9）；
/// * **防连点**：非单字批次绝不让同一个词紧挨着重复；收尾只剩 1 个难词时自动穿插
///   本批已学完词的轻量巩固卡（`isFiller: true`）；
/// * **完成交棒 FSRS-6**：连对 3 次后写入初始稳定性、难度与首次到期日。
abstract final class LearningEngine {
  /// 陌生词（L0/L1）滑动工作窗口的目标容量（冷却空窗期允许临时扩至 +1 = 5 词）。
  static const int defaultWindowSize = 4;

  /// 队列中同时在途的最大词数上限（严守 Cowan 4±1 工作记忆容量：最多 5 词同时在脑中循环，
  /// 必须有词毕业或标熟腾出位置才滑入第 6 个新词，最快在第 11 步即可看到第 1 个词毕业）。
  static const int maxInFlightWords = 5;

  /// 首次答错 / 点「不认识」后的抢救间隔（张卡）。
  static const int failFirstGap = 2;

  /// 同一词再次答错后的抢救间隔（张卡），保持在 2–3 张卡内避免机械感。
  static const int failRepeatGap = 3;

  /// 查看提示后答对（未升关）的再测间隔（张卡）。
  static const int hintGap = 3;

  /// 通过第 1 关（L0 → L1）后的巩固间隔目标（实际分布 4–6 张卡）。
  static const int level1Gap = 4;

  /// 通过第 2 关（L1 → L2 无提示终测）后的延迟间隔目标（严控 5 词窗口下实际分布 6–9 张卡）。
  static const int level2Gap = 7;

  static LearningSessionPlan buildPlan({
    required String sessionId,
    required String deckId,
    required DateTime startedAt,
    required int batchSize,
    required LearningSelection selection,
    required List<LearningQueueItem> Function(LearningCandidate candidate)
    questionBuilder,
    int windowSize = defaultWindowSize,
  }) {
    final selected = <LearningCandidate>[
      ...selection.continuation,
      ...selection.newWords,
    ];
    final newIds = selection.newWords
        .map((candidate) => candidate.word.id)
        .toSet();
    final snapshots = [
      for (final candidate in selected)
        LearningWordSnapshot(
          wordId: candidate.word.id,
          lemma: candidate.word.lemma,
          pronunciation: candidate.word.pronunciation,
          partOfSpeech: candidate.word.partOfSpeech,
          definition: candidate.sense.definition,
          example: candidate.sense.example,
          exampleTranslation: candidate.sense.exampleTranslation,
          isNew: newIds.contains(candidate.word.id),
          initialLevel: _initialLevelFor(candidate),
        ),
    ];

    final effectiveWindow = math.max(1, windowSize);
    final initialCount = math.min(effectiveWindow, selected.length);
    final queue = <LearningQueueItem>[];
    var seedTurn = 0;
    for (var i = 0; i < initialCount; i++) {
      for (final item in questionBuilder(selected[i])) {
        queue.add(item.copyWith(dueTurn: seedTurn));
        seedTurn++;
      }
    }
    final pendingWordIds = [
      for (var i = initialCount; i < selected.length; i++) selected[i].word.id,
    ];

    return LearningSessionPlan(
      id: sessionId,
      deckId: deckId,
      startedAt: startedAt.toUtc(),
      targetCount: selected.length,
      batchSize: batchSize,
      words: List<LearningWordSnapshot>.unmodifiable(snapshots),
      queue: List<LearningQueueItem>.unmodifiable(queue),
      pendingWordIds: List<String>.unmodifiable(pendingWordIds),
      windowSize: effectiveWindow,
      turn: 0,
    );
  }

  static String itemId(String wordId, int level, int answers) {
    return '$wordId|L$level|A$answers';
  }

  /// 应用一次作答，按渐进拉长间隔重新调度并按需从待入队池滑入新词。
  static LearningAnswerResult apply({
    required LearningSessionPlan plan,
    required WordProgress progress,
    required bool wasCorrect,
    required bool hintUsed,
    required int elapsedMs,
    required DateTime nowUtc,
    required LocalDate today,
    required bool spelling,
    required LearningQueueItem Function(String wordId, int level, int answers)
    itemBuilder,
    int? selectedOptionIndex,
    String? typedAnswer,
    double desiredRetention = 0.90,
    bool enableFuzz = true,
    Map<LocalDate, int>? dailyLoadCounts,
  }) {
    final head = plan.queue.isEmpty ? null : plan.queue.first;
    final wordId = head?.wordId ?? progress.wordId;
    final nextTurn = plan.turn + 1;

    // 穿插巩固卡：只标记已答并推进轮次，不改动单词 FSRS 排期，也不再生成后续卡片。
    if (head != null && head.isFiller) {
      final queue = <LearningQueueItem>[
        head.copyWith(
          submitted: true,
          wasCorrect: wasCorrect,
          hintUsed: hintUsed || head.hintUsed,
          selectedOptionIndex: selectedOptionIndex,
          typedAnswer: typedAnswer,
        ),
        ...plan.queue.skip(1),
      ];
      return LearningAnswerResult(
        plan: plan.copyWith(
          queue: List<LearningQueueItem>.unmodifiable(queue),
          turn: nextTurn,
        ),
        progress: progress,
        completed: false,
        consecutiveCorrect: progress.consecutiveCorrect,
        isFiller: true,
      );
    }

    final previousStats = plan.statsFor(wordId);
    final stats = previousStats.record(
      wasCorrect: wasCorrect,
      usedHint: hintUsed,
      elapsedMs: elapsedMs,
    );

    var updated = applyRating(
      progress,
      rating: wasCorrect ? Rating.good : Rating.again,
      today: today,
      nowUtc: nowUtc,
      hintUsed: hintUsed,
    );

    final completed = isBaseLearningComplete(updated);
    String? nextDueLabel;
    if (completed) {
      updated = completeBaseLearning(
        updated,
        today: today,
        nowUtc: nowUtc,
        failCount: stats.fails,
        hintUsed: stats.hintUsed,
        lastAnswerMs: stats.lastAnswerMs,
        desiredRetention: desiredRetention,
        enableFuzz: enableFuzz,
        dailyLoadCounts: dailyLoadCounts,
      );
      nextDueLabel = updated.intervalDays == 1
          ? '明天'
          : '${updated.intervalDays} 天后';
    }

    final nextStats = <String, LearningWordStats>{...plan.stats, wordId: stats};
    final finished = completed && !plan.finishedWordIds.contains(wordId)
        ? <String>[...plan.finishedWordIds, wordId]
        : plan.finishedWordIds;

    final submittedHead = head?.copyWith(
      submitted: true,
      wasCorrect: wasCorrect,
      hintUsed: hintUsed || head.hintUsed,
      selectedOptionIndex: selectedOptionIndex,
      typedAnswer: typedAnswer,
    );

    final upcoming = <LearningQueueItem>[
      for (var index = 1; index < plan.queue.length; index++)
        if (!(completed && plan.queue[index].wordId == wordId))
          plan.queue[index],
    ];

    LearningQueueItem? scheduledNext;
    if (!completed) {
      final targetGap = _targetGap(
        wasCorrect: wasCorrect,
        hintUsed: hintUsed,
        consecutiveCorrect: updated.consecutiveCorrect,
        failCount: stats.fails,
      );
      scheduledNext = itemBuilder(
        wordId,
        updated.consecutiveCorrect,
        stats.answers,
      ).copyWith(dueTurn: nextTurn + targetGap);
      upcoming.add(scheduledNext);
    }

    final pending = <String>[...plan.pendingWordIds];
    _refillWindow(
      upcoming: upcoming,
      pending: pending,
      plan: plan,
      nextTurn: nextTurn,
      allowCoolingExpansion: true,
      itemBuilder: itemBuilder,
    );

    _sortUpcoming(upcoming, nextStats);

    // 防止同一个词紧挨着重复出现：有其它词则优先让其它词顶到前面；
    // 若批次收尾只剩这 1 个词且本批已有学完的其它词，则穿插 1 张轻量巩固卡。
    if (upcoming.isNotEmpty && upcoming.first.wordId == wordId) {
      final altIndex = upcoming.indexWhere((item) => item.wordId != wordId);
      if (altIndex > 0) {
        final alt = upcoming.removeAt(altIndex);
        upcoming.insert(0, alt);
      } else if (!completed) {
        final fillerWordId = _pickFillerWordId(
          finishedWordIds: finished,
          excludeWordId: wordId,
          stepIndex: stats.answers,
        );
        if (fillerWordId != null) {
          upcoming.insert(
            0,
            LearningQueueItem(
              id: '$fillerWordId|filler|$wordId|A${stats.answers}',
              wordId: fillerWordId,
              kind: LearningStepKind.wordCard,
              round: 0,
              isFiller: true,
              dueTurn: nextTurn,
            ),
          );
        }
      }
    }

    int? nextGapCards;
    if (scheduledNext != null) {
      final pos = upcoming.indexWhere((item) => item.id == scheduledNext!.id);
      if (pos > 0) {
        nextGapCards = pending.isEmpty
            ? pos
            : math.max(pos, scheduledNext.dueTurn - nextTurn);
      }
    }

    final queue = <LearningQueueItem>[
      ?submittedHead,
      ...upcoming,
    ];

    return LearningAnswerResult(
      plan: plan.copyWith(
        queue: List<LearningQueueItem>.unmodifiable(queue),
        pendingWordIds: List<String>.unmodifiable(pending),
        turn: nextTurn,
        stats: nextStats,
        finishedWordIds: List<String>.unmodifiable(finished),
      ),
      progress: updated,
      completed: completed,
      consecutiveCorrect: updated.consecutiveCorrect,
      nextDueLabel: nextDueLabel,
      nextGapCards: nextGapCards,
    );
  }

  /// 将某个词标熟（斩词），移出队列与待入队池，并按需立即从待入队池补位。
  static LearningSessionPlan markKnown(
    LearningSessionPlan plan,
    String wordId, {
    LearningQueueItem Function(String wordId, int level, int answers)?
    itemBuilder,
  }) {
    final remaining = plan.queue
        .where((item) => item.wordId != wordId)
        .toList();
    final pending = plan.pendingWordIds
        .where((id) => id != wordId)
        .toList();
    final known = plan.knownWordIds.contains(wordId)
        ? plan.knownWordIds
        : <String>[...plan.knownWordIds, wordId];

    if (itemBuilder != null && pending.isNotEmpty) {
      final hasSubmittedHead =
          remaining.isNotEmpty && remaining.first.submitted;
      final submittedHead = hasSubmittedHead ? remaining.removeAt(0) : null;
      _refillWindow(
        upcoming: remaining,
        pending: pending,
        plan: plan,
        nextTurn: plan.turn,
        itemBuilder: itemBuilder,
      );
      _sortUpcoming(remaining, plan.stats);
      if (submittedHead != null) {
        remaining.insert(0, submittedHead);
      }
    }

    return plan.copyWith(
      queue: List<LearningQueueItem>.unmodifiable(remaining),
      pendingWordIds: List<String>.unmodifiable(pending),
      knownWordIds: List<String>.unmodifiable(known),
    );
  }

  /// 恢复旧会话并过滤掉外部已标熟/暂停的词后，按窗口容量把待入队词补进队列。
  static LearningSessionPlan refillPending(
    LearningSessionPlan plan, {
    required LearningQueueItem Function(String wordId, int level, int answers)
    itemBuilder,
  }) {
    if (plan.pendingWordIds.isEmpty) return plan;
    final remaining = <LearningQueueItem>[...plan.queue];
    final pending = <String>[...plan.pendingWordIds];
    final hasSubmittedHead = remaining.isNotEmpty && remaining.first.submitted;
    final submittedHead = hasSubmittedHead ? remaining.removeAt(0) : null;

    _refillWindow(
      upcoming: remaining,
      pending: pending,
      plan: plan,
      nextTurn: plan.turn,
      itemBuilder: itemBuilder,
    );
    if (pending.length == plan.pendingWordIds.length) {
      return plan;
    }
    _sortUpcoming(remaining, plan.stats);
    if (submittedHead != null) {
      remaining.insert(0, submittedHead);
    }
    return plan.copyWith(
      queue: List<LearningQueueItem>.unmodifiable(remaining),
      pendingWordIds: List<String>.unmodifiable(pending),
    );
  }

  /// 在连续学习流中直接追加一批新词到待入队池，并按窗口容量立即补位，不打断当前学习节奏。
  static LearningSessionPlan appendWords(
    LearningSessionPlan plan, {
    required List<LearningWordSnapshot> additions,
    required LearningQueueItem Function(String wordId, int level, int answers)
    itemBuilder,
  }) {
    if (additions.isEmpty) return plan;
    final existingIds = plan.words.map((w) => w.wordId).toSet();
    final fresh = [
      for (final word in additions)
        if (existingIds.add(word.wordId)) word,
    ];
    if (fresh.isEmpty) return plan;
    final expanded = plan.copyWith(
      targetCount: plan.targetCount + fresh.length,
      words: List<LearningWordSnapshot>.unmodifiable([...plan.words, ...fresh]),
      pendingWordIds: List<String>.unmodifiable([
        ...plan.pendingWordIds,
        for (final word in fresh) word.wordId,
      ]),
    );
    return refillPending(expanded, itemBuilder: itemBuilder);
  }

  /// 提交后点「继续」：把已答的队首题出队。
  static LearningSessionPlan advance(LearningSessionPlan plan) {
    if (plan.queue.isEmpty) return plan;
    return plan.copyWith(
      queue: List<LearningQueueItem>.unmodifiable(
        plan.queue.skip(1).toList(growable: false),
      ),
    );
  }

  static int _initialLevelFor(LearningCandidate candidate) {
    final progress = candidate.progress;
    if (progress != null &&
        progress.curriculumState == CurriculumState.learning) {
      return progress.consecutiveCorrect.clamp(
        0,
        kRequiredConsecutiveCorrect - 1,
      );
    }
    return 0;
  }

  static int _targetGap({
    required bool wasCorrect,
    required bool hintUsed,
    required int consecutiveCorrect,
    required int failCount,
  }) {
    if (!wasCorrect) {
      return failCount <= 1 ? failFirstGap : failRepeatGap;
    }
    if (hintUsed) {
      return hintGap;
    }
    if (consecutiveCorrect == 1) {
      return level1Gap;
    }
    if (consecutiveCorrect >= 2) {
      return level2Gap;
    }
    return hintGap;
  }

  static void _refillWindow({
    required List<LearningQueueItem> upcoming,
    required List<String> pending,
    required LearningSessionPlan plan,
    required int nextTurn,
    required LearningQueueItem Function(String wordId, int level, int answers)
    itemBuilder,
    bool allowCoolingExpansion = false,
  }) {
    final maxInFlight = math.max(maxInFlightWords, plan.windowSize + 1);
    var nextNewDue = nextTurn;
    for (final item in upcoming) {
      if (!item.isFiller &&
          item.round <= 1 &&
          plan.statsFor(item.wordId).answers == 0 &&
          item.dueTurn >= nextNewDue) {
        nextNewDue = item.dueTurn + 1;
      }
    }
    while (pending.isNotEmpty) {
      final activeL0L1 = _distinctWordCount(upcoming, maxRound: 2);
      final totalReal = _distinctWordCount(upcoming);
      final earliestDue = upcoming.isEmpty
          ? nextTurn
          : upcoming.fold<int>(
              upcoming.first.dueTurn,
              (minVal, item) => math.min(minVal, item.dueTurn),
            );
      final needSlot = activeL0L1 < plan.windowSize && totalReal < maxInFlight;
      final coolingGap =
          allowCoolingExpansion &&
          earliestDue > nextTurn &&
          totalReal < maxInFlight &&
          activeL0L1 < plan.windowSize + 1;
      if (!needSlot && !coolingGap) break;

      final nextWordId = pending.removeAt(0);
      final initialLevel = plan.wordFor(nextWordId)?.initialLevel ?? 0;
      final answersSeed = math.max(
        initialLevel,
        plan.statsFor(nextWordId).answers,
      );
      upcoming.add(
        itemBuilder(
          nextWordId,
          initialLevel,
          answersSeed,
        ).copyWith(dueTurn: nextNewDue),
      );
      nextNewDue++;
    }
  }

  static int _distinctWordCount(
    List<LearningQueueItem> items, {
    int? maxRound,
  }) {
    final seen = <String>{};
    for (final item in items) {
      if (item.isFiller) continue;
      if (maxRound != null && item.round > maxRound) continue;
      seen.add(item.wordId);
    }
    return seen.length;
  }

  static void _sortUpcoming(
    List<LearningQueueItem> upcoming,
    Map<String, LearningWordStats> stats,
  ) {
    final indexed = [
      for (var i = 0; i < upcoming.length; i++) (index: i, item: upcoming[i]),
    ];
    indexed.sort((a, b) {
      final byDue = a.item.dueTurn.compareTo(b.item.dueTurn);
      if (byDue != 0) return byDue;
      final byPriority = _priority(a.item, stats).compareTo(
        _priority(b.item, stats),
      );
      if (byPriority != 0) return byPriority;
      return a.index.compareTo(b.index);
    });
    for (var i = 0; i < indexed.length; i++) {
      upcoming[i] = indexed[i].item;
    }
  }

  /// 同一 `dueTurn` 下的优先级：穿插卡 < 错词抢救 < L1 巩固 < L2 终测 < 刚滑入新词。
  static int _priority(
    LearningQueueItem item,
    Map<String, LearningWordStats> stats,
  ) {
    if (item.isFiller) return -1;
    if (item.round <= 1) {
      final answers = stats[item.wordId]?.answers ?? 0;
      return answers > 0 ? 0 : 3;
    }
    if (item.round == 2) return 1;
    return 2;
  }

  static String? _pickFillerWordId({
    required List<String> finishedWordIds,
    required String excludeWordId,
    required int stepIndex,
  }) {
    final pool = finishedWordIds
        .where((id) => id != excludeWordId)
        .toList(growable: false);
    if (pool.isEmpty) return null;
    return pool[stepIndex % pool.length];
  }
}
