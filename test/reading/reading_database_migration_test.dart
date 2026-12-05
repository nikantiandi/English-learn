import 'dart:io';

import 'package:bilisub_studio/reading/data/database.dart';
import 'package:bilisub_studio/reading/data/reading_repository.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;

const _v4Statements = [
  '''
  CREATE TABLE reading_articles (
    id TEXT NOT NULL PRIMARY KEY,
    title TEXT NOT NULL,
    content TEXT NOT NULL,
    source_type TEXT NOT NULL,
    source_name TEXT,
    author TEXT,
    published_at TEXT,
    summary TEXT,
    site_name TEXT,
    word_count INTEGER NOT NULL DEFAULT 0,
    difficulty TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
  )''',
  '''
  CREATE TABLE reading_progress (
    article_id TEXT NOT NULL REFERENCES reading_articles(id) ON DELETE CASCADE,
    paragraph_index INTEGER NOT NULL DEFAULT 0,
    percent REAL NOT NULL DEFAULT 0,
    updated_at TEXT NOT NULL,
    completed_at TEXT,
    PRIMARY KEY (article_id)
  )''',
  '''
  CREATE TABLE reading_annotations (
    id TEXT NOT NULL PRIMARY KEY,
    article_id TEXT NOT NULL REFERENCES reading_articles(id) ON DELETE CASCADE,
    paragraph_index INTEGER NOT NULL,
    kind TEXT NOT NULL,
    selected_text TEXT,
    note TEXT,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
  )''',
  '''
  CREATE TABLE reading_saved_words (
    id TEXT NOT NULL PRIMARY KEY,
    article_id TEXT NOT NULL REFERENCES reading_articles(id) ON DELETE CASCADE,
    word_id TEXT,
    lemma TEXT NOT NULL,
    definition TEXT NOT NULL,
    sentence TEXT NOT NULL,
    paragraph_index INTEGER NOT NULL,
    created_at TEXT NOT NULL
  )''',
  '''
  CREATE TABLE reading_daily_stats (
    date TEXT NOT NULL PRIMARY KEY,
    active_seconds INTEGER NOT NULL DEFAULT 0,
    words_read INTEGER NOT NULL DEFAULT 0,
    articles_completed INTEGER NOT NULL DEFAULT 0,
    updated_at TEXT NOT NULL
  )''',
  '''
  CREATE TABLE reading_ai_cache (
    key TEXT NOT NULL PRIMARY KEY,
    kind TEXT NOT NULL,
    content TEXT NOT NULL,
    created_at TEXT NOT NULL
  )''',
  '''
  CREATE TABLE reading_settings (
    key TEXT NOT NULL PRIMARY KEY,
    value TEXT NOT NULL,
    updated_at TEXT NOT NULL
  )''',
];

void main() {
  test('v4 reading.sqlite 无损迁移到 v7 并保留旧数据', () async {
    final directory = await Directory.systemTemp.createTemp(
      'reading-migration-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File(p.join(directory.path, 'reading.sqlite'));
    final legacy = sqlite.sqlite3.open(file.path);
    for (final statement in _v4Statements) {
      legacy.execute(statement);
    }
    legacy.execute('PRAGMA user_version = 4');
    legacy.execute(
      'INSERT INTO reading_articles '
      '(id, title, content, source_type, created_at, updated_at) '
      "VALUES (?, ?, ?, ?, ?, ?)",
      [
        'article-1',
        'Legacy article',
        'A reader returns tomorrow.',
        'paste',
        '2026-12-04T09:00:00.000Z',
        '2026-12-04T09:00:00.000Z',
      ],
    );
    legacy.execute(
      'INSERT INTO reading_annotations '
      '(id, article_id, paragraph_index, kind, selected_text, note, '
      'created_at, updated_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [
        'annotation-1',
        'article-1',
        0,
        'phrase',
        'returns tomorrow',
        'legacy note',
        '2026-12-04T09:00:00.000Z',
        '2026-12-04T09:00:00.000Z',
      ],
    );
    legacy.execute(
      'INSERT INTO reading_saved_words '
      '(id, article_id, word_id, lemma, definition, sentence, '
      'paragraph_index, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
      [
        'word-1',
        'article-1',
        'legacy-word-id',
        'reader',
        'n. 读者',
        'A reader returns tomorrow.',
        0,
        '2026-12-04T09:00:00.000Z',
      ],
    );
    legacy.close();

    final db = ReadingDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final repository = ReadingRepository(db);

    expect(db.schemaVersion, 7);
    expect((await repository.getArticle('article-1'))?.title, 'Legacy article');
    final annotation = (await repository.listAnnotations('article-1')).single;
    expect(annotation.selectedText, 'returns tomorrow');
    expect(annotation.note, 'legacy note');
    final word = (await repository.listSavedWords('article-1')).single;
    expect(word.lemma, 'reader');
    expect(word.definition, 'n. 读者');
    expect(word.sentence, 'A reader returns tomorrow.');

    final annotationColumns = await db
        .customSelect('PRAGMA table_info(reading_annotations)')
        .get();
    final wordColumns = await db
        .customSelect('PRAGMA table_info(reading_saved_words)')
        .get();
    expect(
      annotationColumns.map((row) => row.read<String>('name')),
      containsAll(['meaning', 'color', 'start_offset', 'end_offset']),
    );
    expect(
      wordColumns.map((row) => row.read<String>('name')),
      containsAll(['pronunciation', 'context_meaning', 'note']),
    );
    final articleColumns = await db
        .customSelect('PRAGMA table_info(reading_articles)')
        .get();
    expect(
      articleColumns.map((row) => row.read<String>('name')),
      containsAll(['folder', 'tags', 'deleted_at']),
    );
    final customFeedColumns = await db
        .customSelect('PRAGMA table_info(reading_custom_feeds)')
        .get();
    expect(
      customFeedColumns.map((row) => row.read<String>('name')),
      containsAll(['id', 'title', 'feed_url', 'site_url', 'category']),
    );
  });

  test('v6 reading.sqlite 增量迁移到 v7 并补充软删除字段', () async {
    final directory = await Directory.systemTemp.createTemp(
      'reading-migration-v6-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File(p.join(directory.path, 'reading.sqlite'));
    final current = ReadingDatabase(NativeDatabase(file));
    await current.customStatement(
      'INSERT INTO reading_articles '
      '(id, title, content, source_type, created_at, updated_at) '
      "VALUES (?, ?, ?, ?, ?, ?)",
      [
        'article-v6',
        'Version six',
        'A legacy article that must survive the schema upgrade.',
        'paste',
        '2026-12-04T09:00:00.000Z',
        '2026-12-04T09:00:00.000Z',
      ],
    );
    await current.close();

    final legacy = sqlite.sqlite3.open(file.path);
    legacy.execute('ALTER TABLE reading_articles DROP COLUMN deleted_at');
    legacy.execute('PRAGMA user_version = 6');
    legacy.close();

    final db = ReadingDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final repository = ReadingRepository(db);
    expect(db.schemaVersion, 7);
    expect((await repository.getArticle('article-v6'))?.title, 'Version six');
    final columns = await db
        .customSelect('PRAGMA table_info(reading_articles)')
        .get();
    expect(
      columns.map((row) => row.read<String>('name')),
      contains('deleted_at'),
    );
  });
}
