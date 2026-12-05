import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

import 'config.dart';
import 'podcast/podcast_controller.dart';
import 'podcast/podcast_service.dart';
import 'practice/application/practice_controller.dart';
import 'practice/data/database.dart';
import 'practice/data/kaoyan_asset_repository.dart';
import 'practice/domain/clock.dart';
import 'practice/services/pdf_launcher_service.dart';
import 'practice/services/practice_ai_service.dart';
import 'reading/application/reading_controller.dart';
import 'reading/data/database.dart';
import 'reading/services/reading_ai_service.dart';
import 'screens/shell_screen.dart';
import 'services/app_logger.dart';
import 'services/check_in_store.dart';
import 'services/download_settings_store.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'vocabulary/application/vocabulary_controller.dart';
import 'vocabulary/data/database.dart';
import 'vocabulary/domain/clock.dart';
import 'widgets/startup_splash.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _installErrorHandlers();
  try {
    MediaKit.ensureInitialized();
  } catch (error, stack) {
    AppLogger.write('MediaKit.ensureInitialized', error, stack);
  }
  final config = await AppConfig.load();
  final customChrome = _setupWindow();
  runApp(BiliSubApp(config: config, customChrome: customChrome));
}

void _installErrorHandlers() {
  FlutterError.onError = (details) {
    AppLogger.write('FlutterError', details.exceptionAsString(), details.stack);
    FlutterError.presentError(details);
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    AppLogger.write('Unhandled', error, stack);
    return true;
  };

  ErrorWidget.builder = (details) {
    return const Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: Color(0xFFF6F4E8),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              '这个界面暂时无法显示，请关闭后重新打开应用。',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.6,
                color: Color(0xFF5F5C50),
              ),
            ),
          ),
        ),
      ),
    );
  };
}

/// 使用无边框自绘标题栏；失败时退回系统标题栏，避免出现两层标题。
bool _setupWindow() {
  try {
    final window = WindowManager.instance.getCurrent();
    if (window == null) return false;
    window.title = 'English-learn';
    window.titleBarStyle = TitleBarStyle.hidden;
    window.isWindowControlButtonsVisible = false;
    window.minimumSize = const Size(1024, 680).toNative();
    window.setCornerPreference(WindowCornerPreference.round);
    window.hasShadow = true;
    window.show();
    window.focus();
    return true;
  } catch (_) {
    return false;
  }
}

class BiliSubApp extends StatelessWidget {
  const BiliSubApp({
    super.key,
    required this.config,
    this.customChrome = false,
  });

  final AppConfig config;
  final bool customChrome;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppState(config)..init()),
        ChangeNotifierProvider(
          create: (_) => PodcastController(
            service: BiliSubPodcastService(bilisubRoot: config.bilisubRoot),
          )..init(),
        ),
        ChangeNotifierProvider(
          create: (_) => VocabularyController(
            db: VocabularyDatabase.open(),
            clock: const SystemClock(),
          )..init(),
        ),
        ChangeNotifierProvider(
          create: (context) => PracticeController(
            db: PracticeDatabase.open(),
            assets: BundleKaoyanAssetRepository(),
            aiService: OpenAiPracticeAiService(configPath: config.configFile),
            pdfLauncher: WindowsPdfLauncherService(),
            clock: const SystemPracticeClock(),
            onAttemptSubmitted: (when) => context
                .read<AppState>()
                .recordCheckIn(CheckInSource.practice, now: when),
          )..init(),
        ),
        ChangeNotifierProvider(
          create: (context) {
            final settingsStore = BiliSubDownloadSettingsStore(
              configPath: config.configFile,
            );
            return ReadingController(
              db: ReadingDatabase.open(),
              readingAiService: OpenAiReadingAiService(
                delegate: OpenAiPracticeAiService(
                  configPath: config.configFile,
                ),
              ),
              downloadSettingsLoader: settingsStore.load,
              rawProxyUrlLoader: settingsStore.loadRawProxyUrl,
              seedSampleArticles: true,
              onReadingCheckIn: (_) =>
                  context.read<AppState>().recordCheckIn(CheckInSource.reading),
            )..init();
          },
        ),
      ],
      child: MaterialApp(
        title: 'English-learn',
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(),
        home: _StartupHost(customChrome: customChrome),
      ),
    );
  }
}

class _StartupHost extends StatefulWidget {
  const _StartupHost({required this.customChrome});

  final bool customChrome;

  @override
  State<_StartupHost> createState() => _StartupHostState();
}

class _StartupHostState extends State<_StartupHost>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade;
  late final Animation<double> _opacity;
  Timer? _minimumTimer;
  var _minimumElapsed = false;
  var _dismissing = false;
  var _splashVisible = true;

  @override
  void initState() {
    super.initState();
    _fade = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
    _opacity = Tween<double>(
      begin: 1,
      end: 0,
    ).animate(CurvedAnimation(parent: _fade, curve: Curves.easeOutCubic));
    // 从首帧真正渲染后开始计时，避免引擎冷启动较慢时启动页一闪而过。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _minimumTimer = Timer(const Duration(milliseconds: 1150), () {
        if (!mounted) return;
        setState(() => _minimumElapsed = true);
        _maybeDismiss();
      });
    });
  }

  void _maybeDismiss() {
    if (!mounted || _dismissing || !_minimumElapsed) return;
    if (!context.read<AppState>().initialized) return;
    _dismissing = true;
    _fade.forward().whenComplete(() {
      if (!mounted) return;
      setState(() => _splashVisible = false);
    });
  }

  @override
  void dispose() {
    _minimumTimer?.cancel();
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final initialized = context.select<AppState, bool>(
      (state) => state.initialized,
    );
    if (initialized && _minimumElapsed && !_dismissing) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _maybeDismiss());
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        ShellScreen(customChrome: widget.customChrome),
        if (_splashVisible)
          Positioned(
            top: widget.customChrome ? 40 : 0,
            left: 0,
            right: 0,
            bottom: 0,
            child: AbsorbPointer(
              child: FadeTransition(
                opacity: _opacity,
                child: const StartupSplash(key: ValueKey('startup-splash')),
              ),
            ),
          ),
      ],
    );
  }
}
