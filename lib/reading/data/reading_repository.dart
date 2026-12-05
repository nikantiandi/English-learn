import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../source_identity.dart';
import '../data/database.dart' as db;
import '../domain/article_difficulty.dart';
import '../domain/article_source.dart';
import '../domain/models.dart';
import '../domain/text_utils.dart';

class ReadingRepository {
  ReadingRepository(this._db);

  final db.ReadingDatabase _db;
  static const _uuid = Uuid();

  Future<List<ArticleListItem>> listArticles() =>
      _listArticles(includeContent: true);

  Future<List<ArticleListItem>> listArticleSummaries() =>
      _listArticles(includeContent: false);

  Future<List<ArticleListItem>> listDeletedArticles() =>
      _listArticles(includeContent: false, deletedOnly: true);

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
        .write(db.ReadingArticlesCompanion(deletedAt: Value(deletedAt)));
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
            color: Value(annotation.color),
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

  Future<List<({ArticleListItem article, SavedWordContext word})>>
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
    return [
      for (final row in rows)
        if (byId[row.articleId] case final article?)
          (article: article, word: _mapSavedWord(row)),
    ];
  }

  Future<SavedWordContext> upsertSavedWord(SavedWordContext word) {
    final normalizedLemma = normalizeReadingLemma(word.lemma);
    if (normalizedLemma.isEmpty) {
      throw ArgumentError('生词不能为空');
    }
    return _db.transaction(() async {
      final rows =
          await (_db.select(_db.readingSavedWords)
                ..where((table) => table.articleId.equals(word.articleId))
                ..orderBy([(table) => OrderingTerm.desc(table.createdAt)]))
              .get();
      final existing = rows
          .where((row) => normalizeReadingLemma(row.lemma) == normalizedLemma)
          .firstOrNull;
      final saved = SavedWordContext(
        id: existing?.id ?? word.id,
        articleId: word.articleId,
        lemma: normalizedLemma,
        definition: word.definition,
        pronunciation: word.pronunciation ?? existing?.pronunciation,
        contextMeaning: word.contextMeaning ?? existing?.contextMeaning,
        note: word.note ?? existing?.note,
        sentence: word.sentence,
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
              articleId: saved.articleId,
              wordId: const Value(null),
              lemma: saved.lemma,
              definition: saved.definition,
              pronunciation: Value(saved.pronunciation),
              contextMeaning: Value(saved.contextMeaning),
              note: Value(saved.note),
              sentence: saved.sentence,
              paragraphIndex: saved.paragraphIndex,
              createdAt: saved.createdAt.toUtc().toIso8601String(),
            ),
          );
      return saved;
    });
  }

  Future<void> updateSavedWordNote(String id, String? note) async {
    await (_db.update(_db.readingSavedWords)
          ..where((table) => table.id.equals(id)))
        .write(db.ReadingSavedWordsCompanion(note: Value(note)));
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
    final placeholders = List.filled(keys.length, '?').join(', ');
    final rows = await _db
        .customSelect(
          'SELECT key, content FROM reading_ai_cache WHERE key IN ($placeholders)',
          variables: [for (final key in keys) Variable<String>(key)],
        )
        .get();
    final contentByKey = {
      for (final row in rows)
        row.read<String>('key'): row.read<String>('content'),
    };
    final result = <String, String>{};
    for (final text in uniqueTexts) {
      final content = contentByKey['$kind|$text'];
      if (content != null) result[text] = content;
    }
    return result;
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
    color: row.color as String?,
    startOffset: row.startOffset as int?,
    endOffset: row.endOffset as int?,
    createdAt: DateTime.parse(row.createdAt as String),
    updatedAt: DateTime.parse(row.updatedAt as String),
  );

  SavedWordContext _mapSavedWord(dynamic row) => SavedWordContext(
    id: row.id as String,
    articleId: row.articleId as String,
    wordId: row.wordId as String?,
    lemma: row.lemma as String,
    definition: row.definition as String,
    pronunciation: row.pronunciation as String?,
    contextMeaning: row.contextMeaning as String?,
    note: row.note as String?,
    sentence: row.sentence as String,
    paragraphIndex: row.paragraphIndex as int,
    createdAt: DateTime.parse(row.createdAt as String),
  );
}
