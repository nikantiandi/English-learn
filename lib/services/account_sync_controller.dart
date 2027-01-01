import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../podcast/podcast_controller.dart';
import '../practice/application/practice_controller.dart';
import '../reading/application/reading_controller.dart';
import '../reading/services/vocab_review_store.dart';
import '../state/app_state.dart';
import 'ai_usage_store.dart';
import 'app_backup_service.dart';
import 'app_logger.dart';
import 'cloud_sync_service.dart';
import 'cloud_sync_store.dart';
import 'desktop_sync_coordinator.dart';
import 'user_profile_store.dart';

enum AccountSyncState {
  localOnly,
  syncing,
  synced,
  paused,
  needsConfirm,
  error,
}

/// 应用级账号、本地资料与后台自动云同步控制器。
///
/// 统一驱动侧栏账号入口与账号中心页面，并在登录后提供：
/// - 启动自动拉取合并
/// - 窗口切回前台自动同步（带冷却）
/// - 阅读/积累本/精听进度变更后的防抖自动同步
/// - 定时保底同步
class AccountSyncController extends ChangeNotifier {
  AccountSyncController({
    UserProfileStore? profileStore,
    CloudSyncStore? cloudSyncStore,
    CloudSyncService? cloudSyncService,
    DesktopSyncCoordinator? syncCoordinator,
    AppBackupService? backupService,
    bool? enableBackgroundTimers,
    this.debounceDuration = const Duration(seconds: 12),
    this.focusCooldown = const Duration(seconds: 60),
    this.periodicInterval = const Duration(minutes: 5),
    this.startupSyncDelay = const Duration(seconds: 2),
  }) : _profileStore = profileStore ?? UserProfileStore(),
       _cloudSyncStore = cloudSyncStore ?? CloudSyncStore(),
       _cloudSyncService = cloudSyncService ?? CloudSyncService(),
       _backupService = backupService ?? AppBackupService(),
       _enableBackgroundTimers =
           enableBackgroundTimers ?? !Platform.environment.containsKey('FLUTTER_TEST') {
    _syncCoordinator =
        syncCoordinator ??
        DesktopSyncCoordinator(
          store: _cloudSyncStore,
          service: _cloudSyncService,
        );
  }

  static const String defaultServerUrl = 'http://47.93.63.138:8765';

  final UserProfileStore _profileStore;
  final CloudSyncStore _cloudSyncStore;
  final CloudSyncService _cloudSyncService;
  late final DesktopSyncCoordinator _syncCoordinator;
  final AppBackupService _backupService;
  final bool _enableBackgroundTimers;

  final Duration debounceDuration;
  final Duration focusCooldown;
  final Duration periodicInterval;
  final Duration startupSyncDelay;

  AppState? _appState;
  ReadingController? _reading;
  PracticeController? _practice;
  PodcastController? _podcast;
  VocabReviewStore? _vocabReviewStore;
  AiUsageStore? _aiUsageStore;

  int _lastListeningRev = 0;
  int _lastReadingRev = 0;
  int _lastVocabReviewRev = 0;
  int _sessionEpoch = 0;

  UserProfile profile = const UserProfile();
  CloudSyncSettings cloud = const CloudSyncSettings();
  CloudStatus? cloudStatus;

  bool initialized = false;
  bool authenticating = false;
  bool syncing = false;
  bool uploadingBackup = false;
  bool restoringBackup = false;
  bool refreshingStatus = false;
  bool needsAccountRebindConfirmation = false;

  String? statusMessage;
  bool statusIsError = false;
  DateTime? _lastSyncAttemptAt;
  bool _pendingFollowUpSync = false;
  bool _disposed = false;
  Future<void>? _initFuture;

  Timer? _startupTimer;
  Timer? _debounceTimer;
  Timer? _periodicTimer;

  bool get busy =>
      authenticating || syncing || uploadingBackup || restoringBackup;

  bool get isLoggedIn => cloud.isLoggedIn;
  bool get autoSyncEnabled => cloud.autoSyncEnabled;
  String get dataDirectory => _backupService.dataDirectory;
  String get effectiveServerUrl =>
      cloud.serverUrl.isNotEmpty ? cloud.serverUrl : defaultServerUrl;

