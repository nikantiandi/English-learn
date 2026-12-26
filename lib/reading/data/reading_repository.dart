import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:sqlite3/sqlite3.dart' as raw_sqlite;
import 'package:uuid/uuid.dart';

import '../../services/offline_dictionary_service.dart';
import '../../services/word_lookup_service.dart';
import '../../source_identity.dart';
import '../data/database.dart' as db;
import 'reading_backup.dart';
import '../domain/article_difficulty.dart';
import '../domain/article_source.dart';
import '../domain/models.dart';
import '../domain/text_utils.dart';

/// 持久化在线查词缓存的有效期；超过后视为过期并惰性删除。
const Duration wordLookupCacheTtl = Duration(days: 30);

List<String> _decodeCachedStringList(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    final items = decoded
        .whereType<String>()
        .where((item) => item.trim().isNotEmpty)
        .toList(growable: false);
    return items.isEmpty ? const [] : List<String>.unmodifiable(items);
  } catch (_) {
    return const [];
  }
}

List<DictionaryExample> _decodeCachedExamples(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    final result = <DictionaryExample>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      final en = item['en'];
      if (en is! String || en.trim().isEmpty) continue;
      final zh = item['zh'];
      final pos = item['pos'];
      final sense = item['sense'];
      final source = item['source'];
      result.add(
        DictionaryExample(
          en: en,
          zh: zh is String ? zh : null,
          pos: pos is String ? pos : null,
          sense: sense is String ? sense : null,
          source: source is String && source.trim().isNotEmpty
              ? source
              : 'tatoeba',
        ),
      );
    }
    return result.isEmpty
        ? const []
        : List<DictionaryExample>.unmodifiable(result);
  } catch (_) {
    return const [];
  }
}

String? _encodeCachedExamples(List<DictionaryExample> examples) {
  if (examples.isEmpty) return null;
  return jsonEncode([
    for (final example in examples)
      {
        'en': example.en,
        if (example.zh != null) 'zh': example.zh,
        if (example.pos != null) 'pos': example.pos,
        if (example.sense != null) 'sense': example.sense,
        'source': example.source,
      },
  ]);
}

