import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models.dart';
import '../reading/data/reading_backup.dart';
import '../reading/domain/vocab_review.dart';
import 'app_paths.dart';
import 'atomic_file_writer.dart';
import 'cloud_sync_service.dart';
import 'cloud_sync_store.dart';
import 'listening_progress_service.dart';

class AccountSwitchConfirmationRequired implements Exception {
  const AccountSwitchConfirmationRequired({
    required this.previousBoundUserId,
    required this.currentUserId,
    required this.currentUsername,
  });

  final String previousBoundUserId;
  final String currentUserId;
  final String currentUsername;

  @override
  String toString() =>
      '当前本机数据此前绑定了另一个云端账号，切换到 @$currentUsername 同步前请先确认是否合并。';
}

class DesktopSyncResult {
  const DesktopSyncResult({
    required this.articleCount,
    required this.savedWordCount,
    required this.syncedEpisodes,
    required this.syncedAt,
    this.readingUpdated = false,
  });

  final int articleCount;
  final int savedWordCount;
  final int syncedEpisodes;
  final DateTime syncedAt;
  final bool readingUpdated;
}

class _TombstoneTracker {
  _TombstoneTracker(this.filePath);

  final String filePath;

  Future<({Set<String> wordIds, Set<String> annIds})> load() async {
    final file = File(filePath);
    if (!await file.exists()) {
      return (wordIds: <String>{}, annIds: <String>{});
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return (wordIds: <String>{}, annIds: <String>{});
      final words = <String>{
        for (final x in (decoded['wordIds'] as List?) ?? const [])
          if (x is String && x.isNotEmpty) x,
      };
      final anns = <String>{
        for (final x in (decoded['annIds'] as List?) ?? const [])
          if (x is String && x.isNotEmpty) x,
      };
      return (wordIds: words, annIds: anns);
    } catch (_) {
      return (wordIds: <String>{}, annIds: <String>{});
    }
  }

  Future<void> save({
    required Set<String> wordIds,
    required Set<String> annIds,
  }) async {
    final file = File(filePath);
    await file.parent.create(recursive: true);
    final temp = File(
      '$filePath.tmp-$pid-${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      await temp.writeAsString(
        jsonEncode({
          'wordIds': wordIds.toList()..sort(),
          'annIds': annIds.toList()..sort(),
        }),
        encoding: utf8,
        flush: true,
      );
      await atomicReplaceFile(temp.path, file.path);
    } finally {
      if (await temp.exists()) {
        try {
          await temp.delete();
        } catch (_) {}
      }
    }
  }

  Future<void> clear() async {
    final file = File(filePath);
    if (await file.exists()) {
      await file.delete();
    }
  }
}

DateTime _parseIsoUtc(Object? raw) {
  if (raw is String && raw.trim().isNotEmpty) {
    final dt = DateTime.tryParse(raw.trim());
    if (dt != null) return dt.toUtc();
  }
  return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

bool _isNewerOrEqual(Object? incoming, Object? existing) {
  return !_parseIsoUtc(incoming).isBefore(_parseIsoUtc(existing));
}

String? _nullIfEmpty(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

String _encodeTagsForDesktop(Object? raw) {
  if (raw == null) return '';
  if (raw is List) {
    return jsonEncode([for (final x in raw) x.toString()]);
  }
  if (raw is String) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('[')) return trimmed;
    final parts = trimmed
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return parts.isEmpty ? '' : jsonEncode(parts);
  }
  return '';
}

String _safeTombstoneUserId(String userId) {
  final cleaned = userId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  return cleaned.isEmpty ? 'default' : cleaned;
}

String _mapSourceTypeForDesktop(Object? raw) {
  final s = (raw is String ? raw.trim().toLowerCase() : '');
  return switch (s) {
    '' || 'manual' || 'paste' => 'paste',
    'url' || 'web' => 'web',
    'sample' => 'paste',
    'txt' || 'markdown' || 'epub' || 'pdf' || 'transcript' || 'practice' => s,
    _ => 'paste',
  };
}

class DesktopSyncCoordinator {
  DesktopSyncCoordinator({
    required this.store,
    required this.service,
    this.baseDir,
  });

  final CloudSyncStore store;
  final CloudSyncService service;
  final String? baseDir;