  String get displayName {
    if (!profile.isDefaultNickname) {
      return profile.effectiveNickname;
    }
    if (cloud.isLoggedIn) {
      final remoteName = cloud.displayName?.trim();
      if (remoteName != null && remoteName.isNotEmpty) return remoteName;
      final remoteUser = cloud.username?.trim();
      if (remoteUser != null && remoteUser.isNotEmpty) return remoteUser;
    }
    return profile.effectiveNickname;
  }

  String get handleLabel =>
      cloud.isLoggedIn && (cloud.username?.isNotEmpty ?? false)
      ? '@${cloud.username}'
      : '本地账号';

  String get deviceName {
    try {
      final host = Platform.localHostname.trim();
      if (host.isNotEmpty) return '$host · Windows';
    } catch (_) {}
    return '这台 Windows 电脑';
  }

  DateTime? get lastSyncedAt {
    final a = cloud.lastReadingSyncAt;
    final b = cloud.lastListeningSyncAt;
    if (a == null) return b;
    if (b == null) return a;
    return a.isAfter(b) ? a : b;
  }

  AccountSyncState get syncState {
    if (!cloud.isLoggedIn) return AccountSyncState.localOnly;
    if (syncing) return AccountSyncState.syncing;
    if (needsAccountRebindConfirmation) return AccountSyncState.needsConfirm;
    if (statusIsError && statusMessage != null) return AccountSyncState.error;
    if (!cloud.autoSyncEnabled) return AccountSyncState.paused;
    return AccountSyncState.synced;
  }

  void attachDataSources({
    required AppState appState,
    ReadingController? reading,
    PracticeController? practice,
    PodcastController? podcast,
    VocabReviewStore? vocabReviewStore,
    AiUsageStore? aiUsageStore,
  }) {
    if (!identical(_appState, appState)) {
      _appState?.removeListener(_onAppStateChanged);
      _appState = appState;
      _lastListeningRev = appState.listeningSyncRevision;
      appState.addListener(_onAppStateChanged);
    }
    if (!identical(_reading, reading)) {
      _reading?.removeListener(_onReadingChanged);
      _reading = reading;
      _lastReadingRev = reading?.syncRevision ?? 0;
      reading?.addListener(_onReadingChanged);
    }
    if (!identical(_vocabReviewStore, vocabReviewStore)) {
      _vocabReviewStore?.removeListener(_onVocabReviewChanged);
      _vocabReviewStore = vocabReviewStore;
      _lastVocabReviewRev = vocabReviewStore?.syncRevision ?? 0;
      vocabReviewStore?.addListener(_onVocabReviewChanged);
    }
    _aiUsageStore = aiUsageStore;
    _practice = practice;
    _podcast = podcast;
  }

  Future<void> init() {
    final existing = _initFuture;
    if (existing != null) return existing;
    final future = _runInit();
    _initFuture = future;
    return future;
  }

  Future<void> _runInit() async {
    try {
      final results = await Future.wait<Object>([
        _profileStore.load(),
        _cloudSyncStore.load(),
      ]);
      if (_disposed) return;
      profile = results[0] as UserProfile;
      cloud = results[1] as CloudSyncSettings;
      needsAccountRebindConfirmation = _hasUnboundAccountMismatch(cloud);
    } catch (error, stack) {
      AppLogger.write('AccountSyncController.init', error, stack);
    } finally {
      initialized = true;
      _safeNotify();
    }

    if (_disposed || !cloud.isLoggedIn) return;
    _configurePeriodicTimer();
    if (_enableBackgroundTimers) {
      unawaited(refreshCloudStatus(silent: true));
      if (cloud.autoSyncEnabled && !needsAccountRebindConfirmation) {
        _startupTimer?.cancel();
        _startupTimer = Timer(startupSyncDelay, () {
          if (_disposed || !cloud.isLoggedIn || !cloud.autoSyncEnabled) return;
          unawaited(syncNow(silent: true));
        });
      }
    }
  }

  bool _hasUnboundAccountMismatch(CloudSyncSettings settings) {
    final userId = settings.userId;
    final bound = settings.boundUserId;
    return settings.isLoggedIn &&
        userId != null &&
        userId.isNotEmpty &&
        bound != null &&
        bound.isNotEmpty &&
        bound != userId;
  }

  void _onAppStateChanged() {
    final app = _appState;
    if (app == null || _disposed) return;
    final rev = app.listeningSyncRevision;
    if (rev != _lastListeningRev) {
      _lastListeningRev = rev;
      scheduleAutoSync();
    }
  }

