import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;

import '../../services/app_paths.dart';
import 'tables.dart';

part 'database.g.dart';

@DriftDatabase(
  tables: [
    ReadingArticles,
    ReadingProgressRows,
    ReadingAnnotations,
    ReadingSavedWords,
    ReadingDailyStatsRows,
    ReadingAiCacheRows,
    ReadingSettingsRows,
    ReadingCustomFeeds,
    WordLookupCacheRows,
  ],
)
class ReadingDatabase extends _$ReadingDatabase {
  ReadingDatabase(super.e, {this.filePath});

  final String? filePath;

  @override
  int get schemaVersion => 14;

  bool _fts5Available = true;
  bool get isFts5Available => _fts5Available;

  static const _indexes = [
    'CREATE INDEX IF NOT EXISTS idx_reading_articles_updated '
        'ON reading_articles(updated_at)',
    'CREATE INDEX IF NOT EXISTS idx_reading_articles_deleted_updated '
        'ON reading_articles(deleted_at, updated_at)',
    'CREATE INDEX IF NOT EXISTS idx_reading_annotations_article '
        'ON reading_annotations(article_id, paragraph_index)',
    'CREATE INDEX IF NOT EXISTS idx_reading_annotations_created '
        'ON reading_annotations(created_at)',
    'CREATE INDEX IF NOT EXISTS idx_reading_saved_words_article '
        'ON reading_saved_words(article_id, created_at)',
    'CREATE INDEX IF NOT EXISTS idx_reading_saved_words_source '
        'ON reading_saved_words(source_type, source_id, created_at)',
    'CREATE INDEX IF NOT EXISTS idx_reading_saved_words_lemma '
        'ON reading_saved_words(lemma)',
    'CREATE INDEX IF NOT EXISTS idx_reading_saved_words_created '
        'ON reading_saved_words(created_at)',
    'CREATE INDEX IF NOT EXISTS idx_word_lookup_cache_updated '
        'ON word_lookup_cache(updated_at)',
    'CREATE INDEX IF NOT EXISTS idx_reading_ai_cache_created '
        'ON reading_ai_cache(created_at)',
  ];

  Future<void> _ensureIndexes() async {
    for (final statement in _indexes) {
      await customStatement(statement);
    }
  }

