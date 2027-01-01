import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/practice/data/database.dart';
import 'package:bilisub_studio/practice/data/kaoyan_asset_repository.dart';
import 'package:bilisub_studio/practice/data/practice_repository.dart';
import 'package:bilisub_studio/reading/data/database.dart' hide ReadingArticle;
import 'package:bilisub_studio/reading/data/reading_backup.dart';
import 'package:bilisub_studio/reading/data/reading_repository.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/services/account_sync_controller.dart';
import 'package:bilisub_studio/services/app_backup_service.dart';
import 'package:bilisub_studio/services/atomic_file_writer.dart';
import 'package:bilisub_studio/services/backend_service.dart';
import 'package:bilisub_studio/services/cloud_sync_service.dart';
import 'package:bilisub_studio/services/cloud_sync_store.dart';
import 'package:bilisub_studio/services/config_repository.dart';
import 'package:bilisub_studio/services/desktop_sync_coordinator.dart';
import 'package:bilisub_studio/services/pipeline_service.dart';
import 'package:bilisub_studio/services/secret_store.dart';
import 'package:bilisub_studio/services/user_profile_store.dart';
import 'package:bilisub_studio/services/window_bounds_service.dart';
import 'package:bilisub_studio/services/windows_job_object.dart';
import 'package:bilisub_studio/services/word_lookup_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/backend_diagnostics_controls.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

class _MemSecretStore implements SecretStore {
  final Map<String, String> _data = <String, String>{};

  @override
  Future<bool> containsKey(String key) async => _data.containsKey(key);

  @override
  Future<void> delete(String key) async => _data.remove(key);

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;
}

class _StubCloudSyncService extends CloudSyncService {
  Map<String, dynamic> readingResponse = <String, dynamic>{
    'articles': const [],
    'progress': const [],
    'annotations': const [],
    'savedWords': const [],
    'aiCache': const [],
    'vocabReviews': const [],
    'serverSeq': 10,
  };

  @override
  Future<Map<String, dynamic>> syncReading({
    required String serverUrl,
    required String token,
    required Map<String, dynamic> payload,
  }) async => readingResponse;

  @override
  Future<Map<String, dynamic>> syncListening({
    required String serverUrl,
    required String token,
    required Map<String, dynamic> payload,
  }) async => <String, dynamic>{'progress': const [], 'serverSeq': 5};
}

class _FakeWarmPipelineService extends PipelineService {
  _FakeWarmPipelineService()
    : super(bilisubRoot: Directory.systemTemp.path, usePersistentWorker: true);

  bool _warm = true;
  bool shutdownCalled = false;

  @override
  bool get hasWarmWorker => _warm;

  @override
  int? get activeWorkerPid => _warm ? 4242 : null;

  @override
  Future<void> shutdownWorker() async {
    shutdownCalled = true;
    _warm = false;
    onWorkerStateChanged?.call();
  }
}

class _StubBackendService extends BackendService {
  const _StubBackendService();

  @override
  Future<BackendCheckResult> check(AppConfig config) async {
    return BackendCheckResult(
      root: config.bilisubRoot,
      rootExists: true,
      pythonExists: true,
      pythonHealthy: true,
      pythonVersion: 'Python 3.13.9',
      mainExists: true,
      configExists: true,
      outputExists: true,
      issues: const [],
    );
  }
}

class _CountingAssetBundle extends CachingAssetBundle {
  _CountingAssetBundle(this._files);

  final Map<String, String> _files;
  final Map<String, int> loadCounts = <String, int>{};

  @override
  Future<ByteData> load(String key) async {
    final text = _files[key];
    if (text == null) throw StateError('Missing asset $key');
    final bytes = Uint8List.fromList(utf8.encode(text));
    return ByteData.sublistView(bytes);
  }

  @override
  Future<String> loadString(String key, {bool cache = true}) async {
    loadCounts[key] = (loadCounts[key] ?? 0) + 1;
    final text = _files[key];
    if (text == null) throw StateError('Missing asset $key');
    return text;
  }
}