  _TombstoneTracker _tombstonesFor(String userId) => _TombstoneTracker(
        p.join(
          AppPaths.resolveDataDirectory(override: baseDir),
          'cloud_sync_tombstones_${_safeTombstoneUserId(userId)}.json',
        ),
      );

  Future<DesktopSyncResult> syncNow({
    bool allowAccountRebind = false,
    bool emitLocalTombstones = true,
    bool Function()? isStillCurrent,
    Future<String> Function()? exportReading,
    Future<void> Function(String raw)? importReading,
    Future<({
      bool updated,
      int articleCount,
      int savedWordCount,
      Set<String> activeWordIds,
      Set<String> activeAnnotationIds,
    })> Function(Map<String, dynamic> normalizedRemote)? applyRemoteReading,
    Future<Map<String, VocabReviewState>> Function()? loadVocabReviews,
    Future<bool> Function(List<Map<String, dynamic>> remoteReviews)?
        mergeRemoteVocabReviews,
    List<Episode> localEpisodes = const [],
    ListeningProgressData? localListening,
    EpisodeProgress? Function(String dirPath)? getLatestListeningProgress,
    Future<void> Function(String dirPath, EpisodeProgress progress)?
        onUpdateListeningProgress,
  }) async {
    bool stillActive() => isStillCurrent?.call() ?? true;

    final settings = await store.load();
    final token = await store.readToken();
    if (!settings.isConfigured || token == null || token.isEmpty) {
      throw const CloudSyncException('请先登录云端账号后再同步。');
    }
    final currentUserId = settings.userId ?? '';
    if (currentUserId.isNotEmpty &&
        settings.boundUserId != null &&
        settings.boundUserId!.isNotEmpty &&
        settings.boundUserId != currentUserId &&
        !allowAccountRebind) {
      throw AccountSwitchConfirmationRequired(
        previousBoundUserId: settings.boundUserId!,
        currentUserId: currentUserId,
        currentUsername: settings.username ?? currentUserId,
      );
    }

    final nowUtc = DateTime.now().toUtc();
    final nowIso = nowUtc.toIso8601String();
    final tombstones = _tombstonesFor(currentUserId);
    final canUseSinceSeq =
        emitLocalTombstones &&
        currentUserId.isNotEmpty &&
        settings.boundUserId == currentUserId;
    final outgoingReadingSinceSeq =
        canUseSinceSeq ? settings.readingSinceSeq : null;
    final outgoingListeningSinceSeq =
        canUseSinceSeq ? settings.listeningSinceSeq : null;
    int? nextReadingSinceSeq;
    int? nextListeningSinceSeq;
    var articleCount = 0;
    var savedWordCount = 0;
    var readingUpdated = false;

    // 1. Bidirectional Reading Sync
    if (exportReading != null &&
        (applyRemoteReading != null || importReading != null)) {
      final rawLocal = await exportReading();
      final doc = ReadingBackupDocument.fromRaw(rawLocal);
      final localArticles = doc.rows('articles');
      final localProgress = doc.rows('progress');
      final localAnnotations = doc.rows('annotations');
      final localSavedWords = doc.rows('savedWords');

      final prevIds = emitLocalTombstones
          ? await tombstones.load()
          : (wordIds: <String>{}, annIds: <String>{});

      final currentWordIds = {
        for (final w in localSavedWords)
          if (w['id'] is String) w['id'] as String,
      };
      final currentAnnIds = {
        for (final a in localAnnotations)
          if (a['id'] is String) a['id'] as String,
      };

      final outgoingWords = <Map<String, dynamic>>[
        for (final w in localSavedWords)
          {
            ...w,
            'updatedAt': w['updatedAt'] ?? w['createdAt'] ?? nowIso,
            'deletedAt': null,
          },
      ];
      for (final deletedId in prevIds.wordIds.difference(currentWordIds)) {
        outgoingWords.add({
          'id': deletedId,
          'lemma': '',
          'createdAt': nowIso,
          'updatedAt': nowIso,
          'deletedAt': nowIso,
        });
      }

      final outgoingAnns = <Map<String, dynamic>>[
        for (final a in localAnnotations)
          {
            ...a,
            'updatedAt': a['updatedAt'] ?? a['createdAt'] ?? nowIso,
            'deletedAt': null,
          },
      ];
      for (final deletedId in prevIds.annIds.difference(currentAnnIds)) {
        outgoingAnns.add({
          'id': deletedId,
          'articleId': '',
          'createdAt': nowIso,
          'updatedAt': nowIso,
          'deletedAt': nowIso,
        });
      }

      final localVocabReviews = loadVocabReviews != null
          ? await loadVocabReviews()
          : const <String, VocabReviewState>{};
      final outgoingVocabReviews = <Map<String, dynamic>>[
        for (final entry in localVocabReviews.values) entry.toJson(),
      ];

      final remote = await service.syncReading(
        serverUrl: settings.serverUrl,
        token: token,
        payload: {
          'since': null,
          'sinceSeq': ?outgoingReadingSinceSeq,
          'articles': localArticles,
          'progress': localProgress,
          'annotations': outgoingAnns,
          'savedWords': outgoingWords,
          'aiCache': doc.rows('aiCache'),
          if (outgoingVocabReviews.isNotEmpty)
            'vocabReviews': outgoingVocabReviews,
        },
      );
      nextReadingSinceSeq = (remote['serverSeq'] as num?)?.toInt();

      // Abort before mutating local state if user logged out / switched account mid-flight.
      if (!stillActive()) {
        return DesktopSyncResult(
          articleCount: 0,
          savedWordCount: 0,
          syncedEpisodes: 0,
          syncedAt: nowUtc,
          readingUpdated: false,
        );
      }

      final remoteArticles = _asMapList(remote['articles']);
      final remoteProgress = _asMapList(remote['progress']);
      final remoteAnnotations = _asMapList(remote['annotations']);
      final remoteSavedWords = _asMapList(remote['savedWords']);
      final remoteAiCache = _asMapList(remote['aiCache']);
      final remoteVocabReviews = _asMapList(remote['vocabReviews']);
      if (mergeRemoteVocabReviews != null && remoteVocabReviews.isNotEmpty) {
        final reviewsUpdated = await mergeRemoteVocabReviews(
          remoteVocabReviews,
        );
        if (reviewsUpdated) readingUpdated = true;
      }

      final remoteDeletedWordIds = {
        for (final w in remoteSavedWords)
          if (w['id'] is String && _nullIfEmpty(w['deletedAt']) != null)
            w['id'] as String,
      };
      final remoteDeletedAnnIds = {
        for (final a in remoteAnnotations)
          if (a['id'] is String && _nullIfEmpty(a['deletedAt']) != null)
            a['id'] as String,
      };

      if (applyRemoteReading != null) {
        final normalizedRemote = <String, dynamic>{
          'articles': [
            for (final r in remoteArticles) _normalizeRemoteArticle(r, nowIso),
          ],
          'progress': remoteProgress,
          'annotations': remoteAnnotations,
          'savedWords': remoteSavedWords,
          'aiCache': remoteAiCache,
        };
        final mergeRes = await applyRemoteReading(normalizedRemote);
        if (mergeRes.updated) readingUpdated = true;
        articleCount = mergeRes.articleCount;
        savedWordCount = mergeRes.savedWordCount;

        if (stillActive()) {
          // Retain pre-flight IDs (excluding remote tombstones) so mid-flight
          // local deletions still emit tombstones on the next sync.
          await tombstones.save(
            wordIds: {
              ...mergeRes.activeWordIds,
              ...currentWordIds.difference(remoteDeletedWordIds),
            },
            annIds: {
              ...mergeRes.activeAnnotationIds,
              ...currentAnnIds.difference(remoteDeletedAnnIds),
            },
          );
        }
      } else {
        // Re-read the latest local snapshot right before merging so in-flight
        // local edits during the HTTP request are preserved instead of wiped.
        final latestRaw = await exportReading();
        if (!stillActive()) {
          return DesktopSyncResult(
            articleCount: 0,
            savedWordCount: 0,
            syncedEpisodes: 0,
            syncedAt: nowUtc,
            readingUpdated: false,
          );
        }
        final latestDoc = ReadingBackupDocument.fromRaw(latestRaw);
        final latestArticles = latestDoc.rows('articles');
        final latestProgress = latestDoc.rows('progress');
        final latestAnnotations = latestDoc.rows('annotations');
        final latestSavedWords = latestDoc.rows('savedWords');
        final latestAiCache = latestDoc.rows('aiCache');

        final mergedArticles = _mergeArticles(
          latestArticles,
          remoteArticles,
          nowIso,
        );
        final mergedProgress = _mergeProgress(
          latestProgress,
          remoteProgress,
          nowIso,
        );
        final mergedAnnotations = _mergeAnnotations(
          latestAnnotations,
          remoteAnnotations,
          nowIso,
        );
        final mergedWords = _mergeSavedWords(
          latestSavedWords,
          remoteSavedWords,
          nowIso,
        );
        final mergedAiCache = _mergeAiCache(
          latestAiCache,
          remoteAiCache,
          nowIso,
        );

        final localReadingChanged =
            !_sameRows(latestArticles, mergedArticles, 'id') ||
            !_sameRows(latestProgress, mergedProgress, 'articleId') ||
            !_sameRows(latestAnnotations, mergedAnnotations, 'id') ||
            !_sameRows(latestSavedWords, mergedWords, 'id') ||
            !_sameRows(latestAiCache, mergedAiCache, 'key');
        if (localReadingChanged) readingUpdated = true;

        if (localReadingChanged) {
          final mergedDoc = ReadingBackupDocument.fromRows(
            articles: mergedArticles,
            progress: mergedProgress,
            annotations: mergedAnnotations,
            savedWords: mergedWords,
            dailyStats: latestDoc.rows('dailyStats'),
            aiCache: mergedAiCache,
            settings: latestDoc.rows('settings'),
            customFeeds: latestDoc.rows('customFeeds'),
            exportedAt: nowUtc,
          );
          await importReading!(mergedDoc.encode());
        }

        if (stillActive()) {
          await tombstones.save(
            wordIds: {
              for (final w in mergedWords)
                if (w['id'] is String) w['id'] as String,
              ...currentWordIds.difference(remoteDeletedWordIds),
            },
            annIds: {
              for (final a in mergedAnnotations)
                if (a['id'] is String) a['id'] as String,
              ...currentAnnIds.difference(remoteDeletedAnnIds),
            },
          );
        }

        articleCount =
            mergedArticles.where((a) => a['deletedAt'] == null).length;
        savedWordCount = mergedWords.length;
      }
    }

    // 2. Bidirectional Listening Progress Sync
    var syncedEpisodes = 0;
    if (localListening != null && localEpisodes.isNotEmpty) {
      final cloudIdToEpisode = <String, Episode>{};
      final outgoingProgress = <Map<String, dynamic>>[];

      for (final ep in localEpisodes) {
        final cloudId = deriveCloudEpisodeId(ep.series, ep.folder);
        cloudIdToEpisode[cloudId] = ep;
        final prog = localListening.forEpisode(ep.dirPath);
        if (prog != null && prog.hasMeaningfulState) {
          final ts = (prog.lastStudiedAt ?? nowUtc).toUtc().toIso8601String();
          outgoingProgress.add({
            'episodeId': cloudId,
            'positionMs': prog.positionMs,
            'durationMs': prog.durationMs,
            'activeSentenceIndex': prog.activeSentenceIndex,
            'totalSentences': prog.totalSentences,
            'maxReachedIndex': prog.maxReachedIndex,
            'starredIndices': prog.starredIndices.toList()..sort(),
            if (prog.starredChanges.isNotEmpty)
              'starredChanges': {
                for (final entry in prog.starredChanges.entries)
                  '${entry.key}': entry.value.toJson(),
              },
            'listenedSeconds': prog.listenedSeconds,
            'completed': prog.completed,
            'lastStudiedAt': ts,
            'updatedAt': ts,
          });
        }
      }

      final remoteListening = await service.syncListening(
        serverUrl: settings.serverUrl,
        token: token,
        payload: {
          'since': null,
          'sinceSeq': ?outgoingListeningSinceSeq,
          'progress': outgoingProgress,
        },
      );
      nextListeningSinceSeq = (remoteListening['serverSeq'] as num?)?.toInt();

      if (!stillActive()) {
        return DesktopSyncResult(
          articleCount: articleCount,
          savedWordCount: savedWordCount,
          syncedEpisodes: 0,
          syncedAt: nowUtc,
          readingUpdated: readingUpdated,
        );
      }

      for (final item in _asMapList(remoteListening['progress'])) {
        if (!stillActive()) break;
        final epId = item['episodeId'] as String?;
        if (epId == null) continue;
        final ep = cloudIdToEpisode[epId];
        if (ep == null) continue;
        final remoteParsed = EpisodeProgress.fromJson(item);
        if (remoteParsed == null || onUpdateListeningProgress == null) continue;

        final latestLocal = getLatestListeningProgress != null
            ? getLatestListeningProgress(ep.dirPath)
            : localListening.forEpisode(ep.dirPath);
        final merged = _mergeEpisodeProgress(latestLocal, remoteParsed);
        if (!_sameEpisodeProgress(latestLocal, merged)) {
          await onUpdateListeningProgress(ep.dirPath, merged);
          syncedEpisodes++;
        }
      }
    }

    if (currentUserId.isNotEmpty && stillActive()) {
      await store.recordSyncSuccess(
        boundUserId: currentUserId,
        syncedAt: nowUtc,
        readingSinceSeq: nextReadingSinceSeq,
        listeningSinceSeq: nextListeningSinceSeq,
      );
    }

    return DesktopSyncResult(
      articleCount: articleCount,
      savedWordCount: savedWordCount,
      syncedEpisodes: syncedEpisodes,
      syncedAt: nowUtc,
      readingUpdated: readingUpdated,
    );
  }