  Future<void> _ensureFullTextSearch({bool forceRebuild = false}) async {
    try {
      final existing = await customSelect(
        "SELECT name FROM sqlite_master "
        "WHERE type = 'table' AND name = 'reading_articles_fts'",
      ).get();
      final existed = existing.isNotEmpty;
      await customStatement('''
        CREATE VIRTUAL TABLE IF NOT EXISTS reading_articles_fts USING fts5(
          title,
          author,
          site_name,
          folder,
          tags,
          summary,
          content,
          content='reading_articles',
          content_rowid='rowid',
          tokenize='unicode61 remove_diacritics 2'
        )
      ''');
      await customStatement('''
        CREATE TRIGGER IF NOT EXISTS reading_articles_fts_ai
        AFTER INSERT ON reading_articles BEGIN
          INSERT INTO reading_articles_fts(
            rowid, title, author, site_name, folder, tags, summary, content
          )
          VALUES (
            new.rowid,
            new.title,
            COALESCE(new.author, ''),
            COALESCE(new.site_name, ''),
            COALESCE(new.folder, ''),
            COALESCE(new.tags, ''),
            COALESCE(new.summary, ''),
            new.content
          );
        END
      ''');
      await customStatement('''
        CREATE TRIGGER IF NOT EXISTS reading_articles_fts_ad
        AFTER DELETE ON reading_articles BEGIN
          INSERT INTO reading_articles_fts(
            reading_articles_fts, rowid, title, author, site_name, folder, tags, summary, content
          )
          VALUES (
            'delete',
            old.rowid,
            old.title,
            COALESCE(old.author, ''),
            COALESCE(old.site_name, ''),
            COALESCE(old.folder, ''),
            COALESCE(old.tags, ''),
            COALESCE(old.summary, ''),
            old.content
          );
        END
      ''');
      await customStatement('''
        CREATE TRIGGER IF NOT EXISTS reading_articles_fts_au
        AFTER UPDATE ON reading_articles BEGIN
          INSERT INTO reading_articles_fts(
            reading_articles_fts, rowid, title, author, site_name, folder, tags, summary, content
          )
          VALUES (
            'delete',
            old.rowid,
            old.title,
            COALESCE(old.author, ''),
            COALESCE(old.site_name, ''),
            COALESCE(old.folder, ''),
            COALESCE(old.tags, ''),
            COALESCE(old.summary, ''),
            old.content
          );
          INSERT INTO reading_articles_fts(
            rowid, title, author, site_name, folder, tags, summary, content
          )
          VALUES (
            new.rowid,
            new.title,
            COALESCE(new.author, ''),
            COALESCE(new.site_name, ''),
            COALESCE(new.folder, ''),
            COALESCE(new.tags, ''),
            COALESCE(new.summary, ''),
            new.content
          );
        END
      ''');
      if (!existed || forceRebuild) {
        await customStatement(
          "INSERT INTO reading_articles_fts(reading_articles_fts) VALUES('rebuild')",
        );
      }
      _fts5Available = true;
    } catch (_) {
      _fts5Available = false;
    }
  }

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (m) async {
        await m.createAll();
        await _ensureIndexes();
        await _ensureFullTextSearch();
      },
      onUpgrade: (m, from, to) async {
        if (from < 2) {
          await m.addColumn(readingArticles, readingArticles.author);
          await m.addColumn(readingArticles, readingArticles.publishedAt);
          await m.addColumn(readingArticles, readingArticles.summary);
          await m.addColumn(readingArticles, readingArticles.siteName);
          await m.addColumn(readingArticles, readingArticles.wordCount);
          await m.addColumn(readingArticles, readingArticles.difficulty);
        }
        if (from < 3) {
          await m.createTable(readingDailyStatsRows);
        }
        if (from < 4) {
          await m.createTable(readingAiCacheRows);
        }
        if (from < 5) {
          await m.addColumn(readingSavedWords, readingSavedWords.pronunciation);
          await m.addColumn(
            readingSavedWords,
            readingSavedWords.contextMeaning,
          );
          await m.addColumn(readingSavedWords, readingSavedWords.note);
          await m.addColumn(readingAnnotations, readingAnnotations.meaning);
          await m.addColumn(readingAnnotations, readingAnnotations.color);
          await m.addColumn(readingAnnotations, readingAnnotations.startOffset);
          await m.addColumn(readingAnnotations, readingAnnotations.endOffset);
        }
        if (from < 6) {
          await m.addColumn(readingArticles, readingArticles.folder);
          await m.addColumn(readingArticles, readingArticles.tags);
          await m.createTable(readingCustomFeeds);
        }
        if (from < 7) {
          await m.addColumn(readingArticles, readingArticles.deletedAt);
        }
        if (from < 8) {
          await _migrateSavedWordsToUnifiedNotebook();
        }
        if (from < 9) {
          await m.createTable(wordLookupCacheRows);
        }
        if (from == 9) {
          await m.addColumn(
            wordLookupCacheRows,
            wordLookupCacheRows.pronunciationUk,
          );
          await m.addColumn(
            wordLookupCacheRows,
            wordLookupCacheRows.pronunciationUs,
          );
          await m.addColumn(
            wordLookupCacheRows,
            wordLookupCacheRows.englishDefinition,
          );
          await m.addColumn(wordLookupCacheRows, wordLookupCacheRows.examTags);
          await m.addColumn(
            wordLookupCacheRows,
            wordLookupCacheRows.collinsStars,
          );
          await m.addColumn(
            wordLookupCacheRows,
            wordLookupCacheRows.isOxford3000,
          );
          await m.addColumn(wordLookupCacheRows, wordLookupCacheRows.wordForms);
          await m.addColumn(wordLookupCacheRows, wordLookupCacheRows.examples);
        }
        if (from < 11) {
          await _migrateSavedWordsFkSetNull();
        }
        if (from < 12) {
          final cols = await customSelect(
            'PRAGMA table_info(reading_saved_words)',
          ).get();
          final hasUpdatedAt = cols.any(
            (row) => row.read<String>('name') == 'updated_at',
          );
          if (!hasUpdatedAt) {
            await m.addColumn(readingSavedWords, readingSavedWords.updatedAt);
          }
          await customStatement(
            'UPDATE reading_saved_words '
            'SET updated_at = created_at '
            "WHERE updated_at IS NULL OR TRIM(updated_at) = ''",
          );
        }
        if (from < 13) {
          await _ensureFullTextSearch(forceRebuild: true);
        }
        if (from < 14) {
          await _ensureIndexes();
        }
      },
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON');
        if (filePath != null) {
          await customStatement('PRAGMA journal_mode = WAL');
          await customStatement('PRAGMA busy_timeout = 5000');
        }
        if (details.wasCreated || details.hadUpgrade) {
          await _ensureIndexes();
          await _ensureFullTextSearch();
        }
      },
    );
  }

  Future<void> _migrateSavedWordsToUnifiedNotebook() async {
    await customStatement('''
      CREATE TABLE reading_saved_words_v8 (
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
      )
    ''');
    await customStatement('''
      INSERT INTO reading_saved_words_v8 (
        id,
        article_id,
        source_type,
        source_id,
        source_title,
        word_id,
        lemma,
        definition,
        pronunciation,
        context_meaning,
        note,
        sentence,
        sentence_translation,
        paragraph_index,
        created_at
      )
      SELECT
        sw.id,
        sw.article_id,
        'reading',
        sw.article_id,
        a.title,
        sw.word_id,
        sw.lemma,
        sw.definition,
        sw.pronunciation,
        sw.context_meaning,
        sw.note,
        sw.sentence,
        NULL,
        sw.paragraph_index,
        sw.created_at
      FROM reading_saved_words sw
      LEFT JOIN reading_articles a ON a.id = sw.article_id
    ''');
    await customStatement('DROP TABLE reading_saved_words');
    await customStatement(
      'ALTER TABLE reading_saved_words_v8 RENAME TO reading_saved_words',
    );
  }

  Future<void> _migrateSavedWordsFkSetNull() async {
    await customStatement('PRAGMA foreign_keys = OFF');
    try {
      await customStatement('''
        CREATE TABLE reading_saved_words_v11 (
          id TEXT NOT NULL PRIMARY KEY,
          article_id TEXT NULL REFERENCES reading_articles(id) ON DELETE SET NULL,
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
        )
      ''');
      await customStatement('''
        INSERT INTO reading_saved_words_v11 (
          id,
          article_id,
          source_type,
          source_id,
          source_title,
          word_id,
          lemma,
          definition,
          pronunciation,
          context_meaning,
          note,
          sentence,
          sentence_translation,
          paragraph_index,
          created_at
        )
        SELECT
          id,
          article_id,
          source_type,
          source_id,
          source_title,
          word_id,
          lemma,
          definition,
          pronunciation,
          context_meaning,
          note,
          sentence,
          sentence_translation,
          paragraph_index,
          created_at
        FROM reading_saved_words
      ''');
      await customStatement('DROP TABLE reading_saved_words');
      await customStatement(
        'ALTER TABLE reading_saved_words_v11 RENAME TO reading_saved_words',
      );
    } finally {
      await customStatement('PRAGMA foreign_keys = ON');
    }
  }

  static ReadingDatabase open({String? directory}) {
    final base = AppPaths.resolveDataDirectory(override: directory);
    Directory(base).createSync(recursive: true);
    final file = File(p.join(base, 'reading.sqlite'));
    return ReadingDatabase(
      NativeDatabase.createInBackground(file),
      filePath: file.path,
    );
  }
}
