import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../data/mobile_local_store.dart';
import '../models/models.dart';
import '../services/listening_audio_handler.dart';
import '../services/mobile_audio_cache.dart';
import '../services/mobile_auth_store.dart';
import '../services/mobile_cloud_client.dart';
import '../services/mobile_offline_dictionary.dart';
import '../services/mobile_sync_coordinator.dart';
import '../services/mobile_tts_service.dart';
import '../services/mobile_url_article_fetcher.dart';
import '../theme/mobile_theme.dart';

class MobileAppState extends ChangeNotifier {
  MobileAppState({
    required this.cloudClient,
    required this.authStore,
    required this.dictionary,
    required this.urlFetcher,
    required this.playback,
    MobileTtsService? tts,
    this.audioCacheOverride,
    this.dbBaseDirOverride,
  }) : tts = tts ?? MobileTtsService() {
    _lastPlaybackEpisodeId = playback.currentEpisode?.id;
    playback.addListener(_onPlaybackChanged);
    this.tts.onBeforeSpeak = () async {
      if (playback.isPlaying) {
        await playback.pausePlayback();
      }
    };
  }

  factory MobileAppState.forTesting({
    required MobileLocalStore store,
    required MobileAudioCache audioCache,
    required MobileCloudClient cloudClient,
    required MobileOfflineDictionary dictionary,
    required ListeningPlaybackController playback,
    MobileUrlArticleFetcher? urlFetcher,
    MobileTtsService? tts,
    AuthSession? session,
  }) {
    final state = MobileAppState(
      cloudClient: cloudClient,
      authStore: MobileAuthStore(),
      dictionary: dictionary,
      urlFetcher: urlFetcher ?? MobileUrlArticleFetcher(),
      playback: playback,
      tts: tts,
      audioCacheOverride: audioCache,
    );
    state._store = store;
    state._audioCache = audioCache;
    state._session = session ??
        const AuthSession(
          serverUrl: defaultCloudServerUrl,
          accessToken: 'test-token',
          expiresAt: '2027-01-01T00:00:00Z',
          user: MobileUser(
            id: 'test-user',
            username: 'tester',
            displayName: 'Test User',
            role: 'user',
            storageQuotaBytes: 300 * 1024 * 1024,
            maxBackups: 3,
            createdAt: '2026-12-24T00:00:00Z',
          ),
        );
    state._initialized = true;
    return state;
  }

  final MobileCloudClient cloudClient;
  final MobileAuthStore authStore;
  final MobileOfflineDictionary dictionary;
  final MobileUrlArticleFetcher urlFetcher;
  final ListeningPlaybackController playback;
  final MobileTtsService tts;
  final MobileAudioCache? audioCacheOverride;
  final String? dbBaseDirOverride;

  final _uuid = const Uuid();

  bool _initialized = false;
  bool _isSyncing = false;
  bool _pendingSync = false;
  bool _pendingForceFull = false;
  DateTime? _lastAutoSyncAt;
  String? _lastPlaybackEpisodeId;
  String _serverUrl = defaultCloudServerUrl;
  AuthSession? _session;
  MobileLocalStore? _store;
  MobileAudioCache? _audioCache;
  CloudAccountStatus? _accountStatus;
  String? _lastSyncAt;
  String? _syncError;
  String? _authNotice;

  MobileAppThemeStyle _themeStyle = MobileAppThemeStyle.classic;
  bool _followSystemTheme = false;
  MobileAppThemeStyle _preferredLightTheme = MobileAppThemeStyle.classic;
  MobileAppThemeStyle _preferredDarkTheme = MobileAppThemeStyle.graphiteDark;
  MobileReaderSettings _readerSettings = const MobileReaderSettings();
  double _listeningSpeed = 1.0;
  String _listeningDisplayMode = 'bilingual';
  bool _listeningLookupEnabled = true;
  double _ttsRate = 1.0;
  String? _prefsFilePath;

  List<MobileListeningEpisode> _episodes = const [];
  Map<String, MobileEpisodeProgress> _episodeProgress = const {};
  List<MobileReadingArticle> _articles = const [];
  Map<String, MobileReadingProgress> _readingProgress = const {};
  Map<String, int> _annotationCounts = const {};
  List<MobileSavedWord> _savedWords = const [];
  Set<String> _savedWordLemmas = const {};
  Set<String> _cachedEpisodeIds = const {};
  int _audioCacheBytes = 0;

