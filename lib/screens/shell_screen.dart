import 'dart:async';
import 'dart:io' show Platform, exit;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../models.dart';
import '../podcast/podcast_controller.dart';
import '../practice/application/practice_controller.dart';
import '../reading/application/reading_controller.dart';
import '../reading/services/vocab_review_store.dart';
import '../services/account_sync_controller.dart';
import '../services/ai_usage_store.dart';
import '../services/app_backup_service.dart';
import '../services/app_logger.dart';
import '../services/desktop_tray_service.dart';
import '../services/file_drop_service.dart';
import '../services/overlay_guard_service.dart';
import '../services/update_controller.dart';
import '../services/window_bounds_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/lazy_page_stack.dart';
import '../widgets/app_caption.dart';
import '../widgets/command_palette_dialog.dart';
import '../widgets/overlay_warning_banner.dart';
import '../widgets/sidebar.dart';
import '../practice/presentation/practice_view.dart';
import '../reading/presentation/reading_view.dart';
import 'home_view.dart';
import 'overview_view.dart';
import 'profile_view.dart';
import 'settings_view.dart';
import 'study_screen.dart';

/// 判断全局壳层快捷键在当前文本编辑/输入法组合状态下是否应当触发。
bool shouldHandleShellShortcut(
  LogicalKeyboardKey key, {
  required bool isEditingText,
  required bool isComposing,
}) {
  if (isComposing) return false;
  if (isEditingText) {
    return key == LogicalKeyboardKey.keyK || key == LogicalKeyboardKey.comma;
  }
  return true;
}

/// 生成桌面窗口与自绘标题栏的动态上下文标题。
String formatShellWindowTitle({
  required AppView view,
  Episode? activeEpisode,
}) {
  final suffix = switch (view) {
    AppView.overview => '总览',
    AppView.home => '听力工作台',
    AppView.study =>
      activeEpisode != null && activeEpisode.title.trim().isNotEmpty
          ? activeEpisode.title.trim()
          : '精听学习',
    AppView.reading => '深度阅读',
    AppView.practice => '考研真题',
    AppView.profile => '个人中心',
  };
  return 'English-learn · $suffix';
}

/// 解析窗口关闭前需要弹窗确认的原因；返回 `null` 表示可直接退出。
String? resolveShellCloseGuardReason({
  required bool hasRunningPipelineTask,
  required bool isCloudSyncBusy,
  bool isUploadingBackup = false,
  bool isRestoringBackup = false,
}) {
  if (hasRunningPipelineTask) {
    return '当前仍有正在执行的音视频下载、转写或翻译任务。关闭窗口会立即终止该任务，确定要退出吗？';
  }
  if (isRestoringBackup) {
    return '正在从云端恢复备份数据。此时关闭窗口可能导致本地数据不完整，确定要退出吗？';
  }
  if (isUploadingBackup) {
    return '正在上传全量备份到云端。关闭窗口会中断本次上传，确定要退出吗？';
  }
  if (isCloudSyncBusy) {
    return '正在执行云端同步操作。关闭窗口会中断同步，确定要退出吗？';
  }
  return null;
}

class ShellScreen extends StatefulWidget {
  const ShellScreen({
    super.key,
    this.customChrome = false,
    this.allowGlobalShortcuts = true,
    this.overlayGuardService,
    this.trayService,
    this.overlayCheckInitialDelay = const Duration(milliseconds: 1500),
    this.overlayCheckFollowUpDelay = const Duration(seconds: 5),
  });

