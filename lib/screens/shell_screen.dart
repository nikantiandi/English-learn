import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../models.dart';
import '../podcast/podcast_controller.dart';
import '../practice/application/practice_controller.dart';
import '../services/account_sync_controller.dart';
import '../services/file_drop_service.dart';
import '../services/overlay_guard_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/lazy_page_stack.dart';
import '../widgets/app_caption.dart';
import '../widgets/overlay_warning_banner.dart';
import '../widgets/quick_jump_dialog.dart';
import '../widgets/sidebar.dart';
import '../practice/presentation/practice_view.dart';
import '../reading/presentation/reading_view.dart';
import 'home_view.dart';
import 'overview_view.dart';
import 'profile_view.dart';
import 'settings_view.dart';
import 'study_screen.dart';

class ShellScreen extends StatefulWidget {
  const ShellScreen({
    super.key,
    this.customChrome = false,
    this.allowGlobalShortcuts = true,
    this.overlayGuardService,
    this.overlayCheckInitialDelay = const Duration(milliseconds: 1500),
    this.overlayCheckFollowUpDelay = const Duration(seconds: 5),
  });

  final bool customChrome;
  final bool allowGlobalShortcuts;
  final OverlayGuardService? overlayGuardService;
  final Duration overlayCheckInitialDelay;
  final Duration overlayCheckFollowUpDelay;

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  Window? _window;
  ListenerId? _focusListener;
  AppState? _app;
  late final OverlayGuardService _overlayGuardService;
  List<DetectedGameOverlay> _detectedOverlays = const <DetectedGameOverlay>[];
  bool _overlayWarningDismissed = false;
  Timer? _overlayCheckTimer;
  StreamSubscription<String>? _fileDropSub;
  bool _settingsDialogVisible = false;
  bool _closingSettingsDialog = false;
  NavigatorState? _settingsNavigator;
  Route<void>? _settingsRoute;

  @override
  void initState() {
    super.initState();
    _overlayGuardService = widget.overlayGuardService ?? OverlayGuardService();
    _scheduleOverlayCheck(
      delay: widget.overlayCheckInitialDelay,
      allowFollowUp: true,
    );
    HardwareKeyboard.instance.addHandler(_onGlobalKey);
    _fileDropSub = FileDropService.instance.onMediaFileDropped.listen((path) {
      if (!mounted) return;
      _app?.acceptDroppedMediaFile(path);
    });
    if (!widget.customChrome) return;
    try {
      final window = WindowManager.instance.getCurrent();
      if (window == null) return;
      _window = window;
      _focusListener = window.addListener((event) {
        if (event is WindowFocusedEvent && mounted) {
          context.read<AppState>().refreshLibrary(
            silent: true,
            minInterval: const Duration(seconds: 5),
          );
          context.read<AccountSyncController?>()?.onWindowFocused();
        }
      });
    } catch (_) {
      // 窗口事件不可用时忽略，刷新按钮仍然可用。
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = Provider.of<AppState>(context, listen: false);
    if (!identical(_app, app)) {
      _app?.removeListener(_handleAppChanged);
      _app = app;
      app.addListener(_handleAppChanged);
      _handleAppChanged();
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
      unawaited(showQuickJumpDialog(context));
      return true;
    }
    return false;
  }

  void _handleAppChanged() {
    final app = _app;
    if (!mounted || app == null) return;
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
    _overlayCheckTimer?.cancel();
    unawaited(_fileDropSub?.cancel());
    HardwareKeyboard.instance.removeHandler(_onGlobalKey);
    _app?.removeListener(_handleAppChanged);
    final window = _window;
    final listener = _focusListener;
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
      backgroundColor: AppColors.bg,
      body: Column(
        children: [
          if (widget.customChrome) const AppCaption(),
          Expanded(
            child: Row(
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
                            color: AppColors.panel,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: AppColors.border),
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
