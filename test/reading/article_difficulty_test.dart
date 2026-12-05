import 'package:bilisub_studio/reading/domain/article_difficulty.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('短句与基础词汇评估为初级难度', () {
    final metrics = assessArticleDifficulty(
      'The cat sat on the mat. The dog ran to the park. '
      'A boy ate an apple and drank some water.',
    );
    expect(metrics.difficulty, ArticleDifficulty.elementary);
    expect(metrics.examLabel, '四级基础');
    expect(metrics.averageSentenceLength, lessThan(12));
  });

  test('长句与学术词汇会提高难度和考试适配', () {
    final metrics = assessArticleDifficulty(
      'The empirical investigation demonstrates that institutional frameworks '
      'significantly influence the distribution of resources, thereby creating '
      'a complex interaction between economic policy and social outcomes across '
      'multiple communities and demographic groups. '
      'Furthermore, the hypothesis requires a comprehensive analysis of '
      'multiple variables before any definitive conclusion can be established, '
      'and the resulting evidence must be interpreted within its specific '
      'historical and cultural context. '
      'Consequently, scholars must evaluate the available data carefully and '
      'acknowledge the limitations inherent in any comprehensive research design.',
    );
    expect(metrics.difficulty, ArticleDifficulty.expert);
    expect(metrics.examLabel, '考研 / 雅思');
    expect(metrics.academicWordRatio, greaterThan(0));
    expect(metrics.longSentenceRatio, greaterThan(0));
  });

  test('空文本返回零指标而不是崩溃', () {
    final metrics = assessArticleDifficulty('');
    expect(metrics.wordCount, 0);
    expect(metrics.sentenceCount, 0);
    expect(metrics.averageSentenceLength, 0);
    expect(metrics.difficulty, ArticleDifficulty.elementary);
  });

  test('常见词形还原后可以命中学术词表', () {
    for (final word in ['analyzing', 'established', 'policies']) {
      final metrics = assessArticleDifficulty('$word.');
      expect(metrics.wordCount, 1, reason: word);
      expect(metrics.academicWordRatio, 1.0, reason: word);
    }
  });

  test('缩写和小数不会虚增句子数量', () {
    final metrics = assessArticleDifficulty(
      'Mr. Smith measured 3.14 units. Dr. Jones verified the result.',
    );
    expect(metrics.sentenceCount, 2);
  });
}