  final bool customChrome;
  final bool allowGlobalShortcuts;
  final OverlayGuardService? overlayGuardService;
  final DesktopTrayService? trayService;
  final Duration overlayCheckInitialDelay;
  final Duration overlayCheckFollowUpDelay;

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  Window? _window;
  ListenerId? _windowListener;
  AppState? _app;
  UpdateController? _updateController;
  late final OverlayGuardService _overlayGuardService;
  late final DesktopTrayService _trayService;
  final WindowBoundsService _windowBoundsService = WindowBoundsService();
  Timer? _boundsSaveTimer;
  Timer? _autoBackupTimer;
  Timer? _silentUpdateTimer;
  Timer? _installerExitFallbackTimer;
  WindowBounds? _lastNormalBounds;
  bool _closePromptVisible = false;
  bool _closingInProgress = false;
  bool _allowCloseBypass = false;
  List<DetectedGameOverlay> _detectedOverlays = const <DetectedGameOverlay>[];
  bool _overlayWarningDismissed = false;
  Timer? _overlayCheckTimer;
  StreamSubscription<FileDropBatch>? _fileDropBatchSub;
  StreamSubscription<FileDropHoverState?>? _dropHoverSub;
  FileDropHoverState? _dropHoverState;
  StreamSubscription<void>? _trayRestoreSub;
  StreamSubscription<void>? _trayNotificationClickSub;
  StreamSubscription<void>? _trayExitSub;
  StreamSubscription<TaskCompletionNotice>? _taskCompletionSub;
  TaskCompletionNotice? _lastTaskNotice;
  bool _settingsDialogVisible = false;
  bool _commandPaletteVisible = false;
  bool _closingSettingsDialog = false;
  NavigatorState? _settingsNavigator;
  Route<void>? _settingsRoute;
  String? _lastWindowTitle;

  @override
  void initState() {
    super.initState();
    _overlayGuardService = widget.overlayGuardService ?? OverlayGuardService();
    _trayService = widget.trayService ?? DesktopTrayService.instance;
    _trayRestoreSub = _trayService.onRestoreRequested.listen((_) {
      if (!mounted) return;
      unawaited(_restoreFromTray());
    });
    _trayNotificationClickSub = _trayService.onNotificationClicked.listen((_) {
      if (!mounted) return;
      unawaited(_handleNotificationClicked());
    });
    _trayExitSub = _trayService.onExitRequested.listen((_) {
      if (!mounted) return;
      unawaited(_exitFromTray());
    });
    _scheduleOverlayCheck(
      delay: widget.overlayCheckInitialDelay,
      allowFollowUp: true,
    );
    _scheduleAutoBackup();
    _scheduleSilentUpdateCheck();
    HardwareKeyboard.instance.addHandler(_onGlobalKey);
    _fileDropBatchSub = FileDropService.instance.onBatchDropped.listen(
      _handleDroppedBatch,
    );
    _dropHoverSub = FileDropService.instance.onHoverStateChanged.listen((
      hover,
    ) {
      if (!mounted || _dropHoverState == hover) return;
      setState(() {
        _dropHoverState = hover;
      });
    });
    if (!widget.customChrome) return;
    try {
      final window = WindowManager.instance.getCurrent();
      if (window == null) return;
      _window = window;
      _captureNormalBounds(window);
      _windowListener = window.addListener(_handleWindowEvent);
    } catch (_) {
      // 窗口事件不可用时忽略，刷新按钮仍然可用。
    }
  }

