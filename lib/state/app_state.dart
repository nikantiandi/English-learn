import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../config.dart';
import '../models.dart';
import '../services/ai_model_store.dart';
import '../services/app_logger.dart';
import '../services/check_in_store.dart';
import '../services/download_settings_store.dart';
import '../services/library_service.dart';
import '../services/library_view_service.dart';
import '../services/listening_progress_service.dart';
import '../services/local_source_history_store.dart';
import '../services/pipeline_service.dart';
import '../services/preferences_service.dart';
import '../services/pronunciation_service.dart';
import '../services/task_history_service.dart';
import '../services/trash_service.dart';
import '../source_identity.dart';
import '../theme.dart';

enum AppView { overview, home, study, reading, practice, profile }

enum SettingsSection {
  general,
  appearance,
  models,
  network,
  environment,
  shortcuts,
  listening,
  practice,
}

enum TaskPhase { idle, running, success, failure, stopped }

class LogEntry {
  const LogEntry(this.text, this.isError);

  final String text;
  final bool isError;
}

class TaskCompletionNotice {
  const TaskCompletionNotice({
    required this.success,
    required this.title,
    required this.message,
    this.episode,
  });

  final bool success;
  final String title;
  final String message;
  final Episode? episode;
}

class AppState extends ChangeNotifier {
  AppState(
    this.config, {
    PreferencesService? preferencesService,
    TrashService? trashService,
    AiModelStore? aiModelStore,
    DownloadSettingsStore? downloadSettingsStore,
    PipelineService? pipelineService,
    LibraryViewService? libraryViewService,
    ListeningProgressService? listeningProgressService,
    CheckInStore? checkInStore,
    TaskHistoryService? taskHistoryService,
    LocalSourceHistoryStore? localSourceHistoryStore,
    StudyPreferences? initialPreferences,
  }) : _preferencesService = preferencesService ?? PreferencesService(),
       preferences = initialPreferences ?? const StudyPreferences(),
       _trashService = trashService ?? TrashService(),
       _aiModelStore =
           aiModelStore ?? BiliSubAiModelStore(configPath: config.configFile),
       _downloadSettingsStore =
           downloadSettingsStore ??
           BiliSubDownloadSettingsStore(configPath: config.configFile),
       _pipelineService =
           pipelineService ??
           PipelineService(
             bilisubRoot: config.bilisubRoot,
             configPath: config.configFile,
           ),
       _libraryViewService = libraryViewService ?? LibraryViewService(),
       _listeningProgressService =
           listeningProgressService ?? ListeningProgressService(),
       _checkInStore = checkInStore ?? CheckInStore(),
       _taskHistoryService = taskHistoryService ?? TaskHistoryService(),
       _localSourceHistoryStore =
           localSourceHistoryStore ?? LocalSourceHistoryStore();

  final AppConfig config;
  final PreferencesService _preferencesService;
  final TrashService _trashService;
  final AiModelStore _aiModelStore;
  final DownloadSettingsStore _downloadSettingsStore;
  final LibraryViewService _libraryViewService;
  final ListeningProgressService _listeningProgressService;
  final CheckInStore _checkInStore;
  final TaskHistoryService _taskHistoryService;
  final LocalSourceHistoryStore _localSourceHistoryStore;
  final PipelineService _pipelineService;
  late final LibraryService _libraryService = LibraryService(
    outputRoot: config.outputDir,
  );

  List<Episode> episodes = const [];
  bool libraryLoading = true;
  String? libraryError;
  bool initialized = false;
  bool _refreshing = false;

  StudyPreferences preferences;
  AppThemeStyle get themeStyle => preferences.themeStyle;
  LibraryViewPreferences libraryView = const LibraryViewPreferences();
  ListeningProgressData listeningProgress = const ListeningProgressData();
  int _listeningSyncRevision = 0;
  int get listeningSyncRevision => _listeningSyncRevision;
  Future<void> _progressSaveChain = Future<void>.value();
  List<TaskHistoryEntry> taskHistory = const [];
  Future<void> _taskHistorySaveChain = Future<void>.value();
  String? _activeTaskHistoryId;
  List<LocalSourceHistoryEntry> localSourceHistory = const [];
  Future<void> _localSourceHistorySaveChain = Future<void>.value();
  Map<DateTime, Set<CheckInSource>> _checkInRecords =
      <DateTime, Set<CheckInSource>>{};
  Map<DateTime, Set<CheckInSource>> _persistedCheckInRecords =
      <DateTime, Set<CheckInSource>>{};
  Future<void>? _checkInsLoadFuture;
  Future<void> _checkInSaveChain = Future<void>.value();
  int _pendingCheckInWrites = 0;
  bool checkInsLoading = true;
  String? checkInError;

  Map<DateTime, Set<CheckInSource>> get checkInRecords => _checkInRecords;

  Set<DateTime> get checkedDays =>
      Set<DateTime>.unmodifiable(_checkInRecords.keys);

  set checkedDays(Set<DateTime> value) {
    _checkInRecords = _freezeCheckInRecords(<DateTime, Set<CheckInSource>>{
      for (final date in value)
        normalizeCheckInDate(date):
            _checkInRecords[normalizeCheckInDate(date)] ??
            const <CheckInSource>{},
    });
    _persistedCheckInRecords = _checkInRecords;
  }

  Set<CheckInSource> checkInSourcesFor(DateTime date) {
    return _checkInRecords[normalizeCheckInDate(date)] ??
        const <CheckInSource>{};
  }

  AiModelSettings? aiModels;
  bool aiModelsLoading = false;
  String? aiModelsError;

  DownloadSettings downloadSettings = const DownloadSettings();
  bool downloadSettingsLoading = false;
  String? downloadSettingsError;

  AppView view = AppView.overview;
  AppView _studyReturnView = AppView.home;
  Episode? activeEpisode;
  ({String dirPath, int sentenceIndex})? _pendingStudyJump;
  String? _pendingDroppedMediaPath;
  final List<String> _pendingDroppedMediaQueue = <String>[];
  String? _pendingDroppedDocumentPath;
  bool settingsOpen = false;
  SettingsSection settingsSection = SettingsSection.general;
  bool _pendingAiProviderEditor = false;

  TaskPhase phase = TaskPhase.idle;
  final List<LogEntry> logs = [];
  final List<String> steps = List<String>.generate(5, (_) => '');
  int stepIndex = -1;
  String? taskUrl;
  DateTime? taskStartedAt;
  int? taskPage;
  bool taskIsLocal = false;
  bool taskDirectAudio = false;
  String? taskTitle;
  String? taskSeries;
  String? taskFeedUrl;
  String? taskGuid;
  String? taskError;
  double? taskClipStartSeconds;
  double? taskClipEndSeconds;
  bool? taskSkipTranslate;
  bool? taskWithPhone;
  bool taskResume = false;
  Episode? lastGenerated;

  bool skipTranslate = false;
  bool withPhone = true;

  static final RegExp _stepLinePattern = RegExp(r'^\[(\d)/5\]');

  bool _starting = false;
  bool _disposed = false;
  DateTime? _lastLibraryRefreshAt;
  Timer? _logNotifyTimer;

