import 'dart:io';

import 'package:bilisub_studio/practice/data/database.dart';
import 'package:bilisub_studio/reading/data/database.dart' hide ReadingArticle;
import 'package:bilisub_studio/reading/data/reading_repository.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/services/offline_dictionary_service.dart';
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
  test('v4 reading.sqlite 无损迁移到 v13 并保留旧数据且重建 FTS5 索引', () async {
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

    expect(db.schemaVersion, 14);
    expect(db.isFts5Available, isTrue);
    expect(await repository.searchArticleIds('tomorrow'), {'article-1'});
    final wordCols = await db
        .customSelect('PRAGMA table_info(reading_saved_words)')
        .get();
    expect(wordCols.map((row) => row.read<String>('name')), contains('updated_at'));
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
        'pronunciation_uk',
        'pronunciation_us',
        'part_of_speech',
        'example',
        'example_translation',
        'english_definition',
        'exam_tags',
        'collins_stars',
        'is_oxford3000',
        'word_forms',
        'examples',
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

  test('查词缓存完整字段往返并惰性清理过期记录', () async {
    var now = DateTime.utc(2026, 12, 23, 12);
    final db = ReadingDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repository = ReadingRepository(db, clock: () => now);

    await repository.cacheWordLookup(
      'anchor',
      const WordLookupResult(
        query: 'anchor',
        lemma: 'anchor',
        definition: 'n. 锚',
        source: WordLookupSource.onlineYoudao,
        pronunciation: '/ˈæŋkə(r)/',
        pronunciationUk: '/ˈæŋkə(r)/',
        pronunciationUs: '/ˈæŋkər/',
        partOfSpeech: 'n.',
        example: 'Drop the anchor.',
        exampleTranslation: '抛锚。',
        examples: [
          DictionaryExample(
            en: 'Drop the anchor.',
            zh: '抛锚。',
            pos: 'n.',
            sense: '锚',
            source: 'youdao',
          ),
          DictionaryExample(
            en: 'She anchored the ship.',
            zh: '她抛锚固定了船。',
            pos: 'v.',
            sense: '固定',
            source: 'youdao',
          ),
        ],
        englishDefinition: 'n. a heavy object used to moor a vessel',
        examTags: ['四级', '考研'],
        collinsStars: 3,
        isOxford3000: true,
        wordForms: ['复数 anchors', '过去式 anchored'],
      ),
    );

    final cached = await repository.getCachedWordLookup(['anchor']);
    expect(cached, isNotNull);
    expect(cached!.pronunciationUk, '/ˈæŋkə(r)/');
    expect(cached.pronunciationUs, '/ˈæŋkər/');
    expect(cached.examples, hasLength(2));
    expect(cached.examples[1].senseLabel, 'v. 固定');
    expect(cached.examTags, ['四级', '考研']);
    expect(cached.collinsStars, 3);
    expect(cached.isOxford3000, isTrue);
    expect(cached.wordForms, ['复数 anchors', '过去式 anchored']);
    expect(
      cached.englishDefinition,
      'n. a heavy object used to moor a vessel',
    );

    // 29 天内仍有效
    now = now.add(const Duration(days: 29));
    expect(await repository.getCachedWordLookup(['anchor']), isNotNull);

    // 超过 30 天后过期并删除记录
    now = now.add(const Duration(days: 2));
    expect(await repository.getCachedWordLookup(['anchor']), isNull);
    expect(await db.select(db.wordLookupCacheRows).get(), isEmpty);
  });

  test('v9 reading.sqlite 增量迁移到 v12 并保留旧查词缓存', () async {
    final directory = await Directory.systemTemp.createTemp(
      'reading-migration-v9-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File(p.join(directory.path, 'reading.sqlite'));
    final current = ReadingDatabase(NativeDatabase(file));
    await current.customStatement(
      'INSERT INTO word_lookup_cache '
      '(key, lemma, definition, pronunciation, part_of_speech, example, '
      'example_translation, source, updated_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        'legacy',
        'legacy',
        'adj. 旧缓存',
        '/ˈleɡəsi/',
        'adj.',
        'A legacy row.',
        '一条旧记录。',
        'onlineYoudao',
        '2026-12-20T00:00:00.000Z',
      ],
    );
    await current.close();

    final legacy = sqlite.sqlite3.open(file.path);
    for (final column in [
      'pronunciation_uk',
      'pronunciation_us',
      'english_definition',
      'exam_tags',
      'collins_stars',
      'is_oxford3000',
      'word_forms',
      'examples',
    ]) {
      legacy.execute('ALTER TABLE word_lookup_cache DROP COLUMN $column');
    }
    legacy.execute('PRAGMA user_version = 9');
    legacy.close();

    final db = ReadingDatabase(NativeDatabase(file));
    addTearDown(db.close);
    final repository = ReadingRepository(
      db,
      clock: () => DateTime.utc(2026, 12, 23),
    );
    expect(db.schemaVersion, 14);
    expect(db.isFts5Available, isTrue);
    final wordCols = await db
        .customSelect('PRAGMA table_info(reading_saved_words)')
        .get();
    expect(wordCols.map((row) => row.read<String>('name')), contains('updated_at'));
    final columns = await db
        .customSelect('PRAGMA table_info(word_lookup_cache)')
        .get();
    expect(
      columns.map((row) => row.read<String>('name')),
      containsAll([
        'pronunciation_uk',
        'pronunciation_us',
        'english_definition',
        'exam_tags',
        'collins_stars',
        'is_oxford3000',
        'word_forms',
        'examples',
      ]),
    );
    final cached = await repository.getCachedWordLookup(['legacy']);
    expect(cached, isNotNull);
    expect(cached!.lemma, 'legacy');
    expect(cached.definition, 'adj. 旧缓存');
    expect(cached.examTags, isEmpty);
    expect(cached.collinsStars, 0);
    expect(cached.isOxford3000, isFalse);
    expect(cached.examples.single.en, 'A legacy row.');
    expect(cached.examples.single.zh, '一条旧记录。');
  });

  test('v6 reading.sqlite 增量迁移到 v12 并补充软删除、多来源生词与查词缓存表', () async {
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
    expect(db.schemaVersion, 14);
    expect(db.isFts5Available, isTrue);
    expect(await repository.searchArticleIds('survive'), {'article-v6'});
    final wordCols = await db
        .customSelect('PRAGMA table_info(reading_saved_words)')
        .get();
    expect(wordCols.map((row) => row.read<String>('name')), contains('updated_at'));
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

  test('文件数据库打开后设置 PRAGMA busy_timeout = 5000', () async {
    final directory = await Directory.systemTemp.createTemp(
      'db-busy-timeout-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final file = File(p.join(directory.path, 'reading.sqlite'));
    final db = ReadingDatabase(NativeDatabase(file), filePath: file.path);
    addTearDown(db.close);

    final row = await db.customSelect('PRAGMA busy_timeout').getSingle();
    expect(row.data.values.single, 5000);

    final practiceFile = File(p.join(directory.path, 'practice.sqlite'));
    final practiceDb = PracticeDatabase(
      NativeDatabase(practiceFile),
      filePath: practiceFile.path,
    );
    addTearDown(practiceDb.close);

    final practiceRow = await practiceDb
        .customSelect('PRAGMA busy_timeout')
        .getSingle();
    expect(practiceRow.data.values.single, 5000);
  });

  test('FTS5 全文检索覆盖 800 字符后正文并随增删改自动同步', () async {
    final db = ReadingDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repository = ReadingRepository(db);
    final now = DateTime.utc(2027, 1, 1);
    final filler = List<String>.filled(260, 'ordinary').join(' ');

    await repository.insertArticle(
      ReadingArticle(
        id: 'long-1',
        title: 'Long Essay',
        content: '$filler ephemeral quantum breakthrough 量子计算指南',
        sourceType: ReadingSourceType.paste,
        folder: 'Science',
        tags: const ['physics'],
        createdAt: now,
        updatedAt: now,
      ),
    );
    await repository.insertArticle(
      ReadingArticle(
        id: 'short-2',
        title: 'Short Note',
        content: 'Just a simple note about daily habits.',
        sourceType: ReadingSourceType.paste,
        createdAt: now,
        updatedAt: now,
      ),
    );

    expect(db.isFts5Available, isTrue);
    // 超过 800 字符的正文词、前缀、多词 AND、词中子串、中文均可检索到。
    expect(await repository.searchArticleIds('ephemeral'), {'long-1'});
    expect(await repository.searchArticleIds('ephem'), {'long-1'});
    expect(await repository.searchArticleIds('ephemeral breakthrough'), {
      'long-1',
    });
    expect(await repository.searchArticleIds('phemer'), {'long-1'});
    expect(await repository.searchArticleIds('量子计算'), {'long-1'});
    // 特殊字符不会触发 FTS5 语法错误。
    expect(
      await repository.searchArticleIds('"ephemeral" OR * % _'),
      isA<Set<String>>(),
    );

    // 更新正文后触发器自动刷新 FTS5：旧词失效、新词命中。
    await repository.updateArticle(
      ReadingArticle(
        id: 'long-1',
        title: 'Long Essay',
        content: '$filler serendipity nebula',
        sourceType: ReadingSourceType.paste,
        createdAt: now,
        updatedAt: now.add(const Duration(minutes: 1)),
      ),
    );
    expect(await repository.searchArticleIds('ephemeral'), isEmpty);
    expect(await repository.searchArticleIds('serendipity'), {'long-1'});

    // 软删除与恢复
    await repository.deleteArticle('long-1');
    expect(await repository.searchArticleIds('serendipity'), isEmpty);
    expect(
      await repository.searchArticleIds('serendipity', deletedOnly: true),
      {'long-1'},
    );
    await repository.restoreArticle('long-1');
    expect(await repository.searchArticleIds('serendipity'), {'long-1'});

    // 永久删除
    await repository.permanentlyDeleteArticle('long-1');
    expect(await repository.searchArticleIds('serendipity'), isEmpty);
  });
}