  /// 本地恢复旧版 ZIP 备份后清理同步墓碑与增量游标，确保下次同步执行全量拉取合并，
  /// 不会误将云端较新的文章、标注或生词当作本地删除。
  Future<void> resetSyncStateForLocalRestore() async {
    final settings = await store.load();
    await _tombstonesFor(settings.userId ?? '').clear();
    await store.clearSyncCursors();
  }

  /// Restoring an older desktop ZIP backup clears local tombstone tracking first
  /// so a subsequent pull merges all newer mobile articles/words cleanly.
  Future<DesktopSyncResult> reconcileAfterBackupRestore({
    bool allowAccountRebind = false,
    bool Function()? isStillCurrent,
    Future<String> Function()? exportReading,
    Future<void> Function(String raw)? importReading,
    Future<({
      bool updated,
      int articleCount,
      int savedWordCount,
      Set<String> activeWordIds,
      Set<String> activeAnnotationIds,
    })> Function(Map<String, dynamic> normalizedRemote)? applyRemoteReading,
    Future<Map<String, VocabReviewState>> Function()? loadVocabReviews,
    Future<bool> Function(List<Map<String, dynamic>> remoteReviews)?
        mergeRemoteVocabReviews,
    List<Episode> localEpisodes = const [],
    ListeningProgressData? localListening,
    EpisodeProgress? Function(String dirPath)? getLatestListeningProgress,
    Future<void> Function(String dirPath, EpisodeProgress progress)?
        onUpdateListeningProgress,
  }) async {
    await resetSyncStateForLocalRestore();
    return syncNow(
      allowAccountRebind: allowAccountRebind,
      emitLocalTombstones: false,
      isStillCurrent: isStillCurrent,
      exportReading: exportReading,
      importReading: importReading,
      applyRemoteReading: applyRemoteReading,
      loadVocabReviews: loadVocabReviews,
      mergeRemoteVocabReviews: mergeRemoteVocabReviews,
      localEpisodes: localEpisodes,
      localListening: localListening,
      getLatestListeningProgress: getLatestListeningProgress,
      onUpdateListeningProgress: onUpdateListeningProgress,
    );
  }