  void _onReadingChanged() {
    final reading = _reading;
    if (reading == null || _disposed) return;
    final rev = reading.syncRevision;
    if (rev != _lastReadingRev) {
      _lastReadingRev = rev;
      scheduleAutoSync();
    }
  }

  void _onVocabReviewChanged() {
    final reviews = _vocabReviewStore;
    if (reviews == null || _disposed) return;
    final rev = reviews.syncRevision;
    if (rev != _lastVocabReviewRev) {
      _lastVocabReviewRev = rev;
      scheduleAutoSync();
    }
  }

  void _configurePeriodicTimer() {
    _periodicTimer?.cancel();
    _periodicTimer = null;
    if (!_enableBackgroundTimers ||
        !cloud.isLoggedIn ||
        !cloud.autoSyncEnabled) {
      return;
    }
    _periodicTimer = Timer.periodic(periodicInterval, (_) {
      if (_disposed ||
          !cloud.isLoggedIn ||
          !cloud.autoSyncEnabled ||
          needsAccountRebindConfirmation ||
          busy) {
        return;
      }
      unawaited(syncNow(silent: true));
    });
  }

  /// 本地学习数据变更后调度防抖后台同步。
  void scheduleAutoSync() {
    if (_disposed ||
        !cloud.isLoggedIn ||
        !cloud.autoSyncEnabled ||
        needsAccountRebindConfirmation) {
      return;
    }
    if (syncing) {
      _pendingFollowUpSync = true;
      return;
    }
    _debounceTimer?.cancel();
    _debounceTimer = Timer(debounceDuration, () {
      if (_disposed ||
          !cloud.isLoggedIn ||
          !cloud.autoSyncEnabled ||
          needsAccountRebindConfirmation) {
        return;
      }
      unawaited(syncNow(silent: true));
    });
  }

  /// 桌面窗口重新获得焦点时触发轻量拉取（带冷却，避免频繁请求）。
  void onWindowFocused() {
    if (_disposed ||
        !cloud.isLoggedIn ||
        !cloud.autoSyncEnabled ||
        needsAccountRebindConfirmation ||
        busy) {
      return;
    }
    final last = _lastSyncAttemptAt;
    if (last != null && DateTime.now().difference(last) < focusCooldown) {
      return;
    }
    unawaited(syncNow(silent: true));
  }

  Future<void> reloadProfile() async {
    try {
      profile = await _profileStore.load();
      _safeNotify();
    } catch (error, stack) {
      AppLogger.write('AccountSyncController.reloadProfile', error, stack);
    }
  }

  Future<void> updateProfile({
    String? nickname,
    String? bio,
    int? avatarColorIndex,
    String? avatarSourceFilePath,
    bool clearAvatarImage = false,
  }) async {
    var nextAvatarPath = profile.avatarImagePath;
    if (clearAvatarImage) {
      if (nextAvatarPath != null) {
        await _profileStore.deleteManagedAvatar(nextAvatarPath);
      }
      nextAvatarPath = null;
    } else if (avatarSourceFilePath != null &&
        avatarSourceFilePath.trim().isNotEmpty) {
      nextAvatarPath = await _profileStore.importAvatarImage(
        avatarSourceFilePath,
        previousManagedPath: profile.avatarImagePath,
      );
    }

    final updated = await _profileStore.save(
      profile.copyWith(
        nickname: nickname ?? profile.nickname,
        bio: bio ?? profile.bio,
        avatarColorIndex: avatarColorIndex ?? profile.avatarColorIndex,
        avatarImagePath: nextAvatarPath,
        clearAvatarImage: clearAvatarImage,
      ),
    );
    profile = updated;
    _safeNotify();
  }

