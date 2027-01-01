import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../data/mobile_local_store.dart';
import '../data/mobile_profile_store.dart';
import '../models/models.dart';
import '../services/listening_audio_handler.dart';
import '../services/mobile_audio_cache.dart';
import '../services/mobile_auth_store.dart';
import '../services/mobile_cloud_client.dart';
import '../services/mobile_offline_dictionary.dart';
import '../services/mobile_sync_coordinator.dart';
import '../services/mobile_tts_service.dart';
import '../theme/mobile_theme.dart';

enum MobileAccountSyncState {
  syncing,
  synced,
  paused,
  error,
}

class MobileAppState extends ChangeNotifier {
  MobileAppState({
    required this.cloudClient,
    required this.authStore,
    required this.dictionary,
    required this.playback,
    this.ownsPlayback = false,
    MobileTtsService? tts,
    this.audioCacheOverride,
    this.dbBaseDirOverride,
    this.cellularCheckOverride,
    this.imagePickerOverride,
    this.shareFileOverride,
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
    MobileTtsService? tts,
    AuthSession? session,
    Future<bool> Function()? cellularCheckOverride,
    Future<String?> Function()? imagePickerOverride,
    Future<bool> Function(String fileName, String content, String mimeType)?
        shareFileOverride,
    String? dbBaseDirOverride,
  }) {
    final state = MobileAppState(
      cloudClient: cloudClient,
      authStore: MobileAuthStore(),
      dictionary: dictionary,
      playback: playback,
      tts: tts,
      audioCacheOverride: audioCache,
      dbBaseDirOverride: dbBaseDirOverride,
      cellularCheckOverride: cellularCheckOverride,
      imagePickerOverride: imagePickerOverride,
      shareFileOverride: shareFileOverride,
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
    if (dbBaseDirOverride != null) {
      state._prefsFilePath = p.join(dbBaseDirOverride, 'mobile_ui_prefs.json');
      state._profileStore = MobileUserProfileStore(
        baseDir: dbBaseDirOverride,
        userId: state._session!.user.id,
      );
    }
    state._initialized = true;
    return state;
  }

  final MobileCloudClient cloudClient;
  final MobileAuthStore authStore;
  final MobileOfflineDictionary dictionary;
  final ListeningPlaybackController playback;
  final bool ownsPlayback;
  final MobileTtsService tts;
  final MobileAudioCache? audioCacheOverride;
  final String? dbBaseDirOverride;
  final Future<bool> Function()? cellularCheckOverride;
  final Future<String?> Function()? imagePickerOverride;
  final Future<bool> Function(String fileName, String content, String mimeType)?
      shareFileOverride;

  static const _systemChannel = MethodChannel('com.englishlearn.mobile/system');
  static const _shareChannel = MethodChannel('com.englishlearn.mobile/share');
  bool _cellularDownloadsApprovedThisSession = false;
  Uri? _cachedArtworkUri;
  String? _pendingProcessText;
  bool _shareChannelBound = false;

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

  bool _autoSyncEnabled = true;
  Timer? _periodicSyncTimer;
  MobileUserProfileStore? _profileStore;
  MobileUserProfile _profile = const MobileUserProfile();
  Set<String> _checkedDayKeys = const {};

  MobileAppThemeStyle _themeStyle = MobileAppThemeStyle.classic;
  bool _followSystemTheme = false;
  MobileAppThemeStyle _preferredLightTheme = MobileAppThemeStyle.classic;
  MobileAppThemeStyle _preferredDarkTheme = MobileAppThemeStyle.graphiteDark;
  MobileReaderSettings _readerSettings = const MobileReaderSettings();
  double _listeningSpeed = 1.0;
  String _listeningDisplayMode = 'bilingual';
  bool _listeningLookupEnabled = true;
  bool _listeningAutoFollow = true;
  double _ttsRate = 1.0;
  bool _preferUkAccent = false;
  bool _autoCheckInOnActivity = true;
  Map<String, int> _readingSecondsByDay = const {};
  List<String> _recentLookupWords = const [];
  String? _prefsFilePath;

  List<MobileListeningEpisode> _episodes = const [];
  Map<String, MobileEpisodeProgress> _episodeProgress = const {};
  List<MobileReadingArticle> _articles = const [];
  Map<String, MobileReadingProgress> _readingProgress = const {};
  Map<String, int> _annotationCounts = const {};
  List<MobileSavedWord> _savedWords = const [];
  Set<String> _savedWordLemmas = const {};
  Map<String, MobileVocabReviewState> _vocabReviewStates = const {};
  Set<String> _cachedEpisodeIds = const {};
  int _audioCacheBytes = 0;
  int _pendingSyncCount = 0;
  String _appVersion = '1.0.0';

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

  bool get autoSyncEnabled => _autoSyncEnabled;
  MobileUserProfile get profile => _profile;
  String get displayName {
    if (_profile.hasCustomNickname) {
      return _profile.nickname.trim();
    }
    final remoteName = user?.displayName.trim();
    if (remoteName != null && remoteName.isNotEmpty) return remoteName;
    final remoteUser = user?.username.trim();
    if (remoteUser != null && remoteUser.isNotEmpty) return remoteUser;
    return MobileUserProfile.defaultNickname;
  }
  MobileAccountSyncState get syncState {
    if (_isSyncing) return MobileAccountSyncState.syncing;
    if (_syncError != null && _syncError!.trim().isNotEmpty) {
      return MobileAccountSyncState.error;
    }
    if (!_autoSyncEnabled) return MobileAccountSyncState.paused;
    return MobileAccountSyncState.synced;
  }

  static String _dayKey(DateTime dt) {
    final local = dt.toLocal();
    return '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}';
  }

  bool get isCheckedInToday => _checkedDayKeys.contains(_dayKey(DateTime.now()));
  int get totalCheckedDays => _checkedDayKeys.length;
  int get currentStreakDays {
    if (_checkedDayKeys.isEmpty) return 0;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    DateTime? cursor = _checkedDayKeys.contains(_dayKey(today))
        ? today
        : (_checkedDayKeys.contains(_dayKey(yesterday)) ? yesterday : null);
    if (cursor == null) return 0;
    var streak = 0;
    while (_checkedDayKeys.contains(_dayKey(cursor!))) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  MobileAppThemeStyle get themeStyle => _themeStyle;
  bool get followSystemTheme => _followSystemTheme;
  MobileAppThemeStyle get preferredLightTheme => _preferredLightTheme;
  MobileAppThemeStyle get preferredDarkTheme => _preferredDarkTheme;
  MobileReaderSettings get readerSettings => _readerSettings;
  double get listeningSpeed => _listeningSpeed;
  String get listeningDisplayMode => _listeningDisplayMode;
  bool get listeningLookupEnabled => _listeningLookupEnabled;
  bool get listeningAutoFollow => _listeningAutoFollow;
  double get ttsRate => _ttsRate;
  bool get preferUkAccent => _preferUkAccent;
  bool get autoCheckInOnActivity => _autoCheckInOnActivity;
  Map<String, int> get readingSecondsByDay => _readingSecondsByDay;
  int get totalReadingSeconds {
    var sum = 0;
    for (final v in _readingSecondsByDay.values) {
      sum += v;
    }
    return sum;
  }

  int get todayReadingSeconds =>
      _readingSecondsByDay[_dayKey(DateTime.now())] ?? 0;

  int get last7DaysReadingSeconds {
    final now = DateTime.now();
    var sum = 0;
    for (var i = 0; i < 7; i++) {
      final d = now.subtract(Duration(days: i));
      sum += _readingSecondsByDay[_dayKey(d)] ?? 0;
    }
    return sum;
  }

  List<String> get recentLookupWords => _recentLookupWords;

  List<MobileListeningEpisode> get episodes => _episodes;
  Map<String, MobileEpisodeProgress> get episodeProgress => _episodeProgress;
  List<MobileReadingArticle> get articles => _articles;
  Map<String, MobileReadingProgress> get readingProgress => _readingProgress;
  Map<String, int> get annotationCounts => _annotationCounts;
  List<MobileSavedWord> get savedWords => _savedWords;
  Set<String> get savedWordLemmas => _savedWordLemmas;
  Map<String, MobileVocabReviewState> get vocabReviewStates =>
      _vocabReviewStates;
  Set<String> get cachedEpisodeIds => _cachedEpisodeIds;
  int get audioCacheBytes => _audioCacheBytes;
  int get pendingSyncCount => _pendingSyncCount;
  String get appVersion => _appVersion;
  bool get cellularDownloadsApprovedThisSession =>
      _cellularDownloadsApprovedThisSession;
  String? get pendingProcessText => _pendingProcessText;

  int get completedArticlesCount => _articles
      .where((a) => _readingProgress[a.id]?.isCompleted == true)
      .length;

  int get totalStarredSentencesCount {
    var sum = 0;
    for (final p in _episodeProgress.values) {
      sum += p.starredIndices.length;
    }
    return sum;
  }

  int get totalAnnotationsCount {
    var sum = 0;
    for (final cnt in _annotationCounts.values) {
      sum += cnt;
    }
    return sum;
  }

  void enqueueProcessText(String text) {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return;
    _pendingProcessText = cleaned;
    notifyListeners();
  }

  String? consumePendingProcessText() {
    final text = _pendingProcessText;
    if (text == null) return null;
    _pendingProcessText = null;
    return text;
  }

  Future<bool> shareTextFile({
    required String fileName,
    required String content,
    String mimeType = 'text/plain',
  }) async {
    final override = shareFileOverride;
    if (override != null) {
      return override(fileName, content, mimeType);
    }
    if (!Platform.isAndroid) {
      await Clipboard.setData(ClipboardData(text: content));
      return false;
    }
    final ok = await _systemChannel.invokeMethod<bool>('shareTextFile', {
      'fileName': fileName,
      'content': content,
      'mimeType': mimeType,
    });
    return ok == true;
  }

  Future<String?> pickLocalImageFile() async {
    final override = imagePickerOverride;
    if (override != null) return override();
    if (!Platform.isAndroid) return null;
    final path = await _systemChannel.invokeMethod<String>('pickImageFile');
    if (path == null || path.trim().isEmpty) return null;
    return path.trim();
  }

  Future<void> _bindShareChannel() async {
    if (_shareChannelBound) return;
    _shareChannelBound = true;
    try {
      _shareChannel.setMethodCallHandler((call) async {
        if (call.method == 'onProcessText') {
          final text = (call.arguments as String?)?.trim() ?? '';
          if (text.isNotEmpty) {
            enqueueProcessText(text);
          }
        }
      });
      final initialProcessText = await _shareChannel.invokeMethod<dynamic>(
        'consumeInitialProcessText',
      );
      if (initialProcessText is String &&
          initialProcessText.trim().isNotEmpty) {
        enqueueProcessText(initialProcessText);
      }
    } catch (_) {}
  }

  int get totalListenedSeconds {
    var sum = 0;
    for (final p in _episodeProgress.values) {
      sum += p.listenedSeconds;
    }
    return sum;
  }

  void approveCellularDownloadsForSession() {
    _cellularDownloadsApprovedThisSession = true;
  }

  Future<bool> isOnCellularNetwork() async {
    final override = cellularCheckOverride;
    if (override != null) return override();
    if (!Platform.isAndroid) return false;
    try {
      return await _systemChannel.invokeMethod<bool>('isCellularNetwork') ==
          true;
    } catch (_) {
      return false;
    }
  }

  Future<Uri?> _ensureArtworkUri() async {
    if (_cachedArtworkUri != null) return _cachedArtworkUri;
    try {
      final cache = _audioCache;
      if (cache == null) return null;
      final artFile = File(p.join(cache.cacheRoot.path, 'app_mark_art.png'));
      if (!await artFile.exists()) {
        final data = await rootBundle.load('assets/brand/app_mark.png');
        await artFile.parent.create(recursive: true);
        await artFile.writeAsBytes(
          data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          flush: true,
        );
      }
      _cachedArtworkUri = Uri.file(artFile.path);
      return _cachedArtworkUri;
    } catch (_) {
      return null;
    }
  }

  bool isWordDueForReview(String wordId, {DateTime? now}) {
    final review = _vocabReviewStates[wordId];
    if (review == null) return true;
    return review.isDueAt((now ?? DateTime.now()).toUtc());
  }

  int get dueVocabCount {
    final nowUtc = DateTime.now().toUtc();
    var count = 0;
    for (final w in _savedWords) {
      final review = _vocabReviewStates[w.id];
      if (review == null || review.isDueAt(nowUtc)) {
        count++;
      }
    }
    return count;
  }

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
      if (map['listeningAutoFollow'] is bool) {
        _listeningAutoFollow = map['listeningAutoFollow'] as bool;
      }
      final savedTtsRate = (map['ttsRate'] as num?)?.toDouble();
      if (savedTtsRate != null && savedTtsRate >= 0.5 && savedTtsRate <= 2.0) {
        _ttsRate = savedTtsRate;
      }
      if (map['preferUkAccent'] is bool) {
        _preferUkAccent = map['preferUkAccent'] as bool;
      }
      if (map['autoCheckInOnActivity'] is bool) {
        _autoCheckInOnActivity = map['autoCheckInOnActivity'] as bool;
      }
      if (map['autoSyncEnabled'] is bool) {
        _autoSyncEnabled = map['autoSyncEnabled'] as bool;
      }
      final rawReadingSecs = map['readingSecondsByDay'];
      if (rawReadingSecs is Map) {
        final next = <String, int>{};
        for (final entry in rawReadingSecs.entries) {
          final k = entry.key.toString().trim();
          final v = (entry.value as num?)?.toInt() ?? 0;
          if (k.isNotEmpty && v > 0) next[k] = v;
        }
        _readingSecondsByDay = next;
      }
      final rawCheckedDays = map['checkedDayKeys'];
      if (rawCheckedDays is List) {
        _checkedDayKeys = {
          for (final item in rawCheckedDays)
            if (item is String && item.trim().isNotEmpty) item.trim(),
        };
      }
      final rawHistory = map['recentLookupWords'];
      if (rawHistory is List) {
        _recentLookupWords = [
          for (final item in rawHistory)
            if (item is String && item.trim().isNotEmpty) item.trim(),
        ].take(20).toList(growable: false);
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
          'listeningAutoFollow': _listeningAutoFollow,
          'ttsRate': _ttsRate,
          'preferUkAccent': _preferUkAccent,
          'autoCheckInOnActivity': _autoCheckInOnActivity,
          'autoSyncEnabled': _autoSyncEnabled,
          'readingSecondsByDay': _readingSecondsByDay,
          'checkedDayKeys': _checkedDayKeys.toList()..sort(),
          'recentLookupWords': _recentLookupWords,
        }),
        flush: true,
      );
    } catch (_) {}
  }

  Future<void> setThemeStyle(MobileAppThemeStyle style) async {
    if (_followSystemTheme) {
      if (style.isDark) {
        if (_preferredDarkTheme == style) return;
        _preferredDarkTheme = style;
      } else {
        if (_preferredLightTheme == style) return;
        _preferredLightTheme = style;
      }
      notifyListeners();
      await _saveLocalPreferences();
      return;
    }
    if (_themeStyle == style) return;
    _themeStyle = style;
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

  Future<void> setListeningAutoFollow(bool enabled) async {
    if (_listeningAutoFollow == enabled) return;
    _listeningAutoFollow = enabled;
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

  Future<void> setPreferUkAccent(bool uk) async {
    if (_preferUkAccent == uk) return;
    _preferUkAccent = uk;
    notifyListeners();
    await _saveLocalPreferences();
  }

  Future<void> setAutoCheckInOnActivity(bool enabled) async {
    if (_autoCheckInOnActivity == enabled) return;
    _autoCheckInOnActivity = enabled;
    notifyListeners();
    await _saveLocalPreferences();
  }

  Future<void> recordReadingDuration(int seconds) async {
    if (seconds <= 0) return;
    final key = _dayKey(DateTime.now());
    final next = Map<String, int>.from(_readingSecondsByDay);
    next[key] = (next[key] ?? 0) + seconds;
    // Keep at most 365 days of local history to keep prefs compact.
    if (next.length > 365) {
      final sortedKeys = next.keys.toList()..sort();
      for (final oldKey in sortedKeys.take(next.length - 365)) {
        next.remove(oldKey);
      }
    }
    _readingSecondsByDay = next;
    if (_autoCheckInOnActivity && next[key]! >= 30) {
      _maybeAutoCheckIn();
    }
    notifyListeners();
    await _saveLocalPreferences();
  }

  void _maybeAutoCheckIn() {
    if (!_autoCheckInOnActivity) return;
    final key = _dayKey(DateTime.now());
    if (_checkedDayKeys.contains(key)) return;
    _checkedDayKeys = {..._checkedDayKeys, key};
  }

  Future<void> recordLookupHistory(String word) async {
    final cleaned = word.trim();
    if (cleaned.isEmpty) return;
    final lower = cleaned.toLowerCase();
    final next = <String>[
      cleaned,
      for (final w in _recentLookupWords)
        if (w.toLowerCase() != lower) w,
    ].take(20).toList(growable: false);
    _recentLookupWords = next;
    notifyListeners();
    await _saveLocalPreferences();
  }

  Future<void> setAutoSyncEnabled(bool enabled) async {
    if (_autoSyncEnabled == enabled) return;
    _autoSyncEnabled = enabled;
    _configurePeriodicSyncTimer();
    notifyListeners();
    await _saveLocalPreferences();
    if (enabled && isAuthenticated) {
      scheduleAutoSync(minInterval: Duration.zero);
    }
  }

  void _configurePeriodicSyncTimer() {
    _periodicSyncTimer?.cancel();
    _periodicSyncTimer = null;
    if (!_autoSyncEnabled ||
        !isAuthenticated ||
        Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }
    _periodicSyncTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      if (_autoSyncEnabled && isAuthenticated && !_isSyncing) {
        syncNow().catchError((_) => null);
      }
    });
  }

  Future<void> checkInToday() async {
    final key = _dayKey(DateTime.now());
    if (_checkedDayKeys.contains(key)) return;
    _checkedDayKeys = {..._checkedDayKeys, key};
    notifyListeners();
    await _saveLocalPreferences();
  }

  Future<void> updateProfile({
    required String nickname,
    required String bio,
    required int avatarColorIndex,
    String? newAvatarSourcePath,
    bool clearAvatarImage = false,
  }) async {
    final store = _profileStore;
    var avatarPath = _profile.avatarImagePath;
    if (clearAvatarImage) {
      if (avatarPath != null && store != null) {
        await store.deleteManagedAvatar(avatarPath);
      }
      avatarPath = null;
    } else if (newAvatarSourcePath != null &&
        newAvatarSourcePath.trim().isNotEmpty &&
        newAvatarSourcePath != avatarPath) {
      if (store != null) {
        avatarPath = await store.importAvatarImage(
          newAvatarSourcePath,
          previousManagedPath: avatarPath,
        );
      } else {
        avatarPath = newAvatarSourcePath;
      }
    }
    final next = _profile.copyWith(
      nickname: nickname.trim(),
      bio: bio.trim(),
      avatarColorIndex: avatarColorIndex,
      avatarImagePath: avatarPath,
      clearAvatarImage: clearAvatarImage,
      createdAt: _profile.createdAt ?? DateTime.now().toUtc(),
    );
    _profile = store != null ? await store.save(next) : next;
    notifyListeners();
  }

  Future<void> clearLookupHistory() async {
    if (_recentLookupWords.isEmpty) return;
    _recentLookupWords = const [];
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
    // Clean up orphaned .part files from interrupted downloads asynchronously.
    unawaited(
      _audioCache!.pruneOrphanedPartFiles().then((removed) async {
        if (removed > 0 && _audioCache != null) {
          _audioCacheBytes = await _audioCache!.totalCacheBytes();
          notifyListeners();
        }
      }).catchError((_) {}),
    );

    final savedSession = await authStore.loadSession();
    if (savedSession != null) {
      await _activateSession(savedSession, triggerSync: true);
    }
    // Warm up offline dictionary in background without blocking splash
    dictionary.ensureReady().catchError((_) {});
    if (Platform.isAndroid) {
      try {
        final v = await _systemChannel.invokeMethod<String>('getAppVersion');
        if (v != null && v.trim().isNotEmpty) {
          _appVersion = v.trim();
        }
      } catch (_) {}
    }
    await _bindShareChannel();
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
    _profileStore = MobileUserProfileStore(
      baseDir: baseDir,
      userId: session.user.id,
    );
    _profile = await _profileStore!.load();
    _session = session;
    _serverUrl = session.serverUrl;
    _authNotice = null;
    _syncError = null;
    await reloadLocalData();
    _configurePeriodicSyncTimer();
    notifyListeners();
    if (triggerSync && _autoSyncEnabled) {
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
    _periodicSyncTimer?.cancel();
    _periodicSyncTimer = null;
    _store = null;
    _profileStore = null;
    _profile = const MobileUserProfile();
    _session = null;
    _accountStatus = null;
    _episodes = const [];
    _episodeProgress = const {};
    _articles = const [];
    _readingProgress = const {};
    _annotationCounts = const {};
    _savedWords = const [];
    _savedWordLemmas = const {};
    _vocabReviewStates = const {};
    _cachedEpisodeIds = const {};
    _pendingSyncCount = 0;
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

  Future<List<CloudSessionInfo>> listSessions() async {
    final s = _session;
    if (s == null) return const [];
    return cloudClient.listSessions(
      serverUrl: s.serverUrl,
      token: s.accessToken,
    );
  }

  Future<int> revokeOtherSessions() async {
    final s = _session;
    if (s == null) return 0;
    return cloudClient.revokeOtherSessions(
      serverUrl: s.serverUrl,
      token: s.accessToken,
    );
  }

  Future<void> revokeSession(String sessionId) async {
    final s = _session;
    if (s == null) return;
    await cloudClient.revokeSession(
      serverUrl: s.serverUrl,
      token: s.accessToken,
      sessionId: sessionId,
    );
  }

  Future<void> deleteAccount(String password) async {
    final s = _session;
    if (s == null) return;
    await cloudClient.deleteAccount(
      serverUrl: s.serverUrl,
      token: s.accessToken,
      password: password,
    );
    await playback.stopAndClear();
    await authStore.clearSession();
    await _store?.close();
    _periodicSyncTimer?.cancel();
    _periodicSyncTimer = null;
    _store = null;
    _profileStore = null;
    _profile = const MobileUserProfile();
    _session = null;
    _accountStatus = null;
    _episodes = const [];
    _episodeProgress = const {};
    _articles = const [];
    _readingProgress = const {};
    _annotationCounts = const {};
    _savedWords = const [];
    _savedWordLemmas = const {};
    _vocabReviewStates = const {};
    _cachedEpisodeIds = const {};
    _pendingSyncCount = 0;
    _pendingSync = false;
    _pendingForceFull = false;
    _syncError = null;
    _authNotice = '账号已注销，云端数据已永久删除。';
    notifyListeners();
  }

  Future<WrongBookResponse> fetchWrongBook({
    String status = 'active',
    String examType = 'all',
  }) async {
    final s = _session;
    if (s == null) {
      return const WrongBookResponse(
        items: [],
        totalCount: 0,
        activeCount: 0,
      );
    }
    return cloudClient.fetchWrongBook(
      serverUrl: s.serverUrl,
      token: s.accessToken,
      status: status,
      examType: examType,
    );
  }

  Future<void> reloadLocalData() async {
    final st = _store;
    if (st == null || !st.db.isOpen) return;
    final episodes = await st.listEpisodes();
    if (_store != st || !st.db.isOpen) return;
    final episodeProgress = await st.getAllEpisodeProgressMap();
    if (_store != st || !st.db.isOpen) return;
    final articles = await st.listArticles();
    if (_store != st || !st.db.isOpen) return;
    final readingProgress = await st.getAllProgressMap();
    if (_store != st || !st.db.isOpen) return;
    final annotationCounts = await st.getAnnotationCountsByArticle();
    if (_store != st || !st.db.isOpen) return;
    final savedWords = await st.listSavedWords();
    final savedWordLemmas = {
      for (final w in savedWords)
        if (w.lemma.trim().isNotEmpty) w.lemma.trim().toLowerCase(),
    };
    if (_store != st || !st.db.isOpen) return;
    final vocabReviewStates = await st.getAllVocabReviewStates();
    if (_store != st || !st.db.isOpen) return;
    final lastSyncAt = await st.getSyncCursor('last_sync_at');
    if (_store != st || !st.db.isOpen) return;
    final pendingSyncCount = await st.countPendingDirtyItems();
    if (_store != st || !st.db.isOpen) return;
    CloudAccountStatus? cachedAccountStatus;
    if (_accountStatus == null) {
      final cachedStatusRaw =
          await st.getSyncCursor('cached_account_status_json');
      if (_store != st || !st.db.isOpen) return;
      if (cachedStatusRaw != null && cachedStatusRaw.isNotEmpty) {
        try {
          final decoded = jsonDecode(cachedStatusRaw);
          if (decoded is Map) {
            cachedAccountStatus = CloudAccountStatus.fromJson(
              Map<String, dynamic>.from(decoded),
            );
          }
        } catch (_) {}
      }
    }
    int? audioCacheBytes;
    Set<String>? cachedEpisodeIds;
    if (_audioCache != null) {
      audioCacheBytes = await _audioCache!.totalCacheBytes();
      cachedEpisodeIds = await _audioCache!.computeCachedEpisodeIds(episodes);
    }
    if (_store != st || !st.db.isOpen) return;
    // Commit all reloaded snapshots atomically so listeners never observe
    // partially refreshed state (e.g., new articles before pending queries finish).
    _episodes = episodes;
    _episodeProgress = episodeProgress;
    _articles = articles;
    _readingProgress = readingProgress;
    _annotationCounts = annotationCounts;
    _savedWords = savedWords;
    _savedWordLemmas = savedWordLemmas;
    _vocabReviewStates = vocabReviewStates;
    _lastSyncAt = lastSyncAt;
    _pendingSyncCount = pendingSyncCount;
    if (_accountStatus == null && cachedAccountStatus != null) {
      _accountStatus = cachedAccountStatus;
    }
    if (audioCacheBytes != null && cachedEpisodeIds != null) {
      _audioCacheBytes = audioCacheBytes;
      _cachedEpisodeIds = cachedEpisodeIds;
    }
    notifyListeners();
  }

  void scheduleAutoSync({Duration minInterval = const Duration(seconds: 12)}) {
    if (!isAuthenticated || !_autoSyncEnabled) return;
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
    if (s == null || !_isActiveStore(st)) return null;
    final activeStore = st!;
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
        store: activeStore,
        serverUrl: s.serverUrl,
        accessToken: s.accessToken,
        audioCache: _audioCache,
      );
      final summary = await coordinator.syncAll(
        forceFullReading: forceFullReading,
      );
      if (!_isActiveStore(activeStore)) return summary;
      try {
        final fetchedStatus = await cloudClient.fetchStatus(
          serverUrl: s.serverUrl,
          token: s.accessToken,
        );
        if (!_isActiveStore(activeStore)) return summary;
        _accountStatus = fetchedStatus;
        await activeStore.setSyncCursor(
          'cached_account_status_json',
          jsonEncode(fetchedStatus.toJson()),
        );
      } catch (_) {}
      if (!_isActiveStore(activeStore)) return summary;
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
    // Clean up orphaned .part files from interrupted downloads asynchronously.
    unawaited(
      _audioCache!.pruneOrphanedPartFiles().then((removed) async {
        if (removed > 0 && _audioCache != null) {
          _audioCacheBytes = await _audioCache!.totalCacheBytes();
          notifyListeners();
        }
      }).catchError((_) {}),
    );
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
    final artUri = await _ensureArtworkUri();
    await playback.loadEpisode(
      episode: ep,
      localAudioFile: prepared.audioFile,
      subtitles: prepared.subtitles,
      initialProgress: initial,
      artUri: artUri,
      onPersistProgress: (prog) async {
        final storeRef = _store;
        if (!_isActiveStore(storeRef)) return;
        final activeStore = storeRef!;
        await activeStore.upsertEpisodeProgress(prog);
        if (!_isActiveStore(activeStore)) return;
        final pendingSyncCount = await activeStore.countPendingDirtyItems();
        if (!_isActiveStore(activeStore)) return;
        _episodeProgress = {..._episodeProgress, prog.episodeId: prog};
        _pendingSyncCount = pendingSyncCount;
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

  bool _isActiveStore(MobileLocalStore? st) {
    return st != null && identical(st, _store) && st.db.isOpen;
  }

  Future<MobileReadingArticle> createArticle({
    required String title,
    required String content,
    String sourceType = 'manual',
    String sourceName = '',
    String author = '',
    String siteName = '',
    String summary = '',
  }) async {
    final st = _store;
    if (!_isActiveStore(st)) {
      throw StateError('尚未初始化本地存储，无法创建文章。');
    }
    final activeStore = st!;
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
    await activeStore.upsertArticle(article);
    if (!_isActiveStore(activeStore)) return article;
    await reloadLocalData();
    syncNow().catchError((_) => null);
    return article;
  }

  Future<void> deleteArticle(String articleId) async {
    final st = _store;
    if (st == null || !st.db.isOpen) return;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await st.softDeleteArticle(articleId, nowIso);
    if (!st.db.isOpen) return;
    await reloadLocalData();
    syncNow().catchError((_) => null);
  }

  Future<MobileReadingArticle?> updateArticle(
    MobileReadingArticle existing, {
    required String title,
    required String content,
    String? folder,
    String? tags,
  }) async {
    final st = _store;
    if (st == null) return null;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final cleanContent = content.trim();
    final wc = cleanContent
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .length;
    final updated = MobileReadingArticle(
      id: existing.id,
      title: title.trim().isEmpty ? existing.title : title.trim(),
      content: cleanContent.isEmpty ? existing.content : cleanContent,
      sourceType: existing.sourceType,
      sourceName: existing.sourceName,
      author: existing.author,
      publishedAt: existing.publishedAt,
      summary: existing.summary,
      siteName: existing.siteName,
      wordCount: wc,
      difficulty: existing.difficulty,
      folder: (folder ?? existing.folder).trim(),
      tags: (tags ?? existing.tags).trim(),
      createdAt: existing.createdAt,
      updatedAt: nowIso,
      deletedAt: null,
    );
    await st.upsertArticle(updated);
    await reloadLocalData();
    syncNow().catchError((_) => null);
    return updated;
  }

  Future<void> restoreArticle(MobileReadingArticle article) async {
    final st = _store;
    if (st == null || !st.db.isOpen) return;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await st.upsertArticle(
      MobileReadingArticle(
        id: article.id,
        title: article.title,
        content: article.content,
        sourceType: article.sourceType,
        sourceName: article.sourceName,
        author: article.author,
        publishedAt: article.publishedAt,
        summary: article.summary,
        siteName: article.siteName,
        wordCount: article.wordCount,
        difficulty: article.difficulty,
        folder: article.folder,
        tags: article.tags,
        createdAt: article.createdAt,
        updatedAt: nowIso,
        deletedAt: null,
      ),
    );
    if (!st.db.isOpen) return;
    await reloadLocalData();
    syncNow().catchError((_) => null);
  }

  Future<void> updateReadingProgress({
    required String articleId,
    required int paragraphIndex,
    required double percent,
    bool markCompleted = false,
    bool clearCompleted = false,
  }) async {
    final st = _store;
    if (st == null || !st.db.isOpen) return;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final existing = await st.getProgress(articleId);
    if (!st.db.isOpen) return;
    final completedAt = clearCompleted
        ? null
        : (markCompleted
            ? (existing?.completedAt ?? nowIso)
            : existing?.completedAt);
    final completedUpdatedAt = (markCompleted || clearCompleted)
        ? nowIso
        : existing?.completedUpdatedAt;
    final resolvedPct = markCompleted
        ? 1.0
        : (clearCompleted
            ? percent.clamp(0.0, 0.99)
            : percent.clamp(0.0, 1.0));
    final prog = MobileReadingProgress(
      articleId: articleId,
      paragraphIndex: paragraphIndex,
      percent: resolvedPct,
      updatedAt: nowIso,
      completedAt: completedAt,
      completedUpdatedAt: completedUpdatedAt,
    );
    await st.upsertProgress(prog);
    if (!_isActiveStore(st)) return;
    final pendingSyncCount = await st.countPendingDirtyItems();
    if (!_isActiveStore(st)) return;
    _readingProgress = {..._readingProgress, articleId: prog};
    _pendingSyncCount = pendingSyncCount;
    if (markCompleted) {
      _maybeAutoCheckIn();
      unawaited(_saveLocalPreferences());
    }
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
    final st = _store;
    if (!_isActiveStore(st)) {
      throw StateError('尚未初始化本地存储，无法添加批注。');
    }
    final activeStore = st!;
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
    await activeStore.upsertAnnotation(ann);
    if (!_isActiveStore(activeStore)) return ann;
    final annotationCounts = await activeStore.getAnnotationCountsByArticle();
    if (!_isActiveStore(activeStore)) return ann;
    final pendingSyncCount = await activeStore.countPendingDirtyItems();
    if (!_isActiveStore(activeStore)) return ann;
    _annotationCounts = annotationCounts;
    _pendingSyncCount = pendingSyncCount;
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
    if (!_isActiveStore(st)) return;
    final activeStore = st!;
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
    await activeStore.upsertAnnotation(updated);
    if (!_isActiveStore(activeStore)) return;
    final pendingSyncCount = await activeStore.countPendingDirtyItems();
    if (!_isActiveStore(activeStore)) return;
    _pendingSyncCount = pendingSyncCount;
    notifyListeners();
    syncNow().catchError((_) => null);
  }

  Future<void> deleteAnnotation(String annotationId) async {
    final st = _store;
    if (!_isActiveStore(st)) return;
    final activeStore = st!;
    await activeStore.softDeleteAnnotation(
      annotationId,
      DateTime.now().toUtc().toIso8601String(),
    );
    if (!_isActiveStore(activeStore)) return;
    final annotationCounts = await activeStore.getAnnotationCountsByArticle();
    if (!_isActiveStore(activeStore)) return;
    final pendingSyncCount = await activeStore.countPendingDirtyItems();
    if (!_isActiveStore(activeStore)) return;
    _annotationCounts = annotationCounts;
    _pendingSyncCount = pendingSyncCount;
    notifyListeners();
    syncNow().catchError((_) => null);
  }

  MobileSavedWord? findExistingSavedWord({
    required String lemma,
    String sentence = '',
  }) {
    final normLemma = lemma.trim().toLowerCase();
    if (normLemma.isEmpty) return null;
    final normSentence = sentence.trim();
    for (final w in _savedWords) {
      if (w.lemma.trim().toLowerCase() == normLemma &&
          w.sentence.trim() == normSentence) {
        return w;
      }
    }
    return null;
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
    String? existingId,
  }) async {
    final st = _store;
    if (!_isActiveStore(st)) {
      throw StateError('尚未初始化本地存储，无法收藏生词。');
    }
    final activeStore = st!;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    MobileSavedWord? existing;
    if (existingId != null && existingId.isNotEmpty) {
      for (final w in _savedWords) {
        if (w.id == existingId) {
          existing = w;
          break;
        }
      }
    }
    existing ??= findExistingSavedWord(lemma: lemma, sentence: sentence);

    final word = existing != null
        ? MobileSavedWord(
            id: existing.id,
            articleId:
                articleId.isNotEmpty ? articleId : existing.articleId,
            sourceType:
                existing.sourceType.isNotEmpty ? existing.sourceType : sourceType,
            sourceId: sourceId.isNotEmpty ? sourceId : existing.sourceId,
            sourceTitle:
                sourceTitle.isNotEmpty ? sourceTitle : existing.sourceTitle,
            wordId: existing.wordId,
            lemma: lemma.trim().isNotEmpty ? lemma.trim() : existing.lemma,
            definition: definition.trim().isNotEmpty
                ? definition.trim()
                : existing.definition,
            pronunciation: pronunciation.trim().isNotEmpty
                ? pronunciation.trim()
                : existing.pronunciation,
            contextMeaning: contextMeaning.trim(),
            note: note.trim(),
            sentence:
                sentence.trim().isNotEmpty ? sentence.trim() : existing.sentence,
            sentenceTranslation: sentenceTranslation.trim().isNotEmpty
                ? sentenceTranslation.trim()
                : existing.sentenceTranslation,
            paragraphIndex:
                paragraphIndex != 0 ? paragraphIndex : existing.paragraphIndex,
            createdAt: existing.createdAt,
            updatedAt: nowIso,
            deletedAt: null,
          )
        : MobileSavedWord(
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
    await activeStore.upsertSavedWord(word);
    if (!_isActiveStore(activeStore)) return word;
    await reloadLocalData();
    syncNow().catchError((_) => null);
    return word;
  }

  Future<void> updateSavedWordNote(MobileSavedWord word, String newNote) async {
    final st = _store;
    if (st == null || !st.db.isOpen) return;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await st.upsertSavedWord(
      word.copyWith(note: newNote.trim(), updatedAt: nowIso),
    );
    if (!st.db.isOpen) return;
    await reloadLocalData();
    syncNow().catchError((_) => null);
  }

  Future<void> deleteSavedWord(String wordId) async {
    final st = _store;
    if (st == null || !st.db.isOpen) return;
    await st.softDeleteSavedWord(
      wordId,
      DateTime.now().toUtc().toIso8601String(),
    );
    if (!st.db.isOpen) return;
    await reloadLocalData();
    syncNow().catchError((_) => null);
  }

  Future<MobileVocabReviewState?> recordVocabReview(
    String wordId, {
    required bool mastered,
    DateTime? now,
  }) async {
    final st = _store;
    if (st == null || !st.db.isOpen) return null;
    final next = computeNextVocabReview(
      _vocabReviewStates[wordId],
      wordId: wordId,
      mastered: mastered,
      now: now,
    );
    await st.upsertVocabReviewState(next);
    if (!_isActiveStore(st)) return next;
    final pendingSyncCount = await st.countPendingDirtyItems();
    if (!_isActiveStore(st)) return next;
    _vocabReviewStates = {..._vocabReviewStates, wordId: next};
    _pendingSyncCount = pendingSyncCount;
    _maybeAutoCheckIn();
    unawaited(_saveLocalPreferences());
    notifyListeners();
    return next;
  }

  Future<void> restoreSavedWord(MobileSavedWord word) async {
    final st = _store;
    if (st == null || !st.db.isOpen) return;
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
    if (!st.db.isOpen) return;
    await reloadLocalData();
    syncNow().catchError((_) => null);
  }

  @override
  void dispose() {
    _periodicSyncTimer?.cancel();
    _periodicSyncTimer = null;
    if (_shareChannelBound) {
      _shareChannel.setMethodCallHandler(null);
      _shareChannelBound = false;
    }
    playback.removeListener(_onPlaybackChanged);
    if (ownsPlayback && playback is ListeningAudioHandler) {
      unawaited((playback as ListeningAudioHandler).disposeHandler());
    }
    cloudClient.close();
    super.dispose();
  }
}