  Map<String, dynamic> _normalizeRemoteArticle(
    Map<String, dynamic> r,
    String nowIso,
  ) {
    final rawContent = (r['content'] as String?) ?? '';
    return <String, dynamic>{
      'id': r['id'],
      'title': (r['title'] as String?)?.isNotEmpty == true
          ? r['title']
          : 'Untitled',
      'content': rawContent.isNotEmpty ? rawContent : ' ',
      'sourceType': _mapSourceTypeForDesktop(r['sourceType']),
      'sourceName': _nullIfEmpty(r['sourceName']),
      'author': _nullIfEmpty(r['author']),
      'publishedAt': _nullIfEmpty(r['publishedAt']),
      'summary': _nullIfEmpty(r['summary']),
      'siteName': _nullIfEmpty(r['siteName']),
      'wordCount': (r['wordCount'] as num?)?.toInt() ?? 0,
      'difficulty': _nullIfEmpty(r['difficulty']),
      'folder': _nullIfEmpty(r['folder']),
      'tags': _nullIfEmpty(_encodeTagsForDesktop(r['tags'])),
      'createdAt': _nullIfEmpty(r['createdAt']) ?? nowIso,
      'updatedAt': _nullIfEmpty(r['updatedAt']) ?? nowIso,
      'deletedAt': _nullIfEmpty(r['deletedAt']),
    };
  }

