import 'dart:io';

import 'package:bilisub_studio/practice/data/database.dart';
import 'package:bilisub_studio/reading/data/database.dart' hide ReadingArticle;
import 'package:bilisub_studio/reading/data/reading_repository.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('permanently deleting an article preserves saved words with articleId set null', () async {
    final db = ReadingDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = ReadingRepository(db);

    final art = ReadingArticle(
      id: 'art-del-1',
      title: 'Temporary Article',
      content: 'Some lucid text.',
      sourceType: ReadingSourceType.paste,
      createdAt: DateTime.utc(2026, 12, 24, 1),
      updatedAt: DateTime.utc(2026, 12, 24, 1),
    );
    await repo.insertArticle(art);
    await repo.upsertSavedWord(
      SavedWordContext(
        id: 'sw-keep-1',
        articleId: art.id,
        sourceType: SavedWordSourceType.reading,
        sourceId: art.id,
        sourceTitle: art.title,
        lemma: 'lucid',
        definition: 'clear',
        sentence: 'Some lucid text.',
        paragraphIndex: 0,
        createdAt: DateTime.utc(2026, 12, 24, 1),
      ),
    );

    // Soft-delete must bump updatedAt so LWW propagates the deletion.
    await repo.deleteArticle(art.id);
    final deletedRows = await repo.listDeletedArticles();
    expect(deletedRows, hasLength(1));
    final deletedRow = await (db.select(db.readingArticles)
          ..where((t) => t.id.equals(art.id)))
        .getSingle();
    expect(
      DateTime.parse(deletedRow.updatedAt).isAfter(art.updatedAt),
      isTrue,
    );

    // Permanent delete must NOT cascade-delete saved words!
    await repo.permanentlyDeleteArticle(art.id);
    final remainingWords = await repo.listAllSavedWords();
    expect(remainingWords, hasLength(1));
    expect(remainingWords.single.word.lemma, 'lucid');
    expect(remainingWords.single.word.articleId, isNull);
  });

  test('mergeSyncedRemote preserves local dailyStats, settings, and newer local rows', () async {
    final db = ReadingDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = ReadingRepository(db);

    await repo.insertArticle(
      ReadingArticle(
        id: 'local-art',
        title: 'Newer Local',
        content: 'Updated locally.',
        sourceType: ReadingSourceType.paste,
        createdAt: DateTime.utc(2026, 12, 24, 1),
        updatedAt: DateTime.utc(2026, 12, 24, 5),
      ),
    );
    await repo.addReadingActivity(
      date: DateTime.utc(2026, 12, 24),
      activeSeconds: 300,
      wordsRead: 150,
      articlesCompleted: 0,
    );

    final res = await repo.mergeSyncedRemote({
      'articles': [
        {
          'id': 'local-art',
          'title': 'Stale Remote',
          'content': 'Old.',
          'sourceType': 'paste',
          'createdAt': '2026-12-24T01:00:00Z',
          'updatedAt': '2026-12-24T02:00:00Z',
        },
        {
          'id': 'remote-art',
          'title': 'Fresh Remote',
          'content': 'Hello from mobile.',
          'sourceType': 'web',
          'wordCount': 3,
          'createdAt': '2026-12-24T06:00:00Z',
          'updatedAt': '2026-12-24T06:00:00Z',
        },
      ],
      'progress': [
        {
          'articleId': 'orphan-article',
          'paragraphIndex': 2,
          'percent': 0.5,
          'updatedAt': '2026-12-24T06:00:00Z',
        },
      ],
      'annotations': const [],
      'savedWords': [
        {
          'id': 'remote-word',
          'articleId': 'orphan-article',
          'sourceType': 'reading',
          'lemma': 'resilient',
          'definition': 'strong',
          'sentence': 'Stay resilient.',
          'paragraphIndex': 0,
          'createdAt': '2026-12-24T06:00:00Z',
          'updatedAt': '2026-12-24T06:00:00Z',
        },
      ],
      'aiCache': const [],
    });

    expect(res.updated, isTrue);
    expect(res.articleCount, 2);
    expect(res.savedWordCount, 1);

    final localArt = await repo.getArticle('local-art');
    expect(localArt?.title, 'Newer Local');

    final stats = await repo.getDailyStats(DateTime.utc(2026, 12, 24));
    expect(stats.activeSeconds, 300);

    final words = await repo.listAllSavedWords();
    expect(words.single.word.lemma, 'resilient');
    expect(words.single.word.articleId, isNull);
  });

  test('desktop file databases enable WAL mode and practice indexes', () async {
    final temp = await Directory.systemTemp.createTemp('el-wal-');
    addTearDown(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (await temp.exists()) {
        await temp.delete(recursive: true);
      }
    });

    final readingDb = ReadingDatabase.open(directory: temp.path);
    final practiceDb = PracticeDatabase.open(directory: temp.path);
    try {
      final readingMode = await readingDb
          .customSelect('PRAGMA journal_mode')
          .getSingle();
      expect(readingMode.data.values.first.toString().toLowerCase(), 'wal');

      final practiceMode = await practiceDb
          .customSelect('PRAGMA journal_mode')
          .getSingle();
      expect(practiceMode.data.values.first.toString().toLowerCase(), 'wal');

      final practiceIndexes = await practiceDb
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type='index' AND name='idx_attempts_status_updated'",
          )
          .get();
      expect(practiceIndexes, hasLength(1));
    } finally {
      await readingDb.close();
      await practiceDb.close();
    }
  });
}
