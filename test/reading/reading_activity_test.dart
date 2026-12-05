import 'package:bilisub_studio/reading/domain/reading_activity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('阅读词数按450词每分钟封顶', () {
    final delta = calculateReadingActivityDelta(
      activeSeconds: 30,
      cumulativeWords: 10000,
      countedWords: 0,
      progress: 0.2,
      previouslyCompleted: false,
    );
    expect(delta.activeSeconds, 30);
    expect(delta.wordsRead, 225);
    expect(delta.articlesCompleted, 0);
  });

  test('结合最高已读位置去重，不回补已计词数', () {
    final delta = calculateReadingActivityDelta(
      activeSeconds: 60,
      cumulativeWords: 800,
      countedWords: 500,
      progress: 0.6,
      previouslyCompleted: false,
    );
    expect(delta.wordsRead, 300);
  });

  test('首次达到95%只计一次完成', () {
    final first = calculateReadingActivityDelta(
      activeSeconds: 10,
      cumulativeWords: 100,
      countedWords: 100,
      progress: 0.96,
      previouslyCompleted: false,
    );
    final repeated = calculateReadingActivityDelta(
      activeSeconds: 10,
      cumulativeWords: 100,
      countedWords: 100,
      progress: 1,
      previouslyCompleted: true,
    );
    expect(first.articlesCompleted, 1);
    expect(repeated.articlesCompleted, 0);
  });

  test('无活跃秒数时不增加词数', () {
    final delta = calculateReadingActivityDelta(
      activeSeconds: 0,
      cumulativeWords: 1000,
      countedWords: 0,
      progress: 0.5,
      previouslyCompleted: false,
    );
    expect(delta.wordsRead, 0);
  });
}