  EpisodeProgress _mergeEpisodeProgress(
    EpisodeProgress? local,
    EpisodeProgress remote,
  ) {
    if (local == null) return remote;
    final localTs =
        local.lastStudiedAt?.toUtc() ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final remoteTs =
        remote.lastStudiedAt?.toUtc() ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final remoteWins = !remoteTs.isBefore(localTs);
    final mergedStarState = mergeStarredSentenceState(
      localStarred: local.starredIndices,
      localChanges: local.starredChanges,
      remoteStarred: remote.starredIndices,
      remoteChanges: remote.starredChanges,
    );
    return EpisodeProgress(
      positionMs: remoteWins ? remote.positionMs : local.positionMs,
      durationMs: local.durationMs > remote.durationMs
          ? local.durationMs
          : remote.durationMs,
      activeSentenceIndex: remoteWins
          ? remote.activeSentenceIndex
          : local.activeSentenceIndex,
      totalSentences: local.totalSentences > remote.totalSentences
          ? local.totalSentences
          : remote.totalSentences,
      maxReachedIndex: local.maxReachedIndex > remote.maxReachedIndex
          ? local.maxReachedIndex
          : remote.maxReachedIndex,
      starredIndices: mergedStarState.starredIndices,
      starredChanges: mergedStarState.starredChanges,
      listenedSeconds: local.listenedSeconds > remote.listenedSeconds
          ? local.listenedSeconds
          : remote.listenedSeconds,
      completed: local.completed || remote.completed,
      lastStudiedAt: remoteWins ? remote.lastStudiedAt : local.lastStudiedAt,
    );
  }