  Future<void> authenticate({
    required bool registerMode,
    required String serverUrl,
    required String username,
    required String password,
    String displayName = '',
    String inviteCode = '',
  }) async {
    if (busy) return;
    final normalizedUrl = normalizeCloudServerUrl(serverUrl);
    authenticating = true;
    statusMessage = null;
    statusIsError = false;
    _safeNotify();

    try {
      final auth = registerMode
          ? await _cloudSyncService.register(
              serverUrl: normalizedUrl,
              username: username,
              password: password,
              displayName: displayName,
              inviteCode: inviteCode,
              deviceName: deviceName,
            )
          : await _cloudSyncService.login(
              serverUrl: normalizedUrl,
              username: username,
              password: password,
              deviceName: deviceName,
            );
      final saved = await _cloudSyncStore.saveAccountSession(
        serverUrl: normalizedUrl,
        accessToken: auth.accessToken,
        userId: auth.userId,
        username: auth.username,
        displayName: auth.displayName,
      );
      if (_disposed) return;
      _sessionEpoch++;
      cloud = saved;
      needsAccountRebindConfirmation = _hasUnboundAccountMismatch(saved);
      if (profile.isDefaultNickname && auth.displayName.trim().isNotEmpty) {
        profile = await _profileStore.save(
          profile.copyWith(nickname: auth.displayName.trim()),
        );
      }
      statusMessage = registerMode
          ? '已注册并登录 @${auth.username}'
          : '已登录 @${auth.username}';
      statusIsError = false;
      _configurePeriodicTimer();
      _safeNotify();
    } catch (error) {
      if (_disposed) return;
      statusMessage = '$error';
      statusIsError = true;
      _safeNotify();
      rethrow;
    } finally {
      authenticating = false;
      _safeNotify();
    }

    if (!_disposed && cloud.isLoggedIn) {
      unawaited(refreshCloudStatus(silent: true));
      if (cloud.autoSyncEnabled && !needsAccountRebindConfirmation) {
        unawaited(syncNow(silent: true));
      }
    }
  }

  Future<void> logout() async {
    if (busy) return;
    _startupTimer?.cancel();
    _debounceTimer?.cancel();
    _periodicTimer?.cancel();
    _periodicTimer = null;

    final token = await _cloudSyncStore.readToken();
    if (cloud.serverUrl.isNotEmpty && token != null && token.isNotEmpty) {
      await _cloudSyncService.logout(
        serverUrl: cloud.serverUrl,
        token: token,
      );
    }
    final cleared = await _cloudSyncStore.clearAccountSession();
    if (_disposed) return;
    _sessionEpoch++;
    cloud = cleared;
    cloudStatus = null;
    needsAccountRebindConfirmation = false;
    statusMessage = '已退出云端账号，当前切换为本地账号模式（本机学习记录不受影响）。';
    statusIsError = false;
    _safeNotify();
  }

  Future<void> setAutoSyncEnabled(bool enabled) async {
    final updated = await _cloudSyncStore.setAutoSyncEnabled(enabled);
    if (_disposed) return;
    cloud = updated;
    if (!enabled) {
      _debounceTimer?.cancel();
      _startupTimer?.cancel();
    }
    _configurePeriodicTimer();
    _safeNotify();
    if (enabled && cloud.isLoggedIn && !needsAccountRebindConfirmation) {
      unawaited(syncNow(silent: true));
    }
  }

  Future<CloudStatus?> refreshCloudStatus({bool silent = false}) async {
    if (!cloud.isLoggedIn || refreshingStatus) return cloudStatus;
    final token = await _cloudSyncStore.readToken();
    if (token == null || token.isEmpty) return null;

    refreshingStatus = true;
    if (!silent) _safeNotify();
    try {
      final status = await _cloudSyncService.testConnection(
        serverUrl: cloud.serverUrl,
        token: token,
      );
      if (_disposed) return null;
      cloudStatus = status;
      return status;
    } catch (error) {
      if (!silent && !_disposed) {
        statusMessage = '获取云端状态失败：$error';
        statusIsError = true;
      }
      return null;
    } finally {
      refreshingStatus = false;
      _safeNotify();
    }
  }

