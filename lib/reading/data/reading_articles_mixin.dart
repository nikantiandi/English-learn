part of 'reading_repository.dart';

mixin _ReadingArticlesMixin on _ReadingRepositoryBase {
  static final RegExp _ftsTokenPattern = RegExp(r"^[A-Za-z0-9][A-Za-z0-9'-]*$");

  /// 将适合 FTS5 的拉丁/数字检索词构造为安全的前缀 AND 查询；
  /// 对包含中文、特殊标点或过短单字符的输入返回 null，交由全正文 LIKE 兜底。
  static String? buildFts5MatchQuery(String rawQuery) {
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) return null;
    final parts = trimmed.split(RegExp(r'\s+')).where((part) => part.isNotEmpty);
    final tokens = <String>[];
    for (final part in parts) {
      if (part.length < 2 || !_ftsTokenPattern.hasMatch(part)) {
        return null;
      }
      final escaped = part.replaceAll('"', '""');
      tokens.add('"$escaped"*');
    }
    return tokens.isEmpty ? null : tokens.join(' ');
  }

  static String _escapeLikePattern(String value) {
    return value
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
  }

  /// 基于 SQLite FTS5 + 全正文 LIKE 兜底检索匹配的文章 ID 集合（覆盖标题、元数据与完整正文）。
  Future<Set<String>> searchArticleIds(
    String rawQuery, {
    bool deletedOnly = false,
  }) async {
    final query = rawQuery.trim();
    if (query.isEmpty) return const <String>{};
    final deletedClause = deletedOnly
        ? 'a.deleted_at IS NOT NULL'
        : 'a.deleted_at IS NULL';

    final ftsQuery = _db.isFts5Available ? buildFts5MatchQuery(query) : null;
    if (ftsQuery != null) {
      try {
        final ftsRows = await _db
            .customSelect(
              'SELECT a.id '
              'FROM reading_articles_fts f '
              'JOIN reading_articles a ON a.rowid = f.rowid '
              'WHERE reading_articles_fts MATCH ? AND $deletedClause',
              variables: [Variable<String>(ftsQuery)],
            )
            .get();
        if (ftsRows.isNotEmpty) {
          return {for (final row in ftsRows) row.read<String>('id')};
        }
      } catch (_) {
        // FTS5 语法或虚拟表异常时回退到全正文 LIKE 检索。
      }
    }

    final terms = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((term) => term.isNotEmpty)
        .toList(growable: false);
    if (terms.isEmpty) return const <String>{};
    const haystack =
        "LOWER(a.title || ' ' || COALESCE(a.author, '') || ' ' || "
        "COALESCE(a.site_name, '') || ' ' || COALESCE(a.folder, '') || ' ' || "
        "COALESCE(a.tags, '') || ' ' || COALESCE(a.summary, '') || ' ' || "
        'a.content)';
    final clauses = List<String>.filled(
      terms.length,
      "$haystack LIKE ? ESCAPE '\\'",
    ).join(' AND ');
    final likeRows = await _db
        .customSelect(
          'SELECT a.id FROM reading_articles a '
          'WHERE $deletedClause AND $clauses',
          variables: [
            for (final term in terms)
              Variable<String>('%${_escapeLikePattern(term)}%'),
          ],
        )
        .get();
    return {for (final row in likeRows) row.read<String>('id')};
  }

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
}
