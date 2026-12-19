import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/services/reading_markdown_exporter.dart';
import 'package:flutter_test/flutter_test.dart';

ArticleListItem _article(String id, String title) {
  final now = DateTime(2026, 12, 4, 9);
  return ArticleListItem(
    article: ReadingArticle(
      id: id,
      title: title,
      content: 'Content',
      sourceType: ReadingSourceType.paste,
      createdAt: now,
      updatedAt: now,
    ),
  );
}

void main() {
  test('Markdown 导出包含生词、短语、笔记并按文章筛选', () {
    final firstArticle = _article('article-1', 'First article');
    final secondArticle = _article('article-2', 'Second article');
    final now = DateTime(2026, 12, 4, 9);
    final words = [
      SavedWordEntry(
        article: firstArticle,
        occurrenceCount: 2,
        word: SavedWordContext(
          id: 'word-1',
          articleId: firstArticle.article.id,
          lemma: 'reader',
          definition: 'n. 读者',
          pronunciation: '/ˈriːdər/',
          contextMeaning: '打开书的人',
          note: '结合上下文记忆',
          sentence: 'The reader opened the book.',
          paragraphIndex: 1,
          createdAt: now,
        ),
      ),
      SavedWordEntry(
        article: secondArticle,
        word: SavedWordContext(
          id: 'word-2',
          articleId: secondArticle.article.id,
          lemma: 'reader',
          definition: 'n. 读者',
          sentence: 'Another reader arrived.',
          paragraphIndex: 0,
          createdAt: now,
        ),
      ),
    ];
    final annotations = [
      SavedAnnotationEntry(
        article: firstArticle,
        annotation: ReadingAnnotation(
          id: 'phrase-1',
          articleId: firstArticle.article.id,
          paragraphIndex: 1,
          kind: ReadingAnnotationKind.phrase,
          selectedText: 'opened the book',
          meaning: '打开书',
          createdAt: now,
          updatedAt: now,
        ),
      ),
      SavedAnnotationEntry(
        article: firstArticle,
        annotation: ReadingAnnotation(
          id: 'note-1',
          articleId: firstArticle.article.id,
          paragraphIndex: 1,
          kind: ReadingAnnotationKind.note,
          selectedText: 'The reader opened the book.',
          note: '注意一般过去时。',
          createdAt: now,
          updatedAt: now,
        ),
      ),
      SavedAnnotationEntry(
        article: secondArticle,
        annotation: ReadingAnnotation(
          id: 'phrase-2',
          articleId: secondArticle.article.id,
          paragraphIndex: 0,
          kind: ReadingAnnotationKind.phrase,
          selectedText: 'Another reader',
          createdAt: now,
          updatedAt: now,
        ),
      ),
    ];

    final markdown = ReadingMarkdownExporter.buildMarkdown(
      words: words,
      annotations: annotations,
      articleId: firstArticle.article.id,
      articleTitle: firstArticle.article.title,
      exportedAt: now,
    );

    expect(markdown, contains('# 学习积累本'));
    expect(markdown, contains('## 生词'));
    expect(markdown, contains('## 短语与好句'));
    expect(markdown, contains('## 段落笔记'));
    expect(markdown, contains('/ˈriːdər/'));
    expect(markdown, contains('语境义：打开书的人'));
    expect(markdown, contains('累计出现：2 次'));
    expect(markdown, contains('opened the book'));
    expect(markdown, contains('注意一般过去时。'));
    expect(markdown, isNot(contains('Second article')));
    expect(markdown, isNot(contains('Another reader')));
  });

  test('Markdown 导出将结构化 JSON 语境义格式化为纯文本', () {
    final article = _article('article-1', 'Lock article');
    final now = DateTime(2026, 12, 19, 10);
    final words = [
      SavedWordEntry(
        article: article,
        word: SavedWordContext(
          id: 'word-1',
          articleId: article.article.id,
          lemma: 'dials',
          definition: 'n. 表盘',
          contextMeaning:
              '{"items":[{"term":"dials","meaning":"拨盘","note":"指带 0–6 数字的圆形轮。","detail":null}]}',
          sentence: 'Turn the dials to open the lock.',
          paragraphIndex: 0,
          createdAt: now,
        ),
      ),
    ];

    final markdown = ReadingMarkdownExporter.buildMarkdown(
      words: words,
      annotations: const [],
      articleId: article.article.id,
      articleTitle: article.article.title,
      exportedAt: now,
    );

    expect(markdown, contains('- 语境义：拨盘：指带 0–6 数字的圆形轮。'));
    expect(markdown, isNot(contains('"items"')));
    expect(markdown, isNot(contains('*')));
  });
}