  Future<DesktopSyncResult?> syncNow({
    bool allowAccountRebind = false,
    bool silent = false,
  }) async {
    if (!cloud.isLoggedIn) {
      if (!silent) {
        statusMessage = '请先登录云端账号后再同步。';
        statusIsError = true;
        _safeNotify();
      }
      return null;
    }
    if (syncing) {
      _pendingFollowUpSync = true;
      return null;
    }
    if (uploadingBackup || restoringBackup || authenticating) {
      return null;
    }

    _debounceTimer?.cancel();
    _pendingFollowUpSync = false;
    _lastSyncAttemptAt = DateTime.now();
    syncing = true;
    if (!silent) {
      statusMessage = null;
      statusIsError = false;
    }
    _safeNotify();

    final expectedUserId = cloud.userId;
    final expectedEpoch = _sessionEpoch;
    bool isStillCurrent() =>
        !_disposed &&
        _sessionEpoch == expectedEpoch &&
        cloud.userId == expectedUserId;

    try {
      final app = _appState;
      final reading = _reading;
      final reviews = _vocabReviewStore;
      if (app != null) {
        await app.flushPendingUserDataSaves();
      }
      if (reviews != null) {
        await reviews.flushPendingSaves();
      }
      final result = await _syncCoordinator.syncNow(
        allowAccountRebind: allowAccountRebind,
        isStillCurrent: isStillCurrent,
        exportReading: reading?.exportAllData,
        applyRemoteReading: reading?.applySyncedRemote,
        loadVocabReviews: reviews?.load,
        mergeRemoteVocabReviews: reviews?.mergeRemoteStates,
        localEpisodes: app?.episodes ?? const [],
        localListening: app?.listeningProgress,
        getLatestListeningProgress: app?.progressForEpisode,
        onUpdateListeningProgress: app == null
            ? null
            : (dirPath, progress) =>
                  app.saveEpisodeProgress(dirPath, progress, fromSync: true),
      );
      if (!isStillCurrent()) return null;
      final reloaded = await _cloudSyncStore.load();
      if (!isStillCurrent()) return null;
      cloud = reloaded;
      needsAccountRebindConfirmation = false;
      if (!silent || statusIsError) {
        statusMessage =
            '已同步 · 文章 ${result.articleCount} 篇 · 生词 ${result.savedWordCount} 词';
        statusIsError = false;
      }
      unawaited(refreshCloudStatus(silent: true));
      return result;
    } on AccountSwitchConfirmationRequired {
      if (_disposed) return null;
      needsAccountRebindConfirmation = true;
      statusMessage = '检测到切换了云端账号，请确认合并后再继续自动同步。';
      statusIsError = false;
      _safeNotify();
      if (!silent) rethrow;
      return null;
    } catch (error) {
      if (_disposed) return null;
      statusMessage = '同步失败：$error';
      statusIsError = true;
      if (!silent) rethrow;
      return null;
    } finally {
      syncing = false;
      _safeNotify();
      if (_pendingFollowUpSync &&
          !_disposed &&
          cloud.isLoggedIn &&
          cloud.autoSyncEnabled &&
          !needsAccountRebindConfirmation) {
        _pendingFollowUpSync = false;
        scheduleAutoSync();
      }
    }
  }

  Future<void> _flushAllDataSourcesBeforeBackup() async {
    await Future.wait<void>([
      if (_appState != null) _appState!.flushPendingUserDataSaves(),
      if (_practice != null) _practice!.flushPendingSaves(),
      if (_vocabReviewStore != null) _vocabReviewStore!.flushPendingSaves(),
      if (_aiUsageStore != null) _aiUsageStore!.flushPendingSaves(),
    ]);
  }

  Future<Uint8List> createBackupSnapshotBytes() async {
    await _flushAllDataSourcesBeforeBackup();
    return _backupService.createBackupBytes(
      exportReading: _reading?.exportAllData,
      exportPractice: _practice?.exportAllData,
    );
  }

  Future<CloudBackupMeta> uploadCloudBackup() async {
    if (busy) {
      throw const CloudSyncException('当前正在执行其他云端操作，请稍候。');
    }
    final token = await _cloudSyncStore.readToken();
    if (!cloud.isLoggedIn || token == null || token.isEmpty) {
      throw const CloudSyncException('请先登录云端账号。');
    }

    uploadingBackup = true;
    statusMessage = null;
    statusIsError = false;
    _safeNotify();

    try {
      final zipBytes = await createBackupSnapshotBytes();
      final meta = await _cloudSyncService.uploadBackup(
        serverUrl: cloud.serverUrl,
        token: token,
        zipBytes: zipBytes,
      );
      final updated = await _cloudSyncStore.recordBackupSuccess(
        syncedAt: meta.uploadedAt ?? DateTime.now().toUtc(),
        sha256: meta.sha256,
        sizeBytes: meta.sizeBytes,
      );
      if (!_disposed) {
        cloud = updated;
        statusMessage = '已上传全量备份至云端（${formatByteSize(meta.sizeBytes)}）。';
        statusIsError = false;
      }
      unawaited(refreshCloudStatus(silent: true));
      return meta;
    } catch (error) {
      if (!_disposed) {
        statusMessage = '上传失败：$error';
        statusIsError = true;
      }
      rethrow;
    } finally {
      uploadingBackup = false;
      _safeNotify();
    }
  }

