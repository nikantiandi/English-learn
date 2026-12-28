part of 'reading_repository.dart';

mixin _ReadingVocabularyMixin
    on _ReadingRepositoryBase, _ReadingArticlesMixin, _ReadingCacheAndFeedsMixin {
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
}
