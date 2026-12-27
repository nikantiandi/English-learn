import 'dart:io';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart';
import 'package:bilisub_studio/reading/domain/vocab_review.dart';
import 'package:bilisub_studio/screens/profile_view.dart';
import 'package:bilisub_studio/services/account_sync_controller.dart';
import 'package:bilisub_studio/services/app_backup_service.dart';
import 'package:bilisub_studio/services/cloud_sync_service.dart';
import 'package:bilisub_studio/services/cloud_sync_store.dart';
import 'package:bilisub_studio/services/desktop_sync_coordinator.dart';
import 'package:bilisub_studio/services/listening_progress_service.dart';
import 'package:bilisub_studio/services/user_profile_store.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/sidebar.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

import 'support/memory_secret_store.dart';

class _InMemoryUserProfileStore extends UserProfileStore {
  int loadCalls = 0;
  UserProfile _current = const UserProfile();

  @override
  Future<UserProfile> load() async {
    loadCalls++;
    return _current;
  }

  @override
  Future<UserProfile> save(UserProfile profile) async {
    _current = profile.copyWith(
      nickname: profile.effectiveNickname,
      bio: profile.effectiveBio,
      avatarColorIndex: profile.safeColorIndex,
      createdAt: profile.createdAt ?? DateTime.utc(2026, 12, 1),
    );
    return _current;
  }
}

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
  Future<CloudSyncSettings> setAutoSyncEnabled(bool enabled) async {
    _current = _current.copyWith(autoSyncEnabled: enabled);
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

class _FakeDesktopSyncCoordinator extends DesktopSyncCoordinator {
  _FakeDesktopSyncCoordinator({required super.store, required super.service});

  @override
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
    final settings = await store.load();
    final now = DateTime.now().toUtc();
    if (settings.userId != null && settings.userId!.isNotEmpty) {
      await store.recordSyncSuccess(
        boundUserId: settings.userId!,
        syncedAt: now,
      );
    }
    return DesktopSyncResult(
      articleCount: 8,
      savedWordCount: 42,
      syncedEpisodes: 1,
      syncedAt: now,
    );
  }
}

class _FakeCloudSyncService extends CloudSyncService {
  int loginCalls = 0;
  int registerCalls = 0;
  int statusCalls = 0;
  int readingSyncCalls = 0;
  int listeningSyncCalls = 0;
  Map<String, dynamic>? nextReadingResponse;

  @override
  Future<CloudAuthResult> login({
    required String serverUrl,
    required String username,
    required String password,
    String deviceName = 'Windows Desktop',
  }) async {
    loginCalls++;
    return CloudAuthResult(
      accessToken: 'tok-login-1',
      userId: 'user-alice',
      username: username,
      displayName: 'Alice',
    );
  }

  @override
  Future<CloudAuthResult> register({
    required String serverUrl,
    required String username,
    required String password,
    String displayName = '',
    String inviteCode = '',
    String deviceName = 'Windows Desktop',
  }) async {
    registerCalls++;
    return CloudAuthResult(
      accessToken: 'tok-reg-1',
      userId: 'user-reg',
      username: username,
      displayName: displayName.isEmpty ? username : displayName,
    );
  }

  @override
  Future<void> logout({
    required String serverUrl,
    required String token,
  }) async {}

  @override
  Future<CloudStatus> testConnection({
    required String serverUrl,
    required String token,
  }) async {
    statusCalls++;
    return CloudStatus(
      backup: CloudBackupMeta(
        uploadedAt: DateTime.utc(2026, 12, 24, 10, 0),
        exportedAt: DateTime.utc(2026, 12, 24, 10, 0),
        sha256: 'abc',
        sizeBytes: 245760,
      ),
      episodeCount: 3,
      storageUsageBytes: 12 * 1024 * 1024,
      storageQuotaBytes: 500 * 1024 * 1024,
      articleCount: 8,
      savedWordCount: 42,
    );
  }

