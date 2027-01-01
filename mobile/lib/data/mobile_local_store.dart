import 'dart:convert';
import 'dart:math' as math;

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../models/models.dart';

DateTime _parseIsoUtc(String? raw) {
  if (raw == null || raw.trim().isEmpty) {
    return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
  }
  final parsed = DateTime.tryParse(raw.trim());
  return parsed?.toUtc() ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

bool _isNewerOrEqual(String? incoming, String? existing) {
  return !_parseIsoUtc(incoming).isBefore(_parseIsoUtc(existing));
}

String _sanitizeUserId(String userId) {
  final cleaned = userId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  return cleaned.isEmpty ? 'default' : cleaned;
}

class MobileLocalStore {
  MobileLocalStore(this.db, {required this.userId});

  final Database db;
  final String userId;

  static Future<MobileLocalStore> openForUser(
    String baseDir,
    String userId,
  ) async {
    final safeId = _sanitizeUserId(userId);
    final dbPath = p.join(baseDir, 'mobile_local_$safeId.db');
    final db = await openDatabase(
      dbPath,
      version: 6,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE articles (
            id TEXT PRIMARY KEY,
            title TEXT NOT NULL,
            content TEXT NOT NULL,
            source_type TEXT NOT NULL DEFAULT 'manual',
            source_name TEXT NOT NULL DEFAULT '',
            author TEXT NOT NULL DEFAULT '',
            published_at TEXT NOT NULL DEFAULT '',
            summary TEXT NOT NULL DEFAULT '',
            site_name TEXT NOT NULL DEFAULT '',
            word_count INTEGER NOT NULL DEFAULT 0,
            difficulty TEXT NOT NULL DEFAULT '',
            folder TEXT NOT NULL DEFAULT '',
            tags TEXT NOT NULL DEFAULT '',
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            deleted_at TEXT,
            sync_dirty INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await db.execute('''
          CREATE TABLE reading_progress (
            article_id TEXT PRIMARY KEY,
            paragraph_index INTEGER NOT NULL DEFAULT 0,
            percent REAL NOT NULL DEFAULT 0.0,
            updated_at TEXT NOT NULL,
            completed_at TEXT,
            completed_updated_at TEXT,
            sync_dirty INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await db.execute('''
          CREATE TABLE annotations (
            id TEXT PRIMARY KEY,
            article_id TEXT NOT NULL,
            paragraph_index INTEGER NOT NULL DEFAULT 0,
            kind TEXT NOT NULL DEFAULT 'highlight',
            selected_text TEXT NOT NULL DEFAULT '',
            note TEXT NOT NULL DEFAULT '',
            meaning TEXT NOT NULL DEFAULT '',
            color TEXT NOT NULL DEFAULT 'yellow',
            start_offset INTEGER NOT NULL DEFAULT 0,
            end_offset INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            deleted_at TEXT,
            sync_dirty INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await db.execute('''
          CREATE TABLE saved_words (
            id TEXT PRIMARY KEY,
            article_id TEXT NOT NULL DEFAULT '',
            source_type TEXT NOT NULL DEFAULT 'reading',
            source_id TEXT NOT NULL DEFAULT '',
            source_title TEXT NOT NULL DEFAULT '',
            word_id TEXT NOT NULL DEFAULT '',
            lemma TEXT NOT NULL,
            definition TEXT NOT NULL DEFAULT '',
            pronunciation TEXT NOT NULL DEFAULT '',
            context_meaning TEXT NOT NULL DEFAULT '',
            note TEXT NOT NULL DEFAULT '',
            sentence TEXT NOT NULL DEFAULT '',
            sentence_translation TEXT NOT NULL DEFAULT '',
            paragraph_index INTEGER NOT NULL DEFAULT 0,
            created_at TEXT NOT NULL,
            updated_at TEXT NOT NULL,
            deleted_at TEXT,
            sync_dirty INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await db.execute('''
          CREATE TABLE ai_cache (
            cache_key TEXT PRIMARY KEY,
            kind TEXT NOT NULL DEFAULT '',
            article_id TEXT NOT NULL DEFAULT '',
            content TEXT NOT NULL DEFAULT '',
            created_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE episodes (
            id TEXT PRIMARY KEY,
            series TEXT NOT NULL DEFAULT '未分类',
            title TEXT NOT NULL,
            duration REAL NOT NULL DEFAULT 0.0,
            sentence_count INTEGER NOT NULL DEFAULT 0,
            audio_file TEXT NOT NULL DEFAULT 'audio.mp3',
            audio_ext TEXT NOT NULL DEFAULT '.mp3',
            audio_size_bytes INTEGER NOT NULL DEFAULT 0,
            audio_sha256 TEXT NOT NULL DEFAULT '',
            is_demo INTEGER NOT NULL DEFAULT 0,
            pushed_at TEXT NOT NULL DEFAULT ''
          )
        ''');
        await db.execute('''
          CREATE TABLE episode_subtitles (
            episode_id TEXT PRIMARY KEY,
            subtitles_json TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE episode_progress (
            episode_id TEXT PRIMARY KEY,
            position_ms INTEGER NOT NULL DEFAULT 0,
            duration_ms INTEGER NOT NULL DEFAULT 0,
            active_sentence_index INTEGER NOT NULL DEFAULT 0,
            total_sentences INTEGER NOT NULL DEFAULT 0,
            max_reached_index INTEGER NOT NULL DEFAULT 0,
            starred_indices_json TEXT NOT NULL DEFAULT '[]',
            starred_changes_json TEXT NOT NULL DEFAULT '{}',
            listened_seconds INTEGER NOT NULL DEFAULT 0,
            completed INTEGER NOT NULL DEFAULT 0,
            last_studied_at TEXT NOT NULL DEFAULT '',
            updated_at TEXT NOT NULL,
            sync_dirty INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await db.execute('''
          CREATE TABLE sync_cursors (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');
        await _createVocabReviewTable(db);
        await _createIndexes(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          for (final table in const [
            'articles',
            'reading_progress',
            'annotations',
            'saved_words',
            'episode_progress',
          ]) {
            try {
              await db.execute(
                'ALTER TABLE $table ADD COLUMN sync_dirty INTEGER NOT NULL DEFAULT 1',
              );
            } catch (_) {}
          }
          await _createIndexes(db);
        }
        if (oldVersion < 3) {
          await _createVocabReviewTable(db);
        }
        if (oldVersion < 4) {
          await _createIndexes(db);
        }
        if (oldVersion < 5) {
          try {
            await db.execute(
              'ALTER TABLE reading_progress ADD COLUMN completed_updated_at TEXT',
            );
          } catch (_) {}
          try {
            await db.execute(
              "ALTER TABLE episode_progress ADD COLUMN starred_changes_json TEXT NOT NULL DEFAULT '{}'",
            );
          } catch (_) {}
          try {
            await db.execute(
              "ALTER TABLE vocab_review_state ADD COLUMN updated_at TEXT NOT NULL DEFAULT ''",
            );
          } catch (_) {}
          try {
            await db.execute(
              'ALTER TABLE vocab_review_state ADD COLUMN sync_dirty INTEGER NOT NULL DEFAULT 1',
            );
          } catch (_) {}
          await db.execute(
            "UPDATE vocab_review_state SET updated_at = last_reviewed_at WHERE updated_at = ''",
          );
        }
        if (oldVersion < 6) {
          try {
            await db.execute(
              "ALTER TABLE ai_cache ADD COLUMN article_id TEXT NOT NULL DEFAULT ''",
            );
          } catch (_) {}
          final rows = await db.query(
            'ai_cache',
            columns: ['cache_key', 'kind'],
          );
          final batch = db.batch();
          for (final r in rows) {
            final key = r['cache_key'] as String? ?? '';
            final rawKind = (r['kind'] as String? ?? '').trim();
            final sep = key.indexOf('|');
            final kind = rawKind.isNotEmpty
                ? rawKind
                : (sep > 0 ? key.substring(0, sep) : '');
            final artId = extractAiCacheArticleId(key, kind);
            if (kind != rawKind || artId.isNotEmpty) {
              batch.update(
                'ai_cache',
                {'kind': kind, 'article_id': artId},
                where: 'cache_key = ?',
                whereArgs: [key],
              );
            }
          }
          await batch.commit(noResult: true);
          await _createIndexes(db);
        }
      },
    );
    return MobileLocalStore(db, userId: userId);
  }

  static Future<void> _createVocabReviewTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS vocab_review_state (
        word_id TEXT PRIMARY KEY,
        repetitions INTEGER NOT NULL DEFAULT 0,
        interval_days INTEGER NOT NULL DEFAULT 0,
        ease_factor REAL NOT NULL DEFAULT 2.5,
        next_review_at TEXT NOT NULL,
        last_reviewed_at TEXT NOT NULL,
        review_count INTEGER NOT NULL DEFAULT 0,
        lapse_count INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL DEFAULT '',
        sync_dirty INTEGER NOT NULL DEFAULT 1
      )
    ''');
  }

  static Future<void> _createIndexes(Database db) async {
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_articles_active_updated '
      'ON articles(deleted_at, updated_at DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_annotations_article_active '
      'ON annotations(article_id, deleted_at, paragraph_index)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_saved_words_active_created '
      'ON saved_words(deleted_at, created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_saved_words_article '
      'ON saved_words(article_id, deleted_at)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ai_cache_kind '
      'ON ai_cache(kind, created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_ai_cache_article_id '
      'ON ai_cache(article_id, created_at DESC)',
    );
  }

  /// Extracts `articleId` from article-scoped AI cache keys such as
  /// `guide|<articleId>|<updatedAt>`, avoiding full-table `%id%` LIKE scans.
  static String extractAiCacheArticleId(String cacheKey, String kind) {
    final cleanKey = cacheKey.trim();
    if (cleanKey.isEmpty) return '';
    final sep = cleanKey.indexOf('|');
    if (sep <= 0) return '';
    final resolvedKind =
        kind.trim().isNotEmpty ? kind.trim() : cleanKey.substring(0, sep);
    if (resolvedKind == 'translate' ||
        resolvedKind == 'paragraph-study-v1' ||
        resolvedKind == 'analyze' ||
        resolvedKind == 'context-v2' ||
        resolvedKind.startsWith('organize')) {
      return '';
    }
    final rest = cleanKey.substring(sep + 1);
    final secondSep = rest.indexOf('|');
    final candidate =
        (secondSep >= 0 ? rest.substring(0, secondSep) : rest).trim();
    // Guard against accidentally indexing free-text sentences with spaces.
    if (candidate.isEmpty || candidate.contains(' ') || candidate.length > 128) {
      return '';
    }
    return candidate;
  }

  static String _escapeSqlLike(String raw) {
    return raw
        .replaceAll('\\', '\\\\')
        .replaceAll('%', '\\%')
        .replaceAll('_', '\\_');
  }

  Future<void> close() => db.close();

  // ------------------------------------------------------------------
  // Sync Cursors
  // ------------------------------------------------------------------

  Future<String?> getSyncCursor(String key) async {
    final rows = await db.query(
      'sync_cursors',
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> setSyncCursor(String key, String value) async {
    await db.insert(
      'sync_cursors',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ------------------------------------------------------------------
  // Articles
  // ------------------------------------------------------------------

  MobileReadingArticle _rowToArticle(Map<String, Object?> r) {
    return MobileReadingArticle(
      id: r['id'] as String,
      title: r['title'] as String,
      content: r['content'] as String,
      sourceType: r['source_type'] as String? ?? 'manual',
      sourceName: r['source_name'] as String? ?? '',
      author: r['author'] as String? ?? '',
      publishedAt: r['published_at'] as String? ?? '',
      summary: r['summary'] as String? ?? '',
      siteName: r['site_name'] as String? ?? '',
      wordCount: (r['word_count'] as num?)?.toInt() ?? 0,
      difficulty: r['difficulty'] as String? ?? '',
      folder: r['folder'] as String? ?? '',
      tags: r['tags'] as String? ?? '',
      createdAt: r['created_at'] as String,
      updatedAt: r['updated_at'] as String,
      deletedAt: r['deleted_at'] as String?,
    );
  }

  Map<String, Object?> _articleToRow(
    MobileReadingArticle a, {
    int syncDirty = 1,
  }) =>
      {
        'id': a.id,
        'title': a.title,
        'content': a.content,
        'source_type': a.sourceType,
        'source_name': a.sourceName,
        'author': a.author,
        'published_at': a.publishedAt,
        'summary': a.summary,
        'site_name': a.siteName,
        'word_count': a.wordCount,
        'difficulty': a.difficulty,
        'folder': a.folder,
        'tags': a.tags,
        'created_at': a.createdAt,
        'updated_at': a.updatedAt,
        'deleted_at': a.deletedAt,
        'sync_dirty': syncDirty,
      };

  Future<List<MobileReadingArticle>> listArticles({String? query}) async {
    final q = query?.trim().toLowerCase() ?? '';
    if (q.isEmpty) {
      final rows = await db.query(
        'articles',
        where: 'deleted_at IS NULL',
        orderBy: 'updated_at DESC',
      );
      return rows.map(_rowToArticle).toList();
    }
    final pattern = '%${_escapeSqlLike(q)}%';
    final rows = await db.query(
      'articles',
      where: "deleted_at IS NULL AND ("
          "LOWER(title) LIKE ? ESCAPE '\\' OR "
          "LOWER(content) LIKE ? ESCAPE '\\' OR "
          "LOWER(source_name) LIKE ? ESCAPE '\\' OR "
          "LOWER(tags) LIKE ? ESCAPE '\\'"
          ")",
      whereArgs: [pattern, pattern, pattern, pattern],
      orderBy: 'updated_at DESC',
    );
    return rows.map(_rowToArticle).toList();
  }

  Future<MobileReadingArticle?> getArticle(String id) async {
    final rows = await db.query(
      'articles',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _rowToArticle(rows.first);
  }

  Future<void> upsertArticle(MobileReadingArticle article) async {
    await db.insert(
      'articles',
      _articleToRow(article),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> softDeleteArticle(String id, String deletedAt) async {
    await db.update(
      'articles',
      {'deleted_at': deletedAt, 'updated_at': deletedAt, 'sync_dirty': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ------------------------------------------------------------------
  // Reading Progress
  // ------------------------------------------------------------------

  MobileReadingProgress _rowToProgress(Map<String, Object?> r) {
    return MobileReadingProgress(
      articleId: r['article_id'] as String,
      paragraphIndex: (r['paragraph_index'] as num?)?.toInt() ?? 0,
      percent: (r['percent'] as num?)?.toDouble() ?? 0.0,
      updatedAt: r['updated_at'] as String,
      completedAt: r['completed_at'] as String?,
      completedUpdatedAt: r['completed_updated_at'] as String?,
    );
  }

  Future<MobileReadingProgress?> getProgress(String articleId) async {
    final rows = await db.query(
      'reading_progress',
      where: 'article_id = ?',
      whereArgs: [articleId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _rowToProgress(rows.first);
  }

  Future<Map<String, MobileReadingProgress>> getAllProgressMap() async {
    final rows = await db.query('reading_progress');
    return {for (final r in rows) r['article_id'] as String: _rowToProgress(r)};
  }

  Future<void> upsertProgress(MobileReadingProgress prog) async {
    await db.insert(
      'reading_progress',
      {
        'article_id': prog.articleId,
        'paragraph_index': prog.paragraphIndex,
        'percent': prog.percent,
        'updated_at': prog.updatedAt,
        'completed_at': prog.completedAt,
        'completed_updated_at': prog.completedUpdatedAt,
        'sync_dirty': 1,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ------------------------------------------------------------------
  // Annotations
  // ------------------------------------------------------------------

  MobileReadingAnnotation _rowToAnnotation(Map<String, Object?> r) {
    return MobileReadingAnnotation(
      id: r['id'] as String,
      articleId: r['article_id'] as String,
      paragraphIndex: (r['paragraph_index'] as num?)?.toInt() ?? 0,
      kind: r['kind'] as String? ?? 'highlight',
      selectedText: r['selected_text'] as String? ?? '',
      note: r['note'] as String? ?? '',
      meaning: r['meaning'] as String? ?? '',
      color: r['color'] as String? ?? 'yellow',
      startOffset: (r['start_offset'] as num?)?.toInt() ?? 0,
      endOffset: (r['end_offset'] as num?)?.toInt() ?? 0,
      createdAt: r['created_at'] as String,
      updatedAt: r['updated_at'] as String,
      deletedAt: r['deleted_at'] as String?,
    );
  }

  Future<List<MobileReadingAnnotation>> listAnnotations(String articleId) async {
    final rows = await db.query(
      'annotations',
      where: 'article_id = ? AND deleted_at IS NULL',
      whereArgs: [articleId],
      orderBy: 'paragraph_index ASC, created_at ASC',
    );
    return rows.map(_rowToAnnotation).toList();
  }

  Future<Map<String, int>> getAnnotationCountsByArticle() async {
    final rows = await db.rawQuery(
      'SELECT article_id, COUNT(*) AS cnt FROM annotations '
      'WHERE deleted_at IS NULL GROUP BY article_id',
    );
    return {
      for (final r in rows)
        if (r['article_id'] is String)
          r['article_id'] as String: (r['cnt'] as num?)?.toInt() ?? 0,
    };
  }

  Future<void> upsertAnnotation(MobileReadingAnnotation ann) async {
    await db.insert(
      'annotations',
      {
        'id': ann.id,
        'article_id': ann.articleId,
        'paragraph_index': ann.paragraphIndex,
        'kind': ann.kind,
        'selected_text': ann.selectedText,
        'note': ann.note,
        'meaning': ann.meaning,
        'color': ann.color,
        'start_offset': ann.startOffset,
        'end_offset': ann.endOffset,
        'created_at': ann.createdAt,
        'updated_at': ann.updatedAt,
        'deleted_at': ann.deletedAt,
        'sync_dirty': 1,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> softDeleteAnnotation(String id, String deletedAt) async {
    await db.update(
      'annotations',
      {'deleted_at': deletedAt, 'updated_at': deletedAt, 'sync_dirty': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ------------------------------------------------------------------
  // Saved Words
  // ------------------------------------------------------------------

  MobileSavedWord _rowToSavedWord(Map<String, Object?> r) {
    return MobileSavedWord(
      id: r['id'] as String,
      articleId: r['article_id'] as String? ?? '',
      sourceType: r['source_type'] as String? ?? 'reading',
      sourceId: r['source_id'] as String? ?? '',
      sourceTitle: r['source_title'] as String? ?? '',
      wordId: r['word_id'] as String? ?? '',
      lemma: r['lemma'] as String,
      definition: r['definition'] as String? ?? '',
      pronunciation: r['pronunciation'] as String? ?? '',
      contextMeaning: r['context_meaning'] as String? ?? '',
      note: r['note'] as String? ?? '',
      sentence: r['sentence'] as String? ?? '',
      sentenceTranslation: r['sentence_translation'] as String? ?? '',
      paragraphIndex: (r['paragraph_index'] as num?)?.toInt() ?? 0,
      createdAt: r['created_at'] as String,
      updatedAt: r['updated_at'] as String,
      deletedAt: r['deleted_at'] as String?,
    );
  }

  Future<List<MobileSavedWord>> listSavedWords({
    String? sourceType,
    String? query,
  }) async {
    final clauses = <String>['deleted_at IS NULL'];
    final args = <Object?>[];
    final src = sourceType?.trim().toLowerCase() ?? '';
    if (src.isNotEmpty && src != 'all') {
      clauses.add('LOWER(source_type) = ?');
      args.add(src);
    }
    final q = query?.trim().toLowerCase() ?? '';
    if (q.isNotEmpty) {
      final pattern = '%${_escapeSqlLike(q)}%';
      clauses.add(
        "("
        "LOWER(lemma) LIKE ? ESCAPE '\\' OR "
        "LOWER(definition) LIKE ? ESCAPE '\\' OR "
        "LOWER(context_meaning) LIKE ? ESCAPE '\\' OR "
        "LOWER(note) LIKE ? ESCAPE '\\' OR "
        "LOWER(sentence) LIKE ? ESCAPE '\\'"
        ")",
      );
      args.addAll([pattern, pattern, pattern, pattern, pattern]);
    }
    final rows = await db.query(
      'saved_words',
      where: clauses.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'created_at DESC',
    );
    return rows.map(_rowToSavedWord).toList();
  }

  Future<void> upsertSavedWord(MobileSavedWord word) async {
    await db.insert(
      'saved_words',
      {
        'id': word.id,
        'article_id': word.articleId,
        'source_type': word.sourceType,
        'source_id': word.sourceId,
        'source_title': word.sourceTitle,
        'word_id': word.wordId,
        'lemma': word.lemma,
        'definition': word.definition,
        'pronunciation': word.pronunciation,
        'context_meaning': word.contextMeaning,
        'note': word.note,
        'sentence': word.sentence,
        'sentence_translation': word.sentenceTranslation,
        'paragraph_index': word.paragraphIndex,
        'created_at': word.createdAt,
        'updated_at': word.updatedAt,
        'deleted_at': word.deletedAt,
        'sync_dirty': 1,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> softDeleteSavedWord(String id, String deletedAt) async {
    await db.update(
      'saved_words',
      {'deleted_at': deletedAt, 'updated_at': deletedAt, 'sync_dirty': 1},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ------------------------------------------------------------------
  // Vocab SRS Review State (synced bidirectionally via /api/sync/reading)
  // ------------------------------------------------------------------

  MobileVocabReviewState _rowToVocabReviewState(Map<String, Object?> r) {
    final lastReviewed = r['last_reviewed_at'] as String? ?? '';
    final updatedRaw = (r['updated_at'] as String? ?? '').trim();
    return MobileVocabReviewState(
      wordId: r['word_id'] as String,
      repetitions: (r['repetitions'] as num?)?.toInt() ?? 0,
      intervalDays: (r['interval_days'] as num?)?.toInt() ?? 0,
      easeFactor: (r['ease_factor'] as num?)?.toDouble() ?? 2.5,
      nextReviewAt: r['next_review_at'] as String? ?? '',
      lastReviewedAt: lastReviewed,
      reviewCount: (r['review_count'] as num?)?.toInt() ?? 0,
      lapseCount: (r['lapse_count'] as num?)?.toInt() ?? 0,
      updatedAt: updatedRaw.isNotEmpty ? updatedRaw : lastReviewed,
    );
  }

  Future<Map<String, MobileVocabReviewState>> getAllVocabReviewStates() async {
    final rows = await db.query('vocab_review_state');
    return {
      for (final r in rows) r['word_id'] as String: _rowToVocabReviewState(r),
    };
  }

  Future<void> upsertVocabReviewState(
    MobileVocabReviewState state, {
    bool syncDirty = true,
  }) async {
    final updatedAt = state.updatedAt.isNotEmpty
        ? state.updatedAt
        : state.lastReviewedAt;
    await db.insert(
      'vocab_review_state',
      {
        'word_id': state.wordId,
        'repetitions': state.repetitions,
        'interval_days': state.intervalDays,
        'ease_factor': state.easeFactor,
        'next_review_at': state.nextReviewAt,
        'last_reviewed_at': state.lastReviewedAt,
        'review_count': state.reviewCount,
        'lapse_count': state.lapseCount,
        'updated_at': updatedAt,
        'sync_dirty': syncDirty ? 1 : 0,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ------------------------------------------------------------------
  // AI Cache (read-only mirror from PC)
  // ------------------------------------------------------------------

  MobileAiCacheEntry _rowToAiCacheEntry(Map<String, Object?> r) {
    final key = r['cache_key'] as String? ?? '';
    final rawKind = (r['kind'] as String? ?? '').trim();
    final sep = key.indexOf('|');
    final kind = rawKind.isNotEmpty
        ? rawKind
        : (sep > 0 ? key.substring(0, sep) : '');
    return MobileAiCacheEntry(
      key: key,
      kind: kind,
      content: r['content'] as String? ?? '',
      createdAt: r['created_at'] as String? ?? '',
    );
  }

  static String _normalizeForAiMatch(String raw) {
    return raw.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  }

  Future<List<MobileAiCacheEntry>> listAiCacheForArticle(
    String articleId, {
    List<String> paragraphs = const [],
  }) async {
    final byKey = <String, MobileAiCacheEntry>{};

    // 1. Direct articleId matches via indexed article_id column or primary-key prefix
    // (e.g. guide|<articleId>|<updatedAt>), avoiding leading-wildcard LIKE table scans.
    final directRows = await db.query(
      'ai_cache',
      where: "article_id = ? OR cache_key LIKE ? ESCAPE '\\'",
      whereArgs: [articleId, 'guide|${_escapeSqlLike(articleId)}|%'],
      orderBy: 'created_at DESC',
    );
    var hasLatestGuide = false;
    for (final r in directRows) {
      final entry = _rowToAiCacheEntry(r);
      if (entry.kind.startsWith('organize') ||
          entry.key.startsWith('organize')) {
        continue;
      }
      if (entry.kind == 'guide') {
        if (hasLatestGuide) continue;
        hasLatestGuide = true;
      }
      byKey[entry.key] = entry;
    }

    // 2. Paragraph-keyed desktop caches (translate|<para>, paragraph-study-v1|<para>)
    // and sentence-keyed caches (analyze|<sentence>, context-v2|<word>|<sentence>).
    final trimmedParas = <String>[
      for (final p in paragraphs)
        if (p.trim().isNotEmpty) p.trim(),
    ];
    final paraIndexByText = <String, int>{};
    final normalizedParas = <String>[];
    for (var i = 0; i < trimmedParas.length; i++) {
      paraIndexByText.putIfAbsent(trimmedParas[i], () => i);
      normalizedParas.add(_normalizeForAiMatch(trimmedParas[i]));
    }

    if (trimmedParas.isNotEmpty) {
      final lookupKeys = <String>[
        for (final p in paraIndexByText.keys) ...[
          'translate|$p',
          'paragraph-study-v1|$p',
        ],
      ];
      const chunkSize = 200;
      for (var start = 0; start < lookupKeys.length; start += chunkSize) {
        final end = math.min(start + chunkSize, lookupKeys.length);
        final batch = lookupKeys.sublist(start, end);
        final placeholders = List.filled(batch.length, '?').join(', ');
        final rows = await db.rawQuery(
          'SELECT cache_key, kind, content, created_at FROM ai_cache '
          'WHERE cache_key IN ($placeholders)',
          batch,
        );
        for (final r in rows) {
          final entry = _rowToAiCacheEntry(r);
          byKey[entry.key] = entry;
        }
      }

      // Precompute single joined body + token set for O(1) rejection of
      // sentences from other articles before exact substring check.
      final combinedParas = normalizedParas.join('\n');
      final articleTokens = <String>{
        for (final p in normalizedParas) ...p.split(' '),
      };

      // Match sentence-level analyze & context-v2 entries via idx_ai_cache_kind index.
      final sentRows = await db.query(
        'ai_cache',
        where: "kind IN ('analyze', 'context-v2')",
        orderBy: 'created_at DESC',
      );
      for (final r in sentRows) {
        final entry = _rowToAiCacheEntry(r);
        if (byKey.containsKey(entry.key)) continue;
        String sentence = '';
        if (entry.kind == 'analyze' || entry.key.startsWith('analyze|')) {
          final sep = entry.key.indexOf('|');
          if (sep >= 0 && sep + 1 < entry.key.length) {
            sentence = entry.key.substring(sep + 1);
          }
        } else if (entry.kind == 'context-v2' ||
            entry.key.startsWith('context-v2|')) {
          final firstSep = entry.key.indexOf('|');
          if (firstSep >= 0) {
            final secondSep = entry.key.indexOf('|', firstSep + 1);
            if (secondSep >= 0 && secondSep + 1 < entry.key.length) {
              sentence = entry.key.substring(secondSep + 1);
            }
          }
        }
        final normSent = _normalizeForAiMatch(sentence);
        if (normSent.length < 4) continue;
        // Interior whitespace-delimited tokens must exist verbatim in articleTokens
        // whenever normSent is a substring of any normalized paragraph.
        final tokens = normSent.split(' ');
        if (tokens.length >= 3) {
          var interiorMatch = true;
          final probeEnd = math.min(tokens.length - 1, 4);
          for (var i = 1; i < probeEnd; i++) {
            if (!articleTokens.contains(tokens[i])) {
              interiorMatch = false;
              break;
            }
          }
          if (!interiorMatch) continue;
        }
        if (combinedParas.contains(normSent)) {
          byKey[entry.key] = entry;
        }
      }
    }

    int kindRank(String kind) => switch (kind) {
          'guide' => 0,
          'paragraph-study-v1' => 1,
          'translate' => 1,
          'analyze' => 2,
          'context-v2' => 3,
          _ => 4,
        };

    int paraOrder(MobileAiCacheEntry entry) {
      final sep = entry.key.indexOf('|');
      if (sep < 0 || sep + 1 >= entry.key.length) return 999999;
      final rem = entry.key.substring(sep + 1).trim();
      return paraIndexByText[rem] ?? 999999;
    }

    final result = byKey.values.toList();
    result.sort((a, b) {
      final ra = kindRank(a.kind);
      final rb = kindRank(b.kind);
      if (ra != rb) return ra.compareTo(rb);
      if (ra == 1) {
        final pa = paraOrder(a);
        final pb = paraOrder(b);
        if (pa != pb) return pa.compareTo(pb);
        // Show paragraph study right beside translation for the same paragraph
        if (a.kind != b.kind) {
          return a.kind == 'paragraph-study-v1' ? -1 : 1;
        }
      }
      return b.createdAt.compareTo(a.createdAt);
    });
    return result;
  }

  // ------------------------------------------------------------------
  // Listening Episodes & Progress
  // ------------------------------------------------------------------

  Future<List<MobileListeningEpisode>> listEpisodes() async {
    final rows = await db.query(
      'episodes',
      orderBy: 'is_demo ASC, pushed_at DESC',
    );
    return rows
        .map(
          (r) => MobileListeningEpisode(
            id: r['id'] as String,
            series: r['series'] as String? ?? '未分类',
            title: r['title'] as String,
            duration: (r['duration'] as num?)?.toDouble() ?? 0.0,
            sentenceCount: (r['sentence_count'] as num?)?.toInt() ?? 0,
            audioFile: r['audio_file'] as String? ?? 'audio.mp3',
            audioExt: r['audio_ext'] as String? ?? '.mp3',
            audioSizeBytes: (r['audio_size_bytes'] as num?)?.toInt() ?? 0,
            audioSha256: r['audio_sha256'] as String? ?? '',
            isDemo: (r['is_demo'] as num?)?.toInt() == 1,
            pushedAt: r['pushed_at'] as String? ?? '',
          ),
        )
        .toList();
  }

  Future<List<String>> upsertEpisodes(
    List<MobileListeningEpisode> episodes,
  ) async {
    final removedIds = <String>[];
    await db.transaction((txn) async {
      final keepIds = episodes.map((e) => e.id).toSet();
      final existing = await txn.query('episodes', columns: ['id']);
      for (final row in existing) {
        final id = row['id'] as String;
        if (!keepIds.contains(id)) {
          removedIds.add(id);
          await txn.delete('episodes', where: 'id = ?', whereArgs: [id]);
          await txn.delete(
            'episode_subtitles',
            where: 'episode_id = ?',
            whereArgs: [id],
          );
        }
      }
      for (final ep in episodes) {
        await txn.insert(
          'episodes',
          {
            'id': ep.id,
            'series': ep.series,
            'title': ep.title,
            'duration': ep.duration,
            'sentence_count': ep.sentenceCount,
            'audio_file': ep.audioFile,
            'audio_ext': ep.audioExt,
            'audio_size_bytes': ep.audioSizeBytes,
            'audio_sha256': ep.audioSha256,
            'is_demo': ep.isDemo ? 1 : 0,
            'pushed_at': ep.pushedAt,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
    return removedIds;
  }

  Future<void> deleteEpisodeLocal(String episodeId) async {
    await db.delete('episodes', where: 'id = ?', whereArgs: [episodeId]);
    await db.delete(
      'episode_subtitles',
      where: 'episode_id = ?',
      whereArgs: [episodeId],
    );
  }

  Future<List<MobileSubtitleItem>> getEpisodeSubtitles(String episodeId) async {
    final rows = await db.query(
      'episode_subtitles',
      where: 'episode_id = ?',
      whereArgs: [episodeId],
      limit: 1,
    );
    if (rows.isEmpty) return const [];
    final raw = rows.first['subtitles_json'] as String? ?? '[]';
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map)
            MobileSubtitleItem.fromJson(Map<String, dynamic>.from(item)),
      ];
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveEpisodeSubtitles(
    String episodeId,
    List<MobileSubtitleItem> subtitles,
  ) async {
    await db.insert(
      'episode_subtitles',
      {
        'episode_id': episodeId,
        'subtitles_json': jsonEncode([for (final s in subtitles) s.toJson()]),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  MobileEpisodeProgress _rowToEpisodeProgress(Map<String, Object?> r) {
    final starsRaw = r['starred_indices_json'] as String? ?? '[]';
    final stars = <int>[];
    try {
      final decoded = jsonDecode(starsRaw);
      if (decoded is List) {
        for (final x in decoded) {
          if (x is num) stars.add(x.toInt());
        }
      }
    } catch (_) {}
    stars.sort();
    final changes = parseMobileStarredChanges(r['starred_changes_json']);
    return MobileEpisodeProgress(
      episodeId: r['episode_id'] as String,
      positionMs: (r['position_ms'] as num?)?.toInt() ?? 0,
      durationMs: (r['duration_ms'] as num?)?.toInt() ?? 0,
      activeSentenceIndex: (r['active_sentence_index'] as num?)?.toInt() ?? 0,
      totalSentences: (r['total_sentences'] as num?)?.toInt() ?? 0,
      maxReachedIndex: (r['max_reached_index'] as num?)?.toInt() ?? 0,
      starredIndices: stars,
      starredChanges: changes,
      listenedSeconds: (r['listened_seconds'] as num?)?.toInt() ?? 0,
      completed: (r['completed'] as num?)?.toInt() == 1,
      lastStudiedAt: r['last_studied_at'] as String? ?? '',
      updatedAt: r['updated_at'] as String,
    );
  }

  Future<MobileEpisodeProgress?> getEpisodeProgress(String episodeId) async {
    final rows = await db.query(
      'episode_progress',
      where: 'episode_id = ?',
      whereArgs: [episodeId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _rowToEpisodeProgress(rows.first);
  }

  Future<Map<String, MobileEpisodeProgress>> getAllEpisodeProgressMap() async {
    final rows = await db.query('episode_progress');
    return {
      for (final r in rows) r['episode_id'] as String: _rowToEpisodeProgress(r),
    };
  }

  Future<void> upsertEpisodeProgress(MobileEpisodeProgress prog) async {
    await db.insert(
      'episode_progress',
      {
        'episode_id': prog.episodeId,
        'position_ms': prog.positionMs,
        'duration_ms': prog.durationMs,
        'active_sentence_index': prog.activeSentenceIndex,
        'total_sentences': prog.totalSentences,
        'max_reached_index': prog.maxReachedIndex,
        'starred_indices_json': jsonEncode(prog.starredIndices),
        'starred_changes_json': jsonEncode({
          for (final entry in prog.starredChanges.entries)
            '${entry.key}': entry.value.toJson(),
        }),
        'listened_seconds': prog.listenedSeconds,
        'completed': prog.completed ? 1 : 0,
        'last_studied_at': prog.lastStudiedAt,
        'updated_at': prog.updatedAt,
        'sync_dirty': 1,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ------------------------------------------------------------------
  // Sync Payload Export & LWW Remote Merge
  // ------------------------------------------------------------------

  Future<int> countPendingDirtyItems() async {
    const tables = [
      'articles',
      'reading_progress',
      'annotations',
      'saved_words',
      'vocab_review_state',
      'episode_progress',
    ];
    var total = 0;
    for (final table in tables) {
      if (!db.isOpen) return total;
      final rows = await db.rawQuery(
        'SELECT COUNT(*) AS cnt FROM $table WHERE sync_dirty = 1',
      );
      if (rows.isNotEmpty) {
        total += (rows.first['cnt'] as num?)?.toInt() ?? 0;
      }
    }
    return total;
  }

  Future<Map<String, dynamic>> exportDirtyReadingPayload(
    String? since, {
    int? sinceSeq,
    bool includeAll = false,
  }) async {
    final whereClause = includeAll ? null : 'sync_dirty = 1';
    final articleRows = await db.query('articles', where: whereClause);
    final progressRows = await db.query('reading_progress', where: whereClause);
    final annRows = await db.query('annotations', where: whereClause);
    final wordRows = await db.query('saved_words', where: whereClause);
    final reviewRows = await db.query('vocab_review_state', where: whereClause);

    // Dirty flag tracks unacknowledged local edits (including tombstones),
    // remaining immune to phone-vs-server clock skew while avoiding full
    // re-upload of unchanged full-text articles on every sync.
    return {
      'since': since,
      'sinceSeq': ?sinceSeq,
      'articles': [for (final r in articleRows) _rowToArticle(r).toJson()],
      'progress': [for (final r in progressRows) _rowToProgress(r).toJson()],
      'annotations': [for (final r in annRows) _rowToAnnotation(r).toJson()],
      'savedWords': [for (final r in wordRows) _rowToSavedWord(r).toJson()],
      'aiCache': const <Map<String, dynamic>>[],
      'vocabReviews': [
        for (final r in reviewRows) _rowToVocabReviewState(r).toJson(),
      ],
    };
  }

  Future<void> markReadingPayloadSynced(
    Map<String, dynamic> sentPayload,
  ) async {
    await db.transaction((txn) async {
      final articles = sentPayload['articles'];
      if (articles is List) {
        for (final item in articles) {
          if (item is! Map) continue;
          final id = item['id'] as String?;
          final updatedAt = item['updatedAt'] as String?;
          if (id == null || updatedAt == null) continue;
          await txn.update(
            'articles',
            {'sync_dirty': 0},
            where: 'id = ? AND updated_at = ?',
            whereArgs: [id, updatedAt],
          );
        }
      }
      final progress = sentPayload['progress'];
      if (progress is List) {
        for (final item in progress) {
          if (item is! Map) continue;
          final id = item['articleId'] as String?;
          final updatedAt = item['updatedAt'] as String?;
          if (id == null || updatedAt == null) continue;
          await txn.update(
            'reading_progress',
            {'sync_dirty': 0},
            where: 'article_id = ? AND updated_at = ?',
            whereArgs: [id, updatedAt],
          );
        }
      }
      final annotations = sentPayload['annotations'];
      if (annotations is List) {
        for (final item in annotations) {
          if (item is! Map) continue;
          final id = item['id'] as String?;
          final updatedAt = item['updatedAt'] as String?;
          if (id == null || updatedAt == null) continue;
          await txn.update(
            'annotations',
            {'sync_dirty': 0},
            where: 'id = ? AND updated_at = ?',
            whereArgs: [id, updatedAt],
          );
        }
      }
      final savedWords = sentPayload['savedWords'];
      if (savedWords is List) {
        for (final item in savedWords) {
          if (item is! Map) continue;
          final id = item['id'] as String?;
          final updatedAt = item['updatedAt'] as String?;
          if (id == null || updatedAt == null) continue;
          await txn.update(
            'saved_words',
            {'sync_dirty': 0},
            where: 'id = ? AND updated_at = ?',
            whereArgs: [id, updatedAt],
          );
        }
      }
      final vocabReviews = sentPayload['vocabReviews'];
      if (vocabReviews is List) {
        for (final item in vocabReviews) {
          if (item is! Map) continue;
          final wordId = item['wordId'] as String?;
          final updatedAt =
              (item['updatedAt'] as String?) ??
              (item['lastReviewedAt'] as String?);
          if (wordId == null || updatedAt == null) continue;
          await txn.update(
            'vocab_review_state',
            {'sync_dirty': 0},
            where: 'word_id = ? AND updated_at = ?',
            whereArgs: [wordId, updatedAt],
          );
        }
      }
    });
  }

  Future<void> applyRemoteReadingSync(Map<String, dynamic> response) async {
    await db.transaction((txn) async {
      // Articles
      final rawArts = response['articles'];
      if (rawArts is List) {
        for (final item in rawArts) {
          if (item is! Map) continue;
          final remote = MobileReadingArticle.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (remote.id.isEmpty) continue;
          final existing = await txn.query(
            'articles',
            columns: ['updated_at', 'deleted_at'],
            where: 'id = ?',
            whereArgs: [remote.id],
            limit: 1,
          );
          if (existing.isNotEmpty) {
            final exUpd = existing.first['updated_at'] as String?;
            final exDel = existing.first['deleted_at'] as String?;
            if (!_isNewerOrEqual(remote.updatedAt, exUpd)) continue;
            if (_parseIsoUtc(remote.updatedAt) == _parseIsoUtc(exUpd) &&
                exDel != null &&
                remote.deletedAt == null) {
              continue;
            }
          }
          await txn.insert(
            'articles',
            _articleToRow(remote, syncDirty: 0),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      // Progress
      final rawProg = response['progress'];
      if (rawProg is List) {
        for (final item in rawProg) {
          if (item is! Map) continue;
          final remote = MobileReadingProgress.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (remote.articleId.isEmpty) continue;
          final existing = await txn.query(
            'reading_progress',
            where: 'article_id = ?',
            whereArgs: [remote.articleId],
            limit: 1,
          );
          if (existing.isNotEmpty) {
            final local = _rowToProgress(existing.first);
            final localHasExplicit =
                local.completedUpdatedAt != null &&
                local.completedUpdatedAt!.isNotEmpty;
            final remoteHasExplicit =
                remote.completedUpdatedAt != null &&
                remote.completedUpdatedAt!.isNotEmpty;

            String? mergedCompleted;
            String? mergedCompletedUpdatedAt;
            if (localHasExplicit && remoteHasExplicit) {
              if (_isNewerOrEqual(
                remote.completedUpdatedAt,
                local.completedUpdatedAt,
              )) {
                mergedCompleted = remote.completedAt;
                mergedCompletedUpdatedAt = remote.completedUpdatedAt;
              } else {
                mergedCompleted = local.completedAt;
                mergedCompletedUpdatedAt = local.completedUpdatedAt;
              }
            } else if (remoteHasExplicit) {
              if (local.completedAt != null &&
                  _parseIsoUtc(local.completedAt)
                      .isAfter(_parseIsoUtc(remote.completedUpdatedAt))) {
                mergedCompleted = local.completedAt;
                mergedCompletedUpdatedAt = local.completedAt;
              } else {
                mergedCompleted = remote.completedAt;
                mergedCompletedUpdatedAt = remote.completedUpdatedAt;
              }
            } else if (localHasExplicit) {
              if (remote.completedAt != null &&
                  _parseIsoUtc(remote.completedAt)
                      .isAfter(_parseIsoUtc(local.completedUpdatedAt))) {
                mergedCompleted = remote.completedAt;
                mergedCompletedUpdatedAt = remote.completedAt;
              } else {
                mergedCompleted = local.completedAt;
                mergedCompletedUpdatedAt = local.completedUpdatedAt;
              }
            } else {
              mergedCompleted = local.completedAt ?? remote.completedAt;
              mergedCompletedUpdatedAt = null;
            }

            if (_isNewerOrEqual(remote.updatedAt, local.updatedAt)) {
              final stillDirty =
                  (mergedCompleted != remote.completedAt ||
                          mergedCompletedUpdatedAt !=
                              remote.completedUpdatedAt)
                      ? 1
                      : 0;
              await txn.insert(
                'reading_progress',
                {
                  'article_id': remote.articleId,
                  'paragraph_index': remote.paragraphIndex,
                  'percent': remote.percent,
                  'updated_at': remote.updatedAt,
                  'completed_at': mergedCompleted,
                  'completed_updated_at': mergedCompletedUpdatedAt,
                  'sync_dirty': stillDirty,
                },
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            } else if (mergedCompleted != local.completedAt ||
                mergedCompletedUpdatedAt != local.completedUpdatedAt) {
              await txn.update(
                'reading_progress',
                {
                  'completed_at': mergedCompleted,
                  'completed_updated_at': mergedCompletedUpdatedAt,
                  'sync_dirty': 1,
                },
                where: 'article_id = ?',
                whereArgs: [remote.articleId],
              );
            }
          } else {
            await txn.insert(
              'reading_progress',
              {
                'article_id': remote.articleId,
                'paragraph_index': remote.paragraphIndex,
                'percent': remote.percent,
                'updated_at': remote.updatedAt,
                'completed_at': remote.completedAt,
                'completed_updated_at': remote.completedUpdatedAt,
                'sync_dirty': 0,
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
      }

      // Annotations
      final rawAnns = response['annotations'];
      if (rawAnns is List) {
        for (final item in rawAnns) {
          if (item is! Map) continue;
          final remote = MobileReadingAnnotation.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (remote.id.isEmpty) continue;
          final existing = await txn.query(
            'annotations',
            columns: ['updated_at', 'deleted_at'],
            where: 'id = ?',
            whereArgs: [remote.id],
            limit: 1,
          );
          if (existing.isNotEmpty) {
            final exUpd = existing.first['updated_at'] as String?;
            final exDel = existing.first['deleted_at'] as String?;
            if (!_isNewerOrEqual(remote.updatedAt, exUpd)) continue;
            if (_parseIsoUtc(remote.updatedAt) == _parseIsoUtc(exUpd) &&
                exDel != null &&
                remote.deletedAt == null) {
              continue;
            }
          }
          await txn.insert(
            'annotations',
            {
              'id': remote.id,
              'article_id': remote.articleId,
              'paragraph_index': remote.paragraphIndex,
              'kind': remote.kind,
              'selected_text': remote.selectedText,
              'note': remote.note,
              'meaning': remote.meaning,
              'color': remote.color,
              'start_offset': remote.startOffset,
              'end_offset': remote.endOffset,
              'created_at': remote.createdAt,
              'updated_at': remote.updatedAt,
              'deleted_at': remote.deletedAt,
              'sync_dirty': 0,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      // Saved words
      final rawWords = response['savedWords'];
      if (rawWords is List) {
        for (final item in rawWords) {
          if (item is! Map) continue;
          final remote = MobileSavedWord.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (remote.id.isEmpty) continue;
          final existing = await txn.query(
            'saved_words',
            columns: ['updated_at', 'deleted_at'],
            where: 'id = ?',
            whereArgs: [remote.id],
            limit: 1,
          );
          if (existing.isNotEmpty) {
            final exUpd = existing.first['updated_at'] as String?;
            final exDel = existing.first['deleted_at'] as String?;
            if (!_isNewerOrEqual(remote.updatedAt, exUpd)) continue;
            if (_parseIsoUtc(remote.updatedAt) == _parseIsoUtc(exUpd) &&
                exDel != null &&
                remote.deletedAt == null) {
              continue;
            }
          }
          await txn.insert(
            'saved_words',
            {
              'id': remote.id,
              'article_id': remote.articleId,
              'source_type': remote.sourceType,
              'source_id': remote.sourceId,
              'source_title': remote.sourceTitle,
              'word_id': remote.wordId,
              'lemma': remote.lemma,
              'definition': remote.definition,
              'pronunciation': remote.pronunciation,
              'context_meaning': remote.contextMeaning,
              'note': remote.note,
              'sentence': remote.sentence,
              'sentence_translation': remote.sentenceTranslation,
              'paragraph_index': remote.paragraphIndex,
              'created_at': remote.createdAt,
              'updated_at': remote.updatedAt,
              'deleted_at': remote.deletedAt,
              'sync_dirty': 0,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      // AI cache
      final rawAi = response['aiCache'];
      if (rawAi is List) {
        for (final item in rawAi) {
          if (item is! Map) continue;
          final entry = MobileAiCacheEntry.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (entry.key.isEmpty) continue;
          final sep = entry.key.indexOf('|');
          final resolvedKind = entry.kind.trim().isNotEmpty
              ? entry.kind.trim()
              : (sep > 0 ? entry.key.substring(0, sep) : '');
          await txn.insert(
            'ai_cache',
            {
              'cache_key': entry.key,
              'kind': resolvedKind,
              'article_id': extractAiCacheArticleId(entry.key, resolvedKind),
              'content': entry.content,
              'created_at': entry.createdAt,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      // Vocab SM-2 review states (LWW by updatedAt, tie-break by reviewCount)
      final rawReviews = response['vocabReviews'];
      if (rawReviews is List) {
        for (final item in rawReviews) {
          if (item is! Map) continue;
          final remote = MobileVocabReviewState.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (remote.wordId.isEmpty) continue;
          final existing = await txn.query(
            'vocab_review_state',
            where: 'word_id = ?',
            whereArgs: [remote.wordId],
            limit: 1,
          );
          if (existing.isNotEmpty) {
            final local = _rowToVocabReviewState(existing.first);
            final localTs = _parseIsoUtc(
              local.updatedAt.isNotEmpty
                  ? local.updatedAt
                  : local.lastReviewedAt,
            );
            final remoteTs = _parseIsoUtc(
              remote.updatedAt.isNotEmpty
                  ? remote.updatedAt
                  : remote.lastReviewedAt,
            );
            if (remoteTs.isBefore(localTs) ||
                (remoteTs == localTs &&
                    remote.reviewCount < local.reviewCount)) {
              continue;
            }
          }
          await txn.insert(
            'vocab_review_state',
            {
              'word_id': remote.wordId,
              'repetitions': remote.repetitions,
              'interval_days': remote.intervalDays,
              'ease_factor': remote.easeFactor,
              'next_review_at': remote.nextReviewAt,
              'last_reviewed_at': remote.lastReviewedAt,
              'review_count': remote.reviewCount,
              'lapse_count': remote.lapseCount,
              'updated_at': remote.updatedAt.isNotEmpty
                  ? remote.updatedAt
                  : remote.lastReviewedAt,
              'sync_dirty': 0,
            },
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }

      final serverTime = response['serverTime'] as String?;
      if (serverTime != null && serverTime.isNotEmpty) {
        await txn.insert(
          'sync_cursors',
          {'key': 'reading_since', 'value': serverTime},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      final serverSeq = (response['serverSeq'] as num?)?.toInt();
      if (serverSeq != null && serverSeq >= 0) {
        await txn.insert(
          'sync_cursors',
          {'key': 'reading_since_seq', 'value': serverSeq.toString()},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<Map<String, dynamic>> exportListeningProgressPayload(
    String? since, {
    int? sinceSeq,
    bool includeAll = false,
  }) async {
    final rows = await db.query(
      'episode_progress',
      where: includeAll ? null : 'sync_dirty = 1',
    );
    return {
      'since': since,
      'sinceSeq': ?sinceSeq,
      'progress': [
        for (final r in rows) _rowToEpisodeProgress(r).toJson(),
      ],
    };
  }

  Future<void> markListeningPayloadSynced(
    Map<String, dynamic> sentPayload,
  ) async {
    final progress = sentPayload['progress'];
    if (progress is! List || progress.isEmpty) return;
    await db.transaction((txn) async {
      for (final item in progress) {
        if (item is! Map) continue;
        final id = item['episodeId'] as String?;
        final updatedAt = item['updatedAt'] as String?;
        if (id == null || updatedAt == null) continue;
        await txn.update(
          'episode_progress',
          {'sync_dirty': 0},
          where: 'episode_id = ? AND updated_at = ?',
          whereArgs: [id, updatedAt],
        );
      }
    });
  }

  Future<void> applyRemoteListeningSync(Map<String, dynamic> response) async {
    await db.transaction((txn) async {
      final raw = response['progress'];
      if (raw is List) {
        for (final item in raw) {
          if (item is! Map) continue;
          final remote = MobileEpisodeProgress.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (remote.episodeId.isEmpty) continue;
          final existing = await txn.query(
            'episode_progress',
            where: 'episode_id = ?',
            whereArgs: [remote.episodeId],
            limit: 1,
          );
          if (existing.isNotEmpty) {
            final local = _rowToEpisodeProgress(existing.first);
            final remoteWins = _isNewerOrEqual(remote.updatedAt, local.updatedAt);
            final mergedStarState = mergeMobileStarredState(
              localStarred: local.starredIndices,
              localChanges: local.starredChanges,
              remoteStarred: remote.starredIndices,
              remoteChanges: remote.starredChanges,
            );
            final mergedStarred = mergedStarState.starredIndices;
            final mergedChanges = mergedStarState.starredChanges;
            final remoteStarredSet = remote.starredIndices.toSet();
            final starredDiffersFromRemote =
                mergedStarred.length != remoteStarredSet.length ||
                !mergedStarred.every(remoteStarredSet.contains) ||
                mergedChanges.length != remote.starredChanges.length;
            final merged = MobileEpisodeProgress(
              episodeId: remote.episodeId,
              positionMs: remoteWins ? remote.positionMs : local.positionMs,
              durationMs: math.max(local.durationMs, remote.durationMs),
              activeSentenceIndex: remoteWins
                  ? remote.activeSentenceIndex
                  : local.activeSentenceIndex,
              totalSentences: math.max(
                local.totalSentences,
                remote.totalSentences,
              ),
              maxReachedIndex: math.max(
                local.maxReachedIndex,
                remote.maxReachedIndex,
              ),
              starredIndices: mergedStarred,
              starredChanges: mergedChanges,
              listenedSeconds: math.max(
                local.listenedSeconds,
                remote.listenedSeconds,
              ),
              completed: local.completed || remote.completed,
              lastStudiedAt: remoteWins
                  ? remote.lastStudiedAt
                  : local.lastStudiedAt,
              updatedAt: remoteWins ? remote.updatedAt : local.updatedAt,
            );
            final differsFromRemote = !remoteWins ||
                merged.maxReachedIndex != remote.maxReachedIndex ||
                merged.listenedSeconds != remote.listenedSeconds ||
                merged.completed != remote.completed ||
                starredDiffersFromRemote;
            await txn.insert(
              'episode_progress',
              {
                'episode_id': merged.episodeId,
                'position_ms': merged.positionMs,
                'duration_ms': merged.durationMs,
                'active_sentence_index': merged.activeSentenceIndex,
                'total_sentences': merged.totalSentences,
                'max_reached_index': merged.maxReachedIndex,
                'starred_indices_json': jsonEncode(merged.starredIndices),
                'starred_changes_json': jsonEncode({
                  for (final entry in merged.starredChanges.entries)
                    '${entry.key}': entry.value.toJson(),
                }),
                'listened_seconds': merged.listenedSeconds,
                'completed': merged.completed ? 1 : 0,
                'last_studied_at': merged.lastStudiedAt,
                'updated_at': merged.updatedAt,
                'sync_dirty': differsFromRemote ? 1 : 0,
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          } else {
            await txn.insert(
              'episode_progress',
              {
                'episode_id': remote.episodeId,
                'position_ms': remote.positionMs,
                'duration_ms': remote.durationMs,
                'active_sentence_index': remote.activeSentenceIndex,
                'total_sentences': remote.totalSentences,
                'max_reached_index': remote.maxReachedIndex,
                'starred_indices_json': jsonEncode(remote.starredIndices),
                'starred_changes_json': jsonEncode({
                  for (final entry in remote.starredChanges.entries)
                    '${entry.key}': entry.value.toJson(),
                }),
                'listened_seconds': remote.listenedSeconds,
                'completed': remote.completed ? 1 : 0,
                'last_studied_at': remote.lastStudiedAt,
                'updated_at': remote.updatedAt,
                'sync_dirty': 0,
              },
              conflictAlgorithm: ConflictAlgorithm.replace,
            );
          }
        }
      }
      final serverTime = response['serverTime'] as String?;
      if (serverTime != null && serverTime.isNotEmpty) {
        await txn.insert(
          'sync_cursors',
          {'key': 'listening_since', 'value': serverTime},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
      final serverSeq = (response['serverSeq'] as num?)?.toInt();
      if (serverSeq != null && serverSeq >= 0) {
        await txn.insert(
          'sync_cursors',
          {'key': 'listening_since_seq', 'value': serverSeq.toString()},
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }
}
