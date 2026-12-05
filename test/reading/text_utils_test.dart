import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/domain/text_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('按空行拆分段落并统一换行', () {
    final paragraphs = splitReadingParagraphs(
      'First line.\r\nStill first.\r\n\r\nSecond paragraph.\n\n\nThird.',
    );
    expect(paragraphs, hasLength(3));
    expect(paragraphs.first, contains('First line.\nStill first.'));
    expect(paragraphs[1], 'Second paragraph.');
  });

  test('统计英文词数并估算阅读时间', () {
    expect(countEnglishWords('Hello, world! This is a test.'), 6);
    expect(estimateReadingMinutes('word ' * 360), 2);
    expect(estimateReadingMinutes(''), 1);
  });

  test('标题优先使用显式标题，否则取第一行', () {
    expect(
      inferArticleTitle(content: 'First line\nBody', explicitTitle: ' Custom '),
      'Custom',
    );
    expect(inferArticleTitle(content: 'First line\nBody'), 'First line');
  });

  test('归一化生词 lemma 用于跨文章去重', () {
    expect(normalizeReadingLemma(' Reader '), 'reader');
    expect(normalizeReadingLemma('READER’S'), 'reader');
    expect(normalizeReadingLemma("‘reader’"), 'reader');
  });

  test('根据扩展名识别 Markdown 文件', () {
    expect(sourceTypeForFileName('article.MD'), ReadingSourceType.markdown);
    expect(sourceTypeForFileName('article.txt'), ReadingSourceType.txt);
  });

  test('提取包含目标单词的句子', () {
    final paragraph =
        'First sentence. The curious reader opened the book. Last sentence.';
    expect(
      firstSentenceContaining(paragraph, 'reader'),
      'The curious reader opened the book.',
    );
  });

  test('按句末标点拆分句子并保留标点', () {
    expect(
      splitReadingSentences(
        'First sentence. The reader asked, "Why?" Then she left!',
      ),
      ['First sentence.', 'The reader asked, "Why?"', 'Then she left!'],
    );
  });

  test('常见称谓和缩写中的句点不会误断句', () {
    expect(
      splitReadingSentences(
        'Mr. Smith met Mrs. Jones. Dr. Brown and Prof. White arrived.',
      ),
      ['Mr. Smith met Mrs. Jones.', 'Dr. Brown and Prof. White arrived.'],
    );
    expect(
      splitReadingSentences(
        'The report cites e.g. several studies and i.e. local data. '
        'It compares the U.S. and U.K. models. She earned a Ph.D.',
      ),
      [
        'The report cites e.g. several studies and i.e. local data.',
        'It compares the U.S. and U.K. models.',
        'She earned a Ph.D.',
      ],
    );
  });

  test('小数和版本号中的句点不会误断句', () {
    expect(
      splitReadingSentences(
        'The value is 3.14 in version 2.1. This is stable.',
      ),
      ['The value is 3.14 in version 2.1.', 'This is stable.'],
    );
  });

  test('其余常见缩写中的句点不会误断句', () {
    expect(splitReadingSentences('Ms. Green met Sr. Brown and Jr. Smith.'), [
      'Ms. Green met Sr. Brown and Jr. Smith.',
    ]);
    expect(splitReadingSentences('St. Louis is a city, etc. It is large.'), [
      'St. Louis is a city, etc.',
      'It is large.',
    ]);
    expect(splitReadingSentences('The score was 2 vs. 3. It ended.'), [
      'The score was 2 vs. 3.',
      'It ended.',
    ]);
  });

  test('原句提取使用完整词边界且不区分大小写', () {
    const paragraph =
        'First sentence about start. The art was beautiful. Last.';
    expect(firstSentenceContaining(paragraph, 'art'), 'The art was beautiful.');
    expect(firstSentenceContaining(paragraph, 'ART'), 'The art was beautiful.');
    expect(
      firstSentenceContaining('Dr. Smith arrived. He analyzed the data.', 'He'),
      'He analyzed the data.',
    );
  });
}
