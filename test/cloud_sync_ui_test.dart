import 'dart:typed_data';

import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/services/cloud_sync_service.dart';
import 'package:bilisub_studio/services/cloud_sync_store.dart';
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
  Future<CloudSyncSettings> save({
    required String serverUrl,
    String? token,
    bool clearToken = false,
  }) async {
    final normalized = serverUrl.trim().isEmpty
        ? ''
        : normalizeCloudServerUrl(serverUrl);
    if (clearToken) {
      _token = null;
    } else if (token != null && token.trim().isNotEmpty) {
      _token = token.trim();
    }
    _current = _current.copyWith(
      serverUrl: normalized,
      hasToken: _token != null && _token!.isNotEmpty,
    );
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
}

class _FakeCloudSyncService extends CloudSyncService {
  int testCalls = 0;
  int uploadCalls = 0;
  int downloadCalls = 0;
  Uint8List? uploadedBytes;

  @override
  Future<CloudStatus> testConnection({
    required String serverUrl,
    required String token,
  }) async {
    testCalls++;
    return CloudStatus(
      backup: CloudBackupMeta(
        uploadedAt: DateTime.utc(2026, 12, 23, 14, 0),
        exportedAt: DateTime.utc(2026, 12, 23, 13, 59),
        sha256: 'abc123',
        sizeBytes: 2048,
      ),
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
      uploadedAt: DateTime.utc(2026, 12, 23, 15, 0),
      exportedAt: DateTime.utc(2026, 12, 23, 15, 0),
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
    'CloudSyncCard saves config, tests connection, uploads and restores backup',
    (WidgetTester tester) async {
      final store = _InMemoryCloudSyncStore();
      final service = _FakeCloudSyncService();
      Uint8List? restoredBytes;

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
        find.byKey(const ValueKey('cloud-sync-token-field')),
        'my-personal-token',
      );
      await tester.tap(find.byKey(const ValueKey('cloud-sync-save-test')));
      await tester.pumpAndSettle();

      expect(service.testCalls, 1);
      expect(find.textContaining('连接成功'), findsOneWidget);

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
        updatedAt: DateTime(2026, 12, 23),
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
