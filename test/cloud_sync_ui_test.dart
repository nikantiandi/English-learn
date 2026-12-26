import 'dart:typed_data';

import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/services/cloud_sync_service.dart';
import 'package:bilisub_studio/services/cloud_sync_store.dart';
import 'package:bilisub_studio/services/desktop_sync_coordinator.dart';
import 'package:bilisub_studio/widgets/cloud_sync_card.dart';
import 'package:bilisub_studio/widgets/study/study_header.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _InMemoryCloudSyncStore extends CloudSyncStore {
  CloudSyncSettings _current = const CloudSyncSettings();
  String? _token;

  @override
  Future<CloudSyncSettings> load() async => _current;

  @override
  Future<String?> readToken() async => _token;

  @override
  Future<CloudSyncSettings> saveAccountSession({
    required String serverUrl,
    required String accessToken,
    required String userId,
    required String username,
    required String displayName,
  }) async {
    _token = accessToken;
    _current = _current.copyWith(
      serverUrl: normalizeCloudServerUrl(serverUrl),
      hasToken: true,
      userId: userId,
      username: username,
      displayName: displayName,
    );
    return _current;
  }

  @override
  Future<CloudSyncSettings> clearAccountSession() async {
    _token = null;
    _current = _current.copyWith(hasToken: false, clearAccount: true);
    return _current;
  }

  @override
  Future<CloudSyncSettings> recordBackupSuccess({
    required DateTime syncedAt,
    required String sha256,
    required int sizeBytes,
  }) async {
    _current = _current.copyWith(
      lastBackupAt: syncedAt.toUtc(),
      lastBackupSha256: sha256,
      lastBackupSizeBytes: sizeBytes,
    );
    return _current;
  }

  @override
  Future<CloudSyncSettings> recordSyncSuccess({
    required String boundUserId,
    required DateTime syncedAt,
    int? readingSinceSeq,
    int? listeningSinceSeq,
  }) async {
    _current = _current.copyWith(
      boundUserId: boundUserId,
      lastReadingSyncAt: syncedAt.toUtc(),
      lastListeningSyncAt: syncedAt.toUtc(),
      readingSinceSeq: readingSinceSeq,
      listeningSinceSeq: listeningSinceSeq,
    );
    return _current;
  }
}

class _FakeCloudSyncService extends CloudSyncService {
  int loginCalls = 0;
  int uploadCalls = 0;
  int downloadCalls = 0;
  int syncCalls = 0;
  Uint8List? uploadedBytes;

  @override
  Future<CloudAuthResult> login({
    required String serverUrl,
    required String username,
    required String password,
    String deviceName = 'Windows Desktop',
  }) async {
    loginCalls++;
    return CloudAuthResult(
      accessToken: 'tok-desktop-1',
      userId: 'u-1',
      username: username,
      displayName: 'Alice',
    );
  }

  @override
  Future<CloudStatus> testConnection({
    required String serverUrl,
    required String token,
  }) async {
    return CloudStatus(
      backup: null,
      episodeCount: 2,
      storageUsageBytes: 1024 * 1024,
    );
  }

  @override
  Future<CloudBackupMeta> uploadBackup({
    required String serverUrl,
    required String token,
    required Uint8List zipBytes,
  }) async {
    uploadCalls++;
    uploadedBytes = zipBytes;
    return CloudBackupMeta(
      uploadedAt: DateTime.utc(2026, 12, 24, 5, 0),
      exportedAt: DateTime.utc(2026, 12, 24, 5, 0),
      sha256: 'sha-new',
      sizeBytes: zipBytes.length,
    );
  }

  @override
  Future<Uint8List> downloadLatestBackup({
    required String serverUrl,
    required String token,
  }) async {
    downloadCalls++;
    return Uint8List.fromList([80, 75, 3, 4, 9, 9]);
  }
}

