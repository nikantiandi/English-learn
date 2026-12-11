import 'models.dart';

/// 盲听/英文模式下的单句揭示阶段：隐藏 -> 仅英文 -> 英文+中文。
enum BlindRevealStage { hidden, english, full }

class LineVisibility {
  const LineVisibility({
    required this.showEnglish,
    required this.showChinese,
    required this.showRevealButton,
    required this.revealLabel,
    required this.revealTooltip,
    required this.revealActive,
  });

  final bool showEnglish;
  final bool showChinese;
  final bool showRevealButton;
  final String revealLabel;
  final String revealTooltip;
  final bool revealActive;
}

/// 点击揭示按钮（或按 V 键）后进入下一阶段。
///
/// - 盲听模式：隐藏 → 仅英文 → 中英对照（若无中文则直接回到隐藏） → 隐藏
/// - 英文模式：仅在有中文翻译时在「隐藏中文 / 显示中文」间切换
/// - 中英模式：保持全部显示
BlindRevealStage nextRevealStage({
  required StudyMode mode,
  required BlindRevealStage current,
  required bool hasChinese,
}) {
  switch (mode) {
    case StudyMode.bilingual:
      return BlindRevealStage.full;
    case StudyMode.en:
      if (!hasChinese) return BlindRevealStage.hidden;
      return current == BlindRevealStage.full
          ? BlindRevealStage.hidden
          : BlindRevealStage.full;
    case StudyMode.blind:
      return switch (current) {
        BlindRevealStage.hidden => BlindRevealStage.english,
        BlindRevealStage.english =>
          hasChinese ? BlindRevealStage.full : BlindRevealStage.hidden,
        BlindRevealStage.full => BlindRevealStage.hidden,
      };
  }
}

/// 根据当前学习模式与揭示阶段计算单句的文本展示和右侧按钮文案。
LineVisibility resolveLineVisibility({
  required StudyMode mode,
  required BlindRevealStage stage,
  required bool hasChinese,
}) {
  switch (mode) {
    case StudyMode.bilingual:
      return LineVisibility(
        showEnglish: true,
        showChinese: hasChinese,
        showRevealButton: false,
        revealLabel: '',
        revealTooltip: '',
        revealActive: false,
      );
    case StudyMode.en:
      final showingZh = hasChinese && stage == BlindRevealStage.full;
      return LineVisibility(
        showEnglish: true,
        showChinese: showingZh,
        showRevealButton: hasChinese,
        revealLabel: '中',
        revealTooltip: showingZh ? '隐藏中文 (V)' : '显示中文 (V)',
        revealActive: showingZh,
      );
    case StudyMode.blind:
      return switch (stage) {
        BlindRevealStage.hidden => const LineVisibility(
          showEnglish: false,
          showChinese: false,
          showRevealButton: true,
          revealLabel: '英',
          revealTooltip: '先看英文原文 (V)',
          revealActive: false,
        ),
        BlindRevealStage.english => LineVisibility(
          showEnglish: true,
          showChinese: false,
          showRevealButton: true,
          revealLabel: hasChinese ? '中' : '隐',
          revealTooltip: hasChinese ? '再看中文翻译 (V)' : '重新隐藏原文 (V)',
          revealActive: true,
        ),
        BlindRevealStage.full => LineVisibility(
          showEnglish: true,
          showChinese: hasChinese,
          showRevealButton: true,
          revealLabel: '隐',
          revealTooltip: '重新隐藏原文 (V)',
          revealActive: true,
        ),
      };
  }
}

class PlaybackDecision {
  const PlaybackDecision({
    required this.activeIndex,
    this.loopSeekTo,
    this.jumpToIndex,
    this.pause = false,
    this.pauseAt,
    this.pausedAtSentenceEnd = false,
  });

  final int activeIndex;
  final Duration? loopSeekTo;

  /// 仅难句连播模式下，当前难句播完后需要跳到的下一条难句索引。
  final int? jumpToIndex;
  final bool pause;
  final Duration? pauseAt;

  /// 是否是因为到达单句句尾而自动暂停（便于逐句模式下按空格直接进入下一句）。
  final bool pausedAtSentenceEnd;
}

int sentenceIndexFor(Duration position, List<Sentence> sentences) {
  var low = 0;
  var high = sentences.length - 1;
  final ms = position.inMilliseconds;
  while (low < high) {
    final mid = (low + high + 1) >> 1;
    if (sentences[mid].start * 1000 <= ms) {
      low = mid;
    } else {
      high = mid - 1;
    }
  }
  return low;
}

/// 在全部句子或筛选后的难句列表中计算上一句 / 下一句索引。
int? adjacentSentenceIndex({
  required int currentIndex,
  required int delta,
  required int totalSentences,
  List<int>? visibleIndices,
}) {
  if (totalSentences <= 0 || delta == 0) return null;
  if (visibleIndices == null) {
    final target = currentIndex + delta;
    if (target < 0 || target >= totalSentences) return null;
    return target;
  }
  if (visibleIndices.isEmpty) return null;
  final pos = visibleIndices.indexOf(currentIndex);
  if (pos >= 0) {
    final nextPos = pos + delta;
    if (nextPos < 0 || nextPos >= visibleIndices.length) return null;
    return visibleIndices[nextPos];
  }
  if (delta > 0) {
    for (final candidate in visibleIndices) {
      if (candidate > currentIndex) return candidate;
    }
    return visibleIndices.first;
  }
  for (final candidate in visibleIndices.reversed) {
    if (candidate < currentIndex) return candidate;
  }
  return visibleIndices.last;
}