class ReadingRepository {
  ReadingRepository(this._db, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final db.ReadingDatabase _db;
  final DateTime Function() _clock;
  static const _uuid = Uuid();

  Future<List<ArticleListItem>> listArticles() =>
      _listArticles(includeContent: true);

  Future<List<ArticleListItem>> listArticleSummaries() =>
      _listArticleSummaries(deletedOnly: false);

  Future<List<ArticleListItem>> listDeletedArticles() =>
      _listArticleSummaries(deletedOnly: true);

  Future<List<ArticleListItem>> _listArticleSummaries({
    required bool deletedOnly,
  }) async {
    final where = deletedOnly
        ? 'WHERE a.deleted_at IS NOT NULL'
        : 'WHERE a.deleted_at IS NULL';
    final rows = await _db
        .customSelect(
          'SELECT a.id, a.title, a.source_type AS sourceType, '
          'a.source_name AS sourceName, a.author, a.published_at AS publishedAt, '
          'a.summary, a.site_name AS siteName, a.word_count AS wordCount, '
          'a.difficulty, a.folder, a.tags, a.created_at AS createdAt, '
          'a.updated_at AS updatedAt, a.deleted_at AS deletedAt, '
          'substr(a.content, 1, 800) AS contentPreview, '
          'p.paragraph_index AS progressParagraphIndex, '
          'p.percent AS progressPercent, p.updated_at AS progressUpdatedAt, '
          'p.completed_at AS progressCompletedAt, '
          '(SELECT COUNT(*) FROM reading_annotations an WHERE an.article_id = a.id) AS annotationCount, '
          '(SELECT COUNT(*) FROM reading_saved_words sw WHERE sw.article_id = a.id) AS savedWordCount '
          'FROM reading_articles a '
          'LEFT JOIN reading_progress p ON p.article_id = a.id '
          '$where',
        )
        .get();

    final items = [
      for (final row in rows)
        ArticleListItem(
          article: _mapArticleSummary(row),
          progress: _progressFromSummaryRow(row),
          annotationCount: row.read<int>('annotationCount'),
          savedWordCount: row.read<int>('savedWordCount'),
          contentPreview: row.read<String>('contentPreview'),
        ),
    ];
    items.sort(
      (a, b) => deletedOnly
          ? (b.article.deletedAt ?? DateTime.fromMillisecondsSinceEpoch(0))
                .compareTo(
                  a.article.deletedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
                )
          : b.lastReadAt.compareTo(a.lastReadAt),
    );
    return List<ArticleListItem>.unmodifiable(items);
  }

  Future<List<ArticleListItem>> _listArticles({
    required bool includeContent,
    bool deletedOnly = false,
  }) async {
    final List<dynamic> rows;
    if (includeContent) {
      final query = _db.select(_db.readingArticles);
      query.where(
        (table) => deletedOnly
            ? table.deletedAt.isNotNull()
            : table.deletedAt.isNull(),
      );
      if (!deletedOnly) {
        query.orderBy([(table) => OrderingTerm.desc(table.updatedAt)]);
      }
      rows = await query.get();
    } else {
      final where = deletedOnly
          ? 'WHERE deleted_at IS NOT NULL'
          : 'WHERE deleted_at IS NULL';
      rows = await _db
          .customSelect(
            'SELECT id, title, source_type AS sourceType, '
            'source_name AS sourceName, author, published_at AS publishedAt, '
            'summary, site_name AS siteName, word_count AS wordCount, '
            'difficulty, folder, tags, created_at AS createdAt, '
            'updated_at AS updatedAt, deleted_at AS deletedAt, '
            'substr(content, 1, 800) AS contentPreview '
            'FROM reading_articles $where',
          )
          .get();
    }
    final progressRows = await _db.select(_db.readingProgressRows).get();
    final annotationRows = await _db
        .customSelect(
          'SELECT article_id, COUNT(*) AS count FROM reading_annotations '
          'GROUP BY article_id',
        )
        .get();
    final savedWordRows = await _db
        .customSelect(
          'SELECT article_id, COUNT(*) AS count FROM reading_saved_words '
          'WHERE article_id IS NOT NULL '
          'GROUP BY article_id',
        )
        .get();
    final progressByArticle = {
      for (final row in progressRows) row.articleId: _mapProgress(row),
    };
    final annotationCounts = {
      for (final row in annotationRows)
        row.read<String>('article_id'): row.read<int>('count'),
    };
    final savedWordCounts = {
      for (final row in savedWordRows)
        row.read<String>('article_id'): row.read<int>('count'),
    };
    String rowId(dynamic row) =>
        includeContent ? row.id as String : row.read<String>('id')!;
    final items = [
      for (final row in rows)
        ArticleListItem(
          article: includeContent ? _mapArticle(row) : _mapArticleSummary(row),
          progress: progressByArticle[rowId(row)],
          annotationCount: annotationCounts[rowId(row)] ?? 0,
          savedWordCount: savedWordCounts[rowId(row)] ?? 0,
          contentPreview: includeContent
              ? row.content as String
              : row.read<String>('contentPreview') ?? '',
        ),
    ];
    items.sort(
      (a, b) => deletedOnly
          ? (b.article.deletedAt ?? DateTime.fromMillisecondsSinceEpoch(0))
                .compareTo(
                  a.article.deletedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
                )
          : b.lastReadAt.compareTo(a.lastReadAt),
    );
    return List<ArticleListItem>.unmodifiable(items);
  }

  Future<ReadingArticle?> getArticle(String id) async {
    final row =
        await (_db.select(
              _db.readingArticles,
            )..where((table) => table.id.equals(id) & table.deletedAt.isNull()))
            .getSingleOrNull();
    return row == null ? null : _mapArticle(row);
  }

  Future<ReadingArticle?> findArticleBySourceName(String sourceName) async {
    final target = normalizeSourceUrl(sourceName);
    if (target.isEmpty) return null;
    final rows = await _db
        .customSelect(
          'SELECT id, source_name AS sourceName FROM reading_articles '
          'WHERE source_name IS NOT NULL AND deleted_at IS NULL',
        )
        .get();
    for (final row in rows) {
      final candidate = row.readNullable<String>('sourceName');
      if (candidate != null && normalizeSourceUrl(candidate) == target) {
        return getArticle(row.read<String>('id'));
      }
    }
    return null;
  }

  Future<void> insertArticle(ReadingArticle article) async {
    await _db
        .into(_db.readingArticles)
        .insertOnConflictUpdate(
          db.ReadingArticlesCompanion.insert(
            id: article.id,
            title: article.title,
            content: article.content,
            sourceType: article.sourceType.code,
            sourceName: Value(article.sourceName),
            author: Value(article.author),
            publishedAt: Value(article.publishedAt?.toUtc().toIso8601String()),
            summary: Value(article.summary),
            siteName: Value(article.siteName),
            wordCount: Value(article.wordCount),
            difficulty: Value(article.difficulty.name),
            folder: Value(article.folder),
            tags: Value(article.tags.isEmpty ? null : jsonEncode(article.tags)),
            createdAt: article.createdAt.toUtc().toIso8601String(),
            updatedAt: article.updatedAt.toUtc().toIso8601String(),
            deletedAt: Value(article.deletedAt?.toUtc().toIso8601String()),
          ),
        );
  }

  Future<void> updateArticle(ReadingArticle article) async {
    final metrics = assessArticleDifficulty(article.content);
    await _db.transaction(() async {
      final previous = await (_db.select(
        _db.readingArticles,
      )..where((table) => table.id.equals(article.id))).getSingleOrNull();
      if (previous != null && previous.content != article.content) {
        await _remapParagraphData(
          articleId: article.id,
          oldContent: previous.content,
          newContent: article.content,
        );
      }
      await (_db.update(
        _db.readingArticles,
      )..where((table) => table.id.equals(article.id))).write(
        db.ReadingArticlesCompanion(
          title: Value(article.title),
          content: Value(article.content),
          sourceType: Value(article.sourceType.code),
          sourceName: Value(article.sourceName),
          author: Value(article.author),
          publishedAt: Value(article.publishedAt?.toUtc().toIso8601String()),
          summary: Value(article.summary),
          siteName: Value(article.siteName),
          wordCount: Value(metrics.wordCount),
          difficulty: Value(metrics.difficulty.name),
          folder: Value(article.folder),
          tags: Value(article.tags.isEmpty ? null : jsonEncode(article.tags)),
          updatedAt: Value(article.updatedAt.toUtc().toIso8601String()),
          deletedAt: Value(article.deletedAt?.toUtc().toIso8601String()),
        ),
      );
    });
  }

  Future<void> backfillArticleStats() async {
    final rows = await _db
        .customSelect(
          'SELECT id, content FROM reading_articles '
          'WHERE word_count = 0 OR difficulty IS NULL',
        )
        .get();
    for (final row in rows) {
      final metrics = assessArticleDifficulty(row.read<String>('content'));
      await _db.customStatement(
        'UPDATE reading_articles SET word_count = ?, difficulty = ? WHERE id = ?',
        [metrics.wordCount, metrics.difficulty.name, row.read<String>('id')],
      );
    }
  }

  Future<void> deleteArticle(String id) async {
    final deletedAt = DateTime.now().toUtc().toIso8601String();
    await (_db.update(_db.readingArticles)
          ..where((table) => table.id.equals(id) & table.deletedAt.isNull()))
        .write(
          db.ReadingArticlesCompanion(
            deletedAt: Value(deletedAt),
            updatedAt: Value(deletedAt),
          ),
        );
  }

  Future<void> restoreArticle(String id) async {
    final restoredAt = DateTime.now().toUtc().toIso8601String();
    await (_db.update(_db.readingArticles)
          ..where((table) => table.id.equals(id) & table.deletedAt.isNotNull()))
        .write(
          db.ReadingArticlesCompanion(
            deletedAt: const Value(null),
            updatedAt: Value(restoredAt),
          ),
        );
  }

  Future<void> permanentlyDeleteArticle(String id) async {
    await (_db.delete(
      _db.readingArticles,
    )..where((table) => table.id.equals(id))).go();
  }

  Future<void> deleteArticles(Iterable<String> ids) async {
    final articleIds = ids.toSet().toList(growable: false);
    if (articleIds.isEmpty) return;
    final deletedAt = DateTime.now().toUtc().toIso8601String();
    await (_db.update(_db.readingArticles)..where(
          (table) => table.id.isIn(articleIds) & table.deletedAt.isNull(),
        ))
        .write(
          db.ReadingArticlesCompanion(
            deletedAt: Value(deletedAt),
            updatedAt: Value(deletedAt),
          ),
        );
  }

  Future<void> restoreArticles(Iterable<String> ids) async {
    final articleIds = ids.toSet().toList(growable: false);
    if (articleIds.isEmpty) return;
    final restoredAt = DateTime.now().toUtc().toIso8601String();
    await (_db.update(_db.readingArticles)..where(
          (table) => table.id.isIn(articleIds) & table.deletedAt.isNotNull(),
        ))
        .write(
          db.ReadingArticlesCompanion(
            deletedAt: const Value(null),
            updatedAt: Value(restoredAt),
          ),
        );
  }

  Future<void> organizeArticles(
    Iterable<String> ids, {
    String? folder,
    List<String>? tags,
    bool appendTags = false,
  }) async {
    final articleIds = ids.toSet().toList(growable: false);
    if (articleIds.isEmpty || (folder == null && tags == null)) return;
    final now = DateTime.now().toUtc().toIso8601String();
    final normalizedFolder = folder?.trim();
    final normalizedTags = tags
        ?.map((tag) => tag.trim())
        .where((tag) => tag.isNotEmpty)
        .toSet()
        .toList(growable: false);
    await _db.transaction(() async {
      for (final id in articleIds) {
        final row =
            await (_db.select(_db.readingArticles)..where(
                  (table) => table.id.equals(id) & table.deletedAt.isNull(),
                ))
                .getSingleOrNull();
        if (row == null) continue;
        final nextFolder = folder == null
            ? row.folder
            : (normalizedFolder?.isNotEmpty == true ? normalizedFolder : null);
        var nextTags = row.tags;
        if (normalizedTags != null) {
          final merged = appendTags
              ? {..._decodeTags(row.tags), ...normalizedTags}.toList()
              : normalizedTags;
          nextTags = merged.isEmpty ? null : jsonEncode(merged);
        }
        await (_db.update(
          _db.readingArticles,
        )..where((table) => table.id.equals(id))).write(
          db.ReadingArticlesCompanion(
            folder: Value(nextFolder),
            tags: Value(nextTags),
            updatedAt: Value(now),
          ),
        );
      }
    });
  }

  Future<void> _remapParagraphData({
    required String articleId,
    required String oldContent,
    required String newContent,
  }) async {
    final oldParagraphs = splitReadingParagraphs(oldContent);
    final newParagraphs = splitReadingParagraphs(newContent);
    if (newParagraphs.isEmpty) return;
    final indexMap = _buildParagraphIndexMap(oldParagraphs, newParagraphs);

    final annotations = await (_db.select(
      _db.readingAnnotations,
    )..where((table) => table.articleId.equals(articleId))).get();
    for (final annotation in annotations) {
      final fallback = _clampParagraphIndex(
        indexMap[annotation.paragraphIndex] ?? annotation.paragraphIndex,
        newParagraphs.length,
      );
      final paragraphIndex = _paragraphIndexContaining(
        paragraphs: newParagraphs,
        text: annotation.selectedText,
        fallback: fallback,
      );
      final offsets = _remapOffsets(
        selectedText: annotation.selectedText,
        oldStart: annotation.startOffset,
        oldEnd: annotation.endOffset,
        paragraph: newParagraphs[paragraphIndex],
      );
      await _db.customStatement(
        'UPDATE reading_annotations SET paragraph_index = ?, '
        'start_offset = ?, end_offset = ? WHERE id = ?',
        [paragraphIndex, offsets.$1, offsets.$2, annotation.id],
      );
    }

    final savedWords = await (_db.select(
      _db.readingSavedWords,
    )..where((table) => table.articleId.equals(articleId))).get();
    for (final word in savedWords) {
      final fallback = _clampParagraphIndex(
        indexMap[word.paragraphIndex] ?? word.paragraphIndex,
        newParagraphs.length,
      );
      final paragraphIndex = _paragraphIndexContaining(
        paragraphs: newParagraphs,
        text: word.sentence,
        fallback: fallback,
      );
      await _db.customStatement(
        'UPDATE reading_saved_words SET paragraph_index = ? WHERE id = ?',
        [paragraphIndex, word.id],
      );
    }

    final progress = await (_db.select(
      _db.readingProgressRows,
    )..where((table) => table.articleId.equals(articleId))).getSingleOrNull();
    if (progress != null) {
      final paragraphIndex = _clampParagraphIndex(
        indexMap[progress.paragraphIndex] ?? progress.paragraphIndex,
        newParagraphs.length,
      );
      await _db.customStatement(
        'UPDATE reading_progress SET paragraph_index = ? WHERE article_id = ?',
        [paragraphIndex, articleId],
      );
    }
  }

  Map<int, int> _buildParagraphIndexMap(
    List<String> oldParagraphs,
    List<String> newParagraphs,
  ) {
    String key(String value) => value.replaceAll(RegExp(r'\s+'), ' ').trim();
    final occurrences = <String, List<int>>{};
    for (var i = 0; i < newParagraphs.length; i++) {
      occurrences.putIfAbsent(key(newParagraphs[i]), () => []).add(i);
    }
    final result = <int, int>{};
    for (var i = 0; i < oldParagraphs.length; i++) {
      final matches = occurrences[key(oldParagraphs[i])];
      if (matches != null && matches.isNotEmpty) {
        result[i] = matches.removeAt(0);
      } else {
        result[i] = _clampParagraphIndex(i, newParagraphs.length);
      }
    }
    return result;
  }

  int _paragraphIndexContaining({
    required List<String> paragraphs,
    required String? text,
    required int fallback,
  }) {
    final needle = text?.trim() ?? '';
    if (needle.isEmpty) return fallback;
    final matches = [
      for (var i = 0; i < paragraphs.length; i++)
        if (paragraphs[i].contains(needle)) i,
    ];
    if (matches.isEmpty) return fallback;
    matches.sort((a, b) {
      final aDistance = (a - fallback).abs();
      final bDistance = (b - fallback).abs();
      return aDistance == bDistance
          ? a.compareTo(b)
          : aDistance.compareTo(bDistance);
    });
    return matches.first;
  }

  (int?, int?) _remapOffsets({
    required String? selectedText,
    required int? oldStart,
    required int? oldEnd,
    required String paragraph,
  }) {
    final text = selectedText?.trim() ?? '';
    if (text.isNotEmpty) {
      final start = paragraph.indexOf(text);
      if (start >= 0) return (start, start + text.length);
    }
    if (oldStart == null || oldEnd == null) return (null, null);
    final start = oldStart.clamp(0, paragraph.length);
    final end = oldEnd.clamp(start, paragraph.length);
    return (start, end);
  }

  int _clampParagraphIndex(int index, int length) =>
      length == 0 ? 0 : index.clamp(0, length - 1);

  Future<ReadingProgress?> getProgress(String articleId) async {
    final row = await (_db.select(
      _db.readingProgressRows,
    )..where((table) => table.articleId.equals(articleId))).getSingleOrNull();
    return row == null ? null : _mapProgress(row);
  }

  Future<void> saveProgress(ReadingProgress progress) async {
    await _db
        .into(_db.readingProgressRows)
        .insertOnConflictUpdate(
          db.ReadingProgressRowsCompanion.insert(
            articleId: progress.articleId,
            paragraphIndex: Value(progress.paragraphIndex),
            percent: Value(progress.percent),
            updatedAt: progress.updatedAt.toUtc().toIso8601String(),
            completedAt: Value(progress.completedAt?.toUtc().toIso8601String()),
          ),
        );
  }

  Future<ReadingDailyStats> getDailyStats(DateTime date) async {
    final key = _dateKey(date);
    final row = await (_db.select(
      _db.readingDailyStatsRows,
    )..where((table) => table.date.equals(key))).getSingleOrNull();
    return row == null
        ? ReadingDailyStats(date: DateTime(date.year, date.month, date.day))
        : _mapDailyStats(row);
  }

  Future<List<ReadingDailyStats>> getDailyStatsRange({
    required DateTime start,
    required DateTime end,
  }) async {
    final first = DateTime(start.year, start.month, start.day);
    final last = DateTime(end.year, end.month, end.day);
    if (last.isBefore(first)) return const [];
    final rows =
        await (_db.select(_db.readingDailyStatsRows)..where(
              (table) =>
                  table.date.isBetweenValues(_dateKey(first), _dateKey(last)),
            ))
            .get();
    final byDate = {for (final row in rows) row.date: _mapDailyStats(row)};
    return [
      for (
        var day = first;
        !day.isAfter(last);
        day = DateTime(day.year, day.month, day.day + 1)
      )
        byDate[_dateKey(day)] ?? ReadingDailyStats(date: day),
    ];
  }

  Future<ReadingDailyStats> addReadingActivity({
    required DateTime date,
    required int activeSeconds,
    required int wordsRead,
    required int articlesCompleted,
  }) async {
    final key = _dateKey(date);
    return _db.transaction(() async {
      final row = await (_db.select(
        _db.readingDailyStatsRows,
      )..where((table) => table.date.equals(key))).getSingleOrNull();
      final previous = row == null
          ? ReadingDailyStats(date: DateTime(date.year, date.month, date.day))
          : _mapDailyStats(row);
      final next = ReadingDailyStats(
        date: previous.date,
        activeSeconds: previous.activeSeconds + activeSeconds,
        wordsRead: previous.wordsRead + wordsRead,
        articlesCompleted: previous.articlesCompleted + articlesCompleted,
        updatedAt: DateTime.now(),
      );
      await _db
          .into(_db.readingDailyStatsRows)
          .insertOnConflictUpdate(
            db.ReadingDailyStatsRowsCompanion.insert(
              date: key,
              activeSeconds: Value(next.activeSeconds),
              wordsRead: Value(next.wordsRead),
              articlesCompleted: Value(next.articlesCompleted),
              updatedAt: next.updatedAt!.toUtc().toIso8601String(),
            ),
          );
      return next;
    });
  }

  Future<List<ReadingAnnotation>> listAnnotations(String articleId) async {
    final rows =
        await (_db.select(_db.readingAnnotations)
              ..where((table) => table.articleId.equals(articleId))
              ..orderBy([(table) => OrderingTerm.asc(table.paragraphIndex)]))
            .get();
    return rows.map(_mapAnnotation).toList(growable: false);
  }

  Future<List<SavedAnnotationEntry>> listAllAnnotations({
    Map<String, ArticleListItem>? articlesById,
  }) async {
    final byId =
        articlesById ??
        {
          for (final item in await listArticleSummaries())
            item.article.id: item,
        };
    final rows = await (_db.select(
      _db.readingAnnotations,
    )..orderBy([(table) => OrderingTerm.desc(table.createdAt)])).get();
    return [
      for (final row in rows)
        if (row.kind != ReadingAnnotationKind.bookmark.code)
          if (byId[row.articleId] case final article?)
            SavedAnnotationEntry(
              article: article,
              annotation: _mapAnnotation(row),
            ),
    ];
  }

  Future<void> upsertAnnotation(ReadingAnnotation annotation) async {
    await _db
        .into(_db.readingAnnotations)
        .insertOnConflictUpdate(
          db.ReadingAnnotationsCompanion.insert(
            id: annotation.id,
            articleId: annotation.articleId,
            paragraphIndex: annotation.paragraphIndex,
            kind: annotation.kind.code,
            selectedText: Value(annotation.selectedText),
            note: Value(annotation.note),
            meaning: Value(annotation.meaning),
            startOffset: Value(annotation.startOffset),
            endOffset: Value(annotation.endOffset),
            createdAt: annotation.createdAt.toUtc().toIso8601String(),
            updatedAt: annotation.updatedAt.toUtc().toIso8601String(),
          ),
        );
  }

  Future<void> deleteAnnotation(String id) async {
    await (_db.delete(
      _db.readingAnnotations,
    )..where((table) => table.id.equals(id))).go();
  }

  Future<List<SavedWordContext>> listSavedWords(String articleId) async {
    final rows =
        await (_db.select(_db.readingSavedWords)
              ..where((table) => table.articleId.equals(articleId))
              ..orderBy([(table) => OrderingTerm.desc(table.createdAt)]))
            .get();
    return rows.map(_mapSavedWord).toList(growable: false);
  }

  Future<List<({ArticleListItem? article, SavedWordContext word})>>
  listAllSavedWords({Map<String, ArticleListItem>? articlesById}) async {
    final byId =
        articlesById ??
        {
          for (final item in await listArticleSummaries())
            item.article.id: item,
        };
    final rows = await (_db.select(
      _db.readingSavedWords,
    )..orderBy([(table) => OrderingTerm.desc(table.createdAt)])).get();
    final result = <({ArticleListItem? article, SavedWordContext word})>[];
    for (final row in rows) {
      final word = _mapSavedWord(row);
      if (word.sourceType == SavedWordSourceType.reading &&
          word.articleId != null) {
        final article = byId[word.articleId];
        if (article != null) {
          result.add((article: article, word: word));
        }
      } else {
        result.add((article: null, word: word));
      }
    }
    return result;
  }

  Future<SavedWordContext> upsertSavedWord(SavedWordContext word) {
    final normalizedLemma = normalizeReadingLemma(word.lemma);
    if (normalizedLemma.isEmpty) {
      throw ArgumentError('生词不能为空');
    }
    return _db.transaction(() async {
      final effectiveSourceId = word.effectiveSourceId;
      final List<db.ReadingSavedWord> rows;
      if (word.sourceType == SavedWordSourceType.reading &&
          word.articleId != null) {
        rows =
            await (_db.select(_db.readingSavedWords)
                  ..where((table) => table.articleId.equals(word.articleId!))
                  ..orderBy([(table) => OrderingTerm.desc(table.createdAt)]))
                .get();
      } else {
        rows =
            await (_db.select(_db.readingSavedWords)
                  ..where(
                    (table) =>
                        table.sourceType.equals(word.sourceType.code) &
                        table.sourceId.equals(effectiveSourceId),
                  )
                  ..orderBy([(table) => OrderingTerm.desc(table.createdAt)]))
                .get();
      }
      final existing = rows
          .where((row) => normalizeReadingLemma(row.lemma) == normalizedLemma)
          .firstOrNull;
      final saved = SavedWordContext(
        id: existing?.id ?? word.id,
        articleId: word.articleId ?? existing?.articleId,
        sourceType: word.sourceType,
        sourceId: effectiveSourceId,
        sourceTitle: word.sourceTitle ?? existing?.sourceTitle,
        lemma: normalizedLemma,
        definition: word.definition,
        pronunciation: word.pronunciation ?? existing?.pronunciation,
        contextMeaning: word.contextMeaning ?? existing?.contextMeaning,
        note: word.note ?? existing?.note,
        sentence: word.sentence,
        sentenceTranslation:
            word.sentenceTranslation ?? existing?.sentenceTranslation,
        paragraphIndex: word.paragraphIndex,
        createdAt: existing == null
            ? word.createdAt
            : DateTime.parse(existing.createdAt),
      );
      await _db
          .into(_db.readingSavedWords)
          .insertOnConflictUpdate(
            db.ReadingSavedWordsCompanion.insert(
              id: saved.id,
              articleId: Value(saved.articleId),
              sourceType: Value(saved.sourceType.code),
              sourceId: Value(saved.sourceId),
              sourceTitle: Value(saved.sourceTitle),
              wordId: const Value(null),
              lemma: saved.lemma,
              definition: saved.definition,
              pronunciation: Value(saved.pronunciation),
              contextMeaning: Value(saved.contextMeaning),
              note: Value(saved.note),
              sentence: saved.sentence,
              sentenceTranslation: Value(saved.sentenceTranslation),
              paragraphIndex: saved.paragraphIndex,
              createdAt: saved.createdAt.toUtc().toIso8601String(),
              updatedAt: Value(_clock().toUtc().toIso8601String()),
            ),
          );
      return saved;
    });
  }

  /// 一次性从已下线的旧版 `vocabulary.sqlite` 迁移用户收藏过的精听/阅读生词。
  /// 只读访问旧库，绝不修改或删除旧文件。
  Future<int> migrateLegacyVocabularySqlite(String legacyDbPath) async {
    const flagKey = 'migrated_legacy_vocabulary_v1';
    if (await getSetting(flagKey) == 'true') return 0;

    final file = File(legacyDbPath);
    if (!await file.exists()) {
      await setSetting(flagKey, 'true');
      return 0;
    }

    var imported = 0;
    raw_sqlite.Database? legacy;
    try {
      legacy = raw_sqlite.sqlite3.open(
        legacyDbPath,
        mode: raw_sqlite.OpenMode.readOnly,
      );
      final tables = legacy
          .select("SELECT name FROM sqlite_master WHERE type = 'table'")
          .map((row) => row['name'] as String)
          .toSet();
      if (!tables.contains('words') ||
          !tables.contains('senses') ||
          !tables.contains('deck_words')) {
        await setSetting(flagKey, 'true');
        return 0;
      }
      final rows = legacy.select('''
        SELECT
          dw.deck_id AS deck_id,
          w.lemma AS lemma,
          w.pronunciation AS pronunciation,
          w.created_at AS created_at,
          GROUP_CONCAT(s.definition, '\n') AS definitions,
          MAX(s.example) AS example,
          MAX(s.example_translation) AS example_translation
        FROM deck_words dw
        JOIN words w ON w.id = dw.word_id
        JOIN senses s ON s.word_id = w.id
        WHERE dw.deck_id IN ('deck:listening-vocab', 'deck:reading-vocab')
        GROUP BY dw.deck_id, w.id
        ORDER BY w.created_at DESC
      ''');
      for (final row in rows) {
        final rawLemma = (row['lemma'] as String?)?.trim() ?? '';
        final lemma = normalizeReadingLemma(rawLemma);
        final definition = (row['definitions'] as String?)?.trim() ?? '';
        if (lemma.isEmpty || definition.isEmpty) continue;
        final deckId = row['deck_id'] as String? ?? 'deck:listening-vocab';
        final isListening = deckId == 'deck:listening-vocab';
        final createdAt =
            DateTime.tryParse(row['created_at'] as String? ?? '') ??
            DateTime.now();
        await upsertSavedWord(
          SavedWordContext(
            id: newId(),
            sourceType: isListening
                ? SavedWordSourceType.listening
                : SavedWordSourceType.reading,
            sourceId: 'legacy:$deckId',
            sourceTitle: isListening ? '历史精听生词本' : '历史阅读生词本',
            lemma: lemma,
            definition: definition,
            pronunciation: row['pronunciation'] as String?,
            sentence: (row['example'] as String?)?.trim() ?? '',
            sentenceTranslation: (row['example_translation'] as String?)
                ?.trim(),
            paragraphIndex: 0,
            createdAt: createdAt,
          ),
        );
        imported++;
      }
      await setSetting(flagKey, 'true');
    } catch (_) {
      // 旧库损坏或不可读时静默跳过，不阻塞正常启动。
    } finally {
      legacy?.close();
    }
    return imported;
  }

  Future<void> updateSavedWordNote(String id, String? note) async {
    await (_db.update(_db.readingSavedWords)
          ..where((table) => table.id.equals(id)))
        .write(
          db.ReadingSavedWordsCompanion(
            note: Value(note),
            updatedAt: Value(_clock().toUtc().toIso8601String()),
          ),
        );
  }

  Future<void> deleteSavedWord(String id) async {
    await (_db.delete(
      _db.readingSavedWords,
    )..where((table) => table.id.equals(id))).go();
  }

  Future<String?> getCachedAi(String kind, String text) async {
    final key = '$kind|$text';
    final row = await (_db.select(
      _db.readingAiCacheRows,
    )..where((table) => table.key.equals(key))).getSingleOrNull();
    return row?.content;
  }

  Future<Map<String, String>> getCachedAiBatch(
    String kind,
    Iterable<String> texts,
  ) async {
    final uniqueTexts = texts
        .map((text) => text.trim())
        .where((text) => text.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (uniqueTexts.isEmpty) return const {};
    final keys = [for (final text in uniqueTexts) '$kind|$text'];
    final contentByKey = <String, String>{};
    const chunkSize = 400;
    for (var start = 0; start < keys.length; start += chunkSize) {
      final end = start + chunkSize < keys.length
          ? start + chunkSize
          : keys.length;
      final batch = keys.sublist(start, end);
      final placeholders = List.filled(batch.length, '?').join(', ');
      final rows = await _db
          .customSelect(
            'SELECT key, content FROM reading_ai_cache WHERE key IN ($placeholders)',
            variables: [for (final key in batch) Variable<String>(key)],
          )
          .get();
      for (final row in rows) {
        contentByKey[row.read<String>('key')] = row.read<String>('content');
      }
    }
    final result = <String, String>{};
    for (final text in uniqueTexts) {
      final content = contentByKey['$kind|$text'];
      if (content != null) result[text] = content;
    }
    return result;
  }

  Future<({int entries, int bytes})> getAiCacheStats() async {
    final row = await _db
        .customSelect(
          'SELECT COUNT(*) AS entries, '
          'COALESCE(SUM(LENGTH(CAST(content AS BLOB))), 0) AS bytes '
          'FROM reading_ai_cache',
        )
        .getSingle();
    return (entries: row.read<int>('entries'), bytes: row.read<int>('bytes'));
  }

  Future<void> clearAiCache() async {
    await _db.delete(_db.readingAiCacheRows).go();
  }

  Future<String> exportAllData() async {
    final articles = await _db.select(_db.readingArticles).get();
    final progress = await _db.select(_db.readingProgressRows).get();
    final annotations = await _db.select(_db.readingAnnotations).get();
    final savedWords = await _db.select(_db.readingSavedWords).get();
    final dailyStats = await _db.select(_db.readingDailyStatsRows).get();
    final aiCache = await _db.select(_db.readingAiCacheRows).get();
    final settings = await _db.select(_db.readingSettingsRows).get();
    final customFeeds = await _db.select(_db.readingCustomFeeds).get();
    return ReadingBackupDocument.fromRows(
      articles: [
        for (final row in articles)
          {
            'id': row.id,
            'title': row.title,
            'content': row.content,
            'sourceType': row.sourceType,
            'sourceName': row.sourceName,
            'author': row.author,
            'publishedAt': row.publishedAt,
            'summary': row.summary,
            'siteName': row.siteName,
            'wordCount': row.wordCount,
            'difficulty': row.difficulty,
            'folder': row.folder,
            'tags': row.tags,
            'createdAt': row.createdAt,
            'updatedAt': row.updatedAt,
            'deletedAt': row.deletedAt,
          },
      ],
      progress: [
        for (final row in progress)
          {
            'articleId': row.articleId,
            'paragraphIndex': row.paragraphIndex,
            'percent': row.percent,
            'updatedAt': row.updatedAt,
            'completedAt': row.completedAt,
          },
      ],
      annotations: [
        for (final row in annotations)
          {
            'id': row.id,
            'articleId': row.articleId,
            'paragraphIndex': row.paragraphIndex,
            'kind': row.kind,
            'selectedText': row.selectedText,
            'note': row.note,
            'meaning': row.meaning,
            'color': row.color,
            'startOffset': row.startOffset,
            'endOffset': row.endOffset,
            'createdAt': row.createdAt,
            'updatedAt': row.updatedAt,
          },
      ],
      savedWords: [
        for (final row in savedWords)
          {
            'id': row.id,
            'articleId': row.articleId,
            'sourceType': row.sourceType,
            'sourceId': row.sourceId,
            'sourceTitle': row.sourceTitle,
            'wordId': row.wordId,
            'lemma': row.lemma,
            'definition': row.definition,
            'pronunciation': row.pronunciation,
            'contextMeaning': row.contextMeaning,
            'note': row.note,
            'sentence': row.sentence,
            'sentenceTranslation': row.sentenceTranslation,
            'paragraphIndex': row.paragraphIndex,
            'createdAt': row.createdAt,
            'updatedAt': row.updatedAt ?? row.createdAt,
          },
      ],
      dailyStats: [
        for (final row in dailyStats)
          {
            'date': row.date,
            'activeSeconds': row.activeSeconds,
            'wordsRead': row.wordsRead,
            'articlesCompleted': row.articlesCompleted,
            'updatedAt': row.updatedAt,
          },
      ],
      aiCache: [
        for (final row in aiCache)
          {
            'key': row.key,
            'kind': row.kind,
            'content': row.content,
            'createdAt': row.createdAt,
          },
      ],
      settings: [
        for (final row in settings)
          {'key': row.key, 'value': row.value, 'updatedAt': row.updatedAt},
      ],
      customFeeds: [
        for (final row in customFeeds)
          {
            'id': row.id,
            'title': row.title,
            'feedUrl': row.feedUrl,
            'siteUrl': row.siteUrl,
            'category': row.category,
            'createdAt': row.createdAt,
            'updatedAt': row.updatedAt,
          },
      ],
      exportedAt: DateTime.now(),
    ).encode();
  }

  Future<void> importAllData(String raw) async {
    final backup = ReadingBackupDocument.fromRaw(raw);
    final articles = backup.rows('articles');
    final progress = backup.rows('progress');
    final annotations = backup.rows('annotations');
    final savedWords = backup.rows('savedWords');
    final dailyStats = backup.rows('dailyStats');
    final aiCache = backup.rows('aiCache');
    final settings = backup.rows('settings');
    final customFeeds = backup.rows('customFeeds');

    try {
      await _db.transaction(() async {
        await _db.delete(_db.readingProgressRows).go();
        await _db.delete(_db.readingAnnotations).go();
        await _db.delete(_db.readingSavedWords).go();
        await _db.delete(_db.readingArticles).go();
        await _db.delete(_db.readingCustomFeeds).go();
        await _db.delete(_db.readingDailyStatsRows).go();
        await _db.delete(_db.readingSettingsRows).go();
        await _db.delete(_db.readingAiCacheRows).go();

        for (final row in articles) {
          await _db
              .into(_db.readingArticles)
              .insert(
                db.ReadingArticlesCompanion.insert(
                  id: backupString(row, 'id'),
                  title: backupString(row, 'title'),
                  content: backupString(row, 'content'),
                  sourceType: backupString(row, 'sourceType'),
                  sourceName: Value(backupNullableString(row, 'sourceName')),
                  author: Value(backupNullableString(row, 'author')),
                  publishedAt: Value(backupNullableString(row, 'publishedAt')),
                  summary: Value(backupNullableString(row, 'summary')),
                  siteName: Value(backupNullableString(row, 'siteName')),
                  wordCount: Value(backupInt(row, 'wordCount')),
                  difficulty: Value(backupNullableString(row, 'difficulty')),
                  folder: Value(backupNullableString(row, 'folder')),
                  tags: Value(backupNullableString(row, 'tags')),
                  createdAt: backupIsoDate(row, 'createdAt'),
                  updatedAt: backupIsoDate(row, 'updatedAt'),
                  deletedAt: Value(backupNullableIsoDate(row, 'deletedAt')),
                ),
              );
        }
        for (final row in progress) {
          await _db
              .into(_db.readingProgressRows)
              .insert(
                db.ReadingProgressRowsCompanion.insert(
                  articleId: backupString(row, 'articleId'),
                  paragraphIndex: Value(backupInt(row, 'paragraphIndex')),
                  percent: Value(backupDouble(row, 'percent')),
                  updatedAt: backupIsoDate(row, 'updatedAt'),
                  completedAt: Value(backupNullableIsoDate(row, 'completedAt')),
                ),
              );
        }
        for (final row in annotations) {
          await _db
              .into(_db.readingAnnotations)
              .insert(
                db.ReadingAnnotationsCompanion.insert(
                  id: backupString(row, 'id'),
                  articleId: backupString(row, 'articleId'),
                  paragraphIndex: backupInt(row, 'paragraphIndex'),
                  kind: backupString(row, 'kind'),
                  selectedText: Value(backupNullableString(row, 'selectedText')),
                  note: Value(backupNullableString(row, 'note')),
                  meaning: Value(backupNullableString(row, 'meaning')),
                  color: Value(backupNullableString(row, 'color')),
                  startOffset: Value(backupNullableInt(row, 'startOffset')),
                  endOffset: Value(backupNullableInt(row, 'endOffset')),
                  createdAt: backupIsoDate(row, 'createdAt'),
                  updatedAt: backupIsoDate(row, 'updatedAt'),
                ),
              );
        }
        for (final row in savedWords) {
          final articleId = backupNullableString(row, 'articleId');
          final sourceType =
              backupNullableString(row, 'sourceType') ??
              SavedWordSourceType.reading.code;
          final sourceId = backupNullableString(row, 'sourceId') ?? articleId;
          await _db
              .into(_db.readingSavedWords)
              .insert(
                db.ReadingSavedWordsCompanion.insert(
                  id: backupString(row, 'id'),
                  articleId: Value(articleId),
                  sourceType: Value(sourceType),
                  sourceId: Value(sourceId),
                  sourceTitle: Value(backupNullableString(row, 'sourceTitle')),
                  wordId: Value(backupNullableString(row, 'wordId')),
                  lemma: backupString(row, 'lemma'),
                  definition: backupText(row, 'definition'),
                  pronunciation: Value(
                    backupNullableString(row, 'pronunciation'),
                  ),
                  contextMeaning: Value(
                    backupNullableString(row, 'contextMeaning'),
                  ),
                  note: Value(backupNullableString(row, 'note')),
                  sentence: backupText(row, 'sentence'),
                  sentenceTranslation: Value(
                    backupNullableString(row, 'sentenceTranslation'),
                  ),
                  paragraphIndex: backupInt(row, 'paragraphIndex'),
                  createdAt: backupIsoDate(row, 'createdAt'),
                  updatedAt: Value(
                    backupNullableIsoDate(row, 'updatedAt') ??
                        backupIsoDate(row, 'createdAt'),
                  ),
                ),
              );
        }
        for (final row in dailyStats) {
          await _db
              .into(_db.readingDailyStatsRows)
              .insert(
                db.ReadingDailyStatsRowsCompanion.insert(
                  date: backupIsoDate(row, 'date'),
                  activeSeconds: Value(backupInt(row, 'activeSeconds')),
                  wordsRead: Value(backupInt(row, 'wordsRead')),
                  articlesCompleted: Value(backupInt(row, 'articlesCompleted')),
                  updatedAt: backupIsoDate(row, 'updatedAt'),
                ),
              );
        }
        for (final row in aiCache) {
          await _db
              .into(_db.readingAiCacheRows)
              .insert(
                db.ReadingAiCacheRowsCompanion.insert(
                  key: backupString(row, 'key'),
                  kind: backupString(row, 'kind'),
                  content: backupText(row, 'content'),
                  createdAt: backupIsoDate(row, 'createdAt'),
                ),
              );
        }
        for (final row in settings) {
          await _db
              .into(_db.readingSettingsRows)
              .insert(
                db.ReadingSettingsRowsCompanion.insert(
                  key: backupString(row, 'key'),
                  value: backupText(row, 'value'),
                  updatedAt: backupIsoDate(row, 'updatedAt'),
                ),
              );
        }
        for (final row in customFeeds) {
          await _db
              .into(_db.readingCustomFeeds)
              .insert(
                db.ReadingCustomFeedsCompanion.insert(
                  id: backupString(row, 'id'),
                  title: backupString(row, 'title'),
                  feedUrl: backupString(row, 'feedUrl'),
                  siteUrl: Value(backupNullableString(row, 'siteUrl')),
                  category: Value(backupString(row, 'category')),
                  createdAt: backupIsoDate(row, 'createdAt'),
                  updatedAt: backupIsoDate(row, 'updatedAt'),
                ),
              );
        }
      });
    } on ReadingBackupException {
      rethrow;
    } catch (error) {
      throw ReadingBackupException('备份数据存在冲突或格式异常，无法导入：$error');
    }
  }

  Future<void> cacheAi(String kind, String text, String content) async {
    final key = '$kind|$text';
    await _db
        .into(_db.readingAiCacheRows)
        .insertOnConflictUpdate(
          db.ReadingAiCacheRowsCompanion.insert(
            key: key,
            kind: kind,
            content: content,
            createdAt: DateTime.now().toUtc().toIso8601String(),
          ),
        );
  }

  /// 从 SQLite 读取持久化在线查词缓存，按候选词优先级返回首个未过期命中结果。
  Future<WordLookupResult?> getCachedWordLookup(
    List<String> normalizedCandidates,
  ) async {
    final keys = normalizedCandidates
        .map(normalizeLookupWord)
        .where((key) => key.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (keys.isEmpty) return null;
    final rows = await (_db.select(
      _db.wordLookupCacheRows,
    )..where((table) => table.key.isIn(keys))).get();
    if (rows.isEmpty) return null;
    final byKey = {for (final row in rows) row.key: row};
    final now = _clock();
    for (final key in keys) {
      final row = byKey[key];
      if (row == null) continue;
      final updatedAt = DateTime.tryParse(row.updatedAt);
      if (updatedAt == null ||
          now.toUtc().difference(updatedAt.toUtc()) > wordLookupCacheTtl) {
        // 过期或时间戳损坏的缓存行惰性删除，避免永久占用。
        await (_db.delete(
          _db.wordLookupCacheRows,
        )..where((table) => table.key.equals(row.key))).go();
        continue;
      }
      final source = row.source == WordLookupSource.onlineDictionary.name
          ? WordLookupSource.onlineDictionary
          : WordLookupSource.onlineYoudao;
      final examples = _decodeCachedExamples(row.examples);
      final example =
          row.example ?? (examples.isNotEmpty ? examples.first.en : null);
      final exampleTranslation =
          row.exampleTranslation ??
          (examples.isNotEmpty ? examples.first.zh : null);
      final resolvedExamples = examples.isNotEmpty
          ? examples
          : (example != null
                ? List<DictionaryExample>.unmodifiable([
                    DictionaryExample(en: example, zh: exampleTranslation),
                  ])
                : const <DictionaryExample>[]);
      return WordLookupResult(
        query: key,
        lemma: row.lemma,
        definition: row.definition,
        source: source,
        pronunciation: row.pronunciation,
        pronunciationUk: row.pronunciationUk,
        pronunciationUs: row.pronunciationUs,
        partOfSpeech: row.partOfSpeech,
        example: example,
        exampleTranslation: exampleTranslation,
        examples: resolvedExamples,
        englishDefinition: row.englishDefinition,
        examTags: _decodeCachedStringList(row.examTags),
        collinsStars: row.collinsStars.clamp(0, 5),
        isOxford3000: row.isOxford3000,
        wordForms: _decodeCachedStringList(row.wordForms),
      );
    }
    return null;
  }

  /// 将在线查词结果持久化写入 SQLite（仅缓存 onlineYoudao / onlineDictionary）。
  Future<void> cacheWordLookup(
    String normalizedKey,
    WordLookupResult result,
  ) async {
    if (result.source != WordLookupSource.onlineYoudao &&
        result.source != WordLookupSource.onlineDictionary) {
      return;
    }
    final keys = <String>{
      if (normalizeLookupWord(normalizedKey).isNotEmpty)
        normalizeLookupWord(normalizedKey),
      if (normalizeLookupWord(result.lemma).isNotEmpty)
        normalizeLookupWord(result.lemma),
    };
    if (keys.isEmpty) return;
    final now = _clock().toUtc().toIso8601String();
    final examTags = result.examTags.isEmpty
        ? null
        : jsonEncode(result.examTags);
    final wordForms = result.wordForms.isEmpty
        ? null
        : jsonEncode(result.wordForms);
    final examples = _encodeCachedExamples(result.examples);
    await _db.batch((batch) {
      for (final key in keys) {
        batch.insert(
          _db.wordLookupCacheRows,
          db.WordLookupCacheRowsCompanion.insert(
            key: key,
            lemma: result.lemma,
            definition: result.definition,
            pronunciation: Value(result.pronunciation),
            pronunciationUk: Value(result.pronunciationUk),
            pronunciationUs: Value(result.pronunciationUs),
            partOfSpeech: Value(result.partOfSpeech),
            example: Value(result.example),
            exampleTranslation: Value(result.exampleTranslation),
            englishDefinition: Value(result.englishDefinition),
            examTags: Value(examTags),
            collinsStars: Value(result.collinsStars.clamp(0, 5)),
            isOxford3000: Value(result.isOxford3000),
            wordForms: Value(wordForms),
            examples: Value(examples),
            source: result.source.name,
            updatedAt: now,
          ),
          mode: InsertMode.insertOrReplace,
        );
      }
    });
  }

  Future<List<ReadingCustomFeed>> listCustomFeeds() async {
    final rows = await (_db.select(
      _db.readingCustomFeeds,
    )..orderBy([(table) => OrderingTerm.asc(table.title)])).get();
    return rows.map(_mapCustomFeed).toList(growable: false);
  }

  Future<void> upsertCustomFeed(ReadingCustomFeed feed) async {
    await _db
        .into(_db.readingCustomFeeds)
        .insertOnConflictUpdate(
          db.ReadingCustomFeedsCompanion.insert(
            id: feed.id,
            title: feed.title,
            feedUrl: feed.feedUrl,
            siteUrl: Value(feed.siteUrl),
            category: Value(feed.category.name),
            createdAt: feed.createdAt.toUtc().toIso8601String(),
            updatedAt: feed.updatedAt.toUtc().toIso8601String(),
          ),
        );
  }

  Future<void> deleteCustomFeed(String id) async {
    await (_db.delete(
      _db.readingCustomFeeds,
    )..where((table) => table.id.equals(id))).go();
  }

  Future<String?> getSetting(String key) async {
    final row = await (_db.select(
      _db.readingSettingsRows,
    )..where((table) => table.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> setSetting(String key, String value) async {
    await _db
        .into(_db.readingSettingsRows)
        .insertOnConflictUpdate(
          db.ReadingSettingsRowsCompanion.insert(
            key: key,
            value: value,
            updatedAt: DateTime.now().toUtc().toIso8601String(),
          ),
        );
  }

  Future<ReadingSettings> loadSettings() async {
    final rows = await _db.select(_db.readingSettingsRows).get();
    return ReadingSettings.fromValues({
      for (final row in rows) row.key: row.value,
    });
  }

  Future<void> saveSettings(ReadingSettings settings) async {
    final now = DateTime.now().toUtc().toIso8601String();
    await _db.transaction(() async {
      for (final entry in settings.toValues().entries) {
        await _db
            .into(_db.readingSettingsRows)
            .insertOnConflictUpdate(
              db.ReadingSettingsRowsCompanion.insert(
                key: entry.key,
                value: entry.value,
                updatedAt: now,
              ),
            );
      }
    });
  }

  String newId() => _uuid.v4();

  String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  List<String> _decodeTags(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .map((value) => value.toString().trim())
          .where((value) => value.isNotEmpty)
          .toList(growable: false);
    } on FormatException {
      return const [];
    }
  }

  ReadingCustomFeed _mapCustomFeed(dynamic row) => ReadingCustomFeed(
    id: row.id as String,
    title: row.title as String,
    feedUrl: row.feedUrl as String,
    siteUrl: row.siteUrl as String?,
    category: ArticleCategory.values.firstWhere(
      (category) => category.name == row.category,
      orElse: () => ArticleCategory.society,
    ),
    createdAt: DateTime.parse(row.createdAt as String),
    updatedAt: DateTime.parse(row.updatedAt as String),
  );

  ReadingDailyStats _mapDailyStats(dynamic row) => ReadingDailyStats(
    date: DateTime.parse(row.date as String),
    activeSeconds: row.activeSeconds as int,
    wordsRead: row.wordsRead as int,
    articlesCompleted: row.articlesCompleted as int,
    updatedAt: DateTime.parse(row.updatedAt as String),
  );

  ReadingArticle _mapArticle(dynamic row) => ReadingArticle(
    id: row.id as String,
    title: row.title as String,
    content: row.content as String,
    sourceType: ReadingSourceType.fromCode(row.sourceType as String),
    sourceName: row.sourceName as String?,
    author: row.author as String?,
    publishedAt: row.publishedAt == null
        ? null
        : DateTime.parse(row.publishedAt as String),
    summary: row.summary as String?,
    siteName: row.siteName as String?,
    wordCount: (row.wordCount as num?)?.toInt() ?? 0,
    difficulty: ArticleDifficultyLabel.fromCode(row.difficulty as String?),
    folder: row.folder as String?,
    tags: _decodeTags(row.tags as String?),
    createdAt: DateTime.parse(row.createdAt as String),
    updatedAt: DateTime.parse(row.updatedAt as String),
    deletedAt: row.deletedAt == null
        ? null
        : DateTime.parse(row.deletedAt as String),
  );

  ReadingArticle _mapArticleSummary(dynamic row) => ReadingArticle(
    id: row.read<String>('id')!,
    title: row.read<String>('title')!,
    content: '',
    sourceType: ReadingSourceType.fromCode(row.read<String>('sourceType')),
    sourceName: row.read<String?>('sourceName'),
    author: row.read<String?>('author'),
    publishedAt: row.read<String?>('publishedAt') == null
        ? null
        : DateTime.parse(row.read<String>('publishedAt')!),
    summary: row.read<String?>('summary'),
    siteName: row.read<String?>('siteName'),
    wordCount: row.read<int?>('wordCount') ?? 0,
    difficulty: ArticleDifficultyLabel.fromCode(
      row.read<String?>('difficulty'),
    ),
    folder: row.read<String?>('folder'),
    tags: _decodeTags(row.read<String?>('tags')),
    createdAt: DateTime.parse(row.read<String>('createdAt')!),
    updatedAt: DateTime.parse(row.read<String>('updatedAt')!),
    deletedAt: row.read<String?>('deletedAt') == null
        ? null
        : DateTime.parse(row.read<String>('deletedAt')!),
  );

  ReadingProgress? _progressFromSummaryRow(QueryRow row) {
    final paragraphIndex = row.readNullable<int>('progressParagraphIndex');
    if (paragraphIndex == null) return null;
    final completedAt = row.readNullable<String>('progressCompletedAt');
    return ReadingProgress(
      articleId: row.read<String>('id'),
      paragraphIndex: paragraphIndex,
      percent: row.read<double>('progressPercent'),
      updatedAt: DateTime.parse(row.read<String>('progressUpdatedAt')),
      completedAt: completedAt == null ? null : DateTime.parse(completedAt),
    );
  }

  ReadingProgress _mapProgress(dynamic row) => ReadingProgress(
    articleId: row.articleId as String,
    paragraphIndex: row.paragraphIndex as int,
    percent: (row.percent as num).toDouble(),
    updatedAt: DateTime.parse(row.updatedAt as String),
    completedAt: row.completedAt == null
        ? null
        : DateTime.parse(row.completedAt as String),
  );

  ReadingAnnotation _mapAnnotation(dynamic row) => ReadingAnnotation(
    id: row.id as String,
    articleId: row.articleId as String,
    paragraphIndex: row.paragraphIndex as int,
    kind: ReadingAnnotationKind.fromCode(row.kind as String),
    selectedText: row.selectedText as String?,
    note: row.note as String?,
    meaning: row.meaning as String?,
    startOffset: row.startOffset as int?,
    endOffset: row.endOffset as int?,
    createdAt: DateTime.parse(row.createdAt as String),
    updatedAt: DateTime.parse(row.updatedAt as String),
  );

  /// 在单个 SQLite 事务内按 LWW 增量合并远端同步数据。
  ///
  /// 与 [importAllData] 不同，本方法不会先清空 8 张表，也不会覆盖事务期间
  /// 的 `dailyStats`、`settings`、`customFeeds` 或未冲突的本地编辑。
  Future<({
    bool updated,
    int articleCount,
    int savedWordCount,
    Set<String> activeWordIds,
    Set<String> activeAnnotationIds,
  })> mergeSyncedRemote(
    Map<String, dynamic> normalizedRemote,
  ) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();

    DateTime parseUtc(Object? raw) {
      if (raw is String && raw.trim().isNotEmpty) {
        final dt = DateTime.tryParse(raw.trim());
        if (dt != null) return dt.toUtc();
      }
      return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    }

    bool isNewerOrEqual(Object? incoming, Object? existing) {
      return !parseUtc(incoming).isBefore(parseUtc(existing));
    }

    String? nullIfEmpty(Object? raw) {
      if (raw is! String) return null;
      final trimmed = raw.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    List<Map<String, dynamic>> asMapList(Object? raw) {
      if (raw is! List) return const [];
      return [
        for (final item in raw)
          if (item is Map) Map<String, dynamic>.from(item),
      ];
    }

    var updated = false;
    return _db.transaction(() async {
      // 1. Articles (LWW + preserve tombstone on timestamp tie)
      final localArticles = {
        for (final row in await _db.select(_db.readingArticles).get())
          row.id: row,
      };
      final knownArticleIds = localArticles.keys.toSet();
      for (final r in asMapList(normalizedRemote['articles'])) {
        final id = r['id'] as String?;
        if (id == null || id.isEmpty) continue;
        final existing = localArticles[id];
        final incUpdated = nullIfEmpty(r['updatedAt']) ?? nowIso;
        final incDeleted = nullIfEmpty(r['deletedAt']);
        if (existing != null) {
          if (!isNewerOrEqual(incUpdated, existing.updatedAt)) continue;
          if (parseUtc(incUpdated) == parseUtc(existing.updatedAt) &&
              existing.deletedAt != null &&
              incDeleted == null) {
            continue;
          }
        }
        final rawContent = (r['content'] as String?) ?? '';
        final content = rawContent.isNotEmpty ? rawContent : ' ';
        final title = (r['title'] as String?)?.isNotEmpty == true
            ? r['title'] as String
            : 'Untitled';
        final companion = db.ReadingArticlesCompanion.insert(
          id: id,
          title: title,
          content: content,
          sourceType: (r['sourceType'] as String?)?.isNotEmpty == true
              ? r['sourceType'] as String
              : 'paste',
          sourceName: Value(nullIfEmpty(r['sourceName'])),
          author: Value(nullIfEmpty(r['author'])),
          publishedAt: Value(nullIfEmpty(r['publishedAt'])),
          summary: Value(nullIfEmpty(r['summary'])),
          siteName: Value(nullIfEmpty(r['siteName'])),
          wordCount: Value((r['wordCount'] as num?)?.toInt() ?? 0),
          difficulty: Value(nullIfEmpty(r['difficulty'])),
          folder: Value(nullIfEmpty(r['folder'])),
          tags: Value(nullIfEmpty(r['tags'])),
          createdAt: nullIfEmpty(r['createdAt']) ?? nowIso,
          updatedAt: incUpdated,
          deletedAt: Value(incDeleted),
        );
        await _db.into(_db.readingArticles).insertOnConflictUpdate(companion);
        knownArticleIds.add(id);
        updated = true;
      }

      // 2. Progress (LWW + preserve earliest completedAt; skip orphan FKs)
      final localProgress = {
        for (final row in await _db.select(_db.readingProgressRows).get())
          row.articleId: row,
      };
      for (final r in asMapList(normalizedRemote['progress'])) {
        final articleId = r['articleId'] as String?;
        if (articleId == null ||
            articleId.isEmpty ||
            !knownArticleIds.contains(articleId)) {
          continue;
        }
        final existing = localProgress[articleId];
        final incUpdated = nullIfEmpty(r['updatedAt']) ?? nowIso;
        final incCompleted = nullIfEmpty(r['completedAt']);
        final incCompletedUpdated = nullIfEmpty(r['completedUpdatedAt']);
        if (existing == null) {
          await _db
              .into(_db.readingProgressRows)
              .insertOnConflictUpdate(
                db.ReadingProgressRowsCompanion.insert(
                  articleId: articleId,
                  paragraphIndex: Value(
                    (r['paragraphIndex'] as num?)?.toInt() ?? 0,
                  ),
                  percent: Value((r['percent'] as num?)?.toDouble() ?? 0.0),
                  updatedAt: incUpdated,
                  completedAt: Value(incCompleted),
                ),
              );
          updated = true;
        } else {
          final String? mergedCompleted;
          if (incCompletedUpdated != null) {
            final existingCompleted = existing.completedAt;
            if (existingCompleted != null &&
                parseUtc(existingCompleted).isAfter(
                  parseUtc(incCompletedUpdated),
                )) {
              mergedCompleted = existingCompleted;
            } else {
              mergedCompleted = incCompleted;
            }
          } else {
            mergedCompleted = existing.completedAt ?? incCompleted;
          }
          if (isNewerOrEqual(incUpdated, existing.updatedAt)) {
            await _db
                .into(_db.readingProgressRows)
                .insertOnConflictUpdate(
                  db.ReadingProgressRowsCompanion.insert(
                    articleId: articleId,
                    paragraphIndex: Value(
                      (r['paragraphIndex'] as num?)?.toInt() ?? 0,
                    ),
                    percent: Value((r['percent'] as num?)?.toDouble() ?? 0.0),
                    updatedAt: incUpdated,
                    completedAt: Value(mergedCompleted),
                  ),
                );
            updated = true;
          } else if (mergedCompleted != existing.completedAt) {
            await (_db.update(_db.readingProgressRows)
                  ..where((t) => t.articleId.equals(articleId)))
                .write(
                  db.ReadingProgressRowsCompanion(
                    completedAt: Value(mergedCompleted),
                  ),
                );
            updated = true;
          }
        }
      }

      // 3. Annotations (LWW + tombstone delete; skip orphan FKs)
      final localAnns = {
        for (final row in await _db.select(_db.readingAnnotations).get())
          row.id: row,
      };
      for (final r in asMapList(normalizedRemote['annotations'])) {
        final id = r['id'] as String?;
        if (id == null || id.isEmpty) continue;
        final existing = localAnns[id];
        final incTs = r['updatedAt'] ?? r['createdAt'];
        final incDeleted = nullIfEmpty(r['deletedAt']);
        if (incDeleted != null) {
          if (existing != null &&
              isNewerOrEqual(incTs, existing.updatedAt)) {
            await (_db.delete(_db.readingAnnotations)
                  ..where((t) => t.id.equals(id)))
                .go();
            localAnns.remove(id);
            updated = true;
          }
          continue;
        }
        final articleId = r['articleId'] as String?;
        if (articleId == null ||
            articleId.isEmpty ||
            !knownArticleIds.contains(articleId)) {
          continue;
        }
        if (existing == null || isNewerOrEqual(incTs, existing.updatedAt)) {
          await _db
              .into(_db.readingAnnotations)
              .insertOnConflictUpdate(
                db.ReadingAnnotationsCompanion.insert(
                  id: id,
                  articleId: articleId,
                  paragraphIndex: (r['paragraphIndex'] as num?)?.toInt() ?? 0,
                  kind: (r['kind'] as String?)?.isNotEmpty == true
                      ? r['kind'] as String
                      : 'highlight',
                  selectedText: Value(nullIfEmpty(r['selectedText'])),
                  note: Value(nullIfEmpty(r['note'])),
                  meaning: Value(nullIfEmpty(r['meaning'])),
                  color: Value(nullIfEmpty(r['color']) ?? 'yellow'),
                  startOffset: Value((r['startOffset'] as num?)?.toInt()),
                  endOffset: Value((r['endOffset'] as num?)?.toInt()),
                  createdAt: nullIfEmpty(r['createdAt']) ?? nowIso,
                  updatedAt: nullIfEmpty(r['updatedAt']) ?? nowIso,
                ),
              );
          updated = true;
        }
      }

      // 4. Saved Words (LWW + tombstone delete; detach missing articleId safely)
      final localWords = {
        for (final row in await _db.select(_db.readingSavedWords).get())
          row.id: row,
      };
      for (final r in asMapList(normalizedRemote['savedWords'])) {
        final id = r['id'] as String?;
        if (id == null || id.isEmpty) continue;
        final existing = localWords[id];
        final incTs = r['updatedAt'] ?? r['createdAt'];
        final existingTs = existing == null
            ? null
            : (nullIfEmpty(existing.updatedAt) ?? existing.createdAt);
        final incDeleted = nullIfEmpty(r['deletedAt']);
        if (incDeleted != null) {
          if (existing != null && isNewerOrEqual(incTs, existingTs)) {
            await (_db.delete(_db.readingSavedWords)
                  ..where((t) => t.id.equals(id)))
                .go();
            localWords.remove(id);
            updated = true;
          }
          continue;
        }
        if (existing == null || isNewerOrEqual(incTs, existingTs)) {
          final rawArticleId = nullIfEmpty(r['articleId']);
          final safeArticleId =
              (rawArticleId != null && knownArticleIds.contains(rawArticleId))
              ? rawArticleId
              : null;
          final incCreated = nullIfEmpty(r['createdAt']) ?? nowIso;
          final incUpdated = nullIfEmpty(r['updatedAt']) ?? incCreated;
          await _db
              .into(_db.readingSavedWords)
              .insertOnConflictUpdate(
                db.ReadingSavedWordsCompanion.insert(
                  id: id,
                  articleId: Value(safeArticleId),
                  sourceType: Value(nullIfEmpty(r['sourceType']) ?? 'reading'),
                  sourceId: Value(nullIfEmpty(r['sourceId']) ?? rawArticleId),
                  sourceTitle: Value(nullIfEmpty(r['sourceTitle'])),
                  wordId: Value(nullIfEmpty(r['wordId'])),
                  lemma: (r['lemma'] as String?)?.isNotEmpty == true
                      ? r['lemma'] as String
                      : 'word',
                  definition: (r['definition'] as String?) ?? '',
                  pronunciation: Value(nullIfEmpty(r['pronunciation'])),
                  contextMeaning: Value(nullIfEmpty(r['contextMeaning'])),
                  note: Value(nullIfEmpty(r['note'])),
                  sentence: (r['sentence'] as String?) ?? '',
                  sentenceTranslation: Value(
                    nullIfEmpty(r['sentenceTranslation']),
                  ),
                  paragraphIndex: (r['paragraphIndex'] as num?)?.toInt() ?? 0,
                  createdAt: incCreated,
                  updatedAt: Value(incUpdated),
                ),
              );
          updated = true;
        }
      }

      // 5. AI Cache (LWW by createdAt)
      final localAi = {
        for (final row in await _db.select(_db.readingAiCacheRows).get())
          row.key: row,
      };
      for (final r in asMapList(normalizedRemote['aiCache'])) {
        final key = r['key'] as String?;
        if (key == null || key.isEmpty) continue;
        final existing = localAi[key];
        final incCreated = nullIfEmpty(r['createdAt']) ?? nowIso;
        if (existing == null || isNewerOrEqual(incCreated, existing.createdAt)) {
          await _db
              .into(_db.readingAiCacheRows)
              .insertOnConflictUpdate(
                db.ReadingAiCacheRowsCompanion.insert(
                  key: key,
                  kind: (r['kind'] as String?) ?? '',
                  content: (r['content'] as String?) ?? '',
                  createdAt: incCreated,
                ),
              );
          updated = true;
        }
      }

      final finalArticles = await _db.select(_db.readingArticles).get();
      final finalWords = await _db.select(_db.readingSavedWords).get();
      final finalAnns = await _db.select(_db.readingAnnotations).get();
      return (
        updated: updated,
        articleCount: finalArticles.where((a) => a.deletedAt == null).length,
        savedWordCount: finalWords.length,
        activeWordIds: {for (final w in finalWords) w.id},
        activeAnnotationIds: {for (final a in finalAnns) a.id},
      );
    });
  }

  SavedWordContext _mapSavedWord(dynamic row) => SavedWordContext(
    id: row.id as String,
    articleId: row.articleId as String?,
    sourceType: SavedWordSourceType.fromCode(row.sourceType as String?),
    sourceId: row.sourceId as String?,
    sourceTitle: row.sourceTitle as String?,
    wordId: row.wordId as String?,
    lemma: row.lemma as String,
    definition: row.definition as String,
    pronunciation: row.pronunciation as String?,
    contextMeaning: row.contextMeaning as String?,
    note: row.note as String?,
    sentence: row.sentence as String,
    sentenceTranslation: row.sentenceTranslation as String?,
    paragraphIndex: row.paragraphIndex as int,
    createdAt: DateTime.parse(row.createdAt as String),
  );
}
