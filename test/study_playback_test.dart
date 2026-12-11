import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/study_playback.dart';
import 'package:flutter_test/flutter_test.dart';

List<Sentence> _sentences() {
  return [
    for (var i = 0; i < 4; i++)
      Sentence(
        index: i + 1,
        start: i.toDouble(),
        end: (i + 1).toDouble(),
        text: 'line ${i + 1}',
        zh: '',
      ),
  ];
}

void main() {
  test('普通播放高亮当前句', () {
    final decision = decidePlayback(
      position: const Duration(milliseconds: 1500),
      sentences: _sentences(),
    );
    expect(decision.activeIndex, 1);
    expect(decision.loopSeekTo, isNull);
    expect(decision.pause, isFalse);
  });

  test('单句循环在句尾跳回本句，不把高亮切到下一句', () {
    final decision = decidePlayback(
      position: const Duration(milliseconds: 2100),
      sentences: _sentences(),
      loopIndex: 1,
    );
    expect(decision.activeIndex, 1);
    expect(decision.loopSeekTo, const Duration(seconds: 1));
    expect(decision.pause, isFalse);
  });

  test('单句循环在句内不触发跳转', () {
    final decision = decidePlayback(
      position: const Duration(milliseconds: 1500),
      sentences: _sentences(),
      loopIndex: 1,
    );
    expect(decision.activeIndex, 1);
    expect(decision.loopSeekTo, isNull);
  });

  test('单句播放到句尾要求暂停并保持高亮', () {
    final decision = decidePlayback(
      position: const Duration(milliseconds: 2050),
      sentences: _sentences(),
      stopAfterIndex: 1,
    );
    expect(decision.activeIndex, 1);
    expect(decision.pause, isTrue);
    expect(decision.pauseAt, const Duration(seconds: 2));
  });

  test('点击新句子后忽略播放器上报的旧位置', () {
    final decision = decidePlayback(
      position: const Duration(seconds: 20),
      sentences: _sentences(),
      stopAfterIndex: 1,
    );
    expect(decision.activeIndex, 1);
    expect(decision.pause, isFalse);
  });

  test('尚未真正进入目标句时不因旧句尾位置暂停', () {
    final decision = decidePlayback(
      position: const Duration(seconds: 2),
      sentences: _sentences(),
      stopAfterIndex: 1,
      stopAfterArmed: false,
    );
    expect(decision.activeIndex, 1);
    expect(decision.pause, isFalse);
  });

  test('单句播放尚未到句尾时继续播放', () {
    final decision = decidePlayback(
      position: const Duration(milliseconds: 1500),
      sentences: _sentences(),
      stopAfterIndex: 1,
    );
    expect(decision.activeIndex, 1);
    expect(decision.pause, isFalse);
  });

  test('暂停后保持高亮在原句', () {
    final decision = decidePlayback(
      position: const Duration(milliseconds: 2600),
      sentences: _sentences(),
      holdIndex: 1,
    );
    expect(decision.activeIndex, 1);
    expect(decision.pause, isFalse);
  });

  test('没有句子时返回 0', () {
    final decision = decidePlayback(
      position: const Duration(seconds: 1),
      sentences: const [],
    );
    expect(decision.activeIndex, 0);
  });

  test('逐句停顿模式在当前句结束时自动暂停并标记 pausedAtSentenceEnd', () {
    final decision = decidePlayback(
      position: const Duration(milliseconds: 2050),
      sentences: _sentences(),
      sentenceBySentence: true,
      lastActiveIndex: 1,
    );
    expect(decision.activeIndex, 1);
    expect(decision.pause, isTrue);
    expect(decision.pauseAt, const Duration(seconds: 2));
    expect(decision.pausedAtSentenceEnd, isTrue);
  });

  test('仅听难句模式在句尾自动跳转到下一句难句，末句结束后暂停', () {
    final jump = decidePlayback(
      position: const Duration(milliseconds: 1050),
      sentences: _sentences(),
      lastActiveIndex: 0,
      restrictedIndices: const [0, 3],
    );
    expect(jump.activeIndex, 3);
    expect(jump.jumpToIndex, 3);
    expect(jump.pause, isFalse);

    final finish = decidePlayback(
      position: const Duration(milliseconds: 4050),
      sentences: _sentences(),
      lastActiveIndex: 3,
      restrictedIndices: const [0, 3],
    );
    expect(finish.activeIndex, 3);
    expect(finish.jumpToIndex, isNull);
    expect(finish.pause, isTrue);
    expect(finish.pausedAtSentenceEnd, isTrue);
  });

  test('adjacentSentenceIndex 正确处理普通列表与筛选难句列表', () {
    expect(
      adjacentSentenceIndex(currentIndex: 0, delta: -1, totalSentences: 4),
      isNull,
    );
    expect(
      adjacentSentenceIndex(currentIndex: 1, delta: 1, totalSentences: 4),
      2,
    );
    expect(
      adjacentSentenceIndex(
        currentIndex: 0,
        delta: 1,
        totalSentences: 4,
        visibleIndices: const [0, 2],
      ),
      2,
    );
    expect(
      adjacentSentenceIndex(
        currentIndex: 1,
        delta: 1,
        totalSentences: 4,
        visibleIndices: const [0, 2],
      ),
      2,
    );
    expect(
      adjacentSentenceIndex(
        currentIndex: 2,
        delta: 1,
        totalSentences: 4,
        visibleIndices: const [0, 2],
      ),
      isNull,
    );
  });

  test('stepPlaybackSpeed 按档位步进且不越界', () {
    expect(stepPlaybackSpeed(1.0, -1), 0.9);
    expect(stepPlaybackSpeed(1.0, 1), 1.15);
    expect(stepPlaybackSpeed(0.5, -1), 0.5);
    expect(stepPlaybackSpeed(1.5, 1), 1.5);
  });

  test('盲听分层揭晓：有中文时 隐藏->英文->中文->隐藏，无中文时直接回隐藏', () {
    var stage = BlindRevealStage.hidden;
    expect(
      resolveLineVisibility(
        mode: StudyMode.blind,
        stage: stage,
        hasChinese: true,
      ).revealLabel,
      '英',
    );

    stage = nextRevealStage(
      mode: StudyMode.blind,
      current: stage,
      hasChinese: true,
    );
    expect(stage, BlindRevealStage.english);
    final englishOnly = resolveLineVisibility(
      mode: StudyMode.blind,
      stage: stage,
      hasChinese: true,
    );
    expect(englishOnly.showEnglish, isTrue);
    expect(englishOnly.showChinese, isFalse);
    expect(englishOnly.revealLabel, '中');

    stage = nextRevealStage(
      mode: StudyMode.blind,
      current: stage,
      hasChinese: true,
    );
    expect(stage, BlindRevealStage.full);
    final full = resolveLineVisibility(
      mode: StudyMode.blind,
      stage: stage,
      hasChinese: true,
    );
    expect(full.showEnglish, isTrue);
    expect(full.showChinese, isTrue);
    expect(full.revealLabel, '隐');

    stage = nextRevealStage(
      mode: StudyMode.blind,
      current: stage,
      hasChinese: true,
    );
    expect(stage, BlindRevealStage.hidden);

    // 无中文翻译时在英文模式下不显示无效的「中」按钮
    final enNoZh = resolveLineVisibility(
      mode: StudyMode.en,
      stage: BlindRevealStage.hidden,
      hasChinese: false,
    );
    expect(enNoZh.showRevealButton, isFalse);
  });

  test('收听计时忽略暂停、拖动、缓冲与位置未推进', () {
    Duration count({
      bool playing = true,
      bool dragging = false,
      bool buffering = false,
      Duration position = const Duration(seconds: 2),
      Duration? previous,
    }) {
      return shouldCountListeningTick(
            playing: playing,
            dragging: dragging,
            buffering: buffering,
            position: position,
            previousPosition: previous,
          )
          ? const Duration(seconds: 1)
          : Duration.zero;
    }

    expect(count(), const Duration(seconds: 1));
    expect(count(playing: false), Duration.zero);
    expect(count(dragging: true), Duration.zero);
    expect(count(buffering: true), Duration.zero);
    expect(
      count(
        position: const Duration(seconds: 2),
        previous: const Duration(seconds: 2),
      ),
      Duration.zero,
    );
    expect(
      count(
        position: const Duration(milliseconds: 2300),
        previous: const Duration(seconds: 2),
      ),
      const Duration(seconds: 1),
    );
  });

  test('异步 seek 落稳前丢弃旧位置帧，到达目标窗口或超时后放行', () {
    // 从句 0 (5s) 跳到句 5 (25s-29s)，旧位置 5.1s 应被丢弃
    expect(
      isStalePreSeekPosition(
        position: const Duration(milliseconds: 5100),
        target: const Duration(seconds: 25),
        targetSentenceEnd: const Duration(seconds: 29),
        elapsedSinceSeek: const Duration(milliseconds: 120),
      ),
      isTrue,
    );
    // 到达目标附近 25.05s 立即放行
    expect(
      isStalePreSeekPosition(
        position: const Duration(milliseconds: 25050),
        target: const Duration(seconds: 25),
        targetSentenceEnd: const Duration(seconds: 29),
        elapsedSinceSeek: const Duration(milliseconds: 120),
      ),
      isFalse,
    );
    // 句尾重播当前句 (5s-8s)，旧位置仍在 8.05s 应被丢弃防止立即重暂停
    expect(
      isStalePreSeekPosition(
        position: const Duration(milliseconds: 8050),
        target: const Duration(seconds: 5),
        targetSentenceEnd: const Duration(seconds: 8),
        elapsedSinceSeek: const Duration(milliseconds: 100),
      ),
      isTrue,
    );
    // 超过超时时间后强制放行
    expect(
      isStalePreSeekPosition(
        position: const Duration(milliseconds: 8050),
        target: const Duration(seconds: 5),
        targetSentenceEnd: const Duration(seconds: 8),
        elapsedSinceSeek: const Duration(milliseconds: 950),
      ),
      isFalse,
    );
  });
}
