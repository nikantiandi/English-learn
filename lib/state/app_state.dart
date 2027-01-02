import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../config.dart';
import '../generation_models.dart';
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

part 'app_state_check_in_mixin.dart';
part 'app_state_library_mixin.dart';
part 'app_state_task_pipeline_mixin.dart';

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

abstract class _AppStateBase extends ChangeNotifier {
  _AppStateBase(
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
       _hasInitialPreferences = initialPreferences != null,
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
           localSourceHistoryStore ?? LocalSourceHistoryStore() {
    _pipelineService.onWorkerStateChanged = notifyListeners;
  }

  final AppConfig config;
  final PreferencesService _preferencesService;
  final bool _hasInitialPreferences;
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
  int? _pendingHomeTabIndex;
  String? _pendingDroppedDocumentPath;
  final List<String> _pendingDroppedDocumentQueue = <String>[];
  bool settingsOpen = false;
  SettingsSection settingsSection = SettingsSection.general;
  bool _pendingAiProviderEditor = false;

  TaskPhase phase = TaskPhase.idle;
  final List<LogEntry> logs = [];
  final List<String> steps = List<String>.generate(5, (_) => '');
  final List<QueuedGenerationTask> _taskQueue = <QueuedGenerationTask>[];
  int _taskQueueSeq = 0;
  int stepIndex = -1;

  List<QueuedGenerationTask> get taskQueue =>
      List<QueuedGenerationTask>.unmodifiable(_taskQueue);
  bool get hasQueuedTasks => _taskQueue.isNotEmpty;
  bool get hasActiveOrQueuedTasks =>
      phase == TaskPhase.running || _taskQueue.isNotEmpty;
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

  bool _starting = false;
  bool _disposed = false;
  DateTime? _lastLibraryRefreshAt;
  Timer? _logNotifyTimer;

  final StreamController<TaskCompletionNotice> _taskCompletionController =
      StreamController<TaskCompletionNotice>.broadcast();

  @override
  void notifyListeners() {
    // 关闭窗口时异步任务可能刚好结束，避免对已销毁的状态发通知。
    if (_disposed) return;
    super.notifyListeners();
  }
}

class AppState extends _AppStateBase
    with
        _AppStateCheckInMixin,
        _AppStateLibraryMixin,
        _AppStateTaskPipelineMixin {
  AppState(
    super.config, {
    super.preferencesService,
    super.trashService,
    super.aiModelStore,
    super.downloadSettingsStore,
    super.pipelineService,
    super.libraryViewService,
    super.listeningProgressService,
    super.checkInStore,
    super.taskHistoryService,
    super.localSourceHistoryStore,
    super.initialPreferences,
  });

  Future<void> init({bool awaitLibrary = true}) async {
    try {
      final libraryFuture = refreshLibrary(notify: !awaitLibrary);
      await Future.wait([
        if (awaitLibrary) libraryFuture,
        if (!_hasInitialPreferences) _loadPreferences(notify: false),
        _loadAiModels(notify: false),
        _loadDownloadSettings(notify: false),
        _loadLibraryView(notify: false),
        _loadListeningProgress(notify: false),
        _loadCheckIns(notify: false),
        _loadTaskHistory(notify: false),
        _loadLocalSourceHistory(notify: false),
      ]);
      if (!awaitLibrary) {
        unawaited(libraryFuture);
      }
      await _syncListeningAutoCheckIn();
    } catch (error, stack) {
      AppLogger.write('AppState.init', error, stack);
    } finally {
      initialized = true;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _logNotifyTimer?.cancel();
    _logNotifyTimer = null;
    _pipelineService.onWorkerStateChanged = null;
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
    skipTranslate = preferences.skipTranslate;
    withPhone = preferences.withPhone;
    AppColors.apply(preferences.themeStyle);
    PronunciationAccentPreference.set(preferences.pronunciationAccent);
    HumanPronunciationPreference.set(preferences.humanPronunciationEnabled);
    if (notify) notifyListeners();
  }

  void openOverview() {
    view = AppView.overview;
    notifyListeners();
  }

  void openHome() {
    view = AppView.home;
    notifyListeners();
  }

  /// 请求听力工作台切换到指定子页签（0=发现音频，1=链接/本地导入）。
  void requestHomeTab(int index) {
    _pendingHomeTabIndex = index;
    notifyListeners();
  }

  /// 消费听力工作台待切换子页签（一次性）。
  int? takePendingHomeTabIndex() {
    final next = _pendingHomeTabIndex;
    _pendingHomeTabIndex = null;
    return next;
  }

  /// 接收从窗口拖入的本地音视频路径并切到听力工作台。
  void acceptDroppedMediaFile(String path) {
    acceptDroppedMediaFiles([path]);
  }

  /// 批量接收从窗口拖入的本地音视频路径，自动去重排队并切到听力导入页。
  void acceptDroppedMediaFiles(List<String> paths, {bool navigate = true}) {
    final existing = <String>{
      if (_pendingDroppedMediaPath != null)
        _pendingDroppedMediaPath!.toLowerCase(),
      for (final queued in _pendingDroppedMediaQueue) queued.toLowerCase(),
    };
    final normalized = <String>[];
    for (final raw in paths) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      if (existing.add(trimmed.toLowerCase())) {
        normalized.add(trimmed);
      }
    }
    if (normalized.isEmpty) return;
    if (_pendingDroppedMediaPath == null) {
      _pendingDroppedMediaPath = normalized.first;
      if (normalized.length > 1) {
        _pendingDroppedMediaQueue.addAll(normalized.skip(1));
      }
    } else {
      _pendingDroppedMediaQueue.addAll(normalized);
    }
    _pendingHomeTabIndex = 1;
    if (navigate) {
      view = AppView.home;
    }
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

  /// 一次性取出所有待处理的拖入音视频路径（用于多文件批量入队）。
  List<String> takeAllPendingDroppedMediaPaths() {
    final paths = <String>[];
    if (_pendingDroppedMediaPath != null) {
      paths.add(_pendingDroppedMediaPath!);
      _pendingDroppedMediaPath = null;
    }
    if (_pendingDroppedMediaQueue.isNotEmpty) {
      paths.addAll(_pendingDroppedMediaQueue);
      _pendingDroppedMediaQueue.clear();
    }
    return paths;
  }

  /// 接收从窗口拖入的阅读文档路径并切到深度阅读工作台。
  void acceptDroppedDocumentFile(String path) {
    acceptDroppedDocumentFiles([path]);
  }

  /// 批量接收从窗口拖入的阅读文档路径，自动去重排队并切到深度阅读工作台。
  void acceptDroppedDocumentFiles(List<String> paths, {bool navigate = true}) {
    final existing = <String>{
      if (_pendingDroppedDocumentPath != null)
        _pendingDroppedDocumentPath!.toLowerCase(),
      for (final queued in _pendingDroppedDocumentQueue) queued.toLowerCase(),
    };
    final normalized = <String>[];
    for (final raw in paths) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      if (existing.add(trimmed.toLowerCase())) {
        normalized.add(trimmed);
      }
    }
    if (normalized.isEmpty) return;
    if (_pendingDroppedDocumentPath == null) {
      _pendingDroppedDocumentPath = normalized.first;
      if (normalized.length > 1) {
        _pendingDroppedDocumentQueue.addAll(normalized.skip(1));
      }
    } else {
      _pendingDroppedDocumentQueue.addAll(normalized);
    }
    if (navigate) {
      view = AppView.reading;
    }
    notifyListeners();
  }

  String? get pendingDroppedDocumentPath => _pendingDroppedDocumentPath;
  int get pendingDroppedDocumentQueueCount =>
      _pendingDroppedDocumentQueue.length;

  String? takePendingDroppedDocumentPath() {
    final next = _pendingDroppedDocumentPath;
    if (next == null) return null;
    if (_pendingDroppedDocumentQueue.isNotEmpty) {
      _pendingDroppedDocumentPath = _pendingDroppedDocumentQueue.removeAt(0);
    } else {
      _pendingDroppedDocumentPath = null;
    }
    return next;
  }

  /// 一次性取出所有待处理的拖入阅读文档路径（用于多文档批量导入）。
  List<String> takeAllPendingDroppedDocumentPaths() {
    final paths = <String>[];
    if (_pendingDroppedDocumentPath != null) {
      paths.add(_pendingDroppedDocumentPath!);
      _pendingDroppedDocumentPath = null;
    }
    if (_pendingDroppedDocumentQueue.isNotEmpty) {
      paths.addAll(_pendingDroppedDocumentQueue);
      _pendingDroppedDocumentQueue.clear();
    }
    return paths;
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

  Future<void> setWordLookupEnabled(bool value) async {
    if (preferences.wordLookupEnabled == value) return;
    preferences = preferences.copyWith(wordLookupEnabled: value);
    notifyListeners();
    await _persistPreferences();
  }

  Future<void> setSubtitleFontScale(double value) async {
    final clamped = value.clamp(0.85, 1.35).toDouble();
    if ((preferences.subtitleFontScale - clamped).abs() < 0.001) return;
    preferences = preferences.copyWith(subtitleFontScale: clamped);
    notifyListeners();
    await _persistPreferences();
  }

  Future<void> setLoopPauseMs(int value) async {
    final clamped = value.clamp(0, 5000);
    if (preferences.loopPauseMs == clamped) return;
    preferences = preferences.copyWith(loopPauseMs: clamped);
    notifyListeners();
    await _persistPreferences();
  }

  Future<void> setStudyVolume(double value) async {
    final clamped = value.clamp(0.0, 100.0).toDouble();
    if ((preferences.studyVolume - clamped).abs() < 0.1) return;
    preferences = preferences.copyWith(studyVolume: clamped);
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

  Future<void> setHumanPronunciationEnabled(bool enabled) async {
    if (preferences.humanPronunciationEnabled == enabled) return;
    preferences = preferences.copyWith(humanPronunciationEnabled: enabled);
    HumanPronunciationPreference.set(enabled);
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

  Future<void> setAutoCheckUpdates(bool value) async {
    if (preferences.autoCheckUpdates == value) return;
    preferences = preferences.copyWith(autoCheckUpdates: value);
    notifyListeners();
    await _persistPreferences();
  }

  Future<void> resetPreferences() async {
    preferences = StudyPreferences(
      themeStyle: preferences.themeStyle,
      sidebarCollapsed: preferences.sidebarCollapsed,
      minimizeToTrayWhenRunning: preferences.minimizeToTrayWhenRunning,
      autoCheckUpdates: preferences.autoCheckUpdates,
    );
    PronunciationAccentPreference.set(preferences.pronunciationAccent);
    HumanPronunciationPreference.set(preferences.humanPronunciationEnabled);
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
    preferences = preferences.copyWith(skipTranslate: value);
    notifyListeners();
    unawaited(_persistPreferences());
  }

  void setWithPhone(bool value) {
    withPhone = value;
    preferences = preferences.copyWith(withPhone: value);
    notifyListeners();
    unawaited(_persistPreferences());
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
}
