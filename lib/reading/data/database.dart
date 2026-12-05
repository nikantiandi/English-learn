import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;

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
  ],
)
class ReadingDatabase extends _$ReadingDatabase {
  ReadingDatabase(super.e, {this.filePath});

  final String? filePath;

  @override
  int get schemaVersion => 7;

  static const _indexes = [
    'CREATE INDEX IF NOT EXISTS idx_reading_articles_updated '
        'ON reading_articles(updated_at)',
    'CREATE INDEX IF NOT EXISTS idx_reading_annotations_article '
        'ON reading_annotations(article_id, paragraph_index)',
    'CREATE INDEX IF NOT EXISTS idx_reading_saved_words_article '
        'ON reading_saved_words(article_id, created_at)',
  ];

  Future<void> _ensureIndexes() async {
    for (final statement in _indexes) {
      await customStatement(statement);
    }
  }

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (m) async {
        await m.createAll();
        await _ensureIndexes();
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
      },
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON');
        await _ensureIndexes();
      },
    );
  }

  static ReadingDatabase open({String? directory}) {
    final base =
        directory ??
        p.join(
          Platform.environment['APPDATA'] ?? Directory.current.path,
          'English-learn',
        );
    Directory(base).createSync(recursive: true);
    final file = File(p.join(base, 'reading.sqlite'));
    return ReadingDatabase(
      NativeDatabase.createInBackground(file),
      filePath: file.path,
    );
  }
}