  bool get initialized => _initialized;
  bool get isAuthenticated => _session != null && _store != null;
  bool get isSyncing => _isSyncing;
  String get serverUrl => _serverUrl;
  AuthSession? get session => _session;
  MobileUser? get user => _session?.user;
  MobileLocalStore? get store => _store;
  MobileAudioCache? get audioCache => _audioCache;
  CloudAccountStatus? get accountStatus => _accountStatus;
  String? get lastSyncAt => _lastSyncAt;
  String? get syncError => _syncError;
  String? get authNotice => _authNotice;

  MobileAppThemeStyle get themeStyle => _themeStyle;
  bool get followSystemTheme => _followSystemTheme;
  MobileAppThemeStyle get preferredLightTheme => _preferredLightTheme;
  MobileAppThemeStyle get preferredDarkTheme => _preferredDarkTheme;
  MobileReaderSettings get readerSettings => _readerSettings;
  double get listeningSpeed => _listeningSpeed;
  String get listeningDisplayMode => _listeningDisplayMode;
  bool get listeningLookupEnabled => _listeningLookupEnabled;
  double get ttsRate => _ttsRate;

  List<MobileListeningEpisode> get episodes => _episodes;
  Map<String, MobileEpisodeProgress> get episodeProgress => _episodeProgress;
  List<MobileReadingArticle> get articles => _articles;
  Map<String, MobileReadingProgress> get readingProgress => _readingProgress;
  Map<String, int> get annotationCounts => _annotationCounts;
  List<MobileSavedWord> get savedWords => _savedWords;
  Set<String> get savedWordLemmas => _savedWordLemmas;
  Set<String> get cachedEpisodeIds => _cachedEpisodeIds;
  int get audioCacheBytes => _audioCacheBytes;

  void _onPlaybackChanged() {
    // Only notify global app listeners when the active episode switches or stops.
    // High-frequency 5Hz position ticks are consumed directly via `state.playback`.
    final currentId = playback.currentEpisode?.id;
    if (currentId != _lastPlaybackEpisodeId) {
      _lastPlaybackEpisodeId = currentId;
      notifyListeners();
    }
  }

  void clearSyncError() {
    if (_syncError == null) return;
    _syncError = null;
    notifyListeners();
  }

  void clearAuthNotice() {
    if (_authNotice == null) return;
    _authNotice = null;
    notifyListeners();
  }

