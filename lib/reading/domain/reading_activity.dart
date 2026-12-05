import 'dart:math' as math;

/// 一次阅读活跃Tick应写入的增量统计。
class ReadingActivityDelta {
  const ReadingActivityDelta({
    required this.activeSeconds,
    required this.wordsRead,
    required this.articlesCompleted,
  });

  final int activeSeconds;
  final int wordsRead;
  final int articlesCompleted;
}

/// 按450词/分钟封顶，并结合历史最高已读位置去重后计算阅读增量。
ReadingActivityDelta calculateReadingActivityDelta({
  required int activeSeconds,
  required int cumulativeWords,
  required int countedWords,
  required double progress,
  required bool previouslyCompleted,
}) {
  final seconds = math.max(0, activeSeconds);
  final wordBudget = seconds * 450 ~/ 60;
  final newWords = math.min(
    math.max(0, cumulativeWords - countedWords),
    wordBudget,
  );
  final completed = progress >= 0.95 && !previouslyCompleted;
  return ReadingActivityDelta(
    activeSeconds: seconds,
    wordsRead: newWords,
    articlesCompleted: completed ? 1 : 0,
  );
}