  Future<void> init() async {
    try {
      await Future.wait([
        refreshLibrary(notify: false),
        _loadPreferences(notify: false),
        _loadAiModels(notify: false),
        _loadDownloadSettings(notify: false),
        _loadLibraryView(notify: false),
        _loadListeningProgress(notify: false),
        _loadCheckIns(notify: false),
        _loadTaskHistory(notify: false),
        _loadLocalSourceHistory(notify: false),
      ]);
      await _syncListeningAutoCheckIn();
    } catch (error, stack) {
      AppLogger.write('AppState.init', error, stack);
    } finally {
      initialized = true;
      notifyListeners();
    }
  }

  @override
  void notifyListeners() {
    // 关闭窗口时异步任务可能刚好结束，避免对已销毁的状态发通知。
    if (_disposed) return;
    super.notifyListeners();
  }

  final StreamController<TaskCompletionNotice> _taskCompletionController =
      StreamController<TaskCompletionNotice>.broadcast();

  Stream<TaskCompletionNotice> get onTaskCompleted =>
      _taskCompletionController.stream;

  void _emitTaskCompleted(TaskCompletionNotice notice) {
    if (_disposed || _taskCompletionController.isClosed) return;
    _taskCompletionController.add(notice);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _logNotifyTimer?.cancel();
    _logNotifyTimer = null;
    unawaited(_taskCompletionController.close());
    // 应用退出时同步结束仍在运行的 Python / FFmpeg 子进程树，避免留下孤立进程。
    _pipelineService.cancelSync();
    super.dispose();
  }

  Future<void> _loadAiModels({bool notify = true}) async {
    if (aiModelsLoading) return;
    aiModelsLoading = true;
    aiModelsError = null;
    if (notify) notifyListeners();
    try {
      aiModels = await _aiModelStore.load();
    } catch (error) {
      aiModelsError = '$error';
    } finally {
      aiModelsLoading = false;
      if (notify) notifyListeners();
    }
  }

  Future<void> reloadAiModels() => _loadAiModels();

  Future<void> _loadDownloadSettings({bool notify = true}) async {
    if (downloadSettingsLoading) return;
    downloadSettingsLoading = true;
    downloadSettingsError = null;
    if (notify) notifyListeners();
    try {
      downloadSettings = await _downloadSettingsStore.load();
    } catch (error) {
      downloadSettingsError = '$error';
    } finally {
      downloadSettingsLoading = false;
      if (notify) notifyListeners();
    }
  }

  Future<void> reloadDownloadSettings() => _loadDownloadSettings();

  Future<String?> saveDownloadSettings(DownloadSettings next) async {
    try {
      downloadSettings = await _downloadSettingsStore.save(next);
      downloadSettingsError = null;
      notifyListeners();
      return null;
    } catch (error) {
      return '$error';
    }
  }

  Future<String?> setWhisperModel(String model) {
    return _applyAiModelChange(() => _aiModelStore.setWhisperModel(model));
  }

  Future<String?> setActiveAiProvider(String id) {
    return _applyAiModelChange(() => _aiModelStore.setActiveProvider(id));
  }

  Future<String?> saveAiProvider(AiProviderDraft draft) {
    return _applyAiModelChange(() => _aiModelStore.saveProvider(draft));
  }

  Future<String?> deleteAiProvider(String id) {
    return _applyAiModelChange(() => _aiModelStore.deleteProvider(id));
  }

  Future<String?> saveAiProviderKey(String id, String apiKey) {
    return _applyAiModelChange(
      () => _aiModelStore.saveProviderApiKey(id, apiKey),
    );
  }

  Future<String?> clearAiProviderKey(String id) {
    return _applyAiModelChange(() => _aiModelStore.clearProviderApiKey(id));
  }

