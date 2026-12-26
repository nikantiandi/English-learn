import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/reading/data/reading_backup.dart';
import 'package:bilisub_studio/reading/services/vocab_review_store.dart';
import 'package:bilisub_studio/services/cloud_sync_service.dart';
import 'package:bilisub_studio/services/cloud_sync_store.dart';
import 'package:bilisub_studio/services/desktop_sync_coordinator.dart';
import 'package:bilisub_studio/services/listening_progress_service.dart';
import 'package:bilisub_studio/services/secret_store.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemSecrets implements SecretStore {
  final Map<String, String> _m = {};
  @override
  Future<bool> containsKey(String key) async => _m.containsKey(key);
  @override
  Future<void> delete(String key) async => _m.remove(key);
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> write(String key, String value) async => _m[key] = value;
}

class _FakeSyncService extends CloudSyncService {
  Map<String, dynamic>? lastReadingPayload;
  Map<String, dynamic>? lastListeningPayload;
  Map<String, dynamic> readingResponse = {
    'articles': [],
    'progress': [],
    'annotations': [],
    'savedWords': [],
    'aiCache': [],
    'serverTime': '2026-12-24T06:00:00Z',
  };
  Map<String, dynamic> listeningResponse = {
    'progress': [],
    'serverTime': '2026-12-24T06:00:00Z',
  };

  Future<void> Function()? onSyncReading;
  Future<void> Function()? onSyncListening;