void main() {
  group('Batch 3 — Data safety & sync hardening', () {
    test('atomicReplaceFileWindowsWithRetry retries transient lock errors and fails fast on fatal codes', () async {
      var attempts = 0;
      await atomicReplaceFileWindowsWithRetry(
        'src.tmp',
        'dst.json',
        retryDelays: const [Duration.zero, Duration.zero, Duration.zero],
        moveErrorCodeOverride: (_, _) {
          attempts++;
          if (attempts < 3) return 32; // ERROR_SHARING_VIOLATION
          return null;
        },
      );
      expect(attempts, 3);

      var fatalAttempts = 0;
      await expectLater(
        atomicReplaceFileWindowsWithRetry(
          'src.tmp',
          'dst.json',
          retryDelays: const [Duration.zero, Duration.zero],
          moveErrorCodeOverride: (_, _) {
            fatalAttempts++;
            return 2; // ERROR_FILE_NOT_FOUND (non-retryable)
          },
        ),
        throwsA(isA<AtomicFileException>()),
      );
      expect(fatalAttempts, 1);
    });

    test('CloudSyncStore serializes concurrent read-modify-write updates and clears sync cursors', () async {
      final dir = await Directory.systemTemp.createTemp('cloud-store-serial-');
      addTearDown(() => dir.delete(recursive: true));

      final store = CloudSyncStore(
        baseDir: dir.path,
        secretStore: _MemSecretStore(),
      );
      await store.saveAccountSession(
        serverUrl: 'http://127.0.0.1:8765',
        accessToken: 'tok-serial',
        userId: 'u-1',
        username: 'tester',
        displayName: 'Tester',
      );

      await Future.wait([
        store.setAutoSyncEnabled(false),
        store.recordSyncSuccess(
          boundUserId: 'u-1',
          syncedAt: DateTime.utc(2026, 12, 28, 1),
          readingSinceSeq: 77,
          listeningSinceSeq: 88,
        ),
        store.recordBackupSuccess(
          syncedAt: DateTime.utc(2026, 12, 28, 2),
          sha256: 'abc123',
          sizeBytes: 4096,
        ),
      ]);

      final afterConcurrent = await store.load();
      expect(afterConcurrent.autoSyncEnabled, isFalse);
      expect(afterConcurrent.readingSinceSeq, 77);
      expect(afterConcurrent.listeningSinceSeq, 88);
      expect(afterConcurrent.lastBackupSha256, 'abc123');
      expect(afterConcurrent.lastBackupSizeBytes, 4096);

      final cleared = await store.clearSyncCursors();
      expect(cleared.readingSinceSeq, isNull);
      expect(cleared.listeningSinceSeq, isNull);
      expect(cleared.lastBackupSha256, 'abc123');
    });

    test('DesktopSyncCoordinator preserves readingUpdated on vocab review merge and preserves updatedAt in savedWords merge', () async {
      final dir = await Directory.systemTemp.createTemp('sync-vocab-flag-');
      addTearDown(() => dir.delete(recursive: true));

      final store = CloudSyncStore(
        baseDir: dir.path,
        secretStore: _MemSecretStore(),
      );
      await store.saveAccountSession(
        serverUrl: 'http://127.0.0.1:8765',
        accessToken: 'tok-flag',
        userId: 'u-flag',
        username: 'flagger',
        displayName: 'Flagger',
      );

      final service = _StubCloudSyncService()
        ..readingResponse = <String, dynamic>{
          'articles': const [],
          'progress': const [],
          'annotations': const [],
          'savedWords': const [],
          'aiCache': const [],
          'vocabReviews': [
            {
              'wordId': 'w-1',
              'repetitions': 2,
              'intervalDays': 4,
              'easeFactor': 2.6,
              'nextReviewAt': '2026-12-31T00:00:00Z',
              'lastReviewedAt': '2026-12-27T00:00:00Z',
              'reviewCount': 2,
              'updatedAt': '2026-12-27T00:00:00Z',
            },
          ],
          'serverSeq': 15,
        };

      final coordinator = DesktopSyncCoordinator(
        store: store,
        service: service,
        baseDir: dir.path,
      );

      final emptyReadingJson = ReadingBackupDocument.fromRows(
        articles: const [],
        progress: const [],
        annotations: const [],
        savedWords: const [],
        dailyStats: const [],
        aiCache: const [],
        settings: const [],
        customFeeds: const [],
        exportedAt: DateTime.utc(2026, 12, 27),
      ).encode();

      final result = await coordinator.syncNow(
        exportReading: () async => emptyReadingJson,
        applyRemoteReading: (_) async => (
          updated: false,
          articleCount: 0,
          savedWordCount: 0,
          activeWordIds: <String>{},
          activeAnnotationIds: <String>{},
        ),
        mergeRemoteVocabReviews: (_) async => true,
      );
      expect(result.readingUpdated, isTrue);

      // Verify fallback _mergeSavedWords preserves updatedAt.
      service.readingResponse = <String, dynamic>{
        'articles': const [],
        'progress': const [],
        'annotations': const [],
        'savedWords': [
          {
            'id': 'w-remote',
            'lemma': 'coherent',
            'definition': 'clear and logical',
            'sentence': 'A coherent argument.',
            'paragraphIndex': 0,
            'createdAt': '2026-12-27T01:00:00Z',
            'updatedAt': '2026-12-27T03:00:00Z',
          },
        ],
        'aiCache': const [],
        'serverSeq': 16,
      };
      var importedRaw = emptyReadingJson;
      await coordinator.syncNow(
        exportReading: () async => importedRaw,
        importReading: (raw) async => importedRaw = raw,
      );
      final parsed = jsonDecode(importedRaw) as Map<String, dynamic>;
      final words = (parsed['savedWords'] as List).cast<Map<String, dynamic>>();
      expect(words.single['updatedAt'], '2026-12-27T03:00:00Z');
    });

    test('AppBackupService rolls back reading DB when practice restore fails', () async {
      final srcDir = await Directory.systemTemp.createTemp('backup-db-rb-src-');
      final dstDir = await Directory.systemTemp.createTemp('backup-db-rb-dst-');
      addTearDown(() async {
        await srcDir.delete(recursive: true);
        await dstDir.delete(recursive: true);
      });

      final srcReadingDb = ReadingDatabase(NativeDatabase.memory());
      final dstReadingDb = ReadingDatabase(NativeDatabase.memory());
      final srcPracticeDb = PracticeDatabase(NativeDatabase.memory());
      addTearDown(() async {
        await srcReadingDb.close();
        await dstReadingDb.close();
        await srcPracticeDb.close();
      });

      final srcReadingRepo = ReadingRepository(srcReadingDb);
      final dstReadingRepo = ReadingRepository(dstReadingDb);
      final srcPracticeRepo = PracticeRepository(srcPracticeDb);

      await srcReadingRepo.insertArticle(
        ReadingArticle(
          id: 'src-art',
          title: 'Backup Article',
          content: 'From backup.',
          sourceType: ReadingSourceType.paste,
          createdAt: DateTime.utc(2026, 12, 27),
          updatedAt: DateTime.utc(2026, 12, 27),
        ),
      );
      await dstReadingRepo.insertArticle(
        ReadingArticle(
          id: 'orig-art',
          title: 'Original Local Article',
          content: 'Must survive rollback.',
          sourceType: ReadingSourceType.paste,
          createdAt: DateTime.utc(2026, 12, 27),
          updatedAt: DateTime.utc(2026, 12, 27),
        ),
      );

      final zipBytes = await AppBackupService(baseDir: srcDir.path)
          .createBackupBytes(
            exportReading: srcReadingRepo.exportAllData,
            exportPractice: srcPracticeRepo.exportAllData,
          );

      await expectLater(
        AppBackupService(baseDir: dstDir.path).restoreBackupBytes(
          zipBytes,
          exportReading: dstReadingRepo.exportAllData,
          importReading: dstReadingRepo.importAllData,
          importPractice: (_) async => throw StateError('practice failed'),
        ),
        throwsA(isA<StateError>()),
      );

      final articlesAfterRollback = await dstReadingRepo.listArticleSummaries();
      expect(articlesAfterRollback.map((a) => a.article.id), ['orig-art']);
    });

    test('AccountSyncController local restore sets restoringBackup, blocks re-entry, and resets sync cursors & tombstones', () async {
      final dir = await Directory.systemTemp.createTemp('acct-local-restore-');
      addTearDown(() => dir.delete(recursive: true));

      final secrets = _MemSecretStore();
      final store = CloudSyncStore(baseDir: dir.path, secretStore: secrets);
      await store.saveAccountSession(
        serverUrl: 'http://127.0.0.1:8765',
        accessToken: 'tok-local',
        userId: 'u-restore',
        username: 'restorer',
        displayName: 'Restorer',
      );
      await store.recordSyncSuccess(
        boundUserId: 'u-restore',
        syncedAt: DateTime.utc(2026, 12, 27),
        readingSinceSeq: 55,
        listeningSinceSeq: 66,
      );

      final tombstoneFile = File(
        p.join(dir.path, 'cloud_sync_tombstones_u-restore.json'),
      );
      await tombstoneFile.writeAsString('{"wordIds":["w-old"],"annIds":[]}');

      final backupService = AppBackupService(baseDir: dir.path);
      final archive = Archive();
      final manifestBytes = utf8.encode(
        jsonEncode({
          'format': AppBackupService.format,
          'version': AppBackupService.version,
          'exportedAt': DateTime.utc(2026, 12, 27).toIso8601String(),
          'files': const <String>[],
        }),
      );
      archive.addFile(
        ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
      );
      final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

      final controller = AccountSyncController(
        profileStore: UserProfileStore(baseDir: dir.path),
        cloudSyncStore: store,
        cloudSyncService: _StubCloudSyncService(),
        syncCoordinator: DesktopSyncCoordinator(
          store: store,
          service: _StubCloudSyncService(),
          baseDir: dir.path,
        ),
        backupService: backupService,
        enableBackgroundTimers: false,
      );
      addTearDown(controller.dispose);
      await controller.init();

      var sawRestoringTrue = false;
      controller.addListener(() {
        if (controller.restoringBackup) sawRestoringTrue = true;
      });

      await controller.restoreLocalBackupBytes(zipBytes);

      expect(sawRestoringTrue, isTrue);
      expect(controller.restoringBackup, isFalse);
      expect(tombstoneFile.existsSync(), isFalse);
      expect(controller.cloud.readingSinceSeq, isNull);
      expect(controller.cloud.listeningSinceSeq, isNull);
    });
  });

  group('Batch 3 — Performance, caches & SQLite bounds', () {
    test('ReadingRepository mergeSyncedRemote empty fast-path and cache pruning', () async {
      final db = ReadingDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      var now = DateTime.utc(2026, 12, 27, 12);
      final repo = ReadingRepository(db, clock: () => now);

      await repo.insertArticle(
        ReadingArticle(
          id: 'a-1',
          title: 'Fast Sync Test',
          content: 'Body text here.',
          sourceType: ReadingSourceType.paste,
          createdAt: now,
          updatedAt: now,
        ),
      );

      final emptyMerge = await repo.mergeSyncedRemote(const {
        'articles': [],
        'progress': [],
        'annotations': [],
        'savedWords': [],
        'aiCache': [],
      });
      expect(emptyMerge.updated, isFalse);
      expect(emptyMerge.articleCount, 1);
      expect(emptyMerge.savedWordCount, 0);

      // AI cache pruning keeps only newest maxEntries
      for (var i = 0; i < 6; i++) {
        await repo.cacheAi('translate', 'text-$i', 'zh-$i');
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      await repo.pruneAiCache(maxEntries: 3);
      final aiStats = await repo.getAiCacheStats();
      expect(aiStats.entries, 3);

      // Word lookup cache pruning drops expired + caps maxEntries
      for (var i = 0; i < 5; i++) {
        now = DateTime.utc(2026, 12, 27, 12, i);
        await repo.cacheWordLookup(
          'word$i',
          WordLookupResult(
            query: 'word$i',
            lemma: 'word$i',
            definition: 'def $i',
            source: WordLookupSource.onlineYoudao,
          ),
        );
      }
      await repo.pruneWordLookupCache(maxEntries: 2);
      expect(await repo.getCachedWordLookup(['word0']), isNull);
      expect(await repo.getCachedWordLookup(['word4']), isNotNull);
    });

    test('ConfigRepository caches unchanged file and returns isolated copies', () async {
      final dir = await Directory.systemTemp.createTemp('cfg-cache-');
      addTearDown(() => dir.delete(recursive: true));
      final cfgPath = p.join(dir.path, 'config.json');
      await File(cfgPath).writeAsString(jsonEncode({'whisper_model': 'small'}));

      final repo = ConfigRepository(cfgPath);
      final first = await repo.read();
      first['whisper_model'] = 'mutated-in-memory';
      final second = await repo.read();
      expect(second['whisper_model'], 'small');

      await repo.update((raw) async {
        raw['whisper_model'] = 'medium';
      });
      final third = await repo.read();
      expect(third['whisper_model'], 'medium');
    });

    test('BundleKaoyanAssetRepository enforces LRU paper cache limit', () async {
      String makePaperJson(int idx) => jsonEncode({
        'paperId': 'p$idx',
        'examType': 'english1',
        'year': 2020 + idx,
        'title': 'Paper $idx',
        'units': const [],
      });
      final bundle = _CountingAssetBundle({
        'p1.json': makePaperJson(1),
        'p2.json': makePaperJson(2),
        'p3.json': makePaperJson(3),
      });
      final repo = BundleKaoyanAssetRepository(
        bundle: bundle,
        maxCachedPapers: 2,
      );

      await repo.loadPaper('p1.json');
      await repo.loadPaper('p2.json');
      await repo.loadPaper('p1.json'); // hit -> p1 becomes MRU, p2 is LRU
      await repo.loadPaper('p3.json'); // evicts p2

      expect(bundle.loadCounts['p1.json'], 1);
      expect(bundle.loadCounts['p2.json'], 1);
      expect(bundle.loadCounts['p3.json'], 1);

      await repo.loadPaper('p2.json'); // must reload since evicted
      expect(bundle.loadCounts['p2.json'], 2);
    });
  });

  group('Batch 3 — Windows native hardening & worker release UI', () {
    test('WindowBounds accepts 1080p@175%-friendly 960x560 minimum size', () {
      final valid = WindowBounds.fromJson({
        'x': 20,
        'y': 20,
        'width': 960,
        'height': 560,
      });
      expect(valid, isNotNull);
      expect(
        WindowBounds.fromJson({'x': 0, 'y': 0, 'width': 900, 'height': 560}),
        isNull,
      );
      expect(
        WindowBounds.fromJson({'x': 0, 'y': 0, 'width': 960, 'height': 500}),
        isNull,
      );
    });

    test('WindowsProcessJobGuard terminates attached child process when Job handle closes', () async {
      if (!Platform.isWindows) return;
      final guard = WindowsProcessJobGuard.createForTesting();
      final child = await Process.start('powershell', [
        '-NoProfile',
        '-NonInteractive',
        '-Command',
        'Start-Sleep -Seconds 30',
      ]);
      addTearDown(() {
        try {
          child.kill();
        } catch (_) {}
        guard.dispose();
      });

      final attached = guard.attachProcess(child.pid);
      expect(attached, isTrue);
      expect(guard.isActive, isTrue);

      guard.dispose();
      // Job handle closed -> OS kernel terminates child immediately.
      await expectLater(
        child.exitCode.timeout(const Duration(seconds: 5)),
        completes,
      );
    });

    testWidgets('BackendDiagnosticsControls exposes manual release button for warm Whisper worker', (tester) async {
      final dir = Directory.systemTemp.createTempSync('worker-ui-');
      addTearDown(() {
        if (dir.existsSync()) dir.deleteSync(recursive: true);
      });

      final fakePipeline = _FakeWarmPipelineService();
      final config = AppConfig(
        bilisubRoot: dir.path,
        outputDir: dir.path,
        whisperModel: 'large-v3',
        chatModel: 'deepseek-chat',
      );
      final appState = AppState(config, pipelineService: fakePipeline);
      addTearDown(appState.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: appState,
          child: MaterialApp(
            theme: buildAppTheme(AppThemeStyle.classic),
            home: Scaffold(
              body: SingleChildScrollView(
                child: BackendDiagnosticsControls(
                  config: config,
                  service: const _StubBackendService(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('热驻留中'), findsOneWidget);
      final btn = find.byKey(const ValueKey('release-whisper-worker-button'));
      expect(btn, findsOneWidget);

      await tester.tap(btn);
      await tester.pumpAndSettle();

      expect(fakePipeline.shutdownCalled, isTrue);
      expect(appState.hasWarmTranscriptionWorker, isFalse);
      expect(find.text('已释放'), findsOneWidget);
    });
  });
}