  bool _sameEpisodeProgress(EpisodeProgress? a, EpisodeProgress b) {
    if (a == null) return false;
    if (a.positionMs != b.positionMs ||
        a.durationMs != b.durationMs ||
        a.activeSentenceIndex != b.activeSentenceIndex ||
        a.totalSentences != b.totalSentences ||
        a.maxReachedIndex != b.maxReachedIndex ||
        a.listenedSeconds != b.listenedSeconds ||
        a.completed != b.completed ||
        a.starredIndices.length != b.starredIndices.length ||
        !a.starredIndices.containsAll(b.starredIndices) ||
        a.starredChanges.length != b.starredChanges.length) {
      return false;
    }
    for (final entry in b.starredChanges.entries) {
      final other = a.starredChanges[entry.key];
      if (other == null ||
          other.starred != entry.value.starred ||
          other.updatedAt != entry.value.updatedAt) {
        return false;
      }
    }
    return true;
  }

  bool _sameRows(
    List<Map<String, dynamic>> a,
    List<Map<String, dynamic>> b,
    String keyField,
  ) {
    if (a.length != b.length) return false;
    final mapA = <String, String>{};
    for (final row in a) {
      final k = '${row[keyField] ?? ''}';
      mapA[k] = _canonicalJson(row);
    }
    for (final row in b) {
      final k = '${row[keyField] ?? ''}';
      if (mapA[k] != _canonicalJson(row)) return false;
    }
    return true;
  }

  String _canonicalJson(Map<String, dynamic> row) {
    final keys = row.keys.toList()..sort();
    final ordered = <String, Object?>{
      for (final k in keys) k: row[k],
    };
    return jsonEncode(ordered);
  }