  @override
  Future<Map<String, dynamic>> syncReading({
    required String serverUrl,
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    lastReadingPayload = payload;
    if (onSyncReading != null) await onSyncReading!();
    return readingResponse;
  }

  @override
  Future<Map<String, dynamic>> syncListening({
    required String serverUrl,
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    lastListeningPayload = payload;
    if (onSyncListening != null) await onSyncListening!();
    return listeningResponse;
  }
}

String _sampleDesktopReadingJson({
  List<Map<String, dynamic>>? articles,
  List<Map<String, dynamic>>? savedWords,
}) {
  return ReadingBackupDocument.fromRows(
    articles: articles ??
        [
          {
            'id': 'pc-art-1',
            'title': 'PC Article',
            'content': 'Desktop content.',
            'sourceType': 'manual',
            'sourceName': null,
            'author': null,
            'publishedAt': null,
            'summary': null,
            'siteName': null,
            'wordCount': 2,
            'difficulty': null,
            'folder': null,
            'tags': null,
            'createdAt': '2026-12-24T01:00:00Z',
            'updatedAt': '2026-12-24T01:00:00Z',
            'deletedAt': null,
          },
        ],
    progress: const [],
    annotations: const [],
    savedWords: savedWords ??
        [
          {
            'id': 'pc-word-1',
            'articleId': 'pc-art-1',
            'sourceType': 'reading',
            'sourceId': 'pc-art-1',
            'sourceTitle': 'PC Article',
            'wordId': null,
            'lemma': 'lucid',
            'definition': 'clear',
            'pronunciation': null,
            'contextMeaning': null,
            'note': null,
            'sentence': 'A lucid explanation.',
            'sentenceTranslation': null,
            'paragraphIndex': 0,
            'createdAt': '2026-12-24T01:00:00Z',
          },
        ],
    dailyStats: const [],
    aiCache: const [],
    settings: const [],
    customFeeds: const [],
    exportedAt: DateTime.utc(2026, 12, 24, 1, 0),
  ).encode();
}

void main() {
  test('bidirectional sync merges mobile articles and words into desktop reading repo', () async {
    final temp = await Directory.systemTemp.createTemp('el-desk-sync-');
    addTearDown(() => temp.delete(recursive: true));

    final store = CloudSyncStore(baseDir: temp.path, secretStore: _MemSecrets());
    await store.saveAccountSession(
      serverUrl: 'http://47.93.63.138:8765',
      accessToken: 'tok-1',
      userId: 'user-a',
      username: 'alice',
      displayName: 'Alice',
    );

    final service = _FakeSyncService()
      ..readingResponse = {
        'articles': [
          {
            'id': 'mobile-art-1',
            'title': 'Imported on Android',
            'content': 'Mobile article text.',
            'sourceType': 'url',
            'wordCount': 3,
            'createdAt': '2026-12-24T04:00:00Z',
            'updatedAt': '2026-12-24T04:00:00Z',
            'deletedAt': null,
          },
        ],
        'progress': [],
        'annotations': [],
        'savedWords': [
          {
            'id': 'mobile-word-1',
            'articleId': 'mobile-art-1',
            'sourceType': 'reading',
            'lemma': 'resilient',
            'definition': 'able to recover',
            'sentence': 'Stay resilient.',
            'paragraphIndex': 0,
            'createdAt': '2026-12-24T04:05:00Z',
            'updatedAt': '2026-12-24T04:05:00Z',
            'deletedAt': null,
          },
        ],
        'aiCache': [],
        'serverTime': '2026-12-24T04:10:00Z',
      };

    var localReadingJson = _sampleDesktopReadingJson();
    final coordinator = DesktopSyncCoordinator(
      store: store,
      service: service,
      baseDir: temp.path,
    );

    final result = await coordinator.syncNow(
      exportReading: () async => localReadingJson,
      importReading: (raw) async => localReadingJson = raw,
    );

    expect(result.articleCount, 2);
    expect(result.savedWordCount, 2);
    final merged = jsonDecode(localReadingJson) as Map<String, dynamic>;
    final artIds = (merged['articles'] as List).map((a) => a['id']).toSet();
    expect(artIds, containsAll(['pc-art-1', 'mobile-art-1']));
    final wordIds = (merged['savedWords'] as List).map((w) => w['id']).toSet();
    expect(wordIds, containsAll(['pc-word-1', 'mobile-word-1']));
  });

  test('account switch blocks silent merge until explicitly confirmed', () async {
    final temp = await Directory.systemTemp.createTemp('el-desk-guard-');
    addTearDown(() => temp.delete(recursive: true));

    final store = CloudSyncStore(baseDir: temp.path, secretStore: _MemSecrets());
    await store.saveAccountSession(
      serverUrl: 'http://47.93.63.138:8765',
      accessToken: 'tok-a',
      userId: 'user-a',
      username: 'alice',
      displayName: 'Alice',
    );
    await store.recordSyncSuccess(
      boundUserId: 'user-a',
      syncedAt: DateTime.utc(2026, 12, 24, 1, 0),
    );

    // Switch logged-in account to user-b
    await store.saveAccountSession(
      serverUrl: 'http://47.93.63.138:8765',
      accessToken: 'tok-b',
      userId: 'user-b',
      username: 'bob',
      displayName: 'Bob',
    );

    final coordinator = DesktopSyncCoordinator(
      store: store,
      service: _FakeSyncService(),
      baseDir: temp.path,
    );

    await expectLater(
      () => coordinator.syncNow(
        exportReading: () async => _sampleDesktopReadingJson(),
        importReading: (_) async {},
      ),
      throwsA(isA<AccountSwitchConfirmationRequired>()),
    );

    // Explicitly confirming account rebind allows sync to proceed
    await coordinator.syncNow(
      allowAccountRebind: true,
      exportReading: () async => _sampleDesktopReadingJson(),
      importReading: (_) async {},
    );
    final updated = await store.load();
    expect(updated.boundUserId, 'user-b');
  });

  test('reconcileAfterBackupRestore keeps newer mobile records without false tombstones', () async {
    final temp = await Directory.systemTemp.createTemp('el-desk-reconcile-');
    addTearDown(() => temp.delete(recursive: true));

    final store = CloudSyncStore(baseDir: temp.path, secretStore: _MemSecrets());
    await store.saveAccountSession(
      serverUrl: 'http://47.93.63.138:8765',
      accessToken: 'tok-a',
      userId: 'user-a',
      username: 'alice',
      displayName: 'Alice',
    );

    final service = _FakeSyncService()
      ..readingResponse = {
        'articles': [],
        'progress': [],
        'annotations': [],
        'savedWords': [
          {
            'id': 'mobile-new-word',
            'articleId': 'pc-art-1',
            'sourceType': 'reading',
            'lemma': 'serendipity',
            'definition': 'happy chance',
            'sentence': 'Pure serendipity.',
            'paragraphIndex': 0,
            'createdAt': '2026-12-24T05:00:00Z',
            'updatedAt': '2026-12-24T05:00:00Z',
            'deletedAt': null,
          },
        ],
        'aiCache': [],
        'serverTime': '2026-12-24T05:05:00Z',
      };

    final coordinator = DesktopSyncCoordinator(
      store: store,
      service: service,
      baseDir: temp.path,
    );

    // First sync learns about mobile-new-word
    var localJson = _sampleDesktopReadingJson();
    await coordinator.syncNow(
      exportReading: () async => localJson,
      importReading: (raw) async => localJson = raw,
    );
    expect(localJson, contains('mobile-new-word'));

    // Now simulate restoring an OLDER desktop backup ZIP that didn't have mobile-new-word!
    localJson = _sampleDesktopReadingJson();
    await coordinator.reconcileAfterBackupRestore(
      exportReading: () async => localJson,
      importReading: (raw) async => localJson = raw,
    );

    // Must NOT have sent a false tombstone for mobile-new-word!
    final sentWords = (service.lastReadingPayload?['savedWords'] as List?) ?? [];
    expect(
      sentWords.any((w) => w['id'] == 'mobile-new-word' && w['deletedAt'] != null),
      isFalse,
    );
    // And mobile-new-word is restored back into desktop local DB!
    expect(localJson, contains('mobile-new-word'));
  });

  test('review fixes: per-user tombstones, updatedAt-guarded delete, empty content fallback, sourceType mapping', () async {
    final temp = await Directory.systemTemp.createTemp('el-desk-revfix-');
    addTearDown(() => temp.delete(recursive: true));

    final store = CloudSyncStore(baseDir: temp.path, secretStore: _MemSecrets());
    await store.saveAccountSession(
      serverUrl: 'http://47.93.63.138:8765',
      accessToken: 'tok-a',
      userId: 'user-a',
      username: 'alice',
      displayName: 'Alice',
    );

    final service = _FakeSyncService()
      ..readingResponse = {
        'articles': [
          {
            'id': 'mobile-empty-content',
            'title': 'Deleted Mobile Draft',
            'content': '',
            'sourceType': 'url',
            'wordCount': 0,
            'createdAt': '2026-12-24T05:00:00Z',
            'updatedAt': '2026-12-24T05:00:00Z',
            'deletedAt': '2026-12-24T05:01:00Z',
          },
        ],
        'progress': [],
        'annotations': [],
        'savedWords': [
          // Stale remote tombstone (00:30) older than local pc-word-1 (01:00) must NOT delete local word!
          {
            'id': 'pc-word-1',
            'lemma': 'lucid',
            'definition': 'clear',
            'createdAt': '2026-12-24T00:00:00Z',
            'updatedAt': '2026-12-24T00:30:00Z',
            'deletedAt': '2026-12-24T00:30:00Z',
          },
        ],
        'aiCache': [],
        'serverTime': '2026-12-24T05:05:00Z',
      };

    var localJson = _sampleDesktopReadingJson();
    final coordinator = DesktopSyncCoordinator(
      store: store,
      service: service,
      baseDir: temp.path,
    );

    await coordinator.syncNow(
      exportReading: () async => localJson,
      importReading: (raw) async => localJson = raw,
    );

    // 1. Stale remote tombstone did NOT delete newer local pc-word-1
    final merged = jsonDecode(localJson) as Map<String, dynamic>;
    final words = (merged['savedWords'] as List).cast<Map<String, dynamic>>();
    expect(words.any((w) => w['id'] == 'pc-word-1'), isTrue);

    // 2. Empty content on remote article gets non-empty fallback so ReadingBackupDocument.fromRaw + backupString never throws
    final art = (merged['articles'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((a) => a['id'] == 'mobile-empty-content');
    expect((art['content'] as String).isNotEmpty, isTrue);
    expect(art['sourceType'], 'web');

    // 3. Tombstone tracker file is scoped per userId
    expect(File('${temp.path}/cloud_sync_tombstones_user-a.json').existsSync(), isTrue);
    expect(File('${temp.path}/cloud_sync_tombstones.json').existsSync(), isFalse);
  });

  test('in-flight local reading edit is preserved when syncReading returns', () async {
    final temp = await Directory.systemTemp.createTemp('el-desk-inflight-');
    addTearDown(() => temp.delete(recursive: true));

    final store = CloudSyncStore(baseDir: temp.path, secretStore: _MemSecrets());
    await store.saveAccountSession(
      serverUrl: 'http://47.93.63.138:8765',
      accessToken: 'tok-a',
      userId: 'user-a',
      username: 'alice',
      displayName: 'Alice',
    );

    var localJson = _sampleDesktopReadingJson();
    final service = _FakeSyncService()
      ..readingResponse = {
        'articles': [
          {
            'id': 'remote-art-1',
            'title': 'Remote Article',
            'content': 'From mobile.',
            'sourceType': 'url',
            'wordCount': 2,
            'createdAt': '2026-12-24T04:00:00Z',
            'updatedAt': '2026-12-24T04:00:00Z',
            'deletedAt': null,
          },
        ],
        'progress': [],
        'annotations': [],
        'savedWords': [],
        'aiCache': [],
        'serverTime': '2026-12-24T04:05:00Z',
      };

    // Simulate user adding a brand-new local word WHILE syncReading is in flight.
    service.onSyncReading = () async {
      localJson = _sampleDesktopReadingJson(
        savedWords: [
          {
            'id': 'pc-word-1',
            'articleId': 'pc-art-1',
            'sourceType': 'reading',
            'sourceId': 'pc-art-1',
            'sourceTitle': 'PC Article',
            'wordId': null,
            'lemma': 'lucid',
            'definition': 'clear',
            'pronunciation': null,
            'contextMeaning': null,
            'note': null,
            'sentence': 'A lucid explanation.',
            'sentenceTranslation': null,
            'paragraphIndex': 0,
            'createdAt': '2026-12-24T01:00:00Z',
          },
          {
            'id': 'in-flight-word',
            'articleId': 'pc-art-1',
            'sourceType': 'reading',
            'sourceId': 'pc-art-1',
            'sourceTitle': 'PC Article',
            'wordId': null,
            'lemma': 'tenacious',
            'definition': 'persistent',
            'pronunciation': null,
            'contextMeaning': null,
            'note': null,
            'sentence': 'A tenacious learner.',
            'sentenceTranslation': null,
            'paragraphIndex': 0,
            'createdAt': '2026-12-24T04:02:00Z',
          },
        ],
      );
    };

    final coordinator = DesktopSyncCoordinator(
      store: store,
      service: service,
      baseDir: temp.path,
    );
    await coordinator.syncNow(
      exportReading: () async => localJson,
      importReading: (raw) async => localJson = raw,
    );

    final merged = jsonDecode(localJson) as Map<String, dynamic>;
    final artIds = (merged['articles'] as List).map((a) => a['id']).toSet();
    final wordIds = (merged['savedWords'] as List).map((w) => w['id']).toSet();
    expect(artIds, containsAll(['pc-art-1', 'remote-art-1']));
    expect(wordIds, containsAll(['pc-word-1', 'in-flight-word']));
  });

  test('listening merge respects lastStudiedAt, unions starredIndices, and aborts on session switch', () async {
    final temp = await Directory.systemTemp.createTemp('el-desk-listen-');
    addTearDown(() => temp.delete(recursive: true));

    final store = CloudSyncStore(baseDir: temp.path, secretStore: _MemSecrets());
    await store.saveAccountSession(
      serverUrl: 'http://47.93.63.138:8765',
      accessToken: 'tok-a',
      userId: 'user-a',
      username: 'alice',
      displayName: 'Alice',
    );

    final epDir = pJoin(temp.path, 'Ep1');
    final ep = Episode(
      dirPath: epDir,
      series: 'BBC',
      folder: 'Ep1',
      sentencesPath: pJoin(epDir, 'sentences.json'),
      translatedPath: pJoin(epDir, 'translated.json'),
      audioPath: pJoin(epDir, 'audio.mp3'),
      updatedAt: DateTime.utc(2026, 12, 24, 1),
    );
    final cloudId = deriveCloudEpisodeId(ep.series, ep.folder);
    final localProg = EpisodeProgress(
      positionMs: 15000,
      durationMs: 60000,
      activeSentenceIndex: 5,
      totalSentences: 10,
      maxReachedIndex: 6,
      starredIndices: {1, 3},
      listenedSeconds: 90,
      completed: false,
      lastStudiedAt: DateTime.utc(2026, 12, 24, 5, 0),
    );

    final service = _FakeSyncService()
      ..listeningResponse = {
        'progress': [
          {
            'episodeId': cloudId,
            'positionMs': 4000,
            'durationMs': 60000,
            'activeSentenceIndex': 1,
            'totalSentences': 10,
            'maxReachedIndex': 8,
            'starredIndices': [2, 3],
            'listenedSeconds': 40,
            'completed': true,
            'lastStudiedAt': '2026-12-24T04:00:00Z',
            'updatedAt': '2026-12-24T04:00:00Z',
          },
        ],
      };

    final updates = <EpisodeProgress>[];
    final coordinator = DesktopSyncCoordinator(
      store: store,
      service: service,
      baseDir: temp.path,
    );
    await coordinator.syncNow(
      localEpisodes: [ep],
      localListening: ListeningProgressData(episodes: {ep.dirPath: localProg}),
      getLatestListeningProgress: (_) => localProg,
      onUpdateListeningProgress: (_, merged) async => updates.add(merged),
    );

    expect(updates, hasLength(1));
    final merged = updates.single;
    // Newer local playback position wins, while monotonic fields & stars merge!
    expect(merged.positionMs, 15000);
    expect(merged.activeSentenceIndex, 5);
    expect(merged.maxReachedIndex, 8);
    expect(merged.listenedSeconds, 90);
    expect(merged.completed, isTrue);
    expect(merged.starredIndices, {1, 2, 3});

    // Now test mid-flight session invalidation: must NOT mutate state or recordSyncSuccess
    final store2 = CloudSyncStore(baseDir: temp.path, secretStore: _MemSecrets());
    await store2.saveAccountSession(
      serverUrl: 'http://47.93.63.138:8765',
      accessToken: 'tok-b',
      userId: 'user-b',
      username: 'bob',
      displayName: 'Bob',
    );
    var active = true;
    final guardService = _FakeSyncService()
      ..readingResponse = {
        'articles': [
          {
            'id': 'should-not-write',
            'title': 'X',
            'content': 'Y',
            'sourceType': 'manual',
            'createdAt': '2026-12-24T04:00:00Z',
            'updatedAt': '2026-12-24T04:00:00Z',
          },
        ],
        'progress': [],
        'annotations': [],
        'savedWords': [],
        'aiCache': [],
      }
      ..onSyncReading = () async => active = false;

    var imported = false;
    final guardCoordinator = DesktopSyncCoordinator(
      store: store2,
      service: guardService,
      baseDir: temp.path,
    );
    await guardCoordinator.syncNow(
      allowAccountRebind: true,
      isStillCurrent: () => active,
      exportReading: () async => _sampleDesktopReadingJson(),
      importReading: (_) async => imported = true,
    );
    expect(imported, isFalse);
    expect((await store2.load()).boundUserId, 'user-a');
  });

  test('persists serverSeq cursors and sends sinceSeq on subsequent syncs', () async {
    final temp = await Directory.systemTemp.createTemp('el-desk-seq-');
    addTearDown(() => temp.delete(recursive: true));

    final store = CloudSyncStore(baseDir: temp.path, secretStore: _MemSecrets());
    await store.saveAccountSession(
      serverUrl: 'http://47.93.63.138:8765',
      accessToken: 'tok-a',
      userId: 'user-a',
      username: 'alice',
      displayName: 'Alice',
    );

    final epDir = pJoin(temp.path, 'EpSeq');
    final ep = Episode(
      dirPath: epDir,
      series: 'BBC',
      folder: 'EpSeq',
      sentencesPath: pJoin(epDir, 'sentences.json'),
      translatedPath: pJoin(epDir, 'translated.json'),
      audioPath: pJoin(epDir, 'audio.mp3'),
      updatedAt: DateTime.utc(2026, 12, 24, 1),
    );
    var localJson = _sampleDesktopReadingJson();
    final service = _FakeSyncService()
      ..readingResponse = {
        'articles': [],
        'progress': [],
        'annotations': [],
        'savedWords': [],
        'aiCache': [],
        'serverSeq': 42,
        'serverTime': '2026-12-24T06:00:00Z',
      }
      ..listeningResponse = {
        'progress': [],
        'serverSeq': 7,
        'serverTime': '2026-12-24T06:00:00Z',
      };

    final coordinator = DesktopSyncCoordinator(
      store: store,
      service: service,
      baseDir: temp.path,
    );

    // First sync omits sinceSeq because account is not yet bound.
    await coordinator.syncNow(
      exportReading: () async => localJson,
      importReading: (raw) async => localJson = raw,
      localEpisodes: [ep],
      localListening: const ListeningProgressData(episodes: {}),
    );
    expect(service.lastReadingPayload?.containsKey('sinceSeq'), isFalse);
    expect(service.lastListeningPayload?.containsKey('sinceSeq'), isFalse);
    final afterFirst = await store.load();
    expect(afterFirst.readingSinceSeq, 42);
    expect(afterFirst.listeningSinceSeq, 7);

    // Second sync passes stored sinceSeq values.
    await coordinator.syncNow(
      exportReading: () async => localJson,
      importReading: (raw) async => localJson = raw,
      localEpisodes: [ep],
      localListening: const ListeningProgressData(episodes: {}),
    );
    expect(service.lastReadingPayload?['sinceSeq'], 42);
    expect(service.lastListeningPayload?['sinceSeq'], 7);

    // reconcileAfterBackupRestore omits sinceSeq for full pull.
    await coordinator.reconcileAfterBackupRestore(
      exportReading: () async => localJson,
      importReading: (raw) async => localJson = raw,
      localEpisodes: [ep],
      localListening: const ListeningProgressData(episodes: {}),
    );
    expect(service.lastReadingPayload?.containsKey('sinceSeq'), isFalse);
    expect(service.lastListeningPayload?.containsKey('sinceSeq'), isFalse);
  });

  test('syncs vocabReviews bidirectionally, propagates explicit unstar, and respects completedUpdatedAt clear', () async {
    final temp = await Directory.systemTemp.createTemp('el-desk-p0-sync-');
    addTearDown(() => temp.delete(recursive: true));

    final store = CloudSyncStore(baseDir: temp.path, secretStore: _MemSecrets());
    await store.saveAccountSession(
      serverUrl: 'http://47.93.63.138:8765',
      accessToken: 'tok-p0',
      userId: 'user-p0',
      username: 'p0user',
      displayName: 'P0',
    );

    final reviewStore = VocabReviewStore(baseDir: temp.path);
    addTearDown(reviewStore.dispose);
    // Concurrent reviews must serialize cleanly without overwriting each other.
    await Future.wait([
      reviewStore.recordReview(
        'w-local',
        mastered: true,
        now: DateTime.utc(2026, 12, 26, 1, 0),
      ),
      reviewStore.recordReview(
        'w-shared',
        mastered: true,
        now: DateTime.utc(2026, 12, 26, 1, 0),
      ),
    ]);
    final beforeSync = await reviewStore.load();
    expect(beforeSync.keys, containsAll(['w-local', 'w-shared']));

    final epDir = pJoin(temp.path, 'EpStar');
    final ep = Episode(
      dirPath: epDir,
      series: 'BBC',
      folder: 'EpStar',
      sentencesPath: pJoin(epDir, 'sentences.json'),
      translatedPath: pJoin(epDir, 'translated.json'),
      audioPath: pJoin(epDir, 'audio.mp3'),
      updatedAt: DateTime.utc(2026, 12, 26, 1),
    );
    final cloudId = deriveCloudEpisodeId(ep.series, ep.folder);
    final localProg = EpisodeProgress(
      positionMs: 5000,
      durationMs: 60000,
      activeSentenceIndex: 2,
      totalSentences: 10,
      maxReachedIndex: 3,
      starredIndices: {1, 3},
      starredChanges: const {
        1: StarredSentenceChange(
          starred: true,
          updatedAt: '2026-12-26T01:00:00Z',
        ),
        3: StarredSentenceChange(
          starred: true,
          updatedAt: '2026-12-26T01:00:00Z',
        ),
      },
      listenedSeconds: 30,
      completed: false,
      lastStudiedAt: DateTime.utc(2026, 12, 26, 1, 0),
    );

    var localJson = jsonEncode({
      'format': 'english-learn-reading',
      'version': 1,
      'exportedAt': '2026-12-26T01:00:00Z',
      'articles': [
        {
          'id': 'art-1',
          'title': 'Test',
          'content': 'Body',
          'sourceType': 'manual',
          'wordCount': 1,
          'createdAt': '2026-12-26T01:00:00Z',
          'updatedAt': '2026-12-26T01:00:00Z',
        },
      ],
      'progress': [
        {
          'articleId': 'art-1',
          'paragraphIndex': 5,
          'percent': 1.0,
          'updatedAt': '2026-12-26T01:00:00Z',
          'completedAt': '2026-12-26T01:00:00Z',
        },
      ],
      'annotations': const [],
      'savedWords': const [],
      'dailyStats': const [],
      'aiCache': const [],
      'settings': const [],
      'customFeeds': const [],
    });

    final service = _FakeSyncService()
      ..readingResponse = {
        'articles': const [],
        'progress': [
          {
            'articleId': 'art-1',
            'paragraphIndex': 2,
            'percent': 0.4,
            'updatedAt': '2026-12-26T02:00:00Z',
            'completedAt': null,
            'completedUpdatedAt': '2026-12-26T02:00:00Z',
          },
        ],
        'annotations': const [],
        'savedWords': const [],
        'aiCache': const [],
        'vocabReviews': [
          {
            'wordId': 'w-shared',
            'repetitions': 2,
            'intervalDays': 3,
            'easeFactor': 2.7,
            'nextReviewAt': '2026-12-29T02:00:00Z',
            'lastReviewedAt': '2026-12-26T02:00:00Z',
            'reviewCount': 2,
            'lapseCount': 0,
            'updatedAt': '2026-12-26T02:00:00Z',
          },
          {
            'wordId': 'w-mobile',
            'repetitions': 1,
            'intervalDays': 1,
            'easeFactor': 2.6,
            'nextReviewAt': '2026-12-27T02:00:00Z',
            'lastReviewedAt': '2026-12-26T02:00:00Z',
            'reviewCount': 1,
            'lapseCount': 0,
            'updatedAt': '2026-12-26T02:00:00Z',
          },
        ],
        'serverSeq': 10,
      }
      ..listeningResponse = {
        'progress': [
          {
            'episodeId': cloudId,
            'positionMs': 5000,
            'durationMs': 60000,
            'activeSentenceIndex': 2,
            'totalSentences': 10,
            'maxReachedIndex': 3,
            'starredIndices': [1, 4],
            'starredChanges': {
              '3': {'starred': false, 'updatedAt': '2026-12-26T02:00:00Z'},
              '4': {'starred': true, 'updatedAt': '2026-12-26T02:00:00Z'},
            },
            'listenedSeconds': 30,
            'completed': false,
            'lastStudiedAt': '2026-12-26T02:00:00Z',
            'updatedAt': '2026-12-26T02:00:00Z',
          },
        ],
        'serverSeq': 3,
      };

    final updates = <EpisodeProgress>[];
    final coordinator = DesktopSyncCoordinator(
      store: store,
      service: service,
      baseDir: temp.path,
    );
    await coordinator.syncNow(
      exportReading: () async => localJson,
      importReading: (raw) async => localJson = raw,
      loadVocabReviews: reviewStore.load,
      mergeRemoteVocabReviews: reviewStore.mergeRemoteStates,
      localEpisodes: [ep],
      localListening: ListeningProgressData(episodes: {ep.dirPath: localProg}),
      getLatestListeningProgress: (_) => localProg,
      onUpdateListeningProgress: (_, merged) async => updates.add(merged),
    );

    // Outgoing payload included desktop SM-2 review states.
    final sentReviews = service.lastReadingPayload?['vocabReviews'] as List?;
    expect(sentReviews, isNotNull);
    expect(sentReviews!.length, 2);

    // Remote newer SM-2 states merged locally.
    final afterSync = await reviewStore.load();
    expect(afterSync['w-shared']?.repetitions, 2);
    expect(afterSync['w-mobile']?.repetitions, 1);
    expect(afterSync['w-local']?.repetitions, 1);

    // Explicit completedUpdatedAt clear cleared completedAt on desktop.
    final decodedReading = jsonDecode(localJson) as Map<String, dynamic>;
    final prog = (decodedReading['progress'] as List).single as Map<String, dynamic>;
    expect(prog['completedAt'], isNull);

    // Explicit unstar removed 3 while adding 4.
    expect(updates, hasLength(1));
    expect(updates.single.starredIndices, {1, 4});
  });
}

String pJoin(String a, String b) => '$a${Platform.pathSeparator}$b';
