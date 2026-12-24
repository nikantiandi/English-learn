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
      version: 1,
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
            deleted_at TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE reading_progress (
            article_id TEXT PRIMARY KEY,
            paragraph_index INTEGER NOT NULL DEFAULT 0,
            percent REAL NOT NULL DEFAULT 0.0,
            updated_at TEXT NOT NULL,
            completed_at TEXT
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
            deleted_at TEXT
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
            deleted_at TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE ai_cache (
            cache_key TEXT PRIMARY KEY,
            kind TEXT NOT NULL DEFAULT '',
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
            listened_seconds INTEGER NOT NULL DEFAULT 0,
            completed INTEGER NOT NULL DEFAULT 0,
            last_studied_at TEXT NOT NULL DEFAULT '',
            updated_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE sync_cursors (
            key TEXT PRIMARY KEY,
            value TEXT NOT NULL
          )
        ''');
      },
    );
    return MobileLocalStore(db, userId: userId);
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

  Map<String, Object?> _articleToRow(MobileReadingArticle a) => {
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
      };

  Future<List<MobileReadingArticle>> listArticles({String? query}) async {
    final rows = await db.query(
      'articles',
      where: 'deleted_at IS NULL',
      orderBy: 'updated_at DESC',
    );
    final list = rows.map(_rowToArticle).toList();
    final q = query?.trim().toLowerCase() ?? '';
    if (q.isEmpty) return list;
    return list
        .where(
          (a) =>
              a.title.toLowerCase().contains(q) ||
              a.content.toLowerCase().contains(q) ||
              a.sourceName.toLowerCase().contains(q) ||
              a.tags.toLowerCase().contains(q),
        )
        .toList();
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
      {'deleted_at': deletedAt, 'updated_at': deletedAt},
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
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> softDeleteAnnotation(String id, String deletedAt) async {
    await db.update(
      'annotations',
      {'deleted_at': deletedAt, 'updated_at': deletedAt},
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
    final rows = await db.query(
      'saved_words',
      where: 'deleted_at IS NULL',
      orderBy: 'created_at DESC',
    );
    var list = rows.map(_rowToSavedWord).toList();
    final src = sourceType?.trim().toLowerCase() ?? '';
    if (src.isNotEmpty && src != 'all') {
      list = list.where((w) => w.sourceType.toLowerCase() == src).toList();
    }
    final q = query?.trim().toLowerCase() ?? '';
    if (q.isNotEmpty) {
      list = list
          .where(
            (w) =>
                w.lemma.toLowerCase().contains(q) ||
                w.definition.toLowerCase().contains(q) ||
                w.contextMeaning.toLowerCase().contains(q) ||
                w.note.toLowerCase().contains(q) ||
                w.sentence.toLowerCase().contains(q),
          )
          .toList();
    }
    return list;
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
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> softDeleteSavedWord(String id, String deletedAt) async {
    await db.update(
      'saved_words',
      {'deleted_at': deletedAt, 'updated_at': deletedAt},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  // ------------------------------------------------------------------
  // AI Cache (read-only mirror from PC)
  // ------------------------------------------------------------------

  Future<List<MobileAiCacheEntry>> listAiCacheForArticle(
    String articleId,
  ) async {
    final rows = await db.query(
      'ai_cache',
      where: 'cache_key LIKE ?',
      whereArgs: ['%$articleId%'],
      orderBy: 'created_at DESC',
    );
    return rows
        .map(
          (r) => MobileAiCacheEntry(
            key: r['cache_key'] as String,
            kind: r['kind'] as String? ?? '',
            content: r['content'] as String? ?? '',
            createdAt: r['created_at'] as String? ?? '',
          ),
        )
        .toList();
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

  Future<void> upsertEpisodes(List<MobileListeningEpisode> episodes) async {
    await db.transaction((txn) async {
      final keepIds = episodes.map((e) => e.id).toSet();
      final existing = await txn.query('episodes', columns: ['id']);
      for (final row in existing) {
        final id = row['id'] as String;
        if (!keepIds.contains(id)) {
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
    return MobileEpisodeProgress(
      episodeId: r['episode_id'] as String,
      positionMs: (r['position_ms'] as num?)?.toInt() ?? 0,
      durationMs: (r['duration_ms'] as num?)?.toInt() ?? 0,
      activeSentenceIndex: (r['active_sentence_index'] as num?)?.toInt() ?? 0,
      totalSentences: (r['total_sentences'] as num?)?.toInt() ?? 0,
      maxReachedIndex: (r['max_reached_index'] as num?)?.toInt() ?? 0,
      starredIndices: stars,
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
        'listened_seconds': prog.listenedSeconds,
        'completed': prog.completed ? 1 : 0,
        'last_studied_at': prog.lastStudiedAt,
        'updated_at': prog.updatedAt,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  // ------------------------------------------------------------------
  // Sync Payload Export & LWW Remote Merge
  // ------------------------------------------------------------------

  Future<Map<String, dynamic>> exportDirtyReadingPayload(String? since) async {
    final articleRows = await db.query('articles');
    final progressRows = await db.query('reading_progress');
    final annRows = await db.query('annotations');
    final wordRows = await db.query('saved_words');

    // Always upload local state (including tombstones) regardless of phone clock
    // skew vs serverTime; server applies LWW idempotently and uses `since` to
    // filter returned remote changes.
    return {
      'since': since,
      'articles': [for (final r in articleRows) _rowToArticle(r).toJson()],
      'progress': [for (final r in progressRows) _rowToProgress(r).toJson()],
      'annotations': [for (final r in annRows) _rowToAnnotation(r).toJson()],
      'savedWords': [for (final r in wordRows) _rowToSavedWord(r).toJson()],
      'aiCache': const <Map<String, dynamic>>[],
    };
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
            _articleToRow(remote),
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
            final mergedCompleted = local.completedAt ?? remote.completedAt;
            if (_isNewerOrEqual(remote.updatedAt, local.updatedAt)) {
              await txn.insert(
                'reading_progress',
                {
                  'article_id': remote.articleId,
                  'paragraph_index': remote.paragraphIndex,
                  'percent': remote.percent,
                  'updated_at': remote.updatedAt,
                  'completed_at': mergedCompleted,
                },
                conflictAlgorithm: ConflictAlgorithm.replace,
              );
            } else if (mergedCompleted != local.completedAt) {
              await txn.update(
                'reading_progress',
                {'completed_at': mergedCompleted},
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
          await txn.insert(
            'ai_cache',
            {
              'cache_key': entry.key,
              'kind': entry.kind,
              'content': entry.content,
              'created_at': entry.createdAt,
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
    });
  }

  Future<Map<String, dynamic>> exportListeningProgressPayload(
    String? since,
  ) async {
    final rows = await db.query('episode_progress');
    return {
      'since': since,
      'progress': [
        for (final r in rows) _rowToEpisodeProgress(r).toJson(),
      ],
    };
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
              starredIndices: remoteWins
                  ? remote.starredIndices
                  : local.starredIndices,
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
                'listened_seconds': merged.listenedSeconds,
                'completed': merged.completed ? 1 : 0,
                'last_studied_at': merged.lastStudiedAt,
                'updated_at': merged.updatedAt,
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
                'listened_seconds': remote.listenedSeconds,
                'completed': remote.completed ? 1 : 0,
                'last_studied_at': remote.lastStudiedAt,
                'updated_at': remote.updatedAt,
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
    });
  }
}
