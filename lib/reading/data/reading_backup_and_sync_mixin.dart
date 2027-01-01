part of 'reading_repository.dart';

mixin _ReadingBackupAndSyncMixin on _ReadingRepositoryBase {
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

    final remoteArticles = asMapList(normalizedRemote['articles']);
    final remoteProgress = asMapList(normalizedRemote['progress']);
    final remoteAnnotations = asMapList(normalizedRemote['annotations']);
    final remoteSavedWords = asMapList(normalizedRemote['savedWords']);
    final remoteAiCache = asMapList(normalizedRemote['aiCache']);

    Future<
      ({
        int articleCount,
        Set<String> activeWordIds,
        Set<String> activeAnnotationIds,
      })
    >
    queryActiveSummary() async {
      final countRow = await _db
          .customSelect(
            'SELECT COUNT(*) AS c FROM reading_articles WHERE deleted_at IS NULL',
          )
          .getSingle();
      final wordIdRows = await _db
          .customSelect('SELECT id FROM reading_saved_words')
          .get();
      final annIdRows = await _db
          .customSelect('SELECT id FROM reading_annotations')
          .get();
      return (
        articleCount: countRow.read<int>('c'),
        activeWordIds: {for (final r in wordIdRows) r.read<String>('id')},
        activeAnnotationIds: {for (final r in annIdRows) r.read<String>('id')},
      );
    }

    // 远端无任何变更时跳过全表扫描，只执行轻量主键与计数查询。
    if (remoteArticles.isEmpty &&
        remoteProgress.isEmpty &&
        remoteAnnotations.isEmpty &&
        remoteSavedWords.isEmpty &&
        remoteAiCache.isEmpty) {
      final summary = await queryActiveSummary();
      return (
        updated: false,
        articleCount: summary.articleCount,
        savedWordCount: summary.activeWordIds.length,
        activeWordIds: summary.activeWordIds,
        activeAnnotationIds: summary.activeAnnotationIds,
      );
    }

    var updated = false;
    return _db.transaction(() async {
      // 1. Articles (LWW + preserve tombstone on timestamp tie)
      final knownArticleIds = <String>{};
      if (remoteArticles.isNotEmpty) {
        final localArticleMeta = await _db
            .customSelect(
              'SELECT id, updated_at, deleted_at FROM reading_articles',
            )
            .get();
        final localArticles = {
          for (final row in localArticleMeta)
            row.read<String>('id'): (
              updatedAt: row.read<String>('updated_at'),
              deletedAt: row.readNullable<String>('deleted_at'),
            ),
        };
        knownArticleIds.addAll(localArticles.keys);
        for (final r in remoteArticles) {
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
      } else if (remoteProgress.isNotEmpty ||
          remoteAnnotations.isNotEmpty ||
          remoteSavedWords.isNotEmpty) {
        final idRows = await _db
            .customSelect('SELECT id FROM reading_articles')
            .get();
        knownArticleIds.addAll(idRows.map((r) => r.read<String>('id')));
      }

      // 2. Progress (LWW + preserve earliest completedAt; skip orphan FKs)
      if (remoteProgress.isNotEmpty) {
      final localProgress = {
        for (final row in await _db.select(_db.readingProgressRows).get())
          row.articleId: row,
      };
      for (final r in remoteProgress) {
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

      }

      // 3. Annotations (LWW + tombstone delete; skip orphan FKs)
      if (remoteAnnotations.isNotEmpty) {
      final localAnns = {
        for (final row in await _db.select(_db.readingAnnotations).get())
          row.id: row,
      };
      for (final r in remoteAnnotations) {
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

      }

      // 4. Saved Words (LWW + tombstone delete; detach missing articleId safely)
      if (remoteSavedWords.isNotEmpty) {
      final localWords = {
        for (final row in await _db.select(_db.readingSavedWords).get())
          row.id: row,
      };
      for (final r in remoteSavedWords) {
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

      }

      // 5. AI Cache (LWW by createdAt)
      if (remoteAiCache.isNotEmpty) {
      final localAi = {
        for (final row in await _db.select(_db.readingAiCacheRows).get())
          row.key: row,
      };
      for (final r in remoteAiCache) {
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

      }

      final summary = await queryActiveSummary();
      return (
        updated: updated,
        articleCount: summary.articleCount,
        savedWordCount: summary.activeWordIds.length,
        activeWordIds: summary.activeWordIds,
        activeAnnotationIds: summary.activeAnnotationIds,
      );
    });
  }
}