  /// 读取已保存的密钥用于连接测试；读取失败时返回 null，不阻断界面。
  Future<String?> readAiProviderKey(String id) async {
    try {
      return await _aiModelStore.loadProviderApiKey(id);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _applyAiModelChange(
    Future<AiModelSettings> Function() action,
  ) async {
    try {
      aiModels = await action();
      aiModelsError = null;
      notifyListeners();
      return null;
    } catch (error) {
      return '$error';
    }
  }

  Future<void> _loadPreferences({bool notify = true}) async {
    try {
      preferences = await _preferencesService.load();
    } catch (error, stack) {
      AppLogger.write('AppState.loadPreferences', error, stack);
      preferences = const StudyPreferences();
    }
    AppColors.apply(preferences.themeStyle);
    PronunciationAccentPreference.set(preferences.pronunciationAccent);
    if (notify) notifyListeners();
  }

  Future<void> _loadLibraryView({bool notify = true}) async {
    try {
      libraryView = await _libraryViewService.load();
    } catch (_) {
      libraryView = const LibraryViewPreferences();
    }
    if (notify) notifyListeners();
  }

  Future<void> _loadListeningProgress({bool notify = true}) async {
    try {
      listeningProgress = await _listeningProgressService.load();
    } catch (_) {
      listeningProgress = const ListeningProgressData();
    }
    if (notify) notifyListeners();
  }

  Future<void> _loadTaskHistory({bool notify = true}) async {
    var reconciled = false;
    try {
      final loaded = await _taskHistoryService.load();
      taskHistory = List<TaskHistoryEntry>.unmodifiable([
        for (final entry in loaded)
          if (entry.status == TaskPhase.running.name &&
              entry.id != _activeTaskHistoryId)
            () {
              reconciled = true;
              return entry.copyWith(
                status: TaskPhase.stopped.name,
                finishedAt: entry.finishedAt ?? entry.startedAt,
                error: (entry.error == null || entry.error!.isEmpty)
                    ? '应用退出时任务中断'
                    : entry.error,
              );
            }()
          else
            entry,
      ]);
      if (reconciled) {
        unawaited(_persistTaskHistory());
      }
    } catch (_) {
      taskHistory = const [];
    } finally {
      if (notify) notifyListeners();
    }
  }

  Future<void> _persistTaskHistory() {
    final snapshot = List<TaskHistoryEntry>.from(taskHistory);
    _taskHistorySaveChain = _taskHistorySaveChain.then((_) async {
      try {
        await _taskHistoryService.save(snapshot);
      } catch (error, stack) {
        AppLogger.write('AppState.saveTaskHistory', error, stack);
      }
    });
    return _taskHistorySaveChain;
  }

  void _recordTaskStarted() {
    final now = DateTime.now();
    final id = '${now.microsecondsSinceEpoch}';
    _activeTaskHistoryId = id;
    final entry = TaskHistoryEntry(
      id: id,
      title: taskTitle?.isNotEmpty == true
          ? taskTitle!
          : (taskSeries?.isNotEmpty == true ? taskSeries! : taskUrl ?? '未命名任务'),
      source: taskUrl ?? '',
      status: TaskPhase.running.name,
      startedAt: now,
      clipStartSeconds: taskClipStartSeconds,
      clipEndSeconds: taskClipEndSeconds,
    );
    taskHistory = List<TaskHistoryEntry>.unmodifiable(
      [entry, ...taskHistory].take(50),
    );
    notifyListeners();
    unawaited(_persistTaskHistory());
  }

  void _recordTaskFinished(TaskPhase status, {String? error}) {
    final id = _activeTaskHistoryId;
    if (id == null) return;
    taskHistory = List<TaskHistoryEntry>.unmodifiable([
      for (final entry in taskHistory)
        if (entry.id == id)
          entry.copyWith(
            status: status.name,
            finishedAt: DateTime.now(),
            error: error,
          )
        else
          entry,
    ]);
    _activeTaskHistoryId = null;
    notifyListeners();
    unawaited(_persistTaskHistory());
  }

  Future<void> clearTaskHistory() async {
    taskHistory = const [];
    notifyListeners();
    await _persistTaskHistory();
  }

  Future<void> _loadLocalSourceHistory({bool notify = true}) async {
    try {
      localSourceHistory = await _localSourceHistoryStore.load();
    } catch (_) {
      localSourceHistory = const [];
    } finally {
      if (notify) notifyListeners();
    }
  }

  Future<void> _persistLocalSourceHistory() {
    final snapshot = List<LocalSourceHistoryEntry>.from(localSourceHistory);
    _localSourceHistorySaveChain = _localSourceHistorySaveChain.then((_) async {
      try {
        await _localSourceHistoryStore.save(snapshot);
      } catch (error, stack) {
        AppLogger.write('AppState.saveLocalSourceHistory', error, stack);
      }
    });
    return _localSourceHistorySaveChain;
  }

  void _recordLocalSourceHistory({
    String? sourceUrl,
    String? sourceGuid,
    int? page,
    String title = '',
    DateTime? processedAt,
    bool isClip = false,
  }) {
    final normalizedUrl = normalizeSourceUrl(sourceUrl ?? '', page: page);
    final normalizedGuid = normalizeSourceGuid(sourceGuid ?? '');
    if (normalizedUrl.isEmpty && normalizedGuid.isEmpty) return;
    localSourceHistory = upsertLocalSourceHistory(
      localSourceHistory,
      LocalSourceHistoryEntry(
        url: normalizedUrl,
        guid: normalizedGuid,
        title: title,
        processedAt: processedAt ?? DateTime.now(),
        isClip: isClip,
      ),
      maxEntries: LocalSourceHistoryStore.maxEntries,
    );
    unawaited(_persistLocalSourceHistory());
  }

  LocalSourceHistoryEntry? findLocalTranscriptionRecord({
    String? sourceUrl,
    String? sourceGuid,
    int? page,
    bool preferClip = false,
  }) {
    return findLocalSourceHistoryEntry(
      localSourceHistory,
      sourceUrl: sourceUrl,
      sourceGuid: sourceGuid,
      page: page,
      preferClip: preferClip,
    );
  }

  EpisodeProgress? progressForEpisode(String dirPath) {
    return listeningProgress.forEpisode(dirPath);
  }

  Future<void> saveEpisodeProgress(
    String dirPath,
    EpisodeProgress progress, {
    int addListenedSeconds = 0,
    DateTime? now,
    bool fromSync = false,
  }) async {
    final normalized = p.normalize(dirPath);
    final existing = listeningProgress.forEpisode(normalized);
    if (addListenedSeconds == 0 &&
        _sameEpisodeProgressState(existing, progress)) {
      return;
    }

    final nextEpisodes = <String, EpisodeProgress>{};
    for (final entry in listeningProgress.episodes.entries) {
      if (!p.equals(entry.key, normalized)) {
        nextEpisodes[entry.key] = entry.value;
      }
    }
    if (progress.hasMeaningfulState) {
      nextEpisodes[normalized] = progress;
    }

    final effectiveNow = now ?? DateTime.now();
    var nextDaily = listeningProgress.dailySeconds;
    if (addListenedSeconds > 0) {
      final key = listeningDayKey(effectiveNow);
      nextDaily = <String, int>{
        ...listeningProgress.dailySeconds,
        key: (listeningProgress.dailySeconds[key] ?? 0) + addListenedSeconds,
      };
    }

    listeningProgress = ListeningProgressData(
      episodes: Map<String, EpisodeProgress>.unmodifiable(nextEpisodes),
      dailySeconds: Map<String, int>.unmodifiable(nextDaily),
    );
    if (!fromSync) {
      _listeningSyncRevision++;
    }
    notifyListeners();
    await _persistListeningProgress();
    if (listeningProgress.todayListenedSeconds(effectiveNow) >=
        autoCheckInListeningSeconds) {
      await recordCheckIn(CheckInSource.listening, now: effectiveNow);
    }
  }

  bool _sameEpisodeProgressState(EpisodeProgress? a, EpisodeProgress b) {
    if (a == null) return !b.hasMeaningfulState;
    if (!b.hasMeaningfulState) return false;
    return a.positionMs == b.positionMs &&
        a.durationMs == b.durationMs &&
        a.activeSentenceIndex == b.activeSentenceIndex &&
        a.totalSentences == b.totalSentences &&
        a.maxReachedIndex == b.maxReachedIndex &&
        a.listenedSeconds == b.listenedSeconds &&
        a.completed == b.completed &&
        a.starredIndices.length == b.starredIndices.length &&
        a.starredIndices.containsAll(b.starredIndices);
  }

  Future<void> resetEpisodeProgress(
    String dirPath, {
    bool keepStarred = true,
  }) async {
    final existing = progressForEpisode(dirPath);
    if (existing == null) return;
    final reset = EpisodeProgress(
      durationMs: existing.durationMs,
      totalSentences: existing.totalSentences,
      starredIndices: keepStarred ? existing.starredIndices : const <int>{},
      listenedSeconds: existing.listenedSeconds,
    );
    await saveEpisodeProgress(dirPath, reset);
  }

  Future<void> _persistListeningProgress() {
    final snapshot = listeningProgress;
    _progressSaveChain = _progressSaveChain.then((_) async {
      try {
        await _listeningProgressService.save(snapshot);
      } catch (error, stack) {
        AppLogger.write('AppState.saveListeningProgress', error, stack);
      }
    });
    return _progressSaveChain;
  }

  Future<void> _applyEpisodeRenameToProgress(
    Episode episode,
    String newPath,
  ) async {
    final existing = listeningProgress.forEpisode(episode.dirPath);
    if (existing == null) return;
    final nextEpisodes = <String, EpisodeProgress>{};
    for (final entry in listeningProgress.episodes.entries) {
      if (!p.equals(entry.key, episode.dirPath)) {
        nextEpisodes[entry.key] = entry.value;
      }
    }
    nextEpisodes[p.normalize(newPath)] = existing;
    listeningProgress = listeningProgress.copyWith(
      episodes: Map<String, EpisodeProgress>.unmodifiable(nextEpisodes),
    );
    notifyListeners();
    await _persistListeningProgress();
  }

  Future<void> _applySeriesRenameToProgress(
    String oldDirectory,
    String newDirectory,
  ) async {
    var changed = false;
    final nextEpisodes = <String, EpisodeProgress>{};
    for (final entry in listeningProgress.episodes.entries) {
      final path = entry.key;
      if (p.equals(path, oldDirectory)) {
        nextEpisodes[p.normalize(newDirectory)] = entry.value;
        changed = true;
      } else if (p.isWithin(oldDirectory, path)) {
        final migrated = p.normalize(
          p.join(newDirectory, p.relative(path, from: oldDirectory)),
        );
        nextEpisodes[migrated] = entry.value;
        changed = true;
      } else {
        nextEpisodes[path] = entry.value;
      }
    }
    if (!changed) return;
    listeningProgress = listeningProgress.copyWith(
      episodes: Map<String, EpisodeProgress>.unmodifiable(nextEpisodes),
    );
    notifyListeners();
    await _persistListeningProgress();
  }

  Future<void> _removeProgressForEpisode(Episode episode) async {
    final existing = listeningProgress.forEpisode(episode.dirPath);
    if (existing == null) return;
    final nextEpisodes = <String, EpisodeProgress>{};
    for (final entry in listeningProgress.episodes.entries) {
      if (!p.equals(entry.key, episode.dirPath)) {
        nextEpisodes[entry.key] = entry.value;
      }
    }
    listeningProgress = listeningProgress.copyWith(
      episodes: Map<String, EpisodeProgress>.unmodifiable(nextEpisodes),
    );
    notifyListeners();
    await _persistListeningProgress();
  }

  Future<void> _removeProgressForSeries(String targetDirectory) async {
    var changed = false;
    final nextEpisodes = <String, EpisodeProgress>{};
    for (final entry in listeningProgress.episodes.entries) {
      final canonical = p.canonicalize(entry.key);
      if (canonical == targetDirectory ||
          p.isWithin(targetDirectory, canonical)) {
        changed = true;
        continue;
      }
      nextEpisodes[entry.key] = entry.value;
    }
    if (!changed) return;
    listeningProgress = listeningProgress.copyWith(
      episodes: Map<String, EpisodeProgress>.unmodifiable(nextEpisodes),
    );
    notifyListeners();
    await _persistListeningProgress();
  }

  Future<void> _loadCheckIns({bool notify = true, bool replace = false}) {
    final existingLoad = _checkInsLoadFuture;
    if (existingLoad != null) {
      if (!replace) return existingLoad;
      return existingLoad.then((_) => _loadCheckIns(notify: notify, replace: true));
    }

    final loadFuture = () async {
      var needsPersistMerged = false;
      Map<DateTime, Set<CheckInSource>>? mergedSnapshot;
      try {
        final loaded = await _checkInStore.loadRecords();
        final frozenLoaded = _freezeCheckInRecords(loaded);
        if (replace) {
          _checkInRecords = frozenLoaded;
          _persistedCheckInRecords = frozenLoaded;
          checkInError = null;
        } else {
          final merged = <DateTime, Set<CheckInSource>>{};
          for (final entry in loaded.entries) {
            merged[normalizeCheckInDate(entry.key)] = Set<CheckInSource>.from(
              entry.value,
            );
          }
          // 保留加载前可能已写入内存的打卡，避免并发覆盖，并在有新增时写回磁盘。
          for (final entry in _checkInRecords.entries) {
            final day = normalizeCheckInDate(entry.key);
            final target = merged[day];
            if (target == null) {
              merged[day] = Set<CheckInSource>.from(entry.value);
              needsPersistMerged = true;
            } else {
              final beforeLen = target.length;
              target.addAll(entry.value);
              if (target.length != beforeLen) {
                needsPersistMerged = true;
              }
            }
          }
          mergedSnapshot = _freezeCheckInRecords(merged);
          _checkInRecords = mergedSnapshot;
          _persistedCheckInRecords = frozenLoaded;
          checkInError = null;
        }
      } catch (error, stack) {
        AppLogger.write('AppState.loadCheckIns', error, stack);
        checkInError = '打卡记录读取失败';
      } finally {
        checkInsLoading = false;
        _checkInsLoadFuture = null;
        if (notify) notifyListeners();
      }

      if (!replace && needsPersistMerged && mergedSnapshot != null) {
        final snapshot = mergedSnapshot;
        _pendingCheckInWrites += 1;
        final saveFuture = _checkInSaveChain.then((_) async {
          try {
            await _checkInStore.saveRecords(snapshot);
            _persistedCheckInRecords = snapshot;
          } catch (error, stack) {
            AppLogger.write('AppState.loadCheckIns.persistMerged', error, stack);
          }
        });
        _checkInSaveChain = saveFuture;
        await saveFuture;
        _pendingCheckInWrites -= 1;
      }
    }();
    _checkInsLoadFuture = loadFuture;
    return loadFuture;
  }

  Future<void> _syncListeningAutoCheckIn({DateTime? now}) async {
    final effectiveNow = now ?? DateTime.now();
    if (listeningProgress.todayListenedSeconds(effectiveNow) <
        autoCheckInListeningSeconds) {
      return;
    }
    await recordCheckIn(CheckInSource.listening, now: effectiveNow);
  }

  bool isCheckedIn(DateTime date) {
    return _checkInRecords.containsKey(normalizeCheckInDate(date));
  }

  /// 记录某日打卡及触发来源（支持自动触发与手动兜底）。
  ///
  /// 返回值表示本次调用是否「首次点亮」该日期；若当天已打卡但新增了其他学习模块来源，
  /// 会静默追加该来源并落盘，方便日历展示完整学习轨迹。
  Future<bool> recordCheckIn(CheckInSource source, {DateTime? now}) async {
    final today = normalizeCheckInDate(now ?? DateTime.now());
    if (source == CheckInSource.manual && checkInsLoading) return false;

    final pendingLoad = _checkInsLoadFuture;
    if (pendingLoad != null) {
      await pendingLoad;
    }

    final existing = _checkInRecords[today];
    final isFirstForDay = existing == null;
    if (!isFirstForDay) {
      if (source == CheckInSource.manual || existing.contains(source)) {
        return false;
      }
    }

    final next = <DateTime, Set<CheckInSource>>{
      for (final entry in _checkInRecords.entries)
        entry.key: Set<CheckInSource>.from(entry.value),
    };
    next.putIfAbsent(today, () => <CheckInSource>{}).add(source);

    _checkInRecords = _freezeCheckInRecords(next);
    checkInError = null;
    notifyListeners();

    final snapshot = _checkInRecords;
    var failed = false;
    _pendingCheckInWrites += 1;
    final saveFuture = _checkInSaveChain.then((_) async {
      try {
        await _checkInStore.saveRecords(snapshot);
        _persistedCheckInRecords = snapshot;
      } catch (error, stack) {
        failed = true;
        AppLogger.write('AppState.recordCheckIn', error, stack);
      }
    });
    _checkInSaveChain = saveFuture;
    await saveFuture;
    _pendingCheckInWrites -= 1;

    if (failed) {
      if (_pendingCheckInWrites == 0 &&
          !identical(_checkInRecords, _persistedCheckInRecords)) {
        _checkInRecords = _persistedCheckInRecords;
      }
      if (source == CheckInSource.manual) {
        checkInError = '打卡保存失败，请重试';
      }
      notifyListeners();
      return false;
    }
    return isFirstForDay;
  }

  Future<void> checkInToday({DateTime? now}) async {
    await recordCheckIn(CheckInSource.manual, now: now);
  }

  Map<DateTime, Set<CheckInSource>> _freezeCheckInRecords(
    Map<DateTime, Set<CheckInSource>> source,
  ) {
    return Map<DateTime, Set<CheckInSource>>.unmodifiable({
      for (final entry in source.entries)
        normalizeCheckInDate(entry.key): Set<CheckInSource>.unmodifiable(
          entry.value,
        ),
    });
  }

  Future<void> setLibrarySortMode(LibrarySortMode mode) async {
    if (libraryView.sortMode == mode) return;
    libraryView = libraryView.copyWith(sortMode: mode);
    notifyListeners();
    await _persistLibraryView();
  }

  Future<void> setCustomEpisodeOrder(String series, List<String> paths) async {
    final order = <String, List<String>>{
      ...libraryView.episodeOrder,
      series: List<String>.from(paths),
    };
    libraryView = libraryView.copyWith(
      sortMode: LibrarySortMode.custom,
      episodeOrder: order,
    );
    notifyListeners();
    await _persistLibraryView();
  }

  Future<void> _persistLibraryView() async {
    try {
      await _libraryViewService.save(libraryView);
    } catch (_) {
      // 写入失败时保留本次会话内的排序，不打断使用。
    }
  }

  Future<void> _applyEpisodeRenameToOrder(
    Episode episode,
    String newPath,
  ) async {
    final existing = libraryView.episodeOrder[episode.series];
    if (existing == null ||
        !existing.any((path) => p.equals(path, episode.dirPath))) {
      return;
    }
    final isDirectSeries = p.equals(
      p.normalize(episode.dirPath),
      seriesDirectoryOf(episode),
    );
    final newSeries = isDirectSeries ? p.basename(newPath) : episode.series;
    final updated = existing
        .map((path) => p.equals(path, episode.dirPath) ? newPath : path)
        .toList(growable: false);
    final next = {...libraryView.episodeOrder}..remove(episode.series);
    next[newSeries] = updated;
    libraryView = libraryView.copyWith(episodeOrder: next);
    await _persistLibraryView();
  }

  Future<void> _applySeriesRenameToOrder(
    String oldSeries,
    String oldDirectory,
    String newDirectory,
  ) async {
    final existing = libraryView.episodeOrder[oldSeries];
    if (existing == null) return;
    final updated = existing
        .map((path) {
          if (p.equals(path, oldDirectory)) return newDirectory;
          if (p.isWithin(oldDirectory, path)) {
            return p.join(newDirectory, p.relative(path, from: oldDirectory));
          }
          return path;
        })
        .toList(growable: false);
    final next = {...libraryView.episodeOrder}..remove(oldSeries);
    next[p.basename(newDirectory)] = updated;
    libraryView = libraryView.copyWith(episodeOrder: next);
    await _persistLibraryView();
  }

  Future<void> _removeOrderedEpisode(Episode episode) async {
    final existing = libraryView.episodeOrder[episode.series];
    if (existing == null ||
        !existing.any((path) => p.equals(path, episode.dirPath))) {
      return;
    }
    final updated = existing
        .where((path) => !p.equals(path, episode.dirPath))
        .toList(growable: false);
    final next = {...libraryView.episodeOrder};
    if (updated.isEmpty) {
      next.remove(episode.series);
    } else {
      next[episode.series] = updated;
    }
    libraryView = libraryView.copyWith(episodeOrder: next);
    await _persistLibraryView();
  }

  Future<void> _removeOrderedSeries(String series) async {
    if (!libraryView.episodeOrder.containsKey(series)) return;
    final next = {...libraryView.episodeOrder}..remove(series);
    libraryView = libraryView.copyWith(episodeOrder: next);
    await _persistLibraryView();
  }

  Future<void> refreshLibrary({
    bool notify = true,
    bool silent = false,
    Duration? minInterval,
  }) async {
    if (_refreshing) return;
    if (minInterval != null && _lastLibraryRefreshAt != null) {
      if (DateTime.now().difference(_lastLibraryRefreshAt!) < minInterval) {
        return;
      }
    }
    _refreshing = true;
    final showLoading = !silent || episodes.isEmpty;
    if (showLoading) {
      libraryLoading = true;
      libraryError = null;
      if (notify) notifyListeners();
    }
    var changed = showLoading;
    try {
      final scanned = await _libraryService.scan();
      _lastLibraryRefreshAt = DateTime.now();
      if (!_sameEpisodes(episodes, scanned) || libraryError != null) {
        episodes = scanned;
        libraryError = null;
        changed = true;
      }
    } catch (error) {
      final nextError = '$error';
      if (libraryError != nextError || episodes.isNotEmpty) {
        libraryError = nextError;
        episodes = const [];
        changed = true;
      }
    } finally {
      _refreshing = false;
      if (libraryLoading) {
        libraryLoading = false;
        changed = true;
      }
      if (notify && changed) notifyListeners();
    }
  }

  bool _sameEpisodes(List<Episode> a, List<Episode> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].dirPath != b[i].dirPath ||
          a[i].audioPath != b[i].audioPath ||
          a[i].updatedAt != b[i].updatedAt) {
        return false;
      }
    }
    return true;
  }

  Future<String?> deleteEpisode(Episode episode) async {
    final root = p.canonicalize(config.outputDir);
    final target = p.canonicalize(episode.dirPath);
    if (target == root || !p.isWithin(root, target)) {
      return '这一集不在输出目录中，已拒绝删除。';
    }

    if (activeEpisode?.dirPath == episode.dirPath) {
      activeEpisode = null;
      view = AppView.home;
      notifyListeners();
      // 等精听页释放播放器对音频文件的占用。
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }

    try {
      await _trashService.moveDirectoryToRecycleBin(target);
    } catch (error) {
      return '$error';
    }

    await _removeOrderedEpisode(episode);
    await _removeProgressForEpisode(episode);
    if (findLocalTranscriptionRecord(
          sourceUrl: episode.sourceUrl,
          sourceGuid: episode.sourceGuid,
          preferClip: episode.isClip,
        ) ==
        null) {
      _recordLocalSourceHistory(
        sourceUrl: episode.sourceUrl,
        sourceGuid: episode.sourceGuid,
        title: episode.folder,
        processedAt: episode.updatedAt,
        isClip: episode.isClip,
      );
    }
    episodes = episodes
        .where((item) => item.dirPath != episode.dirPath)
        .toList();
    notifyListeners();
    await refreshLibrary();
    return null;
  }

  String? _validateFolderName(String name) {
    if (name.isEmpty) return '名称不能为空。';
    if (name.length > 120) return '名称太长，请控制在 120 个字符以内。';
    if (RegExp(r'[<>:"/\\|?*\x00-\x1F]').hasMatch(name)) {
      return r'名称不能包含 \ / : * ? " < > | 等字符。';
    }
    if (name.endsWith('.')) return '名称不能以句点结尾。';

    const reserved = {
      'CON',
      'PRN',
      'AUX',
      'NUL',
      'COM1',
      'COM2',
      'COM3',
      'COM4',
      'COM5',
      'COM6',
      'COM7',
      'COM8',
      'COM9',
      'LPT1',
      'LPT2',
      'LPT3',
      'LPT4',
      'LPT5',
      'LPT6',
      'LPT7',
      'LPT8',
      'LPT9',
    };
    if (reserved.contains(name.split('.').first.toUpperCase())) {
      return '这个名称是 Windows 保留名，请换一个。';
    }
    return null;
  }

  /// 返回一集所属的系列目录；兼容系列目录下直接放 sentences.json 的情况。
  String seriesDirectoryOf(Episode episode) {
    final parent = p.dirname(episode.dirPath);
    final root = p.canonicalize(config.outputDir);
    if (p.equals(p.canonicalize(parent), root)) {
      return p.normalize(episode.dirPath);
    }
    return p.normalize(parent);
  }

  Future<String?> renameEpisode(Episode episode, String newName) async {
    final name = newName.trim();
    final invalid = _validateFolderName(name);
    if (invalid != null) return invalid;

    final root = p.canonicalize(config.outputDir);
    final source = p.canonicalize(episode.dirPath);
    final target = p.canonicalize(p.join(p.dirname(source), name));
    if (source == root || !p.isWithin(root, source)) {
      return '这一集不在输出目录中，已拒绝重命名。';
    }
    if (!p.isWithin(root, target)) {
      return '新名称不在输出目录中，已拒绝重命名。';
    }
    final sourceDir = Directory(p.normalize(episode.dirPath));
    final targetPath = p.join(p.dirname(sourceDir.path), name);
    final isCaseOnlyRename = target == source && targetPath != sourceDir.path;
    if (target == source && !isCaseOnlyRename) return null;

    if (activeEpisode?.dirPath == episode.dirPath) {
      if (view == AppView.study) {
        return '正在精听这一集，请先返回列表再重命名。';
      }
      activeEpisode = null;
      // 等精听页释放播放器对音频文件的占用。
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }

    if (!await sourceDir.exists()) {
      return '文件夹不存在，可能已被移动或删除。';
    }
    if (!isCaseOnlyRename &&
        (await Directory(targetPath).exists() ||
            await File(targetPath).exists())) {
      return '同一位置已经有同名的文件或文件夹。';
    }

    try {
      // 不要用 canonicalize 后的路径执行重命名：Windows 下它会统一转成小写。
      await sourceDir.rename(targetPath);
    } on FileSystemException catch (error) {
      return '重命名失败：${error.message}';
    } catch (error) {
      return '重命名失败：$error';
    }

    await _applyEpisodeRenameToOrder(episode, targetPath);
    await _applyEpisodeRenameToProgress(episode, targetPath);
    await refreshLibrary();
    return null;
  }

  Future<String?> renameSeries(List<Episode> group, String newName) async {
    if (group.isEmpty) return '系列文件夹为空。';
    final name = newName.trim();
    final invalid = _validateFolderName(name);
    if (invalid != null) return invalid;

    final directory = seriesDirectoryOf(group.first);
    final root = p.canonicalize(config.outputDir);
    final source = p.canonicalize(directory);
    final target = p.canonicalize(p.join(p.dirname(source), name));
    if (source == root || !p.isWithin(root, source)) {
      return '这个系列不在输出目录中，已拒绝重命名。';
    }
    if (!p.isWithin(root, target)) {
      return '新名称不在输出目录中，已拒绝重命名。';
    }
    final sourceDir = Directory(directory);
    final targetPath = p.join(p.dirname(sourceDir.path), name);
    final isCaseOnlyRename = target == source && targetPath != sourceDir.path;
    if (target == source && !isCaseOnlyRename) return null;

    final active = activeEpisode;
    if (active != null) {
      final activePath = p.canonicalize(active.dirPath);
      if (activePath == source || p.isWithin(source, activePath)) {
        if (view == AppView.study) {
          return '正在精听这个系列里的一集，请先返回列表再重命名。';
        }
        activeEpisode = null;
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }

    if (!await sourceDir.exists()) {
      return '文件夹不存在，可能已被移动或删除。';
    }
    if (!isCaseOnlyRename &&
        (await Directory(targetPath).exists() ||
            await File(targetPath).exists())) {
      return '同一位置已经有同名的文件或文件夹。';
    }

    try {
      // 不要用 canonicalize 后的路径执行重命名：Windows 下它会统一转成小写。
      await sourceDir.rename(targetPath);
    } on FileSystemException catch (error) {
      return '重命名失败：${error.message}';
    } catch (error) {
      return '重命名失败：$error';
    }

    await _applySeriesRenameToOrder(group.first.series, directory, targetPath);
    await _applySeriesRenameToProgress(directory, targetPath);
    await refreshLibrary();
    return null;
  }

  Future<String?> deleteSeries(List<Episode> group) async {
    if (group.isEmpty) return '系列文件夹为空。';
    final directory = seriesDirectoryOf(group.first);
    final root = p.canonicalize(config.outputDir);
    final target = p.canonicalize(directory);
    if (target == root || !p.isWithin(root, target)) {
      return '这个系列不在输出目录中，已拒绝删除。';
    }

    final active = activeEpisode;
    if (active != null) {
      final activePath = p.canonicalize(active.dirPath);
      if (activePath == target || p.isWithin(target, activePath)) {
        activeEpisode = null;
        view = AppView.home;
        notifyListeners();
        // 等精听页释放播放器对音频文件的占用。
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }
    }

    try {
      await _trashService.moveDirectoryToRecycleBin(directory);
    } catch (error) {
      return '$error';
    }

    await _removeOrderedSeries(group.first.series);
    await _removeProgressForSeries(target);
    episodes = episodes.where((item) {
      final path = p.canonicalize(item.dirPath);
      return path != target && !p.isWithin(target, path);
    }).toList();
    notifyListeners();
    await refreshLibrary();
    return null;
  }

  void openOverview() {
    view = AppView.overview;
    notifyListeners();
  }

  void openHome() {
    view = AppView.home;
    notifyListeners();
  }

  /// 接收从窗口拖入的本地音视频路径并切到听力工作台。
  void acceptDroppedMediaFile(String path) {
    acceptDroppedMediaFiles([path]);
  }

  /// 批量接收从窗口拖入的本地音视频路径，首条立即可用，其余保留在待处理队列。
  void acceptDroppedMediaFiles(List<String> paths) {
    final normalized = [
      for (final raw in paths)
        if (raw.trim().isNotEmpty) raw.trim(),
    ];
    if (normalized.isEmpty) return;
    if (_pendingDroppedMediaPath == null) {
      _pendingDroppedMediaPath = normalized.first;
      if (normalized.length > 1) {
        _pendingDroppedMediaQueue.addAll(normalized.skip(1));
      }
    } else {
      _pendingDroppedMediaQueue.addAll(normalized);
    }
    view = AppView.home;
    notifyListeners();
  }

  String? get pendingDroppedMediaPath => _pendingDroppedMediaPath;
  int get pendingDroppedMediaQueueCount => _pendingDroppedMediaQueue.length;

  String? takePendingDroppedMediaPath() {
    final next = _pendingDroppedMediaPath;
    if (next == null) return null;
    if (_pendingDroppedMediaQueue.isNotEmpty) {
      _pendingDroppedMediaPath = _pendingDroppedMediaQueue.removeAt(0);
    } else {
      _pendingDroppedMediaPath = null;
    }
    return next;
  }

  /// 接收从窗口拖入的阅读文档路径并切到深度阅读工作台。
  void acceptDroppedDocumentFile(String path) {
    final trimmed = path.trim();
    if (trimmed.isEmpty) return;
    _pendingDroppedDocumentPath = trimmed;
    view = AppView.reading;
    notifyListeners();
  }

  String? get pendingDroppedDocumentPath => _pendingDroppedDocumentPath;

  String? takePendingDroppedDocumentPath() {
    final next = _pendingDroppedDocumentPath;
    _pendingDroppedDocumentPath = null;
    return next;
  }

  void openReading() {
    view = AppView.reading;
    notifyListeners();
  }

  void openPractice() {
    view = AppView.practice;
    notifyListeners();
  }

  void openProfile() {
    view = AppView.profile;
    notifyListeners();
  }

  void openSettings([SettingsSection section = SettingsSection.general]) {
    _pendingAiProviderEditor = false;
    settingsSection = section;
    settingsOpen = true;
    notifyListeners();
  }

  void selectSettingsSection(SettingsSection section) {
    if (settingsSection == section) return;
    settingsSection = section;
    notifyListeners();
  }

  void closeSettings() {
    if (!settingsOpen && !_pendingAiProviderEditor) return;
    settingsOpen = false;
    _pendingAiProviderEditor = false;
    notifyListeners();
  }

  /// 打开设置窗口并定位到 AI 模型；`addProvider` 为 true 时直接弹出添加翻译服务表单。
  void openAiModelSettings({bool addProvider = false}) {
    _pendingAiProviderEditor = addProvider;
    settingsSection = SettingsSection.models;
    settingsOpen = true;
    notifyListeners();
  }

  /// 打开设置窗口并定位到下载与网络，用于配置代理与 Cookie。
  void openNetworkSettings() {
    _pendingAiProviderEditor = false;
    settingsSection = SettingsSection.network;
    settingsOpen = true;
    notifyListeners();
  }

  bool get hasPendingAiProviderEditor => _pendingAiProviderEditor;

  bool consumePendingAiProviderEditor() {
    if (!_pendingAiProviderEditor) return false;
    _pendingAiProviderEditor = false;
    return true;
  }

  Future<void> setDefaultStudyMode(StudyMode mode) async {
    if (preferences.mode == mode) return;
    preferences = preferences.copyWith(mode: mode);
    notifyListeners();
    await _persistPreferences();
  }

  Future<void> setDefaultSpeed(double speed) async {
    if (preferences.speed == speed) return;
    preferences = preferences.copyWith(speed: speed);
    notifyListeners();
    await _persistPreferences();
  }

  Future<void> setDefaultSentenceBySentence(bool value) async {
    if (preferences.sentenceBySentence == value) return;
    preferences = preferences.copyWith(sentenceBySentence: value);
    notifyListeners();
    await _persistPreferences();
  }

  Future<void> setDefaultAutoFollow(bool value) async {
    if (preferences.autoFollow == value) return;
    preferences = preferences.copyWith(autoFollow: value);
    notifyListeners();
    await _persistPreferences();
  }

  Future<void> setPronunciationAccent(PronunciationAccent accent) async {
    if (preferences.pronunciationAccent == accent) return;
    preferences = preferences.copyWith(pronunciationAccent: accent);
    PronunciationAccentPreference.set(accent);
    notifyListeners();
    await _persistPreferences();
  }

  Future<void> setThemeStyle(AppThemeStyle style) async {
    if (preferences.themeStyle == style) return;
    preferences = preferences.copyWith(themeStyle: style);
    AppColors.apply(style);
    notifyListeners();
    await _persistPreferences();
  }

  Future<void> setSidebarCollapsed(bool value) async {
    if (preferences.sidebarCollapsed == value) return;
    preferences = preferences.copyWith(sidebarCollapsed: value);
    notifyListeners();
    await _persistPreferences();
  }

  Future<void> toggleSidebarCollapsed() =>
      setSidebarCollapsed(!preferences.sidebarCollapsed);

  Future<void> setMinimizeToTrayWhenRunning(bool value) async {
    if (preferences.minimizeToTrayWhenRunning == value) return;
    preferences = preferences.copyWith(minimizeToTrayWhenRunning: value);
    notifyListeners();
    await _persistPreferences();
  }

  Future<void> resetPreferences() async {
    preferences = StudyPreferences(
      themeStyle: preferences.themeStyle,
      sidebarCollapsed: preferences.sidebarCollapsed,
      minimizeToTrayWhenRunning: preferences.minimizeToTrayWhenRunning,
    );
    PronunciationAccentPreference.set(preferences.pronunciationAccent);
    notifyListeners();
    await _persistPreferences();
  }

  Future<void> _persistPreferences() async {
    try {
      await _preferencesService.save(preferences);
    } catch (_) {
      // 写入失败时保留本次会话内的选择，不打断使用。
    }
  }

  void openEpisode(Episode episode, {int? sentenceIndex}) {
    final normalizedIndex = sentenceIndex != null && sentenceIndex >= 0
        ? sentenceIndex
        : null;
    if (normalizedIndex != null) {
      _pendingStudyJump = (
        dirPath: episode.dirPath,
        sentenceIndex: normalizedIndex,
      );
    }
    if (view == AppView.study && activeEpisode?.dirPath == episode.dirPath) {
      if (normalizedIndex != null) notifyListeners();
      return;
    }
    if (view != AppView.study) {
      _studyReturnView = view == AppView.overview
          ? AppView.overview
          : AppView.home;
    }
    activeEpisode = episode;
    view = AppView.study;
    notifyListeners();
  }

  /// 取出精听页待跳转的指定句号（一次性消费）。
  int? takePendingStudySentenceIndex(String dirPath) {
    final pending = _pendingStudyJump;
    if (pending == null || !p.equals(pending.dirPath, dirPath)) return null;
    _pendingStudyJump = null;
    return pending.sentenceIndex;
  }

  /// 从精听页返回打开它之前的页面：总览或听力列表。
  void leaveStudy() {
    view = _studyReturnView;
    notifyListeners();
  }

  void setSkipTranslate(bool value) {
    skipTranslate = value;
    notifyListeners();
  }

  void setWithPhone(bool value) {
    withPhone = value;
    notifyListeners();
  }

  Episode? findGeneratedEpisode({
    String? sourceUrl,
    String? sourceGuid,
    int? page,
    bool preferClip = false,
  }) {
    final normalizedGuid = normalizeSourceGuid(sourceGuid ?? '');
    final normalizedUrl = normalizeSourceUrl(sourceUrl ?? '', page: page);
    if (normalizedGuid.isEmpty && normalizedUrl.isEmpty) {
      return null;
    }
    Episode? fallback;
    for (final episode in episodes) {
      final episodeGuid = normalizeSourceGuid(episode.sourceGuid ?? '');
      final episodeUrl = normalizeSourceUrl(episode.sourceUrl ?? '');
      final matched =
          (normalizedGuid.isNotEmpty &&
              episodeGuid.isNotEmpty &&
              episodeGuid == normalizedGuid) ||
          (normalizedUrl.isNotEmpty &&
              episodeUrl.isNotEmpty &&
              episodeUrl == normalizedUrl);
      if (!matched) continue;
      if (preferClip ? episode.isClip : !episode.isClip) return episode;
      fallback ??= episode;
    }
    return fallback;
  }

  /// 等待在途的 JSON 状态写入落盘，避免与全量备份/恢复产生写竞争。
  Future<void> flushPendingUserDataSaves() async {
    await Future.wait([
      _progressSaveChain.catchError((_) {}),
      _checkInSaveChain.catchError((_) {}),
      _taskHistorySaveChain.catchError((_) {}),
      _localSourceHistorySaveChain.catchError((_) {}),
    ]);
  }

  /// 恢复全量备份后重新加载所有保存在用户数据目录中的状态。
  Future<void> reloadUserData() async {
    await flushPendingUserDataSaves();
    await Future.wait([
      _loadPreferences(notify: false),
      _loadLibraryView(notify: false),
      _loadListeningProgress(notify: false),
      _loadCheckIns(notify: false, replace: true),
      _loadTaskHistory(notify: false),
      _loadLocalSourceHistory(notify: false),
    ]);
    await _syncListeningAutoCheckIn();
    notifyListeners();
  }

  Future<void> startTask({
    required String url,
    int? page,
    bool isLocal = false,
    bool directAudio = false,
    String? title,
    String? series,
    String? feedUrl,
    String? guid,
    bool? skipTranslate,
    bool? withPhone,
    double? clipStartSeconds,
    double? clipEndSeconds,
    bool resume = false,
  }) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty || phase == TaskPhase.running || _starting) return;
    if (clipStartSeconds != null &&
        (!clipStartSeconds.isFinite || clipStartSeconds < 0)) {
      return;
    }
    if (clipEndSeconds != null &&
        (!clipEndSeconds.isFinite ||
            clipEndSeconds <= (clipStartSeconds ?? 0))) {
      return;
    }

    final effectivePage = (isLocal || directAudio) ? null : page;
    final effectiveSkipTranslate = skipTranslate ?? this.skipTranslate;
    final effectiveWithPhone = withPhone ?? this.withPhone;
    final before = episodes.map((episode) => episode.dirPath).toSet();
    _starting = true;
    phase = TaskPhase.running;
    logs.clear();
    for (var i = 0; i < steps.length; i++) {
      steps[i] = '';
    }
    stepIndex = 0;
    taskUrl = trimmed;
    taskStartedAt = DateTime.now();
    taskPage = effectivePage;
    taskIsLocal = isLocal;
    taskDirectAudio = directAudio;
    taskTitle = title?.trim();
    taskSeries = series?.trim();
    taskFeedUrl = feedUrl?.trim();
    taskGuid = guid?.trim();
    taskClipStartSeconds = clipStartSeconds;
    taskClipEndSeconds = clipEndSeconds;
    taskSkipTranslate = effectiveSkipTranslate;
    taskWithPhone = effectiveWithPhone;
    taskResume = resume;
    taskError = null;
    lastGenerated = null;
    _recordTaskStarted();
    notifyListeners();

    try {
      final outcome = await _pipelineService.run(
        url: trimmed,
        page: effectivePage,
        skipTranslate: effectiveSkipTranslate,
        phone: effectiveWithPhone,
        directAudio: directAudio,
        title: taskTitle,
        series: taskSeries,
        feedUrl: taskFeedUrl,
        guid: taskGuid,
        clipStartSeconds: clipStartSeconds,
        clipEndSeconds: clipEndSeconds,
        resume: resume,
        onLog: (line, isError) {
          logs.add(LogEntry(line, isError));
          if (logs.length > 900) logs.removeRange(0, 200);
          final match = _stepLinePattern.firstMatch(line);
          if (match != null) {
            final step = int.parse(match.group(1)!);
            stepIndex = (step - 1).clamp(0, steps.length - 1);
            steps[stepIndex] = line;
            _logNotifyTimer?.cancel();
            _logNotifyTimer = null;
            notifyListeners();
            return;
          }
          _scheduleLogNotify();
        },
      );

      switch (outcome.status) {
        case PipelineStatus.success:
          await refreshLibrary();
          final fresh = episodes
              .where((episode) => !before.contains(episode.dirPath))
              .toList();
          final isClipTask =
              taskClipStartSeconds != null || taskClipEndSeconds != null;
          lastGenerated = fresh.isNotEmpty
              ? fresh.first
              : findGeneratedEpisode(
                      sourceUrl: taskUrl,
                      sourceGuid: taskGuid,
                      page: taskPage,
                      preferClip: isClipTask,
                    ) ??
                    episodes
                        .where(
                          (episode) =>
                              (taskTitle == null ||
                                  episode.folder == taskTitle) &&
                              (taskSeries == null ||
                                  episode.series == taskSeries),
                        )
                        .firstOrNull ??
                    (episodes.isNotEmpty ? episodes.first : null);
          stepIndex = steps.length - 1;
          phase = TaskPhase.success;
          if (!taskIsLocal) {
            _recordLocalSourceHistory(
              sourceUrl: taskUrl,
              sourceGuid: taskGuid,
              page: taskPage,
              title: lastGenerated?.folder ?? taskTitle ?? '',
              processedAt: DateTime.now(),
              isClip: isClipTask,
            );
          }
          _recordTaskFinished(TaskPhase.success);
          logs.add(const LogEntry('完成，已加入最近任务。', false));
          _emitTaskCompleted(
            TaskCompletionNotice(
              success: true,
              title: '精听任务已完成',
              message: lastGenerated?.title ?? taskTitle ?? '点击查看生成的剧集。',
              episode: lastGenerated,
            ),
          );
        case PipelineStatus.cancelled:
          phase = TaskPhase.stopped;
          _recordTaskFinished(TaskPhase.stopped);
          logs.add(const LogEntry('任务已停止。', false));
        case PipelineStatus.failure:
          phase = TaskPhase.failure;
          taskError = outcome.message;
          _recordTaskFinished(TaskPhase.failure, error: outcome.message);
          logs.add(LogEntry('生成失败：${outcome.message}', true));
          _emitTaskCompleted(
            TaskCompletionNotice(
              success: false,
              title: '精听任务失败',
              message: outcome.message.isNotEmpty
                  ? outcome.message
                  : '点击返回工作台查看任务日志。',
            ),
          );
      }
    } catch (error) {
      phase = TaskPhase.failure;
      taskError = '$error';
      _recordTaskFinished(TaskPhase.failure, error: '$error');
      logs.add(LogEntry('$error', true));
      _emitTaskCompleted(
        TaskCompletionNotice(
          success: false,
          title: '精听任务失败',
          message: '$error',
        ),
      );
    } finally {
      _logNotifyTimer?.cancel();
      _logNotifyTimer = null;
      _starting = false;
      notifyListeners();
    }
  }

  void _scheduleLogNotify() {
    if (_logNotifyTimer != null) return;
    _logNotifyTimer = Timer(const Duration(milliseconds: 80), () {
      _logNotifyTimer = null;
      notifyListeners();
    });
  }

  Future<void> cancelTask() async {
    if (phase != TaskPhase.running) return;
    await _pipelineService.cancel();
  }

  Future<void> retryTask() async {
    final url = taskUrl;
    if (url == null || url.trim().isEmpty) return;
    await startTask(
      url: url,
      page: taskPage,
      isLocal: taskIsLocal,
      directAudio: taskDirectAudio,
      title: taskTitle,
      series: taskSeries,
      feedUrl: taskFeedUrl,
      guid: taskGuid,
      skipTranslate: taskSkipTranslate,
      withPhone: taskWithPhone,
      clipStartSeconds: taskClipStartSeconds,
      clipEndSeconds: taskClipEndSeconds,
      resume: true,
    );
  }

  void dismissTask() {
    phase = TaskPhase.idle;
    logs.clear();
    stepIndex = -1;
    taskError = null;
    taskUrl = null;
    taskPage = null;
    taskIsLocal = false;
    taskDirectAudio = false;
    taskTitle = null;
    taskSeries = null;
    taskFeedUrl = null;
    taskGuid = null;
    taskClipStartSeconds = null;
    taskClipEndSeconds = null;
    taskSkipTranslate = null;
    taskWithPhone = null;
    taskResume = false;
    notifyListeners();
  }
}
