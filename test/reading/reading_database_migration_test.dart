import 'dart:io';

import 'package:bilisub_studio/reading/data/database.dart';
import 'package:bilisub_studio/reading/data/reading_repository.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/services/word_lookup_service.dart';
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
  test('v4 reading.sqlite 无损迁移到 v9 并保留旧数据', () async {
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

    expect(db.schemaVersion, 9);
    expect((await repository.getArticle('article-1'))?.title, 'Legacy article');
    final annotation = (await repository.listAnnotations('article-1')).single;
    expect(annotation.selectedText, 'returns tomorrow');
    expect(annotation.note, 'legacy note');
    final word = (await repository.listSavedWords('article-1')).single;
    expect(word.lemma, 'reader');
    expect(word.definition, 'n. 读者');
    expect(word.sentence, 'A reader returns tomorrow.');
    expect(word.sourceType, SavedWordSourceType.reading);
    expect(word.sourceTitle, 'Legacy article');

    // 验证迁移后可写入无 articleId 的精听生词。
    await repository.upsertSavedWord(
      SavedWordContext(
        id: 'listening-word-1',
        sourceType: SavedWordSourceType.listening,
        sourceId: r'D:\BiliSub\output\Pod\Ep1',
        sourceTitle: 'Pod · Ep1',
        lemma: 'podcast',
        definition: 'n. 播客',
        sentence: 'This podcast is clear.',
        sentenceTranslation: '这期播客很清晰。',
        paragraphIndex: 1,
        createdAt: DateTime.utc(2026, 12, 6),
      ),
    );
    final allWords = await repository.listAllSavedWords();
    expect(allWords, hasLength(2));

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
      containsAll([
        'pronunciation',
        'context_meaning',
        'note',
        'source_type',
        'source_id',
        'source_title',
        'sentence_translation',
      ]),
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
    final cacheColumns = await db
        .customSelect('PRAGMA table_info(word_lookup_cache)')
        .get();
    expect(
      cacheColumns.map((row) => row.read<String>('name')),
      containsAll([
        'key',
        'lemma',
        'definition',
        'pronunciation',
        'part_of_speech',
        'example',
        'example_translation',
        'source',
        'updated_at',
      ]),
    );

    await repository.cacheWordLookup(
      'opens',
      const WordLookupResult(
        query: 'opens',
        lemma: 'open',
        definition: 'v. 打开；adj. 开放的',
        source: WordLookupSource.onlineYoudao,
        pronunciation: '/ˈoʊpən/',
        partOfSpeech: 'v.',
        example: 'Open the door.',
        exampleTranslation: '打开门。',
      ),
    );
    final cachedByQuery = await repository.getCachedWordLookup(['opens']);
    expect(cachedByQuery, isNotNull);
    expect(cachedByQuery!.lemma, 'open');
    expect(cachedByQuery.source, WordLookupSource.onlineYoudao);
    expect(cachedByQuery.example, 'Open the door.');
    final cachedByLemma = await repository.getCachedWordLookup(['open']);
    expect(cachedByLemma?.definition, 'v. 打开；adj. 开放的');
  });

  test('v6 reading.sqlite 增量迁移到 v9 并补充软删除、多来源生词与查词缓存表', () async {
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
    legacy.execute('DROP INDEX IF EXISTS idx_reading_articles_deleted_updated');
    legacy.execute('ALTER TABLE reading_articles DROP COLUMN deleted_at');
    legacy.execute('PRAGMA user_version = 6');
    legacy.close();

    final db = ReadingDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final repository = ReadingRepository(db);
    expect(db.schemaVersion, 9);
    expect((await repository.getArticle('article-v6'))?.title, 'Version six');
    final columns = await db
        .customSelect('PRAGMA table_info(reading_articles)')
        .get();
    expect(
      columns.map((row) => row.read<String>('name')),
      contains('deleted_at'),
    );
    final cacheColumns = await db
        .customSelect('PRAGMA table_info(word_lookup_cache)')
        .get();
    expect(
      cacheColumns.map((row) => row.read<String>('name')),
      containsAll(['key', 'lemma', 'definition', 'source', 'updated_at']),
    );
  });

  test('一次性从旧版 vocabulary.sqlite 只读迁移精听收藏生词', () async {
    final directory = await Directory.systemTemp.createTemp(
      'legacy-vocab-migrate-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final legacyPath = p.join(directory.path, 'vocabulary.sqlite');
    final legacy = sqlite.sqlite3.open(legacyPath);
    legacy.execute('''
      CREATE TABLE words (
        id TEXT PRIMARY KEY,
        lemma TEXT NOT NULL,
        pronunciation TEXT,
        created_at TEXT NOT NULL
      )
    ''');
    legacy.execute('''
      CREATE TABLE senses (
        id TEXT PRIMARY KEY,
        word_id TEXT NOT NULL,
        definition TEXT NOT NULL,
        example TEXT,
        example_translation TEXT,
        sense_rank INTEGER NOT NULL DEFAULT 1
      )
    ''');
    legacy.execute('''
      CREATE TABLE deck_words (
        deck_id TEXT NOT NULL,
        word_id TEXT NOT NULL,
        position INTEGER NOT NULL
      )
    ''');
    legacy.execute(
      "INSERT INTO words VALUES ('w1', 'ephemeral', '/ɪˈfemərəl/', '2026-12-01T10:00:00.000Z')",
    );
    legacy.execute(
      "INSERT INTO senses VALUES ('s1', 'w1', 'adj. 短暂的', 'Fame is ephemeral.', '名声转瞬即逝。', 1)",
    );
    legacy.execute(
      "INSERT INTO deck_words VALUES ('deck:listening-vocab', 'w1', 0)",
    );
    legacy.close();

    final db = ReadingDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repository = ReadingRepository(db);

    final migrated = await repository.migrateLegacyVocabularySqlite(legacyPath);
    expect(migrated, 1);

    final words = await repository.listAllSavedWords();
    expect(words, hasLength(1));
    expect(words.single.word.lemma, 'ephemeral');
    expect(words.single.word.sourceType, SavedWordSourceType.listening);
    expect(words.single.word.sentence, 'Fame is ephemeral.');
    expect(words.single.word.sentenceTranslation, '名声转瞬即逝。');

    // 第二次调用应幂等跳过。
    expect(await repository.migrateLegacyVocabularySqlite(legacyPath), 0);
  });
}