  List<Map<String, dynamic>> _asMapList(Object? raw) {
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  List<Map<String, dynamic>> _mergeArticles(
    List<Map<String, dynamic>> local,
    List<Map<String, dynamic>> remote,
    String nowIso,
  ) {
    final byId = <String, Map<String, dynamic>>{
      for (final a in local)
        if (a['id'] is String) a['id'] as String: a,
    };
    for (final r in remote) {
      final id = r['id'] as String?;
      if (id == null || id.isEmpty) continue;
      final existing = byId[id];
      final rawContent = (r['content'] as String?) ?? '';
      final normalized = <String, dynamic>{
        'id': id,
        'title': (r['title'] as String?)?.isNotEmpty == true
            ? r['title']
            : 'Untitled',
        'content': rawContent.isNotEmpty ? rawContent : ' ',
        'sourceType': _mapSourceTypeForDesktop(r['sourceType']),
        'sourceName': _nullIfEmpty(r['sourceName']),
        'author': _nullIfEmpty(r['author']),
        'publishedAt': _nullIfEmpty(r['publishedAt']),
        'summary': _nullIfEmpty(r['summary']),
        'siteName': _nullIfEmpty(r['siteName']),
        'wordCount': (r['wordCount'] as num?)?.toInt() ?? 0,
        'difficulty': _nullIfEmpty(r['difficulty']),
        'folder': _nullIfEmpty(r['folder']),
        'tags': _nullIfEmpty(_encodeTagsForDesktop(r['tags'])),
        'createdAt': _nullIfEmpty(r['createdAt']) ?? nowIso,
        'updatedAt': _nullIfEmpty(r['updatedAt']) ?? nowIso,
        'deletedAt': _nullIfEmpty(r['deletedAt']),
      };
      if (existing == null ||
          _isNewerOrEqual(normalized['updatedAt'], existing['updatedAt'])) {
        byId[id] = normalized;
      }
    }
    return byId.values.toList();
  }

  List<Map<String, dynamic>> _mergeProgress(
    List<Map<String, dynamic>> local,
    List<Map<String, dynamic>> remote,
    String nowIso,
  ) {
    final byId = <String, Map<String, dynamic>>{
      for (final pRow in local)
        if (pRow['articleId'] is String) pRow['articleId'] as String: pRow,
    };
    for (final r in remote) {
      final id = r['articleId'] as String?;
      if (id == null || id.isEmpty) continue;
      final existing = byId[id];
      final incCompleted = _nullIfEmpty(r['completedAt']);
      final incCompletedUpdated = _nullIfEmpty(r['completedUpdatedAt']);
      final existingCompleted = _nullIfEmpty(existing?['completedAt']);
      final String? mergedCompleted;
      if (incCompletedUpdated != null) {
        if (existingCompleted != null &&
            _parseIsoUtc(existingCompleted).isAfter(
              _parseIsoUtc(incCompletedUpdated),
            )) {
          mergedCompleted = existingCompleted;
        } else {
          mergedCompleted = incCompleted;
        }
      } else {
        mergedCompleted = existingCompleted ?? incCompleted;
      }
      if (existing == null ||
          _isNewerOrEqual(r['updatedAt'], existing['updatedAt'])) {
        byId[id] = {
          'articleId': id,
          'paragraphIndex': (r['paragraphIndex'] as num?)?.toInt() ?? 0,
          'percent': (r['percent'] as num?)?.toDouble() ?? 0.0,
          'updatedAt': _nullIfEmpty(r['updatedAt']) ?? nowIso,
          'completedAt': mergedCompleted,
        };
      } else if (mergedCompleted != existing['completedAt']) {
        byId[id] = {...existing, 'completedAt': mergedCompleted};
      }
    }
    return byId.values.toList();
  }

  List<Map<String, dynamic>> _mergeAnnotations(
    List<Map<String, dynamic>> local,
    List<Map<String, dynamic>> remote,
    String nowIso,
  ) {
    final byId = <String, Map<String, dynamic>>{
      for (final a in local)
        if (a['id'] is String) a['id'] as String: a,
    };
    for (final r in remote) {
      final id = r['id'] as String?;
      if (id == null || id.isEmpty) continue;
      final existing = byId[id];
      final remoteTs = r['updatedAt'] ?? r['createdAt'];
      final deleted = _nullIfEmpty(r['deletedAt']);
      if (deleted != null) {
        if (existing == null ||
            _isNewerOrEqual(remoteTs, existing['updatedAt'] ?? existing['createdAt'])) {
          byId.remove(id);
        }
        continue;
      }
      if (existing == null ||
          _isNewerOrEqual(remoteTs, existing['updatedAt'])) {
        byId[id] = {
          'id': id,
          'articleId': (r['articleId'] as String?) ?? '',
          'paragraphIndex': (r['paragraphIndex'] as num?)?.toInt() ?? 0,
          'kind': (r['kind'] as String?)?.isNotEmpty == true
              ? r['kind']
              : 'highlight',
          'selectedText': _nullIfEmpty(r['selectedText']),
          'note': _nullIfEmpty(r['note']),
          'meaning': _nullIfEmpty(r['meaning']),
          'color': _nullIfEmpty(r['color']) ?? 'yellow',
          'startOffset': (r['startOffset'] as num?)?.toInt(),
          'endOffset': (r['endOffset'] as num?)?.toInt(),
          'createdAt': _nullIfEmpty(r['createdAt']) ?? nowIso,
          'updatedAt': _nullIfEmpty(r['updatedAt']) ?? nowIso,
        };
      }
    }
    return byId.values.toList();
  }

  List<Map<String, dynamic>> _mergeSavedWords(
    List<Map<String, dynamic>> local,
    List<Map<String, dynamic>> remote,
    String nowIso,
  ) {
    final byId = <String, Map<String, dynamic>>{
      for (final w in local)
        if (w['id'] is String) w['id'] as String: w,
    };
    for (final r in remote) {
      final id = r['id'] as String?;
      if (id == null || id.isEmpty) continue;
      final existing = byId[id];
      final existingTs = existing?['updatedAt'] ?? existing?['createdAt'];
      final remoteTs = r['updatedAt'] ?? r['createdAt'];
      final deleted = _nullIfEmpty(r['deletedAt']);
      if (deleted != null) {
        if (existing == null || _isNewerOrEqual(remoteTs, existingTs)) {
          byId.remove(id);
        }
        continue;
      }
      if (existing == null || _isNewerOrEqual(remoteTs, existingTs)) {
        final articleId = _nullIfEmpty(r['articleId']);
        byId[id] = {
          'id': id,
          'articleId': articleId,
          'sourceType': _nullIfEmpty(r['sourceType']) ?? 'reading',
          'sourceId': _nullIfEmpty(r['sourceId']) ?? articleId,
          'sourceTitle': _nullIfEmpty(r['sourceTitle']),
          'wordId': _nullIfEmpty(r['wordId']),
          'lemma': (r['lemma'] as String?)?.isNotEmpty == true
              ? r['lemma']
              : 'word',
          'definition': (r['definition'] as String?) ?? '',
          'pronunciation': _nullIfEmpty(r['pronunciation']),
          'contextMeaning': _nullIfEmpty(r['contextMeaning']),
          'note': _nullIfEmpty(r['note']),
          'sentence': (r['sentence'] as String?) ?? '',
          'sentenceTranslation': _nullIfEmpty(r['sentenceTranslation']),
          'paragraphIndex': (r['paragraphIndex'] as num?)?.toInt() ?? 0,
          'createdAt': _nullIfEmpty(r['createdAt']) ?? nowIso,
          'updatedAt':
              _nullIfEmpty(r['updatedAt']) ??
              _nullIfEmpty(r['createdAt']) ??
              nowIso,
        };
      }
    }
    return byId.values.toList();
  }

  List<Map<String, dynamic>> _mergeAiCache(
    List<Map<String, dynamic>> local,
    List<Map<String, dynamic>> remote,
    String nowIso,
  ) {
    final byKey = <String, Map<String, dynamic>>{
      for (final c in local)
        if (c['key'] is String) c['key'] as String: c,
    };
    for (final r in remote) {
      final key = r['key'] as String?;
      if (key == null || key.isEmpty) continue;
      final existing = byKey[key];
      if (existing == null ||
          _isNewerOrEqual(r['createdAt'], existing['createdAt'])) {
        byKey[key] = {
          'key': key,
          'kind': (r['kind'] as String?) ?? '',
          'content': (r['content'] as String?) ?? '',
          'createdAt': _nullIfEmpty(r['createdAt']) ?? nowIso,
        };
      }
    }
    return byKey.values.toList();
  }
}