void main() {
  testWidgets(
    'CloudSyncCard supports account login, bidirectional sync, backup upload & restore',
    (WidgetTester tester) async {
      final store = _InMemoryCloudSyncStore();
      final service = _FakeCloudSyncService();
      Uint8List? restoredBytes;
      var syncTriggered = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CloudSyncCard(
                store: store,
                service: service,
                onCreateBackupBytes: () async =>
                    Uint8List.fromList([80, 75, 3, 4]),
                onRestoreBackupBytes: (bytes) async => restoredBytes = bytes,
                onBidirectionalSync: ({bool allowAccountRebind = false}) async {
                  syncTriggered++;
                  return DesktopSyncResult(
                    articleCount: 3,
                    savedWordCount: 12,
                    syncedEpisodes: 1,
                    syncedAt: DateTime.utc(2026, 12, 24, 5, 0),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('cloud-sync-url-field')),
        'http://47.93.63.138:8765/',
      );
      await tester.enterText(
        find.byKey(const ValueKey('cloud-sync-username-field')),
        'alice',
      );
      await tester.enterText(
        find.byKey(const ValueKey('cloud-sync-password-field')),
        'password123',
      );
      await tester.tap(find.byKey(const ValueKey('cloud-sync-auth-submit')));
      await tester.pumpAndSettle();

      expect(service.loginCalls, 1);
      expect(find.textContaining('@alice'), findsAtLeastNWidgets(1));

      await tester.tap(find.byKey(const ValueKey('cloud-sync-bidirectional')));
      await tester.pumpAndSettle();
      expect(syncTriggered, 1);

      await tester.tap(find.byKey(const ValueKey('cloud-sync-upload')));
      await tester.pumpAndSettle();
      expect(service.uploadCalls, 1);
      expect(service.uploadedBytes, Uint8List.fromList([80, 75, 3, 4]));

      await tester.tap(find.byKey(const ValueKey('cloud-sync-restore')));
      await tester.pumpAndSettle();
      expect(find.text('从云端恢复学习数据'), findsOneWidget);
      await tester.tap(find.text('确认恢复'));
      await tester.pumpAndSettle();

      expect(service.downloadCalls, 1);
      expect(restoredBytes, Uint8List.fromList([80, 75, 3, 4, 9, 9]));
    },
  );

  testWidgets(
    'CloudSyncCard blocks backup restore on switched account until confirmed',
    (WidgetTester tester) async {
      final store = _InMemoryCloudSyncStore();
      await store.saveAccountSession(
        serverUrl: 'http://47.93.63.138:8765',
        accessToken: 'tok-b',
        userId: 'user-b',
        username: 'bob',
        displayName: 'Bob',
      );
      await store.recordSyncSuccess(
        boundUserId: 'user-a',
        syncedAt: DateTime.utc(2026, 12, 24, 1, 0),
      );
      final service = _FakeCloudSyncService();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CloudSyncCard(
                store: store,
                service: service,
                onCreateBackupBytes: () async => Uint8List.fromList([1]),
                onRestoreBackupBytes: (_) async {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('cloud-sync-restore')));
      await tester.pumpAndSettle();

      // Account-switch guard MUST trigger before restore proceeds
      expect(find.text('检测到切换了云端账号'), findsOneWidget);
      await tester.tap(find.text('取消'));
      await tester.pumpAndSettle();
      expect(service.downloadCalls, 0);
    },
  );

  testWidgets(
    'StudyHeader shows push-to-cloud action and disables while pushing',
    (WidgetTester tester) async {
      var tapped = 0;
      final episode = Episode(
        dirPath: 'C:/tmp/ep1',
        series: 'Culips',
        folder: 'Episode 259',
        sentencesPath: 'C:/tmp/ep1/sentences.json',
        translatedPath: 'C:/tmp/ep1/translated.json',
        audioPath: 'C:/tmp/ep1/audio.m4a',
        updatedAt: DateTime(2026, 12, 24),
      );

      Widget buildHeader({required bool pushing}) {
        return MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 1100,
              child: StudyHeader(
                episode: episode,
                sentenceCount: 12,
                duration: const Duration(minutes: 5),
                progressPercent: 20,
                completed: false,
                starredCount: 0,
                onlyStarred: false,
                hasProgress: true,
                switching: false,
                pushingCloud: pushing,
                onPushCloud: () => tapped++,
                onBack: () {},
                onToggleStarFilter: () {},
                onRestart: () {},
                onImportReading: () {},
                onOpenFiles: () {},
              ),
            ),
          ),
        );
      }

      await tester.pumpWidget(buildHeader(pushing: false));
      final pushBtn = find.byKey(const ValueKey('study-push-cloud'));
      expect(pushBtn, findsOneWidget);
      await tester.tap(pushBtn);
      expect(tapped, 1);

      await tester.pumpWidget(buildHeader(pushing: true));
      await tester.tap(pushBtn);
      expect(tapped, 1);
    },
  );
}