  Future<void> _loadLocalPreferences() async {
    try {
      final dir = dbBaseDirOverride ??
          (await getApplicationSupportDirectory()).path;
      _prefsFilePath = p.join(dir, 'mobile_ui_prefs.json');
      final file = File(_prefsFilePath!);
      if (!await file.exists()) return;
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map) return;
      final map = Map<String, dynamic>.from(decoded);
      _themeStyle = MobileAppThemeStyle.fromCode(map['themeStyle'] as String?);
      _followSystemTheme = map['followSystemTheme'] == true;
      final savedLight = map['preferredLightTheme'] as String?;
      if (savedLight != null) {
        final parsedLight = MobileAppThemeStyle.fromCode(savedLight);
        if (!parsedLight.isDark) _preferredLightTheme = parsedLight;
      } else if (!_themeStyle.isDark) {
        _preferredLightTheme = _themeStyle;
      }
      final savedDark = map['preferredDarkTheme'] as String?;
      if (savedDark != null) {
        final parsedDark = MobileAppThemeStyle.fromCode(savedDark);
        if (parsedDark.isDark) _preferredDarkTheme = parsedDark;
      } else if (_themeStyle.isDark) {
        _preferredDarkTheme = _themeStyle;
      }
      if (map['readerSettings'] is Map) {
        _readerSettings = MobileReaderSettings.fromJson(
          Map<String, dynamic>.from(map['readerSettings'] as Map),
        );
      }
      final savedSpeed = (map['listeningSpeed'] as num?)?.toDouble();
      if (savedSpeed != null && savedSpeed >= 0.5 && savedSpeed <= 2.0) {
        _listeningSpeed = savedSpeed;
      }
      final savedMode = map['listeningDisplayMode'] as String?;
      if (savedMode == 'bilingual' ||
          savedMode == 'englishOnly' ||
          savedMode == 'blind') {
        _listeningDisplayMode = savedMode!;
      }
      if (map['listeningLookupEnabled'] is bool) {
        _listeningLookupEnabled = map['listeningLookupEnabled'] as bool;
      }
      final savedTtsRate = (map['ttsRate'] as num?)?.toDouble();
      if (savedTtsRate != null && savedTtsRate >= 0.5 && savedTtsRate <= 2.0) {
        _ttsRate = savedTtsRate;
      }
    } catch (_) {}
  }

  Future<void> _saveLocalPreferences() async {
    final path = _prefsFilePath;
    if (path == null) return;
    try {
      final file = File(path);
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({
          'themeStyle': _themeStyle.code,
          'followSystemTheme': _followSystemTheme,
          'preferredLightTheme': _preferredLightTheme.code,
          'preferredDarkTheme': _preferredDarkTheme.code,
          'readerSettings': _readerSettings.toJson(),
          'listeningSpeed': _listeningSpeed,
          'listeningDisplayMode': _listeningDisplayMode,
          'listeningLookupEnabled': _listeningLookupEnabled,
          'ttsRate': _ttsRate,
        }),
        flush: true,
      );
    } catch (_) {}
  }

  Future<void> setThemeStyle(MobileAppThemeStyle style) async {
    final changed = _themeStyle != style || _followSystemTheme;
    if (!changed) return;
    _themeStyle = style;
    _followSystemTheme = false;
    if (style.isDark) {
      _preferredDarkTheme = style;
    } else {
      _preferredLightTheme = style;
    }
    notifyListeners();
    await _saveLocalPreferences();
  }

  Future<void> setFollowSystemTheme(bool enabled) async {
    if (_followSystemTheme == enabled) return;
    _followSystemTheme = enabled;
    notifyListeners();
    await _saveLocalPreferences();
  }

  Future<void> updateReaderSettings(MobileReaderSettings next) async {
    _readerSettings = next;
    notifyListeners();
    await _saveLocalPreferences();
  }

  Future<void> setListeningSpeed(double speed) async {
    final clamped = speed.clamp(0.5, 2.0);
    _listeningSpeed = clamped;
    await playback.setSpeed(clamped);
    notifyListeners();
    await _saveLocalPreferences();
  }

  Future<void> setListeningDisplayMode(String mode) async {
    if (_listeningDisplayMode == mode) return;
    _listeningDisplayMode = mode;
    notifyListeners();
    await _saveLocalPreferences();
  }

  Future<void> setListeningLookupEnabled(bool enabled) async {
    if (_listeningLookupEnabled == enabled) return;
    _listeningLookupEnabled = enabled;
    notifyListeners();
    await _saveLocalPreferences();
  }

  Future<void> setTtsRate(double rate) async {
    final clamped = rate.clamp(0.5, 2.0);
    if (_ttsRate == clamped) return;
    _ttsRate = clamped;
    notifyListeners();
    await _saveLocalPreferences();
  }

  Future<void> initialize() async {
    await _loadLocalPreferences();
    if (_listeningSpeed != 1.0) {
      await playback.setSpeed(_listeningSpeed);
    }
    _serverUrl = await authStore.loadServerUrl();
    if (audioCacheOverride != null) {
      _audioCache = audioCacheOverride;
    } else {
      final cacheDir = await getApplicationCacheDirectory();
      _audioCache = MobileAudioCache(cacheDir);
    }
    _audioCacheBytes = await _audioCache!.totalCacheBytes();

    final savedSession = await authStore.loadSession();
    if (savedSession != null) {
      await _activateSession(savedSession, triggerSync: true);
    }
    // Warm up offline dictionary in background without blocking splash
    dictionary.ensureReady().catchError((_) {});
    _initialized = true;
    notifyListeners();
  }

  Future<void> _activateSession(
    AuthSession session, {
    required bool triggerSync,
  }) async {
    await playback.stopAndClear();
    await _store?.close();
    final baseDir = dbBaseDirOverride ??
        (await getApplicationDocumentsDirectory()).path;
    _store = await MobileLocalStore.openForUser(baseDir, session.user.id);
    _session = session;
    _serverUrl = session.serverUrl;
    _authNotice = null;
    _syncError = null;
    await reloadLocalData();
    notifyListeners();
    if (triggerSync) {
      // Non-blocking initial sync so offline launch stays instant
      syncNow().catchError((_) => null);
    }
  }

  Future<void> login({
    required String serverUrl,
    required String username,
    required String password,
  }) async {
    final session = await cloudClient.login(
      serverUrl: serverUrl,
      username: username,
      password: password,
    );
    await authStore.saveSession(session);
    await _activateSession(session, triggerSync: true);
  }

  Future<void> register({
    required String serverUrl,
    required String username,
    required String password,
    String displayName = '',
    String inviteCode = '',
  }) async {
    final session = await cloudClient.register(
      serverUrl: serverUrl,
      username: username,
      password: password,
      displayName: displayName,
      inviteCode: inviteCode,
    );
    await authStore.saveSession(session);
    await _activateSession(session, triggerSync: true);
  }

  Future<void> logout({String? notice}) async {
    final s = _session;
    if (s != null) {
      await cloudClient.logout(serverUrl: s.serverUrl, token: s.accessToken);
    }
    await playback.stopAndClear();
    await authStore.clearSession();
    await _store?.close();
    _store = null;
    _session = null;
    _accountStatus = null;
    _episodes = const [];
    _episodeProgress = const {};
    _articles = const [];
    _readingProgress = const {};
    _annotationCounts = const {};
    _savedWords = const [];
    _savedWordLemmas = const {};
    _cachedEpisodeIds = const {};
    _pendingSync = false;
    _pendingForceFull = false;
    _syncError = null;
    _authNotice = notice;
    notifyListeners();
  }

  Future<void> changePassword({
    required String oldPassword,
    required String newPassword,
  }) async {
    final s = _session;
    if (s == null) return;
    await cloudClient.changePassword(
      serverUrl: s.serverUrl,
      token: s.accessToken,
      oldPassword: oldPassword,
      newPassword: newPassword,
    );
  }

  Future<void> reloadLocalData() async {
    final st = _store;
    if (st == null) return;
    _episodes = await st.listEpisodes();
    _episodeProgress = await st.getAllEpisodeProgressMap();
    _articles = await st.listArticles();
    _readingProgress = await st.getAllProgressMap();
    _annotationCounts = await st.getAnnotationCountsByArticle();
    _savedWords = await st.listSavedWords();
    _savedWordLemmas = {
      for (final w in _savedWords)
        if (w.lemma.trim().isNotEmpty) w.lemma.trim().toLowerCase(),
    };
    _lastSyncAt = await st.getSyncCursor('last_sync_at');
    if (_audioCache != null) {
      _audioCacheBytes = await _audioCache!.totalCacheBytes();
      _cachedEpisodeIds = await _audioCache!.computeCachedEpisodeIds(_episodes);
    }
    notifyListeners();
  }

  void scheduleAutoSync({Duration minInterval = const Duration(seconds: 12)}) {
    if (!isAuthenticated) return;
    final now = DateTime.now();
    if (_lastAutoSyncAt != null &&
        now.difference(_lastAutoSyncAt!) < minInterval) {
      return;
    }
    _lastAutoSyncAt = now;
    // Defer via microtask so calling scheduleAutoSync() from State.dispose()
    // never triggers notifyListeners() while the widget tree is locked.
    Future<void>.microtask(() {
      if (isAuthenticated) {
        syncNow().catchError((_) => null);
      }
    });
  }

  Future<SyncSummary?> syncNow({bool forceFullReading = false}) async {
    final s = _session;
    final st = _store;
    if (s == null || st == null) return null;
    if (_isSyncing) {
      _pendingSync = true;
      _pendingForceFull = _pendingForceFull || forceFullReading;
      return null;
    }
    _isSyncing = true;
    _syncError = null;
    notifyListeners();
    try {
      final coordinator = MobileSyncCoordinator(
        client: cloudClient,
        store: st,
        serverUrl: s.serverUrl,
        accessToken: s.accessToken,
        audioCache: _audioCache,
      );
      final summary = await coordinator.syncAll(
        forceFullReading: forceFullReading,
      );
      try {
        _accountStatus = await cloudClient.fetchStatus(
          serverUrl: s.serverUrl,
          token: s.accessToken,
        );
      } catch (_) {}
      await reloadLocalData();
      return summary;
    } on MobileCloudException catch (e) {
      _syncError = e.message;
      if (e.isUnauthorized) {
        await logout(notice: '登录状态已失效，请重新登录。');
      }
      rethrow;
    } catch (e) {
      _syncError = '同步失败：$e';
      rethrow;
    } finally {
      _isSyncing = false;
      notifyListeners();
      if (_pendingSync && isAuthenticated) {
        final followUpForce = _pendingForceFull;
        _pendingSync = false;
        _pendingForceFull = false;
        // Fire queued follow-up sync without blocking caller
        Future<void>.microtask(
          () => syncNow(forceFullReading: followUpForce).catchError((_) => null),
        );
      } else {
        _pendingSync = false;
        _pendingForceFull = false;
      }
    }
  }

  // ------------------------------------------------------------------
  // Listening Helpers
  // ------------------------------------------------------------------

  bool isEpisodeCached(MobileListeningEpisode ep) {
    return _cachedEpisodeIds.contains(ep.id);
  }

  Future<({File audioFile, List<MobileSubtitleItem> subtitles})> prepareEpisode(
    MobileListeningEpisode ep, {
    void Function(int received, int total)? onDownloadProgress,
    MobileDownloadCancelToken? cancelToken,
  }) async {
    final s = _session;
    final st = _store;
    final cache = _audioCache;
    if (s == null || st == null || cache == null) {
      throw const MobileCloudException('未登录，无法加载精听集。');
    }
    if (cancelToken?.isCancelled == true) {
      throw const MobileDownloadCancelledException();
    }

    var subtitles = await st.getEpisodeSubtitles(ep.id);
    if (subtitles.isEmpty) {
      final detail = await cloudClient.fetchEpisodeDetail(
        serverUrl: s.serverUrl,
        token: s.accessToken,
        episodeId: ep.id,
      );
      subtitles = detail.sentences;
      await st.saveEpisodeSubtitles(ep.id, subtitles);
    }
    if (cancelToken?.isCancelled == true) {
      throw const MobileDownloadCancelledException();
    }

    final audioFile = await cache.ensureCached(
      ep,
      (partFile, onProgress) => cloudClient.downloadEpisodeAudio(
        serverUrl: s.serverUrl,
        token: s.accessToken,
        episodeId: ep.id,
        destinationFile: partFile,
        onProgress: onProgress,
        cancelToken: cancelToken,
      ),
      onProgress: onDownloadProgress,
    );
    _audioCacheBytes = await cache.totalCacheBytes();
    _cachedEpisodeIds = {..._cachedEpisodeIds, ep.id};
    notifyListeners();
    return (audioFile: audioFile, subtitles: subtitles);
  }

  Future<void> preCacheEpisode(
    MobileListeningEpisode ep, {
    void Function(int received, int total)? onDownloadProgress,
    MobileDownloadCancelToken? cancelToken,
  }) async {
    await prepareEpisode(
      ep,
      onDownloadProgress: onDownloadProgress,
      cancelToken: cancelToken,
    );
  }

  Future<void> deleteEpisodeCache(MobileListeningEpisode ep) async {
    if (playback.currentEpisode?.id == ep.id) {
      await playback.stopAndClear();
    }
    await _audioCache?.deleteForEpisode(ep.id);
    if (_audioCache != null) {
      _audioCacheBytes = await _audioCache!.totalCacheBytes();
    }
    _cachedEpisodeIds = {..._cachedEpisodeIds}..remove(ep.id);
    notifyListeners();
  }

  static const _permissionChannel = MethodChannel(
    'com.englishlearn.mobile/permissions',
  );
  bool _requestedNotificationPerm = false;

  Future<void> _ensureNotificationPermissionIfAndroid() async {
    if (_requestedNotificationPerm || !Platform.isAndroid) return;
    _requestedNotificationPerm = true;
    try {
      await _permissionChannel.invokeMethod<bool>(
        'requestNotificationPermission',
      );
    } catch (_) {
      // Never block playback if permission dialog is unavailable
    }
  }

  Future<void> openEpisodeInPlayer(
    MobileListeningEpisode ep, {
    void Function(int received, int total)? onDownloadProgress,
    MobileDownloadCancelToken? cancelToken,
  }) async {
    await _ensureNotificationPermissionIfAndroid();
    final prepared = await prepareEpisode(
      ep,
      onDownloadProgress: onDownloadProgress,
      cancelToken: cancelToken,
    );
    if (cancelToken?.isCancelled == true) {
      throw const MobileDownloadCancelledException();
    }
    final st = _store;
    final initial = await st?.getEpisodeProgress(ep.id);
    if (cancelToken?.isCancelled == true) {
      throw const MobileDownloadCancelledException();
    }
    await playback.loadEpisode(
      episode: ep,
      localAudioFile: prepared.audioFile,
      subtitles: prepared.subtitles,
      initialProgress: initial,
      onPersistProgress: (prog) async {
        await _store?.upsertEpisodeProgress(prog);
        _episodeProgress = {..._episodeProgress, prog.episodeId: prog};
        notifyListeners();
      },
    );
  }

  Future<void> deleteUserEpisode(MobileListeningEpisode ep) async {
    if (ep.isDemo) return;
    final s = _session;
    final st = _store;
    if (s == null || st == null) return;
    if (playback.currentEpisode?.id == ep.id) {
      await playback.stopAndClear();
    }
    await cloudClient.deleteEpisode(
      serverUrl: s.serverUrl,
      token: s.accessToken,
      episodeId: ep.id,
    );
    await st.deleteEpisodeLocal(ep.id);
    await _audioCache?.deleteForEpisode(ep.id);
    await reloadLocalData();
  }

  Future<void> clearAudioCache() async {
    await _audioCache?.clearAll();
    _audioCacheBytes = 0;
    _cachedEpisodeIds = const {};
    notifyListeners();
  }

  // ------------------------------------------------------------------
  // Reading & Vocab Helpers
  // ------------------------------------------------------------------

  Future<MobileReadingArticle> createArticle({
    required String title,
    required String content,
    String sourceType = 'manual',
    String sourceName = '',
    String author = '',
    String siteName = '',
    String summary = '',
  }) async {
    final st = _store!;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final cleanContent = content.trim();
    final wc = cleanContent
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;
    final article = MobileReadingArticle(
      id: _uuid.v4(),
      title: title.trim().isEmpty ? 'Untitled Article' : title.trim(),
      content: cleanContent,
      sourceType: sourceType,
      sourceName: sourceName,
      author: author,
      siteName: siteName,
      summary: summary,
      wordCount: wc,
      createdAt: nowIso,
      updatedAt: nowIso,
    );
    await st.upsertArticle(article);
    await reloadLocalData();
    syncNow().catchError((_) => null);
    return article;
  }

  Future<void> deleteArticle(String articleId) async {
    final st = _store;
    if (st == null) return;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await st.softDeleteArticle(articleId, nowIso);
    await reloadLocalData();
    syncNow().catchError((_) => null);
  }

  Future<void> updateReadingProgress({
    required String articleId,
    required int paragraphIndex,
    required double percent,
    bool markCompleted = false,
  }) async {
    final st = _store;
    if (st == null || !st.db.isOpen) return;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final existing = await st.getProgress(articleId);
    final completedAt = markCompleted
        ? (existing?.completedAt ?? nowIso)
        : existing?.completedAt;
    final prog = MobileReadingProgress(
      articleId: articleId,
      paragraphIndex: paragraphIndex,
      percent: markCompleted ? 1.0 : percent.clamp(0.0, 1.0),
      updatedAt: nowIso,
      completedAt: completedAt,
    );
    await st.upsertProgress(prog);
    _readingProgress = {..._readingProgress, articleId: prog};
    notifyListeners();
  }

  Future<MobileReadingAnnotation> addAnnotation({
    required String articleId,
    required int paragraphIndex,
    required String selectedText,
    required String note,
    String kind = 'note',
    String color = 'yellow',
  }) async {
    final st = _store!;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final ann = MobileReadingAnnotation(
      id: _uuid.v4(),
      articleId: articleId,
      paragraphIndex: paragraphIndex,
      kind: kind,
      selectedText: selectedText.trim(),
      note: note.trim(),
      color: color,
      createdAt: nowIso,
      updatedAt: nowIso,
    );
    await st.upsertAnnotation(ann);
    _annotationCounts = await st.getAnnotationCountsByArticle();
    notifyListeners();
    syncNow().catchError((_) => null);
    return ann;
  }

  Future<void> updateAnnotation(
    MobileReadingAnnotation existing, {
    required String note,
    String? selectedText,
    String? color,
  }) async {
    final st = _store;
    if (st == null) return;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final updated = MobileReadingAnnotation(
      id: existing.id,
      articleId: existing.articleId,
      paragraphIndex: existing.paragraphIndex,
      kind: existing.kind,
      selectedText: (selectedText ?? existing.selectedText).trim(),
      note: note.trim(),
      meaning: existing.meaning,
      color: color ?? existing.color,
      startOffset: existing.startOffset,
      endOffset: existing.endOffset,
      createdAt: existing.createdAt,
      updatedAt: nowIso,
    );
    await st.upsertAnnotation(updated);
    notifyListeners();
    syncNow().catchError((_) => null);
  }

  Future<void> deleteAnnotation(String annotationId) async {
    final st = _store;
    if (st == null) return;
    await st.softDeleteAnnotation(
      annotationId,
      DateTime.now().toUtc().toIso8601String(),
    );
    _annotationCounts = await st.getAnnotationCountsByArticle();
    notifyListeners();
    syncNow().catchError((_) => null);
  }

  Future<MobileSavedWord> saveWord({
    required String lemma,
    required String definition,
    String pronunciation = '',
    String contextMeaning = '',
    String note = '',
    String sentence = '',
    String sentenceTranslation = '',
    String sourceType = 'reading',
    String articleId = '',
    String sourceId = '',
    String sourceTitle = '',
    int paragraphIndex = 0,
  }) async {
    final st = _store!;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final word = MobileSavedWord(
      id: _uuid.v4(),
      articleId: articleId,
      sourceType: sourceType,
      sourceId: sourceId,
      sourceTitle: sourceTitle,
      lemma: lemma.trim(),
      definition: definition.trim(),
      pronunciation: pronunciation.trim(),
      contextMeaning: contextMeaning.trim(),
      note: note.trim(),
      sentence: sentence.trim(),
      sentenceTranslation: sentenceTranslation.trim(),
      paragraphIndex: paragraphIndex,
      createdAt: nowIso,
      updatedAt: nowIso,
    );
    await st.upsertSavedWord(word);
    await reloadLocalData();
    syncNow().catchError((_) => null);
    return word;
  }

  Future<void> updateSavedWordNote(MobileSavedWord word, String newNote) async {
    final st = _store;
    if (st == null) return;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await st.upsertSavedWord(
      word.copyWith(note: newNote.trim(), updatedAt: nowIso),
    );
    await reloadLocalData();
    syncNow().catchError((_) => null);
  }

  Future<void> deleteSavedWord(String wordId) async {
    final st = _store;
    if (st == null) return;
    await st.softDeleteSavedWord(
      wordId,
      DateTime.now().toUtc().toIso8601String(),
    );
    await reloadLocalData();
    syncNow().catchError((_) => null);
  }

  Future<void> restoreSavedWord(MobileSavedWord word) async {
    final st = _store;
    if (st == null) return;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await st.upsertSavedWord(
      MobileSavedWord(
        id: word.id,
        articleId: word.articleId,
        sourceType: word.sourceType,
        sourceId: word.sourceId,
        sourceTitle: word.sourceTitle,
        wordId: word.wordId,
        lemma: word.lemma,
        definition: word.definition,
        pronunciation: word.pronunciation,
        contextMeaning: word.contextMeaning,
        note: word.note,
        sentence: word.sentence,
        sentenceTranslation: word.sentenceTranslation,
        paragraphIndex: word.paragraphIndex,
        createdAt: word.createdAt,
        updatedAt: nowIso,
        deletedAt: null,
      ),
    );
    await reloadLocalData();
    syncNow().catchError((_) => null);
  }

  @override
  void dispose() {
    playback.removeListener(_onPlaybackChanged);
    super.dispose();
  }
}
