import 'dart:convert';

import 'package:bilisub_studio/reading/data/database.dart'
    hide ReadingArticle, ReadingAnnotation, ReadingCustomFeed;
import 'package:bilisub_studio/reading/data/reading_repository.dart';
import 'package:bilisub_studio/reading/data/reading_backup.dart';
import 'package:bilisub_studio/reading/domain/article_source.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late ReadingDatabase db;
  late ReadingRepository repository;

  setUp(() {
    db = ReadingDatabase(NativeDatabase.memory());
    repository = ReadingRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('文章、进度、笔记与语境生词可以持久化并按文章汇总', () async {
    final now = DateTime(2026, 12, 4, 9);
    final article = ReadingArticle(
      id: 'article-1',
      title: 'A small article',
      content: 'First paragraph.\n\nSecond paragraph.',
      sourceType: ReadingSourceType.txt,
      sourceName: 'article.txt',
      createdAt: now,
      updatedAt: now,
    );
    await repository.insertArticle(article);
    await repository.saveProgress(
      ReadingProgress(
        articleId: article.id,
        paragraphIndex: 1,
        percent: 0.5,
        updatedAt: now,
      ),
    );
    await repository.upsertAnnotation(
      ReadingAnnotation(
        id: 'note-1',
        articleId: article.id,
        paragraphIndex: 1,
        kind: ReadingAnnotationKind.note,
        selectedText: 'Second paragraph.',
        note: 'Remember this.',
        meaning: '第二段',
        color: '#FFE082',
        startOffset: 6,
        endOffset: 22,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repository.upsertSavedWord(
      SavedWordContext(
        id: 'word-context-1',
        articleId: article.id,
        wordId: 'w:reader',
        lemma: 'reader',
        definition: 'n. 读者',
        pronunciation: '/ˈriːdər/',
        contextMeaning: '打开书的人',
        note: '注意及物动词用法。',
        sentence: 'The reader opened the book.',
        paragraphIndex: 1,
        createdAt: now,
      ),
    );
    await repository.saveSettings(
      const ReadingSettings(
        fontSize: 19,
        contentWidth: 680,
        highlightSavedWords: false,
        bilingualMode: true,
      ),
    );

    final items = await repository.listArticles();
    expect(items, hasLength(1));
    expect(items.single.article.title, 'A small article');
    expect(items.single.progress?.percent, 0.5);
    expect(items.single.annotationCount, 1);
    expect(items.single.savedWordCount, 1);
    final annotation = (await repository.listAnnotations(article.id)).single;
    expect(annotation.meaning, '第二段');
    expect(annotation.color, '#FFE082');
    expect(annotation.startOffset, 6);
    expect(annotation.endOffset, 22);
    final word = (await repository.listSavedWords(article.id)).single;
    expect(word.pronunciation, '/ˈriːdər/');
    expect(word.contextMeaning, '打开书的人');
    expect(word.note, '注意及物动词用法。');
    final settings = await repository.loadSettings();
    expect(settings.fontSize, 19);
    expect(settings.contentWidth, 680);
    expect(settings.highlightSavedWords, isFalse);
    expect(settings.bilingualMode, isTrue);

    await repository.deleteArticle(article.id);
    expect(await repository.listArticles(), isEmpty);
    expect(await repository.getArticle(article.id), isNull);
    final deleted = await repository.listDeletedArticles();
    expect(deleted.single.article.id, article.id);
    expect(deleted.single.article.deletedAt, isNotNull);
    expect(await repository.listAnnotations(article.id), hasLength(1));
    expect(await repository.listSavedWords(article.id), hasLength(1));

    await repository.restoreArticle(article.id);
    expect(await repository.listArticles(), hasLength(1));
    expect(await repository.listDeletedArticles(), isEmpty);
    expect(await repository.listAnnotations(article.id), hasLength(1));
    expect(await repository.listSavedWords(article.id), hasLength(1));

    await repository.deleteArticle(article.id);
    await repository.permanentlyDeleteArticle(article.id);
    expect(await repository.listDeletedArticles(), isEmpty);
    expect(await repository.listAnnotations(article.id), isEmpty);
    expect(await repository.listSavedWords(article.id), isEmpty);
  });

  test('同一文章按归一化 lemma 去重并更新释义与原句', () async {
    final now = DateTime(2026, 12, 4, 9);
    final article = ReadingArticle(
      id: 'article-dedup',
      title: 'Dedup article',
      content: 'A reader reads.\n\nThe reader returns.',
      sourceType: ReadingSourceType.paste,
      createdAt: now,
      updatedAt: now,
    );
    await repository.insertArticle(article);
    final first = await repository.upsertSavedWord(
      SavedWordContext(
        id: 'word-first',
        articleId: article.id,
        lemma: ' Reader ',
        definition: 'n. 读者',
        sentence: 'A reader reads.',
        paragraphIndex: 0,
        note: '保留这条笔记',
        createdAt: now,
      ),
    );
    final updated = await repository.upsertSavedWord(
      SavedWordContext(
        id: 'word-second',
        articleId: article.id,
        lemma: 'READER',
        definition: 'n. 阅读者',
        pronunciation: '/ˈriːdər/',
        sentence: 'The reader returns.',
        paragraphIndex: 1,
        createdAt: now.add(const Duration(minutes: 1)),
      ),
    );

    expect(updated.id, first.id);
    expect(updated.createdAt.isAtSameMomentAs(first.createdAt), isTrue);
    expect(updated.note, '保留这条笔记');
    final words = await repository.listSavedWords(article.id);
    expect(words, hasLength(1));
    expect(words.single.definition, 'n. 阅读者');
    expect(words.single.pronunciation, '/ˈriːdər/');
    expect(words.single.sentence, 'The reader returns.');
    expect(words.single.paragraphIndex, 1);
    expect(words.single.wordId, isNull);
  });

  test('最近阅读按实际进度时间排序，而不是导入时间', () async {
    final importedAt = DateTime(2026, 12, 4, 9);
    final older = ReadingArticle(
      id: 'older',
      title: 'Older article',
      content: 'Older content.',
      sourceType: ReadingSourceType.web,
      createdAt: importedAt,
      updatedAt: importedAt,
    );
    final newer = ReadingArticle(
      id: 'newer',
      title: 'Newer article',
      content: 'Newer content.',
      sourceType: ReadingSourceType.web,
      createdAt: importedAt.add(const Duration(minutes: 1)),
      updatedAt: importedAt.add(const Duration(minutes: 1)),
    );
    await repository.insertArticle(older);
    await repository.insertArticle(newer);
    await repository.saveProgress(
      ReadingProgress(
        articleId: older.id,
        paragraphIndex: 2,
        percent: 0.4,
        updatedAt: importedAt.add(const Duration(hours: 1)),
      ),
    );

    final items = await repository.listArticles();
    expect(items.first.article.id, older.id);
    expect(
      items.first.lastReadAt,
      importedAt.add(const Duration(hours: 1)).toUtc(),
    );
  });

  test('AI 缓存可批量读取并去重缺失文本', () async {
    await repository.cacheAi('translate', 'Hello world.', '你好，世界。');
    await repository.cacheAi('translate', 'Second text.', '第二段文本。');
    await repository.cacheAi('analyze', 'Hello world.', '句子分析。');

    final cached = await repository.getCachedAiBatch('translate', [
      'Hello world.',
      'Missing text.',
      'Second text.',
      'Hello world.',
    ]);
    expect(cached, {'Hello world.': '你好，世界。', 'Second text.': '第二段文本。'});
    expect(await repository.getCachedAiBatch('translate', const []), isEmpty);
  });

  test('AI 缓存可统计大小并完整清理', () async {
    await repository.cacheAi('translate', 'First', '第一条译文');
    await repository.cacheAi('analyze', 'Second', '第二条分析');
    final stats = await repository.getAiCacheStats();
    expect(stats.entries, 2);
    expect(stats.bytes, greaterThan(0));

    await repository.clearAiCache();
    final cleared = await repository.getAiCacheStats();
    expect(cleared.entries, 0);
    expect(cleared.bytes, 0);
    expect(await repository.getCachedAi('translate', 'First'), isNull);
  });

  test('整库 JSON 备份可恢复文章、进度、标注、生词、订阅与设置', () async {
    final now = DateTime(2026, 12, 5, 9);
    final article = ReadingArticle(
      id: 'backup-article',
      title: 'Backup article',
      content: 'First paragraph.\n\nSecond paragraph.',
      sourceType: ReadingSourceType.txt,
      folder: 'Backup',
      tags: const ['json', 'test'],
      createdAt: now,
      updatedAt: now,
    );
    await repository.insertArticle(article);
    await repository.saveProgress(
      ReadingProgress(
        articleId: article.id,
        paragraphIndex: 1,
        percent: 0.5,
        updatedAt: now,
      ),
    );
    await repository.upsertAnnotation(
      ReadingAnnotation(
        id: 'backup-note',
        articleId: article.id,
        paragraphIndex: 1,
        kind: ReadingAnnotationKind.note,
        note: 'Backup note',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repository.upsertSavedWord(
      SavedWordContext(
        id: 'backup-word',
        articleId: article.id,
        lemma: 'reader',
        definition: 'n. 读者',
        sentence: 'Second paragraph.',
        paragraphIndex: 1,
        createdAt: now,
      ),
    );
    await repository.upsertCustomFeed(
      ReadingCustomFeed(
        id: 'backup-feed',
        title: 'Backup feed',
        feedUrl: 'https://example.com/feed.xml',
        category: ArticleCategory.science,
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repository.saveSettings(const ReadingSettings(fontSize: 19));
    await repository.addReadingActivity(
      date: now,
      activeSeconds: 120,
      wordsRead: 80,
      articlesCompleted: 0,
    );
    await repository.cacheAi('translate', 'Backup', '备份');

    final raw = await repository.exportAllData();
    await db.close();
    final restoredDb = ReadingDatabase(NativeDatabase.memory());
    addTearDown(restoredDb.close);
    final restored = ReadingRepository(restoredDb);
    await restored.importAllData(raw);

    expect((await restored.getArticle(article.id))?.title, 'Backup article');
    expect((await restored.getProgress(article.id))?.paragraphIndex, 1);
    expect(
      (await restored.listAnnotations(article.id)).single.note,
      'Backup note',
    );
    expect((await restored.listSavedWords(article.id)).single.lemma, 'reader');
    expect((await restored.listCustomFeeds()).single.id, 'backup-feed');
    expect((await restored.loadSettings()).fontSize, 19);
    expect((await restored.getDailyStats(now)).activeSeconds, 120);
    expect(await restored.getCachedAi('translate', 'Backup'), '备份');

    await expectLater(
      restored.importAllData('{"format":"english-learn-reading","version":99}'),
      throwsA(isA<ReadingBackupException>()),
    );
  });

  test('自定义订阅、文章分类与日期区间统计可持久化', () async {
    final now = DateTime(2026, 12, 4, 9);
    final feed = ReadingCustomFeed(
      id: 'feed-1',
      title: 'Test Feed',
      feedUrl: 'https://example.com/feed.xml',
      category: ArticleCategory.science,
      createdAt: now,
      updatedAt: now,
    );
    await repository.upsertCustomFeed(feed);
    expect((await repository.listCustomFeeds()).single.title, 'Test Feed');

    final article = ReadingArticle(
      id: 'article-folder',
      title: 'Folder article',
      content: 'A readable article for testing folder and tag persistence.',
      sourceType: ReadingSourceType.txt,
      folder: 'Science',
      tags: const ['space', 'reading'],
      createdAt: now,
      updatedAt: now,
    );
    await repository.insertArticle(article);
    final loaded = await repository.getArticle(article.id);
    expect(loaded?.folder, 'Science');
    expect(loaded?.tags, ['space', 'reading']);

    await repository.addReadingActivity(
      date: DateTime(2026, 12, 2),
      activeSeconds: 120,
      wordsRead: 80,
      articlesCompleted: 0,
    );
    await repository.addReadingActivity(
      date: DateTime(2026, 12, 4),
      activeSeconds: 60,
      wordsRead: 40,
      articlesCompleted: 1,
    );
    final range = await repository.getDailyStatsRange(
      start: DateTime(2026, 12, 1),
      end: DateTime(2026, 12, 4),
    );
    expect(range, hasLength(4));
    expect(range[1].activeSeconds, 120);
    expect(range[2].activeSeconds, 0);
    expect(range[3].wordsRead, 40);
    expect(range[3].articlesCompleted, 1);

    await repository.deleteCustomFeed(feed.id);
    expect(await repository.listCustomFeeds(), isEmpty);
  });

  test('backup import rejects invalid ISO dates and wraps SQLite errors cleanly', () async {
    final badDatePayload = jsonEncode({
      'format': ReadingBackupDocument.format,
      'version': ReadingBackupDocument.version,
      'exportedAt': DateTime.utc(2026, 12, 1).toIso8601String(),
      'articles': [
        {
          'id': 'a1',
          'title': 'Title',
          'content': 'Body text',
          'sourceType': 'txt',
          'wordCount': 2,
          'createdAt': 'not-a-date',
          'updatedAt': DateTime.utc(2026, 12, 1).toIso8601String(),
        },
      ],
      'progress': const [],
      'annotations': const [],
      'savedWords': const [],
      'dailyStats': const [],
      'aiCache': const [],
      'settings': const [],
      'customFeeds': const [],
    });

    await expectLater(
      repository.importAllData(badDatePayload),
      throwsA(isA<ReadingBackupException>()),
    );

    final fkViolationPayload = jsonEncode({
      'format': ReadingBackupDocument.format,
      'version': ReadingBackupDocument.version,
      'exportedAt': DateTime.utc(2026, 12, 1).toIso8601String(),
      'articles': const [],
      'progress': [
        {
          'articleId': 'missing-article',
          'paragraphIndex': 0,
          'percent': 0.5,
          'updatedAt': DateTime.utc(2026, 12, 1).toIso8601String(),
        },
      ],
      'annotations': const [],
      'savedWords': const [],
      'dailyStats': const [],
      'aiCache': const [],
      'settings': const [],
      'customFeeds': const [],
    });

    await expectLater(
      repository.importAllData(fkViolationPayload),
      throwsA(isA<ReadingBackupException>()),
    );

    // 验证 getCachedAiBatch 超过 400 个 key 时分批查询正常
    await repository.cacheAi('translate', 'p0', '译文0');
    await repository.cacheAi('translate', 'p450', '译文450');
    final keys = [for (var i = 0; i < 460; i++) 'p$i'];
    final batch = await repository.getCachedAiBatch('translate', keys);
    expect(batch['p0'], '译文0');
    expect(batch['p450'], '译文450');
  });
}