  @override
  Future<Map<String, dynamic>> syncReading({
    required String serverUrl,
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    readingSyncCalls++;
    if (nextReadingResponse != null) {
      return nextReadingResponse!;
    }
    return {
      'articles': payload['articles'] ?? const [],
      'progress': payload['progress'] ?? const [],
      'annotations': payload['annotations'] ?? const [],
      'savedWords': payload['savedWords'] ?? const [],
      'aiCache': payload['aiCache'] ?? const [],
    };
  }

  @override
  Future<Map<String, dynamic>> syncListening({
    required String serverUrl,
    required String token,
    required Map<String, dynamic> payload,
  }) async {
    listeningSyncCalls++;
    return {'progress': payload['progress'] ?? const []};
  }
}

AppConfig _testConfig(Directory dir) {
  return AppConfig(
    bilisubRoot: dir.path,
    outputDir: p.join(dir.path, 'output'),
    whisperModel: 'large-v3',
    chatModel: 'deepseek-chat',
  );
}

void main() {
  test('UserProfileStore persists profile fields and manages imported avatars', () async {
    final tempDir = await Directory.systemTemp.createTemp('profile_store_test_');
    addTearDown(() => tempDir.delete(recursive: true));

    final store = UserProfileStore(baseDir: tempDir.path);
    final initial = await store.load();
    expect(initial.effectiveNickname, UserProfile.defaultNickname);

    final src1 = File(p.join(tempDir.path, 'src1.png'))..writeAsBytesSync([1, 2, 3]);
    final src2 = File(p.join(tempDir.path, 'src2.png'))..writeAsBytesSync([4, 5, 6]);

    final copied1 = await store.importAvatarImage(src1.path);
    expect(File(copied1).existsSync(), isTrue);

    await store.save(
      UserProfile(
        nickname: '小王',
        bio: '每日精听 20 分钟',
        avatarColorIndex: 3,
        avatarImagePath: copied1,
      ),
    );
    final loaded = await store.load();
    expect(loaded.nickname, '小王');
    expect(loaded.bio, '每日精听 20 分钟');
    expect(loaded.avatarColorIndex, 3);
    expect(loaded.avatarImagePath, copied1);

    final copied2 = await store.importAvatarImage(
      src2.path,
      previousManagedPath: copied1,
    );
    expect(File(copied2).existsSync(), isTrue);
    expect(File(copied1).existsSync(), isFalse);
  });

  test('AccountSyncController auto-syncs on reading change without closing active article', () async {
    final tempDir = await Directory.systemTemp.createTemp('auto_sync_test_');
    addTearDown(() => tempDir.delete(recursive: true));

    final secretStore = MemorySecretStore();
    final cloudStore = CloudSyncStore(
      baseDir: tempDir.path,
      secretStore: secretStore,
    );
    final profileStore = UserProfileStore(baseDir: tempDir.path);
    final cloudService = _FakeCloudSyncService();
    final coordinator = DesktopSyncCoordinator(
      store: cloudStore,
      service: cloudService,
      baseDir: tempDir.path,
    );
    final appState = AppState(_testConfig(tempDir));
    final reading = ReadingController(
      db: ReadingDatabase(NativeDatabase.memory()),
      seedSampleArticles: false,
    );
    await reading.init();
    addTearDown(() async {
      reading.dispose();
    });

    final article = await reading.importText(
      title: 'Test Essay',
      content: 'First paragraph about English learning.\n\nSecond paragraph.',
    );
    await reading.openArticle(article.id);
    expect(reading.activeArticle?.id, article.id);

    final controller = AccountSyncController(
      profileStore: profileStore,
      cloudSyncStore: cloudStore,
      cloudSyncService: cloudService,
      syncCoordinator: coordinator,
      backupService: AppBackupService(baseDir: tempDir.path),
      enableBackgroundTimers: false,
      debounceDuration: const Duration(milliseconds: 60),
      focusCooldown: const Duration(milliseconds: 120),
    );
    controller.attachDataSources(appState: appState, reading: reading);
    addTearDown(controller.dispose);
    await controller.init();

    // Login triggers initial sync + status fetch
    await controller.authenticate(
      registerMode: false,
      serverUrl: 'http://47.93.63.138:8765',
      username: 'alice',
      password: 'password123',
    );
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(controller.isLoggedIn, isTrue);
    expect(controller.displayName, 'Alice');
    expect(cloudService.readingSyncCalls, 1);

    // Simulate remote adding a saved word while desktop article is open
    final nowIso = DateTime.now().toUtc().toIso8601String();
    cloudService.nextReadingResponse = {
      'articles': [
        {
          'id': article.id,
          'title': article.title,
          'content': article.content,
          'sourceType': 'paste',
          'wordCount': article.wordCount,
          'createdAt': article.createdAt.toUtc().toIso8601String(),
          'updatedAt': article.updatedAt.toUtc().toIso8601String(),
        },
      ],
      'progress': const [],
      'annotations': const [],
      'savedWords': [
        {
          'id': 'remote-word-1',
          'articleId': article.id,
          'sourceType': 'reading',
          'sourceId': article.id,
          'lemma': 'resilient',
          'definition': 'adj. 有韧性的',
          'sentence': 'First paragraph about English learning.',
          'paragraphIndex': 0,
          'createdAt': nowIso,
          'updatedAt': nowIso,
        },
      ],
      'aiCache': const [],
    };

    // Local reading mutation schedules debounced auto-sync
    await reading.saveProgress(
      articleId: article.id,
      paragraphIndex: 1,
      percent: 0.5,
    );
    await Future<void>.delayed(const Duration(milliseconds: 140));
    expect(cloudService.readingSyncCalls, 2);
    // Active article stays open after non-disruptive remote merge!
    expect(reading.activeArticle?.id, article.id);
    expect(reading.savedWords.any((w) => w.word.lemma == 'resilient'), isTrue);

    // Pause auto-sync and verify window focus does NOT trigger sync
    await controller.setAutoSyncEnabled(false);
    await Future<void>.delayed(const Duration(milliseconds: 140));
    final countBeforeFocus = cloudService.readingSyncCalls;
    controller.onWindowFocused();
    await Future<void>.delayed(const Duration(milliseconds: 40));
    expect(cloudService.readingSyncCalls, countBeforeFocus);
  });

  testWidgets(
    'ProfileView and Sidebar reflect profile edits, cloud login, auto-sync toggle, and tabs',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 860));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final cloudStore = _InMemoryCloudSyncStore();
      final profileStore = _InMemoryUserProfileStore();
      final cloudService = _FakeCloudSyncService();
      const config = AppConfig(
        bilisubRoot: AppConfig.defaultRoot,
        outputDir: r'D:\BiliSub\output',
        whisperModel: 'large-v3',
        chatModel: 'deepseek-chat',
      );
      final appState = AppState(config)
        ..view = AppView.profile
        ..libraryLoading = false
        ..episodes = [
          Episode(
            dirPath: r'D:\BiliSub\output\BBC\Ep1',
            series: 'BBC',
            folder: 'Ep1',
            sentencesPath: 's.json',
            translatedPath: 't.json',
            audioPath: 'a.mp3',
            updatedAt: DateTime(2026, 12, 20),
          ),
        ];