/// 在倍速档位中步进一档。
double stepPlaybackSpeed(
  double current,
  int delta, [
  List<double> speeds = studySpeeds,
]) {
  if (speeds.isEmpty) return current;
  var closest = 0;
  var bestDiff = (speeds.first - current).abs();
  for (var i = 1; i < speeds.length; i++) {
    final diff = (speeds[i] - current).abs();
    if (diff < bestDiff) {
      bestDiff = diff;
      closest = i;
    }
  }
  final target = (closest + delta).clamp(0, speeds.length - 1);
  return speeds[target];
}

/// 根据播放位置决定高亮句子、循环跳转、难句连跳和单句播完暂停。
///
/// 循环或单句播放时高亮固定在目标句，避免句尾瞬间切到下一句
/// 造成列表来回滚动。
PlaybackDecision decidePlayback({
  required Duration position,
  required List<Sentence> sentences,
  int? loopIndex,
  int? stopAfterIndex,
  int? holdIndex,
  bool stopAfterArmed = true,
  bool sentenceBySentence = false,
  int? lastActiveIndex,
  List<int>? restrictedIndices,
}) {
  if (sentences.isEmpty) {
    return const PlaybackDecision(activeIndex: 0);
  }

  final loopValid =
      loopIndex != null && loopIndex >= 0 && loopIndex < sentences.length;
  final stopValid =
      stopAfterIndex != null &&
      stopAfterIndex >= 0 &&
      stopAfterIndex < sentences.length;
  final holdValid =
      holdIndex != null && holdIndex >= 0 && holdIndex < sentences.length;

  final pinned = loopValid
      ? loopIndex
      : stopValid
      ? stopAfterIndex
      : holdValid
      ? holdIndex
      : null;
  final activeIndex = pinned ?? sentenceIndexFor(position, sentences);

  if (loopValid) {
    final sentence = sentences[loopIndex];
    final end = sentence.endTime;
    final shouldSeek = position >= end;
    return PlaybackDecision(
      activeIndex: loopIndex,
      loopSeekTo: shouldSeek ? sentence.startTime : null,
    );
  }

  if (stopValid) {
    final sentence = sentences[stopAfterIndex];
    final start = sentence.startTime;
    final end = sentence.endTime;
    // 点击新句子后，播放器可能先上报旧位置；只在目标句附近
    // 才认定“播完”，避免一进来就误暂停。
    final inRange =
        position >= start - const Duration(milliseconds: 150) &&
        position <= end + const Duration(milliseconds: 600);
    if (stopAfterArmed && inRange && position >= end) {
      return PlaybackDecision(
        activeIndex: stopAfterIndex,
        pause: true,
        pauseAt: end,
        pausedAtSentenceEnd: true,
      );
    }
    return PlaybackDecision(activeIndex: stopAfterIndex);
  }

  if (holdValid) {
    return PlaybackDecision(activeIndex: holdIndex);
  }

  final lastValid =
      lastActiveIndex != null &&
      lastActiveIndex >= 0 &&
      lastActiveIndex < sentences.length;

  if (sentenceBySentence && lastValid) {
    final sentence = sentences[lastActiveIndex];
    final start = sentence.startTime;
    final end = sentence.endTime;
    final inRange =
        position >= start - const Duration(milliseconds: 150) &&
        position <= end + const Duration(milliseconds: 600);
    if (inRange && position >= end) {
      return PlaybackDecision(
        activeIndex: lastActiveIndex,
        pause: true,
        pauseAt: end,
        pausedAtSentenceEnd: true,
      );
    }
  }

  if (restrictedIndices != null && restrictedIndices.isNotEmpty && lastValid) {
    final pos = restrictedIndices.indexOf(lastActiveIndex);
    if (pos >= 0) {
      final sentence = sentences[lastActiveIndex];
      final start = sentence.startTime;
      final end = sentence.endTime;
      final inRange =
          position >= start - const Duration(milliseconds: 150) &&
          position <= end + const Duration(milliseconds: 600);
      if (inRange && position >= end) {
        if (pos + 1 < restrictedIndices.length) {
          final nextIndex = restrictedIndices[pos + 1];
          return PlaybackDecision(
            activeIndex: nextIndex,
            jumpToIndex: nextIndex,
          );
        }
        return PlaybackDecision(
          activeIndex: lastActiveIndex,
          pause: true,
          pauseAt: end,
          pausedAtSentenceEnd: true,
        );
      }
    }
  }

  return PlaybackDecision(activeIndex: activeIndex);
}

bool shouldCountListeningTick({
  required bool playing,
  required bool dragging,
  required bool buffering,
  required Duration position,
  required Duration? previousPosition,
}) {
  if (!playing || dragging || buffering) return false;
  if (previousPosition == null) return true;
  return (position - previousPosition).inMilliseconds.abs() >= 150;
}

/// 判断异步 `seek(target)` 尚未落稳前，媒体播放器上报的旧位置帧是否应丢弃。
///
/// 防止逐句停顿、单句循环、仅听难句跨句跳转时被旧位置误判为句尾暂停或闪回非目标句。
bool isStalePreSeekPosition({
  required Duration position,
  required Duration target,
  Duration? targetSentenceEnd,
  required Duration elapsedSinceSeek,
  Duration timeout = const Duration(milliseconds: 900),
  Duration preTolerance = const Duration(milliseconds: 300),
  Duration postTolerance = const Duration(milliseconds: 1200),
}) {
  if (elapsedSinceSeek >= timeout) return false;
  final lowerBound =
      target > preTolerance ? target - preTolerance : Duration.zero;
  if (position < lowerBound) return true;
  if (targetSentenceEnd != null && targetSentenceEnd > target) {
    final minUpper = target + const Duration(milliseconds: 250);
    final upperBound = targetSentenceEnd > minUpper
        ? targetSentenceEnd
        : minUpper;
    if (position >= upperBound) return true;
  } else if (position > target + postTolerance) {
    return true;
  }
  return false;
}
