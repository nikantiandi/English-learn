import 'dart:io';

import 'package:bilisub_studio/practice/data/database.dart';
import 'package:bilisub_studio/reading/data/database.dart' hide ReadingArticle;
import 'package:bilisub_studio/reading/data/reading_repository.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;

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

  test('ReadingDatabase upgrades v10 to v12 preserving saved words with setNull FK and updated_at backfill', () async {
    final temp = await Directory.systemTemp.createTemp('el-mig-v10-');
    addTearDown(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (await temp.exists()) {
        await temp.delete(recursive: true);
      }
    });

    final dbPath = p.join(temp.path, 'reading.sqlite');
    final raw = raw_sqlite.sqlite3.open(dbPath);
    try {
      raw.execute('PRAGMA foreign_keys = ON;');
      raw.execute('''
        CREATE TABLE reading_articles (
          id TEXT NOT NULL PRIMARY KEY,
          title TEXT NOT NULL,
          content TEXT NOT NULL,
          source_type TEXT NOT NULL,
          source_name TEXT NULL,
          author TEXT NULL,
          published_at TEXT NULL,
          summary TEXT NULL,
          site_name TEXT NULL,
          word_count INTEGER NOT NULL DEFAULT 0,
          difficulty TEXT NULL,
          folder TEXT NULL,
          tags TEXT NULL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL,
          deleted_at TEXT NULL
        );
        CREATE TABLE reading_progress (
          article_id TEXT NOT NULL PRIMARY KEY REFERENCES reading_articles(id) ON DELETE CASCADE,
          paragraph_index INTEGER NOT NULL DEFAULT 0,
          percent REAL NOT NULL DEFAULT 0,
          updated_at TEXT NOT NULL,
          completed_at TEXT NULL
        );
        CREATE TABLE reading_annotations (
          id TEXT NOT NULL PRIMARY KEY,
          article_id TEXT NOT NULL REFERENCES reading_articles(id) ON DELETE CASCADE,
          paragraph_index INTEGER NOT NULL,
          kind TEXT NOT NULL,
          selected_text TEXT NULL,
          note TEXT NULL,
          meaning TEXT NULL,
          color TEXT NULL,
          start_offset INTEGER NULL,
          end_offset INTEGER NULL,
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        );
        CREATE TABLE reading_saved_words (
          id TEXT NOT NULL PRIMARY KEY,
          article_id TEXT NULL REFERENCES reading_articles(id) ON DELETE CASCADE,
          source_type TEXT NOT NULL DEFAULT 'reading',
          source_id TEXT NULL,
          source_title TEXT NULL,
          word_id TEXT NULL,
          lemma TEXT NOT NULL,
          definition TEXT NOT NULL,
          pronunciation TEXT NULL,
          context_meaning TEXT NULL,
          note TEXT NULL,
          sentence TEXT NOT NULL,
          sentence_translation TEXT NULL,
          paragraph_index INTEGER NOT NULL,
          created_at TEXT NOT NULL
        );
        CREATE TABLE reading_daily_stats (
          date TEXT NOT NULL PRIMARY KEY,
          active_seconds INTEGER NOT NULL DEFAULT 0,
          words_read INTEGER NOT NULL DEFAULT 0,
          articles_completed INTEGER NOT NULL DEFAULT 0,
          updated_at TEXT NOT NULL
        );
        CREATE TABLE reading_ai_cache (
          key TEXT NOT NULL PRIMARY KEY,
          kind TEXT NOT NULL,
          content TEXT NOT NULL,
          created_at TEXT NOT NULL
        );
        CREATE TABLE reading_settings (
          key TEXT NOT NULL PRIMARY KEY,
          value TEXT NOT NULL,
          updated_at TEXT NOT NULL
        );
        CREATE TABLE reading_custom_feeds (
          id TEXT NOT NULL PRIMARY KEY,
          title TEXT NOT NULL,
          feed_url TEXT NOT NULL UNIQUE,
          site_url TEXT NULL,
          category TEXT NOT NULL DEFAULT 'society',
          created_at TEXT NOT NULL,
          updated_at TEXT NOT NULL
        );
        CREATE TABLE word_lookup_cache (
          key TEXT NOT NULL PRIMARY KEY,
          lemma TEXT NOT NULL,
          definition TEXT NOT NULL,
          pronunciation TEXT NULL,
          pronunciation_uk TEXT NULL,
          pronunciation_us TEXT NULL,
          part_of_speech TEXT NULL,
          example TEXT NULL,
          example_translation TEXT NULL,
          english_definition TEXT NULL,
          exam_tags TEXT NULL,
          collins_stars INTEGER NOT NULL DEFAULT 0,
          is_oxford_3000 INTEGER NOT NULL DEFAULT 0,
          word_forms TEXT NULL,
          examples TEXT NULL,
          source TEXT NOT NULL,
          updated_at TEXT NOT NULL
        );
      ''');
      raw.execute(
        "INSERT INTO reading_articles (id, title, content, source_type, created_at, updated_at) "
        "VALUES ('a-v10', 'Old Article', 'Body', 'paste', '2026-12-20T01:00:00Z', '2026-12-20T01:00:00Z')",
      );
      raw.execute(
        "INSERT INTO reading_saved_words (id, article_id, lemma, definition, sentence, paragraph_index, created_at) "
        "VALUES ('sw-v10', 'a-v10', 'cogent', 'convincing', 'A cogent argument.', 0, '2026-12-20T02:00:00Z')",
      );
      raw.execute('PRAGMA user_version = 10;');
    } finally {
      raw.close();
    }

    final migrated = ReadingDatabase.open(directory: temp.path);
    try {
      final repo = ReadingRepository(migrated);
      final row = await (migrated.select(migrated.readingSavedWords)
            ..where((t) => t.id.equals('sw-v10')))
          .getSingle();
      expect(row.lemma, 'cogent');
      expect(row.updatedAt, '2026-12-20T02:00:00Z');

      // Permanent delete must SET NULL instead of cascading delete!
      await repo.permanentlyDeleteArticle('a-v10');
      final afterDelete = await (migrated.select(migrated.readingSavedWords)
            ..where((t) => t.id.equals('sw-v10')))
          .getSingle();
      expect(afterDelete.articleId, isNull);
    } finally {
      await migrated.close();
    }
  });

  test('mergeSyncedRemote uses saved word updatedAt instead of createdAt for LWW', () async {
    final db = ReadingDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    var now = DateTime.utc(2026, 12, 24, 1);
    final repo = ReadingRepository(db, clock: () => now);

    await repo.upsertSavedWord(
      SavedWordContext(
        id: 'sw-lww',
        sourceType: SavedWordSourceType.listening,
        sourceId: 'ep-1',
        sourceTitle: 'Ep 1',
        lemma: 'pragmatic',
        definition: 'practical',
        note: 'initial',
        sentence: 'Be pragmatic.',
        paragraphIndex: 0,
        createdAt: DateTime.utc(2026, 12, 24, 1),
      ),
    );
    // Update local note at 06:00 while createdAt stays 01:00.
    now = DateTime.utc(2026, 12, 24, 6);
    await repo.updateSavedWordNote('sw-lww', 'newer local note');

    // Remote update at 04:00 is newer than createdAt (01:00) but older than updatedAt (06:00).
    await repo.mergeSyncedRemote({
      'articles': const [],
      'progress': const [],
      'annotations': const [],
      'savedWords': [
        {
          'id': 'sw-lww',
          'sourceType': 'listening',
          'sourceId': 'ep-1',
          'lemma': 'pragmatic',
          'definition': 'practical',
          'note': 'stale remote note',
          'sentence': 'Be pragmatic.',
          'paragraphIndex': 0,
          'createdAt': '2026-12-24T01:00:00Z',
          'updatedAt': '2026-12-24T04:00:00Z',
        },
      ],
      'aiCache': const [],
    });

    final words = await repo.listAllSavedWords();
    expect(words.single.word.note, 'newer local note');
  });
}