      final controller = AccountSyncController(
        profileStore: profileStore,
        cloudSyncStore: cloudStore,
        cloudSyncService: cloudService,
        syncCoordinator: _FakeDesktopSyncCoordinator(
          store: cloudStore,
          service: cloudService,
        ),
        backupService: AppBackupService(baseDir: r'D:\BiliSub\output'),
        enableBackgroundTimers: false,
      );
      controller.attachDataSources(appState: appState);
      await controller.init();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(value: appState),
            ChangeNotifierProvider<AccountSyncController>.value(
              value: controller,
            ),
          ],
          child: MaterialApp(
            theme: buildAppTheme(AppThemeStyle.classic),
            home: const Scaffold(
              body: Row(
                children: [
                  Sidebar(),
                  Expanded(child: ProfileView()),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Local account state visible in both ProfileView and Sidebar
      expect(find.text('英语学习者'), findsAtLeastNWidgets(2));
      expect(find.text('本地账号'), findsAtLeastNWidgets(2));

      // Edit local profile via modal dialog
      await tester.tap(find.byKey(const ValueKey('profile-edit-button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('edit-profile-nickname-field')),
        '林同学',
      );
      await tester.enterText(
        find.byKey(const ValueKey('edit-profile-bio-field')),
        '2027 考研英语一冲刺',
      );
      await tester.tap(find.byKey(const ValueKey('edit-profile-save-button')));
      await tester.pumpAndSettle();

      expect(find.text('林同学'), findsAtLeastNWidgets(2));
      expect(find.text('2027 考研英语一冲刺'), findsAtLeastNWidgets(1));

      // Login cloud account via modal dialog
      await tester.tap(find.byKey(const ValueKey('profile-login-button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('auth-dialog-username')),
        'alice',
      );
      await tester.enterText(
        find.byKey(const ValueKey('auth-dialog-password')),
        'secret123',
      );
      await tester.tap(find.byKey(const ValueKey('auth-dialog-submit')));
      await tester.pumpAndSettle();

      expect(cloudService.loginCalls, 1);
      expect(find.text('@alice'), findsAtLeastNWidgets(1));
      expect(
        find.byKey(const ValueKey('profile-auto-sync-toggle')),
        findsOneWidget,
      );
      expect(find.text('@alice · 已同步'), findsOneWidget);

      // Toggle auto-sync off
      await tester.tap(find.byKey(const ValueKey('profile-auto-sync-toggle')));
      await tester.pumpAndSettle();
      expect(controller.autoSyncEnabled, isFalse);
      expect(find.text('@alice · 手动同步'), findsOneWidget);

      // Switch to Stats tab and exercise usage stats panel
      await tester.tap(find.byKey(const ValueKey('profile-tab-stats')));
      await tester.pumpAndSettle();
      expect(find.text('累计打卡'), findsOneWidget);
      expect(find.byKey(const ValueKey('usage-stats-panel')), findsOneWidget);
      expect(find.text('学习统计'), findsOneWidget);
      expect(find.text('听力精听'), findsAtLeastNWidgets(1));
      expect(find.text('学习总时长 · 按日'), findsOneWidget);

      // Switch module to 听力精听 -> action button & footer update
      await tester.tap(
        find.byKey(const ValueKey('usage-stats-module-listening')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('usage-stats-action-button')),
        findsOneWidget,
      );
      expect(find.text('精听材料 1 篇'), findsOneWidget);
      expect(find.text('覆盖系列 1 个'), findsOneWidget);

      // Switch KPI metric tab to 材料更新
      await tester.tap(
        find.byKey(const ValueKey('usage-stats-kpi-listen-materials')),
      );
      await tester.pumpAndSettle();
      expect(find.text('材料更新 · 按日'), findsOneWidget);

      // Switch time range to 近 30 天
      await tester.tap(
        find.byKey(const ValueKey('usage-stats-range-button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('usage-stats-range-30')));
      await tester.pumpAndSettle();
      expect(find.text('近 30 天'), findsAtLeastNWidgets(1));

      // Collapse and re-expand chart
      await tester.tap(
        find.byKey(const ValueKey('usage-stats-chart-toggle')),
      );
      await tester.pumpAndSettle();
      expect(find.text('材料更新 · 按日'), findsNothing);
      await tester.tap(
        find.byKey(const ValueKey('usage-stats-chart-toggle')),
      );
      await tester.pumpAndSettle();
      expect(find.text('材料更新 · 按日'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('profile-tab-data')));
      await tester.pumpAndSettle();
      expect(find.text('本地全量备份'), findsOneWidget);
      expect(find.byKey(const ValueKey('profile-backup-export')), findsOneWidget);
    },
  );

  testWidgets(
    'ProfileView renders cleanly across dark theme and compact desktop width',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 680));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final cloudStore = _InMemoryCloudSyncStore();
      await cloudStore.saveAccountSession(
        serverUrl: 'http://47.93.63.138:8765',
        accessToken: 'tok-dark',
        userId: 'user-dark',
        username: 'nightowl',
        displayName: 'Night Owl',
      );
      final profileStore = _InMemoryUserProfileStore();
      final cloudService = _FakeCloudSyncService();
      const config = AppConfig(
        bilisubRoot: AppConfig.defaultRoot,
        outputDir: r'D:\BiliSub\output',
        whisperModel: 'large-v3',
        chatModel: 'deepseek-chat',
      );
      final appState = AppState(config)
        ..view = AppView.profile
        ..libraryLoading = false;

      final controller = AccountSyncController(
        profileStore: profileStore,
        cloudSyncStore: cloudStore,
        cloudSyncService: cloudService,
        syncCoordinator: _FakeDesktopSyncCoordinator(
          store: cloudStore,
          service: cloudService,
        ),
        backupService: AppBackupService(baseDir: r'D:\BiliSub\output'),
        enableBackgroundTimers: false,
      );
      controller.attachDataSources(appState: appState);
      await controller.init();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<AppState>.value(value: appState),
            ChangeNotifierProvider<AccountSyncController>.value(
              value: controller,
            ),
          ],
          child: MaterialApp(
            theme: buildAppTheme(AppThemeStyle.graphiteDark),
            home: const Scaffold(
              body: Row(
                children: [
                  Sidebar(),
                  Expanded(child: ProfileView()),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Night Owl'), findsAtLeastNWidgets(2));
      expect(find.text('@nightowl'), findsAtLeastNWidgets(1));
      expect(tester.takeException(), isNull);
    },
  );

  test('AccountSyncController.init coalesces concurrent and repeated calls', () async {
    final profileStore = _InMemoryUserProfileStore();
    final cloudStore = _InMemoryCloudSyncStore();
    final cloudService = _FakeCloudSyncService();
    final controller = AccountSyncController(
      profileStore: profileStore,
      cloudSyncStore: cloudStore,
      cloudSyncService: cloudService,
      syncCoordinator: _FakeDesktopSyncCoordinator(
        store: cloudStore,
        service: cloudService,
      ),
      backupService: AppBackupService(baseDir: r'D:\BiliSub\output'),
      enableBackgroundTimers: false,
    );
    addTearDown(controller.dispose);

    await Future.wait([controller.init(), controller.init()]);
    await controller.init();

    expect(profileStore.loadCalls, 1);
  });
}
