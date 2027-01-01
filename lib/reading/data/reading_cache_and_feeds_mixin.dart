part of 'reading_repository.dart';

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

mixin _ReadingCacheAndFeedsMixin on _ReadingRepositoryBase {
  static const int maxAiCacheEntries = 3000;
  static const int maxWordLookupCacheEntries = 2000;
  static const int _pruneIntervalWrites = 20;

  int _aiCacheWriteCount = 0;
  int _wordLookupCacheWriteCount = 0;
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
    _aiCacheWriteCount++;
    if (_aiCacheWriteCount >= _pruneIntervalWrites) {
      _aiCacheWriteCount = 0;
      await pruneAiCache();
    }
  }

  /// 限制 AI 缓存条目上限，按时间清理最旧记录，避免 SQLite 体积无限增长。
  Future<void> pruneAiCache({int maxEntries = maxAiCacheEntries}) async {
    await _db.customStatement(
      'DELETE FROM reading_ai_cache WHERE key IN ('
      'SELECT key FROM reading_ai_cache '
      'ORDER BY created_at DESC LIMIT -1 OFFSET ?'
      ')',
      [maxEntries],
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
    _wordLookupCacheWriteCount++;
    if (_wordLookupCacheWriteCount >= _pruneIntervalWrites) {
      _wordLookupCacheWriteCount = 0;
      await pruneWordLookupCache();
    }
  }

  /// 清理过期在线查词缓存并按更新时间裁剪至条目上限。
  Future<void> pruneWordLookupCache({
    int maxEntries = maxWordLookupCacheEntries,
  }) async {
    final cutoff = _clock()
        .toUtc()
        .subtract(wordLookupCacheTtl)
        .toIso8601String();
    await _db.customStatement(
      'DELETE FROM word_lookup_cache WHERE updated_at < ?',
      [cutoff],
    );
    await _db.customStatement(
      'DELETE FROM word_lookup_cache WHERE key IN ('
      'SELECT key FROM word_lookup_cache '
      'ORDER BY updated_at DESC LIMIT -1 OFFSET ?'
      ')',
      [maxEntries],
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
}
