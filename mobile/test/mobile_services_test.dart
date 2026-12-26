import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:english_learn_mobile/data/mobile_local_store.dart';
import 'package:english_learn_mobile/models/models.dart';
import 'package:english_learn_mobile/services/mobile_audio_cache.dart';
import 'package:english_learn_mobile/services/mobile_cloud_client.dart';
import 'package:english_learn_mobile/services/mobile_offline_dictionary.dart';
import 'package:english_learn_mobile/services/mobile_sync_coordinator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('normalizeServerUrl defaults bare hosts to https and detects insecure http', () {
    expect(normalizeServerUrl('sync.example.com/'), 'https://sync.example.com');
    expect(normalizeServerUrl('http://47.93.63.138:8765/'), 'http://47.93.63.138:8765');
    expect(isInsecureRemoteCloudUrl('http://47.93.63.138:8765'), isTrue);
    expect(isInsecureRemoteCloudUrl('https://sync.example.com'), isFalse);
    expect(isInsecureRemoteCloudUrl('http://127.0.0.1:8765'), isFalse);
  });

  test('MobileCloudClient refuses HTTP redirects', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final sub = server.listen((req) async {
      req.response.statusCode = HttpStatus.temporaryRedirect;
      req.response.headers.set(
        HttpHeaders.locationHeader,
        'https://evil.example/steal',
      );
      await req.response.close();
    });
    try {
      final client = MobileCloudClient();
      await expectLater(
        client.fetchMe(
          serverUrl: 'http://127.0.0.1:${server.port}',
          token: 'tok-secret',
        ),
        throwsA(
          isA<MobileCloudException>()
              .having((e) => e.statusCode, 'statusCode', 307),
        ),
      );
    } finally {
      await sub.cancel();
    }
  });

  test('MobileCloudClient listEpisodes throws on malformed payload', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final sub = server.listen((req) async {
      req.response.headers.contentType = ContentType.json;
      req.response.write(jsonEncode({'unexpected': true}));
      await req.response.close();
    });
    try {
      final client = MobileCloudClient();
      await expectLater(
        client.listEpisodes(
          serverUrl: 'http://127.0.0.1:${server.port}',
          token: 'tok-secret',
        ),
        throwsA(isA<MobileCloudException>()),
      );
    } finally {
      await sub.cancel();
    }
  });

  test('MobileCloudClient supports sessions, account deletion, and wrong book', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final baseUrl = 'http://127.0.0.1:${server.port}';
    final sub = server.listen((req) async {
      req.response.headers.contentType = ContentType.json;
      final path = req.uri.path;
      if (path == '/api/auth/sessions' && req.method == 'GET') {
        req.response.write(jsonEncode({
          'sessions': [
            {
              'id': 's1',
              'deviceName': 'Phone',
              'createdAt': '2026-12-26T00:00:00Z',
              'lastSeenAt': '2026-12-26T01:00:00Z',
              'expiresAt': '2027-01-26T00:00:00Z',
              'isCurrent': true,
            },
            {
              'id': 's2',
              'deviceName': 'Laptop',
              'createdAt': '2026-12-25T00:00:00Z',
              'lastSeenAt': '2026-12-25T12:00:00Z',
              'expiresAt': '2027-01-25T00:00:00Z',
              'isCurrent': false,
            },
          ],
        }));
      } else if (path == '/api/auth/sessions/others' && req.method == 'DELETE') {
        req.response.write(jsonEncode({'revokedCount': 1}));
      } else if (path == '/api/auth/sessions/s2' && req.method == 'DELETE') {
        req.response.write(jsonEncode({'revoked': true, 'id': 's2'}));
      } else if (path == '/api/auth/account' && req.method == 'DELETE') {
        final body = jsonDecode(await utf8.decoder.bind(req).join()) as Map;
        if (body['password'] != 'secret123') {
          req.response.statusCode = 401;
          req.response.write(jsonEncode({'detail': '密码错误'}));
        } else {
          req.response.write(jsonEncode({'deleted': true}));
        }
      } else if (path == '/api/review/wrong-book' && req.method == 'GET') {
        req.response.write(jsonEncode({
          'items': [
            {
              'questionKey': 'eng1_2025_r1_21',
              'paperId': 'p1',
              'unitId': 'u1',
              'examType': 'english_1',
              'year': 2025,
              'sectionKind': 'reading_a',
              'questionNumber': 21,
              'wrongCount': 2,
              'lastWrongAnswer': 'B',
              'lastWrongAt': 1700000000,
              'status': 'active',
              'userNote': '注意转折词',
              'explanations': [
                {
                  'cacheKey': 'k1',
                  'kind': 'explain',
                  'modelName': 'gpt-4o',
                  'contentMarkdown': '正解是 C。',
                  'createdAt': 1700000001,
                },
              ],
            },
          ],
          'totalCount': 1,
          'activeCount': 1,
        }));
      } else {
        req.response.statusCode = 404;
        req.response.write(jsonEncode({'detail': 'not found'}));
      }
      await req.response.close();
    });

    try {
      final client = MobileCloudClient();
      final sessions = await client.listSessions(
        serverUrl: baseUrl,
        token: 'tok',
      );
      expect(sessions, hasLength(2));
      expect(sessions.first.isCurrent, isTrue);

      expect(
        await client.revokeOtherSessions(serverUrl: baseUrl, token: 'tok'),
        1,
      );
      await client.revokeSession(
        serverUrl: baseUrl,
        token: 'tok',
        sessionId: 's2',
      );
      await client.deleteAccount(
        serverUrl: baseUrl,
        token: 'tok',
        password: 'secret123',
      );
      final wb = await client.fetchWrongBook(
        serverUrl: baseUrl,
        token: 'tok',
      );
      expect(wb.totalCount, 1);
      expect(wb.items.first.explanations.first.contentMarkdown, '正解是 C。');
    } finally {
      await sub.cancel();
    }
  });

  test('MobileCloudClient auth, sync, and episodes against local HttpServer', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final baseUrl = 'http://127.0.0.1:${server.port}';
    final sub = server.listen((req) async {
      final path = req.uri.path;
      final body = await utf8.decoder.bind(req).join();
      req.response.headers.contentType = ContentType.json;
      if (path == '/api/health') {
        req.response.write(jsonEncode({
          'status': 'ok',
          'version': '2.0.0',
          'allowRegister': true,
          'inviteCodeRequired': false,
        }));
      } else if (path == '/api/auth/register' || path == '/api/auth/login') {
        final json = jsonDecode(body) as Map<String, dynamic>;
        req.response.statusCode = path.endsWith('register') ? 201 : 200;
        req.response.write(jsonEncode({
          'user': {
            'id': 'u-1',
            'username': json['username'],
            'displayName': json['displayName'] ?? json['username'],
            'role': 'user',
            'storageQuotaBytes': 314572800,
            'maxBackups': 3,
            'createdAt': '2026-12-24T00:00:00Z',
          },
          'accessToken': 'tok-123',
          'expiresAt': '2027-01-24T00:00:00Z',
        }));
      } else if (path == '/api/episodes') {
        expect(req.headers.value('authorization'), 'Bearer tok-123');
        req.response.write(jsonEncode({
          'episodes': [
            {
              'id': 'demo-welcome',
              'series': '精选示例',
              'title': 'Welcome',
              'duration': 44.0,
              'sentenceCount': 7,
              'audioFile': 'audio.mp3',
              'audioExt': '.mp3',
              'audioSizeBytes': 1000,
              'audioSha256': 'deadbeef',
              'isDemo': true,
              'pushedAt': '2026-01-01T00:00:00Z',
            },
          ],
        }));
      } else if (path == '/api/sync/reading') {
        req.response.write(jsonEncode({
          'articles': [],
          'progress': [],
          'annotations': [],
          'savedWords': [],
          'aiCache': [],
          'serverTime': '2026-12-24T05:00:00Z',
        }));
      } else if (path == '/api/sync/listening') {
        req.response.write(jsonEncode({
          'progress': [],
          'serverTime': '2026-12-24T05:00:00Z',
        }));
      } else {
        req.response.statusCode = 404;
        req.response.write(jsonEncode({'detail': 'Not found'}));
      }
      await req.response.close();
    });

    try {
      final client = MobileCloudClient();
      final health = await client.checkHealth(baseUrl);
      expect(health.allowRegister, isTrue);

      final session = await client.register(
        serverUrl: baseUrl,
        username: 'alice',
        password: 'password123',
        displayName: 'Alice',
      );
      expect(session.accessToken, 'tok-123');
      expect(session.user.username, 'alice');

      final episodes = await client.listEpisodes(
        serverUrl: baseUrl,
        token: session.accessToken,
      );
      expect(episodes.length, 1);
      expect(episodes.first.isDemo, isTrue);

      final syncRes = await client.syncReading(
        serverUrl: baseUrl,
        token: session.accessToken,
        payload: const {'since': null},
      );
      expect(syncRes['serverTime'], '2026-12-24T05:00:00Z');
    } finally {
      await sub.cancel();
      await server.close(force: true);
    }
  });

  test('MobileAudioCache verifies SHA-256, reuses cache, and cleans corrupt downloads', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_audio_cache_');
    try {
      final cache = MobileAudioCache(tempDir);
      final goodBytes = utf8.encode('FAKE-MP3-AUDIO-PAYLOAD-FOR-TEST');
      final goodSha = sha256.convert(goodBytes).toString();
      final ep = MobileListeningEpisode(
        id: 'ep-cache-1',
        series: 'Test',
        title: 'Cache Test',
        duration: 10.0,
        sentenceCount: 2,
        audioFile: 'audio.mp3',
        audioExt: '.mp3',
        audioSizeBytes: goodBytes.length,
        audioSha256: goodSha,
      );

      // 1. Corrupt / truncated download must throw and leave zero files behind
      await expectLater(
        () => cache.ensureCached(
          ep,
          (destPartFile, onProgress) async {
            await destPartFile.writeAsBytes(utf8.encode('TRUNCATED'));
          },
        ),
        throwsA(isA<AudioCacheIntegrityException>()),
      );
      expect(tempDir.listSync(recursive: true).whereType<File>(), isEmpty);

      // 2. Valid download succeeds and second call reuses cache without downloading again
      var downloadCalls = 0;
      final cached1 = await cache.ensureCached(
        ep,
        (destPartFile, onProgress) async {
          downloadCalls++;
          await destPartFile.writeAsBytes(goodBytes);
          onProgress?.call(goodBytes.length, goodBytes.length);
        },
      );
      expect(downloadCalls, 1);
      expect(await cached1.readAsBytes(), goodBytes);

      final cached2 = await cache.ensureCached(
        ep,
        (destPartFile, onProgress) async {
          downloadCalls++;
          await destPartFile.writeAsBytes(goodBytes);
        },
      );
      expect(downloadCalls, 1); // zero extra downloads!
      expect(cached2.path, cached1.path);
      expect(await cache.totalCacheBytes(), goodBytes.length);

      await cache.clearAll();
      expect(await cache.totalCacheBytes(), 0);
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  test('MobileSyncCoordinator propagates tombstones and merges remote changes', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_sync_coord_');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final baseUrl = 'http://127.0.0.1:${server.port}';
    Map<String, dynamic>? receivedReadingPayload;

    final sub = server.listen((req) async {
      final path = req.uri.path;
      final body = await utf8.decoder.bind(req).join();
      req.response.headers.contentType = ContentType.json;
      if (path == '/api/sync/reading') {
        receivedReadingPayload = jsonDecode(body) as Map<String, dynamic>;
        req.response.write(jsonEncode({
          'articles': [
            {
              'id': 'remote-art-1',
              'title': 'Synced From PC',
              'content': 'Body from PC.',
              'sourceType': 'manual',
              'wordCount': 3,
              'createdAt': '2026-12-24T06:00:00Z',
              'updatedAt': '2026-12-24T06:00:00Z',
              'deletedAt': null,
            },
          ],
          'progress': [],
          'annotations': [],
          'savedWords': [],
          'aiCache': [],
          'serverTime': '2026-12-24T06:05:00Z',
        }));
      } else if (path == '/api/sync/listening') {
        req.response.write(jsonEncode({
          'progress': [],
          'serverTime': '2026-12-24T06:05:00Z',
        }));
      } else if (path == '/api/episodes') {
        req.response.write(jsonEncode({'episodes': []}));
      } else {
        req.response.statusCode = 404;
        req.response.write('{}');
      }
      await req.response.close();
    });

    try {
      final store = await MobileLocalStore.openForUser(tempDir.path, 'u-sync');
      await store.upsertSavedWord(
        const MobileSavedWord(
          id: 'w-del',
          lemma: 'obsolete',
          definition: 'out of date',
          createdAt: '2026-12-24T01:00:00Z',
          updatedAt: '2026-12-24T01:00:00Z',
        ),
      );
      await store.softDeleteSavedWord('w-del', '2026-12-24T02:00:00Z');

      final cache = MobileAudioCache(tempDir);
      // Seed a removed episode and its cached audio file to verify orphan cleanup
      await store.upsertEpisodes(const [
        MobileListeningEpisode(
          id: 'ep-removed',
          series: 'Old',
          title: 'Removed Ep',
          duration: 10.0,
          sentenceCount: 1,
          audioFile: 'audio.mp3',
          audioExt: '.mp3',
          audioSizeBytes: 10,
          audioSha256: '12345678',
        ),
      ]);
      final epDir = Directory(p.join(tempDir.path, 'episodes'))
        ..createSync(recursive: true);
      final orphanFile = File(p.join(epDir.path, 'ep-removed_12345678.mp3'))
        ..writeAsBytesSync([1, 2, 3, 4]);
      expect(orphanFile.existsSync(), isTrue);

      final coordinator = MobileSyncCoordinator(
        client: MobileCloudClient(),
        store: store,
        serverUrl: baseUrl,
        accessToken: 'tok-xyz',
        audioCache: cache,
      );
      final summary = await coordinator.syncAll();
      expect(summary.articleCount, 1);

      // Orphaned audio file for removed episode was deleted
      expect(orphanFile.existsSync(), isFalse);

      // Tombstone was sent to server
      final sentWords = (receivedReadingPayload?['savedWords'] as List?) ?? [];
      expect(
        sentWords.any((w) => w['id'] == 'w-del' && w['deletedAt'] == '2026-12-24T02:00:00Z'),
        isTrue,
      );
      // Remote article was merged locally
      final articles = await store.listArticles();
      expect(articles.any((a) => a.id == 'remote-art-1'), isTrue);

      // Second sync sends empty reading dirty lists
      receivedReadingPayload = null;
      await coordinator.syncAll();
      expect(receivedReadingPayload?['savedWords'] as List, isEmpty);
      expect(receivedReadingPayload?['articles'] as List, isEmpty);
      await store.close();
    } finally {
      await sub.cancel();
      await server.close(force: true);
      await tempDir.delete(recursive: true);
    }
  });

  test('MobileOfflineDictionary resolves exact word and inflected forms', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_dict_test_');
    try {
      final dbPath = p.join(tempDir.path, 'mini_dict.sqlite');
      final db = await databaseFactory.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE entries (
                key TEXT PRIMARY KEY,
                word TEXT,
                phonetic TEXT,
                phonetic_uk TEXT,
                phonetic_us TEXT,
                translation TEXT,
                en_definition TEXT,
                tags TEXT,
                collins INTEGER,
                oxford INTEGER,
                exchange TEXT,
                example TEXT,
                example_zh TEXT
              )
            ''');
            await db.execute('''
              CREATE TABLE lemmas (
                inflected TEXT PRIMARY KEY,
                lemma TEXT NOT NULL
              )
            ''');
            await db.insert('entries', {
              'key': 'consolidate',
              'word': 'consolidate',
              'phonetic': "kən'sɒlideit",
              'phonetic_uk': "kən'sɒlɪdeɪt",
              'phonetic_us': "kən'sɑːlɪdeɪt",
              'translation': 'vt. 巩固，加强；合并',
              'en_definition': 'make physically stronger or more solid',
              'tags': 'cet6 ky toefl',
              'collins': 2,
              'oxford': 1,
              'exchange': 'p:consolidated/d:consolidated/i:consolidating/3:consolidates',
              'example': 'Sleep helps consolidate new memories.',
              'example_zh': '睡眠有助于巩固新记忆。',
            });
            await db.insert('lemmas', {
              'inflected': 'consolidating',
              'lemma': 'consolidate',
            });
          },
        ),
      );
      await db.close();

      final dict = MobileOfflineDictionary(explicitDbPath: dbPath);
      await dict.ensureReady();

      final direct = await dict.lookup('Consolidate.');
      expect(direct, isNotNull);
      expect(direct!.lemma, 'consolidate');
      expect(direct.definition, contains('巩固'));
      expect(direct.examTags, containsAll(['六级', '考研', '托福']));
      expect(direct.wordForms, isNotEmpty);

      final inflected = await dict.lookup('consolidating');
      expect(inflected, isNotNull);
      expect(inflected!.lemma, 'consolidate');

      // Heuristic suffix fallback when not explicitly in lemmas table
      final heuristic = await dict.lookup('consolidated');
      expect(heuristic, isNotNull);
      expect(heuristic!.lemma, 'consolidate');

      // Prefix autocomplete returns matching words with translations
      final suggestions = await dict.suggestPrefix('cons');
      expect(suggestions.length, 1);
      expect(suggestions.first.word, 'consolidate');
      expect(suggestions.first.translation, contains('巩固'));
      expect(await dict.suggestPrefix('zzz'), isEmpty);
      expect(await dict.suggestPrefix('   '), isEmpty);

      await dict.close();
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  test('MobileOfflineDictionary extracts bundled .bin asset and finds knowledge', () async {
    final assetFile = File('assets/dictionary/offline_dict.sqlite.bin');
    expect(assetFile.existsSync(), isTrue);
    final tempDir = await Directory.systemTemp.createTemp('el_real_dict_');
    try {
      final dict = MobileOfflineDictionary(
        assetLoader: () => assetFile.readAsBytes(),
        storageDirOverride: tempDir.path,
      );
      final observedStates = <DictionaryInitState>[dict.status];
      dict.statusListenable.addListener(() {
        observedStates.add(dict.status);
      });

      final knowledge = await dict.lookup('knowledge');
      expect(knowledge, isNotNull);
      expect(knowledge!.lemma, 'knowledge');
      expect(knowledge.definition, contains('知识'));
      expect(observedStates, contains(DictionaryInitState.extracting));
      expect(dict.status, DictionaryInitState.ready);

      final memories = await dict.lookup('memories');
      expect(memories, isNotNull);
      expect(memories!.definition, isNotEmpty);

      final strengthen = await dict.lookup('strengthen');
      expect(strengthen, isNotNull);
      expect(strengthen!.definition, isNotEmpty);

      final unlikely = await dict.lookup('unlikely');
      expect(unlikely, isNotNull);
      expect(unlikely!.definition, isNotEmpty);

      await dict.close();
      expect(dict.status, DictionaryInitState.idle);
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  test('MobileCloudClient.downloadEpisodeAudio cancels in-flight download and cleans partial file', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_cancel_dl_');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final baseUrl = 'http://127.0.0.1:${server.port}';
    final holdChunk = Completer<void>();

    final sub = server.listen((req) async {
      if (req.uri.path == '/api/episodes/ep-slow/audio') {
        req.response.bufferOutput = false;
        req.response.headers.contentLength = 1024 * 64;
        req.response.add(List<int>.filled(4096, 65));
        await req.response.flush();
        try {
          await holdChunk.future.timeout(const Duration(seconds: 5));
        } catch (_) {}
        try {
          await req.response.close();
        } catch (_) {}
      } else {
        req.response.statusCode = 404;
        await req.response.close();
      }
    });

    try {
      final client = MobileCloudClient();
      final cache = MobileAudioCache(tempDir);
      final token = MobileDownloadCancelToken();
      const ep = MobileListeningEpisode(
        id: 'ep-slow',
        series: 'S',
        title: 'Slow Audio',
        duration: 120,
        sentenceCount: 10,
        audioFile: 'audio.mp3',
        audioExt: '.mp3',
        audioSizeBytes: 65536,
        audioSha256: 'deadbeef',
      );

      await expectLater(
        () => cache.ensureCached(
          ep,
          (partFile, onProgress) => client.downloadEpisodeAudio(
            serverUrl: baseUrl,
            token: 'tok-1',
            episodeId: ep.id,
            destinationFile: partFile,
            cancelToken: token,
            onProgress: (received, total) {
              onProgress?.call(received, total);
              if (received > 0 && !token.isCancelled) {
                token.cancel();
              }
            },
          ),
        ),
        throwsA(isA<MobileDownloadCancelledException>()),
      );

      // Partial .part file must be cleaned up by MobileAudioCache
      final leftover = tempDir.listSync(recursive: true).whereType<File>();
      expect(leftover, isEmpty);
    } finally {
      if (!holdChunk.isCompleted) holdChunk.complete();
      await sub.cancel();
      await server.close(force: true);
      await tempDir.delete(recursive: true);
    }
  });

  test('MobileAudioCache evicts oldest files beyond maxCacheBytes and prunes stale .part files', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_lru_cache_');
    try {
      final cache = MobileAudioCache(tempDir, maxCacheBytes: 120);
      final epDir = Directory(p.join(tempDir.path, 'episodes'))
        ..createSync(recursive: true);

      // Stale orphaned .part file older than maxAge should be pruned
      final stalePart = File(p.join(epDir.path, 'ep-old_deadbeef.mp3.123.part'))
        ..writeAsBytesSync(List<int>.filled(32, 1));
      stalePart.setLastModifiedSync(
        DateTime.now().subtract(const Duration(hours: 2)),
      );
      expect(await cache.pruneOrphanedPartFiles(), 1);
      expect(stalePart.existsSync(), isFalse);

      // Seed 3 cached episodes totaling 180 bytes (> 120 byte cap)
      const ep1 = MobileListeningEpisode(
        id: 'ep-1',
        series: 'S',
        title: 'One',
        duration: 10,
        sentenceCount: 1,
        audioFile: 'audio.mp3',
        audioExt: '.mp3',
        audioSizeBytes: 60,
        audioSha256: '',
      );
      const ep2 = MobileListeningEpisode(
        id: 'ep-2',
        series: 'S',
        title: 'Two',
        duration: 10,
        sentenceCount: 1,
        audioFile: 'audio.mp3',
        audioExt: '.mp3',
        audioSizeBytes: 60,
        audioSha256: '',
      );
      const ep3 = MobileListeningEpisode(
        id: 'ep-3',
        series: 'S',
        title: 'Three',
        duration: 10,
        sentenceCount: 1,
        audioFile: 'audio.mp3',
        audioExt: '.mp3',
        audioSizeBytes: 60,
        audioSha256: '',
      );

      final f1 = await cache.ensureCached(ep1, (part, _) async {
        await part.writeAsBytes(List<int>.filled(60, 1));
      });
      await f1.setLastModified(DateTime.now().subtract(const Duration(minutes: 20)));
      final f2 = await cache.ensureCached(ep2, (part, _) async {
        await part.writeAsBytes(List<int>.filled(60, 2));
      });
      await f2.setLastModified(DateTime.now().subtract(const Duration(minutes: 10)));
      final f3 = await cache.ensureCached(ep3, (part, _) async {
        await part.writeAsBytes(List<int>.filled(60, 3));
      });

      // Oldest (ep-1) must be evicted; ep-2 and ep-3 remain within 120B cap
      expect(f1.existsSync(), isFalse);
      expect(f2.existsSync(), isTrue);
      expect(f3.existsSync(), isTrue);
      expect(await cache.totalCacheBytes(), lessThanOrEqualTo(120));
    } finally {
      await tempDir.delete(recursive: true);
    }
  });
}