  Future<int> restoreCloudBackup() async {
    if (busy) {
      throw const CloudSyncException('当前正在执行其他云端操作，请稍候。');
    }
    final token = await _cloudSyncStore.readToken();
    if (!cloud.isLoggedIn || token == null || token.isEmpty) {
      throw const CloudSyncException('请先登录云端账号。');
    }

    restoringBackup = true;
    _debounceTimer?.cancel();
    statusMessage = null;
    statusIsError = false;
    _safeNotify();

    try {
      final bytes = await _cloudSyncService.downloadLatestBackup(
        serverUrl: cloud.serverUrl,
        token: token,
      );
      await _restoreLocalBackupBytesCore(
        bytes,
        reconcileCloudAfterRestore: true,
      );
      final reloaded = await _cloudSyncStore.load();
      if (!_disposed) {
        cloud = reloaded;
        needsAccountRebindConfirmation = false;
        statusMessage = '已从云端恢复学习数据（${formatByteSize(bytes.length)}）。';
        statusIsError = false;
      }
      unawaited(refreshCloudStatus(silent: true));
      return bytes.length;
    } catch (error) {
      if (!_disposed) {
        statusMessage = '云端恢复失败：$error';
        statusIsError = true;
      }
      rethrow;
    } finally {
      restoringBackup = false;
      _safeNotify();
    }
  }

  Future<void> restoreLocalBackupBytes(
    Uint8List bytes, {
    bool reconcileCloudAfterRestore = false,
  }) async {
    if (busy) {
      throw const CloudSyncException('当前正在执行其他云端同步或备份操作，请稍候。');
    }
    restoringBackup = true;
    _debounceTimer?.cancel();
    _safeNotify();
    try {
      await _restoreLocalBackupBytesCore(
        bytes,
        reconcileCloudAfterRestore: reconcileCloudAfterRestore,
      );
    } finally {
      restoringBackup = false;
      _safeNotify();
    }
  }

  Future<void> _restoreLocalBackupBytesCore(
    Uint8List bytes, {
    required bool reconcileCloudAfterRestore,
  }) async {
    final app = _appState;
    final reviews = _vocabReviewStore;
    await _flushAllDataSourcesBeforeBackup();
    await _backupService.restoreBackupBytes(
      bytes,
      importReading: _reading?.importAllData,
      importPractice: _practice?.importAllData,
      exportReading: _reading?.exportAllData,
      exportPractice: _practice?.exportAllData,
    );
    if (app != null) {
      await app.reloadUserData();
    }
    if (_podcast != null) {
      await _podcast!.reloadUserData();
    }
    if (reviews != null) {
      await reviews.reload();
    }
    if (_aiUsageStore != null) {
      await _aiUsageStore!.load();
    }
    await reloadProfile();

    if (reconcileCloudAfterRestore && cloud.isLoggedIn) {
      final expectedUserId = cloud.userId;
      final expectedEpoch = _sessionEpoch;
      await _syncCoordinator.reconcileAfterBackupRestore(
        allowAccountRebind: true,
        isStillCurrent: () =>
            !_disposed &&
            _sessionEpoch == expectedEpoch &&
            cloud.userId == expectedUserId,
        exportReading: _reading?.exportAllData,
        applyRemoteReading: _reading?.applySyncedRemote,
        loadVocabReviews: reviews?.load,
        mergeRemoteVocabReviews: reviews?.mergeRemoteStates,
        localEpisodes: app?.episodes ?? const [],
        localListening: app?.listeningProgress,
        getLatestListeningProgress: app?.progressForEpisode,
        onUpdateListeningProgress: app == null
            ? null
            : (dirPath, progress) =>
                  app.saveEpisodeProgress(dirPath, progress, fromSync: true),
      );
      if (app != null) {
        await app.reloadUserData();
      }
    } else if (cloud.isLoggedIn) {
      // 本地恢复旧备份后重置同步墓碑和增量游标，防止下次同步误删云端较新记录。
      await _syncCoordinator.resetSyncStateForLocalRestore();
      final reloaded = await _cloudSyncStore.load();
      if (!_disposed) {
        cloud = reloaded;
      }
    }
  }

  void clearStatusMessage() {
    if (statusMessage == null) return;
    statusMessage = null;
    statusIsError = false;
    _safeNotify();
  }

  static String formatByteSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _startupTimer?.cancel();
    _debounceTimer?.cancel();
    _periodicTimer?.cancel();
    _appState?.removeListener(_onAppStateChanged);
    _reading?.removeListener(_onReadingChanged);
    _vocabReviewStore?.removeListener(_onVocabReviewChanged);
    super.dispose();
  }
}
