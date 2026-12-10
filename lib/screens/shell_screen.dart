import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import '../models.dart';
import '../podcast/podcast_controller.dart';
import '../practice/application/practice_controller.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/app_caption.dart';
import '../widgets/sidebar.dart';
import '../practice/presentation/practice_view.dart';
import '../reading/presentation/reading_view.dart';
import 'home_view.dart';
import 'overview_view.dart';
import 'profile_view.dart';
import 'settings_view.dart';
import 'study_screen.dart';

class ShellScreen extends StatefulWidget {
  const ShellScreen({super.key, this.customChrome = false});

  final bool customChrome;

  @override
  State<ShellScreen> createState() => _ShellScreenState();
}

class _ShellScreenState extends State<ShellScreen> {
  Window? _window;
  ListenerId? _focusListener;
  AppState? _app;
  bool _settingsDialogVisible = false;
  bool _closingSettingsDialog = false;
  NavigatorState? _settingsNavigator;
  Route<dynamic>? _shellRoute;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onGlobalKey);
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
        }
      });
    } catch (_) {
      // 窗口事件不可用时忽略，刷新按钮仍然可用。
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _shellRoute = ModalRoute.of(context);
    final app = Provider.of<AppState>(context, listen: false);
    if (!identical(_app, app)) {
      _app?.removeListener(_handleAppChanged);
      _app = app;
      app.addListener(_handleAppChanged);
      _handleAppChanged();
    }
  }

  bool _onGlobalKey(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) return false;
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    final keyboard = HardwareKeyboard.instance;
    final primaryModifier = keyboard.isControlPressed || keyboard.isMetaPressed;
    if (primaryModifier &&
        !keyboard.isAltPressed &&
        !keyboard.isShiftPressed &&
        event.logicalKey == LogicalKeyboardKey.comma) {
      _app?.openSettings();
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
    final navigator = Navigator.of(context);
    _settingsNavigator = navigator;
    try {
      await showSettingsDialog(context);
    } finally {
      _settingsDialogVisible = false;
      _closingSettingsDialog = false;
      _settingsNavigator = null;
      if (_app != null && _app!.settingsOpen) {
        _app!.closeSettings();
      }
    }
  }

  void _dismissSettingsDialog() {
    final navigator = _settingsNavigator;
    final shellRoute = _shellRoute;
    if (navigator == null || !navigator.mounted || shellRoute == null) return;
    _closingSettingsDialog = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!navigator.mounted) return;
      navigator.popUntil((route) => identical(route, shellRoute));
    });
  }

  @override
  void dispose() {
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
                      padding: const EdgeInsets.fromLTRB(0, 10, 10, 10),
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
                          child: const _ShellContent(),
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

    return switch (selection.view) {
      AppView.overview => const OverviewView(),
      AppView.home => const HomeView(),
      AppView.study => StudyScreen(episode: selection.episode),
      AppView.reading => const ReadingView(),
      AppView.practice => const PracticeView(),
      AppView.profile => const ProfileView(),
    };
  }
}