  void _handleDroppedBatch(FileDropBatch batch) {
    if (!mounted) return;
    final app = _app;
    if (app == null) return;
    ReadingController? reading;
    try {
      reading = context.read<ReadingController>();
    } on ProviderNotFoundException {
      reading = null;
    }

    if (batch.isMixed) {
      final stayInReading = app.view == AppView.reading;
      reading?.closeArticle();
      reading?.requestTab(2);
      if (stayInReading) {
        app.acceptDroppedMediaFiles(batch.mediaPaths, navigate: false);
        app.acceptDroppedDocumentFiles(batch.documentPaths, navigate: true);
      } else {
        app.acceptDroppedDocumentFiles(batch.documentPaths, navigate: false);
        app.acceptDroppedMediaFiles(batch.mediaPaths, navigate: true);
      }
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              stayInReading
                  ? '已载入 ${batch.documentPaths.length} 个阅读文档，另有 ${batch.mediaPaths.length} 个音视频已暂存至听力工作台'
                  : '已载入 ${batch.mediaPaths.length} 个音视频，另有 ${batch.documentPaths.length} 个文档已暂存至深度阅读',
            ),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
            action: SnackBarAction(
              label: stayInReading ? '前往听力' : '前往阅读',
              onPressed: () {
                if (stayInReading) {
                  app.requestHomeTab(1);
                  app.openHome();
                } else {
                  reading?.closeArticle();
                  reading?.requestTab(2);
                  app.openReading();
                }
              },
            ),
          ),
        );
      return;
    }

    if (batch.hasMedia) {
      app.acceptDroppedMediaFiles(batch.mediaPaths);
    } else if (batch.hasDocuments) {
      reading?.closeArticle();
      reading?.requestTab(2);
      app.acceptDroppedDocumentFiles(batch.documentPaths);
    }
  }

  void _handleWindowEvent(WindowEvent event) {
    if (!mounted) return;
    switch (event) {
      case WindowFocusedEvent():
        final window = _window;
        if (window != null && window.isVisible && !window.isMinimized) {
          unawaited(_trayService.hideIcon());
        }
        context.read<AppState>().refreshLibrary(
          silent: true,
          minInterval: const Duration(seconds: 5),
        );
        context.read<AccountSyncController?>()?.onWindowFocused();
      case WindowMovedEvent():
      case WindowResizedEvent():
      case WindowMaximizedEvent():
      case WindowRestoredEvent():
        _scheduleSaveWindowBounds();
      case WindowCloseRequestedEvent():
        unawaited(_handleWindowCloseRequested(event));
      default:
        break;
    }
  }

  void _captureNormalBounds(Window window) {
    try {
      if (window.isMinimized || window.isMaximized || window.isFullScreen) {
        return;
      }
      final captured = WindowBounds.fromRect(window.bounds.toRect());
      if (captured != null) {
        _lastNormalBounds = captured;
      }
    } catch (_) {
      // 窗口句柄不可读时跳过本轮采集。
    }
  }

  void _scheduleSaveWindowBounds() {
    final window = _window;
    if (window == null) return;
    _captureNormalBounds(window);
    _boundsSaveTimer?.cancel();
    _boundsSaveTimer = Timer(const Duration(milliseconds: 500), () {
      unawaited(_persistWindowBounds());
    });
  }

  Future<void> _persistWindowBounds() async {
    final window = _window;
    if (window == null) return;
    try {
      final isMaximized = window.isMaximized;
      if (!isMaximized && !window.isMinimized && !window.isFullScreen) {
        _captureNormalBounds(window);
      }
      final base = _lastNormalBounds;
      if (base == null) return;
      await _windowBoundsService.save(base.copyWith(maximized: isMaximized));
    } catch (error, stack) {
      AppLogger.write('WindowBoundsService.save', error, stack);
    }
  }

  ({String title, String message})? _resolveCloseGuardReason() {
    final app = _app;
    final hasRunningTask = app?.hasActiveOrQueuedTasks == true;
    AccountSyncController? accountSync;
    try {
      accountSync = context.read<AccountSyncController?>();
    } on ProviderNotFoundException {
      accountSync = null;
    }
    final isRestoring = accountSync?.restoringBackup == true;
    final isUploading = accountSync?.uploadingBackup == true;
    final isSyncBusy = accountSync?.busy == true;
    final message = resolveShellCloseGuardReason(
      hasRunningPipelineTask: hasRunningTask,
      isCloudSyncBusy: isSyncBusy,
      isUploadingBackup: isUploading,
      isRestoringBackup: isRestoring,
    );
    if (message == null) return null;
    final title = hasRunningTask
        ? '后台任务正在运行'
        : isRestoring || isUploading
            ? '云端备份正在进行'
            : '云端同步正在进行';
    return (title: title, message: message);
  }

  Future<void> _flushBeforeClose() async {
    PracticeController? practice;
    VocabReviewStore? vocabReview;
    AiUsageStore? aiUsage;
    if (mounted) {
      try {
        practice = context.read<PracticeController>();
      } on ProviderNotFoundException {
        practice = null;
      }
      try {
        vocabReview = context.read<VocabReviewStore>();
      } on ProviderNotFoundException {
        vocabReview = null;
      }
      try {
        aiUsage = context.read<AiUsageStore>();
      } on ProviderNotFoundException {
        aiUsage = null;
      }
    }
    try {
      await Future.wait<void>([
        _persistWindowBounds(),
        AppLogger.instance.flush(),
        if (_app != null) _app!.flushPendingUserDataSaves(),
        if (practice != null) practice.flushPendingSaves(),
        if (vocabReview != null) vocabReview.flushPendingSaves(),
        if (aiUsage != null) aiUsage.flushPendingSaves(),
      ]);
    } catch (error, stack) {
      AppLogger.write('ShellScreen.flushBeforeClose', error, stack);
    }
  }

  /// 退出或启动升级安装包前的统一收尾：终止后台子进程/常驻 Worker、刷盘所有持久化数据并清理托盘图标。
  Future<void> _prepareForExit({bool terminateTasks = true}) async {
    if (terminateTasks) {
      if (mounted) {
        try {
          context.read<PodcastController>().cancelActiveRequestsSync();
        } on ProviderNotFoundException {
          // 独立测试环境可能未挂载 PodcastController。
        }
      }
      final app = _app;
      if (app != null) {
        try {
          await app.terminateAllTasksAndWorkersForExit();
        } catch (error, stack) {
          AppLogger.write('ShellScreen.terminateTasks', error, stack);
        }
      }
    }
    await _flushBeforeClose();
    await _trayService.hideIcon();
  }

  Future<void> _prepareForInstallerLaunch() async {
    await _prepareForExit(terminateTasks: true);
    await _trayService.releaseSingleInstanceMutex();
  }

  Future<void> _recoverFromInstallerLaunchFailure() async {
    await _trayService.reacquireSingleInstanceMutex();
  }

  void _exitAfterInstallerLaunch() {
    _allowCloseBypass = true;
    final window = _window;
    if (window != null) {
      try {
        window.close();
      } catch (_) {
        // 窗口句柄不可用时交由兜底定时器退出。
      }
    }
    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      _installerExitFallbackTimer?.cancel();
      _installerExitFallbackTimer = Timer(
        const Duration(milliseconds: 1500),
        () => exit(0),
      );
    }
  }

  Future<void> _restoreFromTray() async {
    try {
      final window = _window;
      if (window != null) {
        if (window.isMinimized) {
          window.restore();
        }
        window.show();
        window.focus();
      }
      await _trayService.hideIcon();
    } catch (_) {
      // 忽略窗口恢复异常。
    }
  }

  Future<void> _handleNotificationClicked() async {
    await _restoreFromTray();
    if (!mounted) return;
    final notice = _lastTaskNotice;
    if (notice == null) return;
    if (notice.success && notice.episode != null) {
      _app?.openEpisode(notice.episode!);
    } else if (!notice.success) {
      _app?.openOverview();
    }
  }

  Future<void> _exitFromTray() async {
    if (_closingInProgress) return;
    _closingInProgress = true;
    try {
      await _prepareForExit(terminateTasks: true);
      _allowCloseBypass = true;
      _window?.close();
    } finally {
      _closingInProgress = false;
    }
  }

  Future<void> _handleTaskCompleted(TaskCompletionNotice notice) async {
    _lastTaskNotice = notice;
    final window = _window;
    final notify = window == null
        ? false
        : shouldSendTaskNotification(
            isWindowVisible: window.isVisible,
            isWindowMinimized: window.isMinimized,
            isWindowFocused: window.isFocused,
          );
    if (!notify) return;
    await _trayService.showNotification(
      title: notice.title,
      body: notice.message,
      isError: !notice.success,
    );
  }

  Future<void> _handleWindowCloseRequested(
    WindowCloseRequestedEvent event,
  ) async {
    if (_allowCloseBypass) {
      await _persistWindowBounds();
      return;
    }
    if (_closePromptVisible || _closingInProgress) {
      event.request.cancel();
      return;
    }
    final decision = event.request.defer();
    if (decision == null) {
      // 当前平台不支持异步延迟决策时先取消关闭，待异步检查或弹窗确认后再显式关闭。
      event.request.cancel();
    }

    final app = _app;
    if (shouldMinimizeToTrayOnClose(
      settingEnabled: app?.preferences.minimizeToTrayWhenRunning == true,
      hasRunningTask: app?.hasActiveOrQueuedTasks == true,
      isTraySupported: _window != null && _trayService.isSupported,
    )) {
      _closingInProgress = true;
      var minimizedToTray = false;
      try {
        final shown = await _trayService.showIcon(
          tooltip: 'English-learn · 正在后台生成任务',
        );
        if (shown) {
          minimizedToTray = true;
          decision?.cancel();
          _window?.hide();
          return;
        }
      } finally {
        _closingInProgress = false;
        if (minimizedToTray) {
          decision?.dispose();
        }
      }
    }

    final reason = _resolveCloseGuardReason();
    if (reason == null) {
      _closingInProgress = true;
      try {
        await _prepareForExit(terminateTasks: true);
        if (decision != null) {
          decision.accept();
        } else {
          _allowCloseBypass = true;
          _window?.close();
        }
      } finally {
        decision?.dispose();
        _closingInProgress = false;
      }
      return;
    }

    _closePromptVisible = true;
    try {
      final shouldClose = await _confirmCloseWithReason(
        title: reason.title,
        message: reason.message,
      );
      if (shouldClose) {
        await _prepareForExit(terminateTasks: true);
        if (decision != null) {
          decision.accept();
        } else {
          _allowCloseBypass = true;
          _window?.close();
        }
      } else {
        decision?.cancel();
      }
    } finally {
      decision?.dispose();
      _closePromptVisible = false;
    }
  }

  Future<bool> _confirmCloseWithReason({
    required String title,
    required String message,
  }) async {
    if (!mounted) return true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: context.palette.panel,
        title: Text(
          title,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: context.palette.ink,
          ),
        ),
        content: Text(
          message,
          style: TextStyle(fontSize: 13.5, height: 1.5, color: context.palette.inkSoft),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('继续等待'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: context.palette.danger,
              foregroundColor: Colors.white,
            ),
            child: const Text('仍然关闭'),
          ),
        ],
      ),
    );
    return confirmed == true;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = Provider.of<AppState>(context, listen: false);
    if (!identical(_app, app)) {
      _app?.removeListener(_handleAppChanged);
      unawaited(_taskCompletionSub?.cancel());
      _app = app;
      app.addListener(_handleAppChanged);
      _taskCompletionSub = app.onTaskCompleted.listen((notice) {
        if (!mounted) return;
        unawaited(_handleTaskCompleted(notice));
      });
      _handleAppChanged();
    }
    UpdateController? updater;
    try {
      updater = Provider.of<UpdateController>(context, listen: false);
    } on ProviderNotFoundException {
      updater = null;
    }
    if (!identical(_updateController, updater)) {
      _updateController?.setInstallerLifecycleHandlers();
      _updateController = updater;
      _updateController?.setInstallerLifecycleHandlers(
        beforeLaunchInstaller: _prepareForInstallerLaunch,
        onLaunchInstallerFailed: _recoverFromInstallerLaunchFailure,
        onAfterLaunchInstaller: _exitAfterInstallerLaunch,
      );
    }
  }

  bool _onGlobalKey(KeyEvent event) {
    if (!mounted || !widget.allowGlobalShortcuts || event is! KeyDownEvent) {
      return false;
    }
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    final keyboard = HardwareKeyboard.instance;
    final primaryModifier = keyboard.isControlPressed || keyboard.isMetaPressed;
    if (!primaryModifier || keyboard.isAltPressed || keyboard.isShiftPressed) {
      return false;
    }
    final key = event.logicalKey;
    final primaryContext = FocusManager.instance.primaryFocus?.context;
    final editableState = primaryContext?.widget is EditableText
        ? (primaryContext is StatefulElement &&
                  primaryContext.state is EditableTextState
              ? primaryContext.state as EditableTextState
              : primaryContext?.findAncestorStateOfType<EditableTextState>())
        : primaryContext?.findAncestorStateOfType<EditableTextState>();
    final isEditingText = editableState != null;
    final composing = editableState?.textEditingValue.composing;
    final isComposing =
        composing != null && composing.isValid && !composing.isCollapsed;
    if (!shouldHandleShellShortcut(
      key,
      isEditingText: isEditingText,
      isComposing: isComposing,
    )) {
      return false;
    }
    if (key == LogicalKeyboardKey.comma) {
      _app?.openSettings();
      return true;
    }
    if (key == LogicalKeyboardKey.digit1) {
      _app?.openOverview();
      return true;
    }
    if (key == LogicalKeyboardKey.digit2) {
      _app?.openHome();
      return true;
    }
    if (key == LogicalKeyboardKey.digit3) {
      _app?.openReading();
      return true;
    }
    if (key == LogicalKeyboardKey.digit4) {
      _app?.openPractice();
      return true;
    }
    if (key == LogicalKeyboardKey.keyB) {
      unawaited(_app?.toggleSidebarCollapsed());
      return true;
    }
    if (key == LogicalKeyboardKey.keyK) {
      unawaited(_presentCommandPalette());
      return true;
    }
    return false;
  }

  Future<void> _presentCommandPalette() async {
    if (!mounted || _commandPaletteVisible) return;
    _commandPaletteVisible = true;
    try {
      await showCommandPalette(context);
    } finally {
      _commandPaletteVisible = false;
    }
  }

  void _syncNativeWindowTitle(String title) {
    if (_lastWindowTitle == title) return;
    _lastWindowTitle = title;
    final window = _window;
    if (window == null) return;
    try {
      window.title = title;
    } catch (_) {
      // 窗口句柄不可用时忽略。
    }
  }

  void _handleAppChanged() {
    final app = _app;
    if (!mounted || app == null) return;
    _syncNativeWindowTitle(
      formatShellWindowTitle(view: app.view, activeEpisode: app.activeEpisode),
    );
    if (app.settingsOpen && !_settingsDialogVisible) {
      _settingsDialogVisible = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_presentSettingsDialog());
      });
    } else if (!app.settingsOpen &&
        _settingsDialogVisible &&
        !_closingSettingsDialog) {
      _dismissSettingsDialog();
    }
  }

  Future<void> _presentSettingsDialog() async {
    final app = _app;
    if (!mounted || app == null || !app.settingsOpen) {
      _settingsDialogVisible = false;
      return;
    }
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = createSettingsDialogRoute();
    _settingsNavigator = navigator;
    _settingsRoute = route;
    try {
      await navigator.push<void>(route);
    } finally {
      _settingsDialogVisible = false;
      _closingSettingsDialog = false;
      _settingsNavigator = null;
      _settingsRoute = null;
      if (_app != null && _app!.settingsOpen) {
        _app!.closeSettings();
      }
    }
  }

  void _dismissSettingsDialog() {
    final navigator = _settingsNavigator;
    final settingsRoute = _settingsRoute;
    if (navigator == null || !navigator.mounted || settingsRoute == null) {
      return;
    }
    _closingSettingsDialog = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!navigator.mounted || !settingsRoute.isActive) return;
      var reachedSettings = false;
      navigator.popUntil((route) {
        if (reachedSettings) return true;
        if (identical(route, settingsRoute)) {
          reachedSettings = true;
          return false;
        }
        return false;
      });
    });
  }

  void _scheduleAutoBackup() {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    _autoBackupTimer = Timer(const Duration(seconds: 20), () {
      unawaited(_runAutoBackupIfDue());
    });
  }

  void _scheduleSilentUpdateCheck() {
    if (Platform.environment.containsKey('FLUTTER_TEST')) return;
    _silentUpdateTimer = Timer(const Duration(seconds: 8), () {
      unawaited(_runSilentUpdateCheckIfEnabled());
    });
  }

  Future<void> _runSilentUpdateCheckIfEnabled() async {
    if (!mounted) return;
    final app = _app;
    if (app == null || !app.preferences.autoCheckUpdates) return;
    UpdateController? updater;
    try {
      updater = context.read<UpdateController>();
    } on ProviderNotFoundException {
      updater = null;
    }
    if (updater == null) return;
    await updater.checkForUpdateSilently(
      enabled: app.preferences.autoCheckUpdates,
    );
  }

  Future<void> _runAutoBackupIfDue() async {
    if (!mounted) return;
    ReadingController? reading;
    PracticeController? practice;
    VocabReviewStore? vocabReview;
    AiUsageStore? aiUsage;
    AccountSyncController? accountSync;
    try {
      reading = context.read<ReadingController>();
    } on ProviderNotFoundException {
      reading = null;
    }
    try {
      practice = context.read<PracticeController>();
    } on ProviderNotFoundException {
      practice = null;
    }
    try {
      vocabReview = context.read<VocabReviewStore>();
    } on ProviderNotFoundException {
      vocabReview = null;
    }
    try {
      aiUsage = context.read<AiUsageStore>();
    } on ProviderNotFoundException {
      aiUsage = null;
    }
    try {
      accountSync = context.read<AccountSyncController?>();
    } on ProviderNotFoundException {
      accountSync = null;
    }
    if (reading == null || practice == null) return;
    if (accountSync?.busy == true) return;
    try {
      await Future.wait<void>([
        if (_app != null) _app!.flushPendingUserDataSaves(),
        practice.flushPendingSaves(),
        if (vocabReview != null) vocabReview.flushPendingSaves(),
        if (aiUsage != null) aiUsage.flushPendingSaves(),
      ]);
      await AppBackupService().runAutoBackupIfDue(
        exportReading: reading.exportAllData,
        exportPractice: practice.exportAllData,
      );
    } catch (error, stack) {
      AppLogger.write('AppBackupService.autoBackup', error, stack);
    }
  }

  void _scheduleOverlayCheck({
    required Duration delay,
    required bool allowFollowUp,
  }) {
    if (!_overlayGuardService.enabled || _overlayWarningDismissed) {
      return;
    }
    _overlayCheckTimer?.cancel();
    _overlayCheckTimer = Timer(delay, () {
      unawaited(_runOverlayCheck(allowFollowUp: allowFollowUp));
    });
  }

  Future<void> _runOverlayCheck({required bool allowFollowUp}) async {
    if (!mounted || _overlayWarningDismissed) return;
    final detected = await _overlayGuardService.detectInjectedOverlays();
    if (!mounted || _overlayWarningDismissed) return;
    if (detected.isNotEmpty) {
      setState(() => _detectedOverlays = detected);
      return;
    }
    if (allowFollowUp) {
      _scheduleOverlayCheck(
        delay: widget.overlayCheckFollowUpDelay,
        allowFollowUp: false,
      );
    }
  }

  @override
  void dispose() {
    _boundsSaveTimer?.cancel();
    _autoBackupTimer?.cancel();
    _silentUpdateTimer?.cancel();
    _installerExitFallbackTimer?.cancel();
    _overlayCheckTimer?.cancel();
    _updateController?.setInstallerLifecycleHandlers();
    _updateController = null;
    unawaited(_fileDropBatchSub?.cancel());
    unawaited(_dropHoverSub?.cancel());
    unawaited(_trayRestoreSub?.cancel());
    unawaited(_trayNotificationClickSub?.cancel());
    unawaited(_trayExitSub?.cancel());
    unawaited(_taskCompletionSub?.cancel());
    HardwareKeyboard.instance.removeHandler(_onGlobalKey);
    _app?.removeListener(_handleAppChanged);
    final window = _window;
    final listener = _windowListener;
    if (window != null && listener != null) {
      try {
        window.removeListener(listener);
      } catch (_) {
        // 窗口已销毁时忽略。
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scaffold = Scaffold(
      backgroundColor: context.palette.bg,
      body: Column(
        children: [
          if (widget.customChrome)
            Selector<AppState, String>(
              selector: (_, app) => formatShellWindowTitle(
                view: app.view,
                activeEpisode: app.activeEpisode,
              ),
              builder: (_, title, _) => AppCaption(title: title),
            ),
          Expanded(
            child: Stack(
              children: [
                Row(
                  children: [
                    FocusTraversalGroup(
                      child: const RepaintBoundary(child: Sidebar()),
                    ),
                    Expanded(
                      child: FocusTraversalGroup(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(0, 8, 8, 8),
                          child: RepaintBoundary(
                            child: Container(
                              decoration: BoxDecoration(
                                color: context.palette.panel,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: context.palette.border),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x06000000),
                                    blurRadius: 14,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                children: [
                                  if (_detectedOverlays.isNotEmpty &&
                                      !_overlayWarningDismissed)
                                    OverlayWarningBanner(
                                      overlays: _detectedOverlays,
                                      onDismiss: () {
                                        _overlayCheckTimer?.cancel();
                                        setState(() {
                                          _overlayWarningDismissed = true;
                                        });
                                      },
                                    ),
                                  const Expanded(child: _ShellContent()),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_dropHoverState != null)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: _FileDropOverlay(state: _dropHoverState!),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    if (!widget.customChrome) return scaffold;
    // Keep the edge handles: the rounded/custom frame does not expose native
    // hit-testing on the right and bottom edges. The native resize messages
    // produced by these handles are coalesced in windows/runner/win32_window.cpp.
    return DragToResizeArea(child: scaffold);
  }
}

/// 拖拽文件悬停在主窗口上时显示的半透明引导遮罩（不拦截指针与原生拖放）。
class _FileDropOverlay extends StatelessWidget {
  const _FileDropOverlay({required this.state});

  final FileDropHoverState state;

  @override
  Widget build(BuildContext context) {
    final IconData icon;
    if (state.mediaCount > 0 && state.documentCount > 0) {
      icon = Icons.file_upload_outlined;
    } else if (state.mediaCount > 0) {
      icon = Icons.audio_file_outlined;
    } else {
      icon = Icons.description_outlined;
    }

    return ColoredBox(
      key: const ValueKey('file-drop-overlay'),
      color: context.palette.panel.withValues(alpha: 0.86),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
          decoration: BoxDecoration(
            color: context.palette.panel,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: context.palette.accent, width: 1.5),
            boxShadow: const [
              BoxShadow(
                color: Color(0x14000000),
                blurRadius: 24,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: context.palette.greenSoft,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.palette.greenBorder),
                ),
                child: Icon(icon, size: 28, color: context.palette.accent),
              ),
              const SizedBox(height: 16),
              Text(
                state.label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: context.palette.ink,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                state.hint,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: context.palette.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 仅订阅主工作区的页面与当前分集，切页或切集时不重建外层 Scaffold 与侧栏。
class _ShellContent extends StatefulWidget {
  const _ShellContent();

  @override
  State<_ShellContent> createState() => _ShellContentState();
}

class _ShellContentState extends State<_ShellContent> {
  AppView? _lastView;

  @override
  Widget build(BuildContext context) {
    final selection = context
        .select<AppState, ({AppView view, Episode? episode})>(
          (app) => (view: app.view, episode: app.activeEpisode),
        );

    if (_lastView == AppView.home && selection.view != AppView.home) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          context.read<PodcastController>().stopPreview();
        } catch (_) {
          // 独立测试环境可能未挂载 PodcastController。
        }
      });
    }
    if (_lastView == AppView.practice && selection.view != AppView.practice) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          context.read<PracticeController>().pauseForNavigation();
        } catch (_) {
          // 独立测试环境可能未挂载 PracticeController。
        }
      });
    } else if (_lastView != null &&
        _lastView != AppView.practice &&
        selection.view == AppView.practice) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        try {
          context.read<PracticeController>().resumeFromNavigation();
        } catch (_) {
          // 独立测试环境可能未挂载 PracticeController。
        }
      });
    }
    _lastView = selection.view;

    return LazyPageStack(
      index: selection.view.index,
      transientIndex: AppView.study.index,
      children: [
        for (final view in AppView.values)
          switch (view) {
            AppView.overview => const OverviewView(),
            AppView.home => const HomeView(),
            AppView.study => StudyScreen(episode: selection.episode),
            AppView.reading => ReadingView(active: selection.view == view),
            AppView.practice => PracticeView(active: selection.view == view),
            AppView.profile => const ProfileView(),
          },
      ],
    );
  }
}
