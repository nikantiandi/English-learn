import 'dart:async';
import 'dart:io';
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
import 'reading/domain/vocab_review.dart';
import 'reading/services/reading_ai_service.dart';
import 'reading/services/vocab_review_store.dart';
import 'screens/shell_screen.dart';
import 'services/account_sync_controller.dart';
import 'services/ai_model_store.dart';
import 'services/ai_usage_store.dart';
import 'services/app_http_client.dart';
import 'services/app_logger.dart';
import 'services/check_in_store.dart';
import 'services/config_repository.dart';
import 'services/download_settings_store.dart';
import 'services/offline_dictionary_service.dart';
import 'services/pipeline_service.dart';
import 'services/preferences_service.dart';
import 'services/pronunciation_service.dart';
import 'services/secret_store.dart';
import 'services/update_controller.dart';
import 'services/update_service.dart';
import 'services/window_bounds_service.dart';
import 'services/word_lookup_service.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/startup_splash.dart';

typedef StartupInputs = ({
  AppConfig config,
  StudyPreferences preferences,
  WindowBounds? bounds,
});

/// 并行读取启动阶段互不依赖的本地配置，单个读取失败时回退默认值并记录日志。
Future<StartupInputs> loadStartupInputs({
  Future<AppConfig> Function()? loadConfig,
  Future<StudyPreferences> Function()? loadPreferences,
  Future<WindowBounds?> Function()? loadBounds,
}) async {
  Future<StudyPreferences> safeLoadPrefs() async {
    try {
      return await (loadPreferences ?? () => PreferencesService().load())();
    } catch (error, stack) {
      AppLogger.write('PreferencesService.load', error, stack);
      return const StudyPreferences();
    }
  }

  Future<WindowBounds?> safeLoadBounds() async {
    try {
      return await (loadBounds ?? () => WindowBoundsService().load())();
    } catch (error, stack) {
      AppLogger.write('WindowBoundsService.load', error, stack);
      return null;
    }
  }

  final configFuture = (loadConfig ?? AppConfig.load)();
  final prefsFuture = safeLoadPrefs();
  final boundsFuture = safeLoadBounds();
  final results = await Future.wait<Object?>([
    configFuture,
    prefsFuture,
    boundsFuture,
  ]);
  return (
    config: results[0]! as AppConfig,
    preferences: results[1]! as StudyPreferences,
    bounds: results[2] as WindowBounds?,
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _installErrorHandlers();
  try {
    MediaKit.ensureInitialized();
  } catch (error, stack) {
    AppLogger.write('MediaKit.ensureInitialized', error, stack);
  }
  final startup = await loadStartupInputs();
  AppColors.apply(startup.preferences.themeStyle);
  PronunciationAccentPreference.set(startup.preferences.pronunciationAccent);
  final customChrome = _setupWindow(startup.bounds);
  runApp(
    BiliSubApp(
      config: startup.config,
      customChrome: customChrome,
      initialPreferences: startup.preferences,
    ),
  );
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
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ColoredBox(
        color: AppColors.bg,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              '这个界面暂时无法显示，请关闭后重新打开应用。',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.6,
                color: AppColors.muted,
              ),
            ),
          ),
        ),
      ),
    );
  };
}

/// 使用无边框自绘标题栏；失败时退回系统标题栏，避免出现两层标题。
bool _setupWindow([WindowBounds? initialBounds]) {
  try {
    final window = WindowManager.instance.getCurrent();
    if (window == null) return false;
    window.title = 'English-learn';
    window.titleBarStyle = TitleBarStyle.hidden;
    window.isWindowControlButtonsVisible = false;
    window.minimumSize = const Size(1024, 680).toNative();
    window.setCornerPreference(WindowCornerPreference.round);
    window.hasShadow = true;
    if (initialBounds != null) {
      final visibleBounds = clampOrNullForMonitors(
        initialBounds,
        queryConnectedMonitorWorkAreas(),
      );
      if (visibleBounds != null) {
        window.bounds = visibleBounds.toRect().toNative();
        if (visibleBounds.maximized) {
          window.maximize();
        }
      }
    }
    // 窗口由原生 runner 的 SetNextFrameCallback 在首帧光栅化完成后显示，
    // 避免启动期白屏或闪烁；若已保存最大化状态，cnativeapi 会记录待最大化标志
    // 并在首次显示时直接以最大化状态呈现。
    return true;
  } catch (_) {
    return false;
  }
}

class BiliSubApp extends StatefulWidget {
  const BiliSubApp({
    super.key,
    required this.config,
    this.customChrome = false,
    this.initialPreferences,
    this.configRepository,
    this.secretStore,
    this.aiModelStore,
    this.downloadSettingsStore,
  });

  final AppConfig config;
  final bool customChrome;
  final StudyPreferences? initialPreferences;
  final ConfigRepository? configRepository;
  final SecretStore? secretStore;
  final BiliSubAiModelStore? aiModelStore;
  final BiliSubDownloadSettingsStore? downloadSettingsStore;

  @override
  State<BiliSubApp> createState() => _BiliSubAppState();
}

class _BiliSubAppState extends State<BiliSubApp> {
  late final ConfigRepository _configRepository;
  late final SecretStore _secretStore;
  late final BiliSubAiModelStore _aiModelStore;
  late final BiliSubDownloadSettingsStore _downloadSettingsStore;
  late final AppHttpClientFactory _httpClientFactory;
  late final OfflineDictionary _offlineDictionary;
  late final PipelineService _pipelineService;
  late final AiUsageStore _aiUsageStore;
  late final VocabReviewStore _vocabReviewStore;

  @override
  void initState() {
    super.initState();
    _aiUsageStore = AiUsageStore();
    unawaited(_aiUsageStore.load().catchError((_) => const AiUsageSnapshot()));
    _vocabReviewStore = VocabReviewStore();
    unawaited(
      _vocabReviewStore.load().catchError((_) => const <String, VocabReviewState>{}),
    );
    _offlineDictionary = OfflineDictionary();
    _configRepository =
        widget.configRepository ?? ConfigRepository(widget.config.configFile);
    _secretStore = widget.secretStore ?? FlutterSecureSecretStore();
    _aiModelStore =
        widget.aiModelStore ??
        BiliSubAiModelStore(
          repository: _configRepository,
          secretStore: _secretStore,
        );
    _downloadSettingsStore =
        widget.downloadSettingsStore ??
        BiliSubDownloadSettingsStore(
          repository: _configRepository,
          secretStore: _secretStore,
        );
    _httpClientFactory = AppHttpClientFactory(
      downloadSettingsLoader: _downloadSettingsStore.load,
      rawProxyUrlLoader: _downloadSettingsStore.loadRawProxyUrl,
    );
    _pipelineService = PipelineService(
      bilisubRoot: widget.config.bilisubRoot,
      configPath: widget.config.configFile,
      activeApiKeyLoader: _aiModelStore.loadActiveApiKey,
      rawProxyUrlLoader: _downloadSettingsStore.loadRawProxyUrl,
      proxyModeLoader: () async =>
          (await _downloadSettingsStore.load()).proxyMode,
    );
  }

  @override
  void dispose() {
    _vocabReviewStore.dispose();
    _aiUsageStore.dispose();
    _offlineDictionary.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        Provider<AppHttpClientFactory>.value(value: _httpClientFactory),
        Provider<OfflineDictionary>.value(value: _offlineDictionary),
        ChangeNotifierProvider<AiUsageStore>.value(value: _aiUsageStore),
        ChangeNotifierProvider<VocabReviewStore>.value(
          value: _vocabReviewStore,
        ),
        ChangeNotifierProvider(
          create: (_) => UpdateController(
            service: UpdateService(httpClientFactory: _httpClientFactory),
          )..loadVersion(),
        ),
        ChangeNotifierProvider(
          create: (_) => AppState(
            widget.config,
            initialPreferences: widget.initialPreferences,
            aiModelStore: _aiModelStore,
            downloadSettingsStore: _downloadSettingsStore,
            pipelineService: _pipelineService,
          )..init(),
        ),
        ChangeNotifierProvider(
          create: (_) => PodcastController(
            service: BiliSubPodcastService(
              bilisubRoot: widget.config.bilisubRoot,
              configPath: widget.config.configFile,
              activeApiKeyLoader: _aiModelStore.loadActiveApiKey,
              rawProxyUrlLoader: _downloadSettingsStore.loadRawProxyUrl,
              proxyModeLoader: () async =>
                  (await _downloadSettingsStore.load()).proxyMode,
            ),
            previewProxyResolver: _httpClientFactory.resolveMediaProxyUrlFor,
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => PracticeController(
            db: PracticeDatabase.open(),
            assets: BundleKaoyanAssetRepository(),
            aiService: OpenAiPracticeAiService(
              configPath: widget.config.configFile,
              repository: _configRepository,
              secretStore: _secretStore,
              httpClientFactory: _httpClientFactory,
              usageStore: _aiUsageStore,
            ),
            pdfLauncher: WindowsPdfLauncherService(),
            clock: const SystemPracticeClock(),
            onAttemptSubmitted: (when) => context
                .read<AppState>()
                .recordCheckIn(CheckInSource.practice, now: when),
          ),
        ),
        ChangeNotifierProvider(
          create: (context) => ReadingController(
            db: ReadingDatabase.open(),
            readingAiService: OpenAiReadingAiService(
              delegate: OpenAiPracticeAiService(
                configPath: widget.config.configFile,
                repository: _configRepository,
                secretStore: _secretStore,
                httpClientFactory: _httpClientFactory,
                usageStore: _aiUsageStore,
              ),
            ),
            downloadSettingsLoader: _downloadSettingsStore.load,
            rawProxyUrlLoader: _downloadSettingsStore.loadRawProxyUrl,
            seedSampleArticles: true,
            onReadingCheckIn: (_) =>
                context.read<AppState>().recordCheckIn(CheckInSource.reading),
          )..init(),
        ),
        ChangeNotifierProvider<AccountSyncController>(
          create: (context) {
            final controller = AccountSyncController();
            controller.attachDataSources(
              appState: context.read<AppState>(),
              reading: context.read<ReadingController>(),
              practice: context.read<PracticeController>(),
              podcast: context.read<PodcastController>(),
              vocabReviewStore: _vocabReviewStore,
              aiUsageStore: _aiUsageStore,
            );
            return controller;
          },
        ),
        Provider<WordLookupService>(
          create: (context) {
            final reading = context.read<ReadingController>();
            final service = WordLookupService(
              localLookup: reading.lookupSavedWordByCandidates,
              localLookupSync: reading.lookupSavedWordByCandidatesSync,
              offlineDictionary: _offlineDictionary,
              persistentCacheRead: reading.getCachedWordLookup,
              persistentCacheWrite: reading.cacheWordLookup,
              httpClientFactory: _httpClientFactory,
            );
            reading.attachSavedWordChangeListener(service.invalidateWords);
            return service;
          },
          dispose: (context, service) {
            try {
              context.read<ReadingController>().attachSavedWordChangeListener(
                null,
              );
            } on ProviderNotFoundException {
              // Widget tree is tearing down without a ReadingController ancestor.
            }
            service.dispose();
          },
        ),
      ],
      child: Selector<AppState, AppThemeStyle>(
        selector: (_, app) => app.themeStyle,
        builder: (context, themeStyle, _) {
          return MaterialApp(
            title: 'English-learn',
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(themeStyle),
            themeAnimationDuration: Duration.zero,
            builder: (context, child) => _ThemeRepaintHost(
              child: child ?? const SizedBox.shrink(),
            ),
            home: _StartupHost(customChrome: widget.customChrome),
          );
        },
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
  Timer? _deferredStage1Timer;
  Timer? _deferredStage2Timer;
  Timer? _showFallbackTimer;
  var _minimumElapsed = false;
  var _dismissing = false;
  var _splashVisible = true;

  @override
  void initState() {
    super.initState();
    _fade = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _opacity = Tween<double>(
      begin: 1,
      end: 0,
    ).animate(CurvedAnimation(parent: _fade, curve: Curves.easeOutCubic));
    // 从首帧真正渲染后短暂过渡，既避免闪屏又不拖慢主界面出现；
    // 非首屏关键服务在首帧后分阶段启动，减少对首页与 AppState 初始化的竞争。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scheduleDeferredInit();
      _scheduleShowFallback();
      _minimumTimer = Timer(const Duration(milliseconds: 350), () {
        if (!mounted) return;
        setState(() => _minimumElapsed = true);
        _maybeDismiss();
      });
    });
  }

  void _scheduleDeferredInit() {
    _deferredStage1Timer = Timer(Duration.zero, () {
      if (!mounted) return;
      final podcast = context.read<PodcastController>();
      if (!podcast.initialized) {
        unawaited(podcast.init());
      }
      final practice = context.read<PracticeController>();
      if (practice.manifest == null) {
        unawaited(practice.init());
      }
    });
    _deferredStage2Timer = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      final accountSync = context.read<AccountSyncController>();
      if (!accountSync.initialized) {
        unawaited(accountSync.init());
      }
      if (!Platform.environment.containsKey('FLUTTER_TEST')) {
        context.read<OfflineDictionary>().warmUp();
      }
    });
  }

  void _scheduleShowFallback() {
    if (!widget.customChrome || Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }
    _showFallbackTimer = Timer(const Duration(milliseconds: 1200), () {
      if (!mounted) return;
      try {
        final window = WindowManager.instance.getCurrent();
        if (window != null && !window.isVisible) {
          window.show();
          window.focus();
        }
      } catch (_) {
        // 忽略兜底显示异常。
      }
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
    _deferredStage1Timer?.cancel();
    _deferredStage2Timer?.cancel();
    _showFallbackTimer?.cancel();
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
        ShellScreen(
          customChrome: widget.customChrome,
          allowGlobalShortcuts: !_splashVisible,
        ),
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

/// 监听全局界面风格切换并在不销毁页面状态的前提下触发整棵子树重绘。
class _ThemeRepaintHost extends StatefulWidget {
  const _ThemeRepaintHost({required this.child});

  final Widget child;

  @override
  State<_ThemeRepaintHost> createState() => _ThemeRepaintHostState();
}

class _ThemeRepaintHostState extends State<_ThemeRepaintHost> {
  AppState? _app;
  AppThemeStyle _appliedStyle = AppColors.currentStyle;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final app = Provider.of<AppState>(context, listen: false);
    if (!identical(_app, app)) {
      _app?.removeListener(_handleAppChanged);
      _app = app;
      _appliedStyle = app.themeStyle;
      app.addListener(_handleAppChanged);
    }
  }

  void _handleAppChanged() {
    final app = _app;
    if (!mounted || app == null) return;
    final next = app.themeStyle;
    if (next == _appliedStyle) return;
    _appliedStyle = next;
    AppColors.apply(next);
    final root = context as Element;
    void markDirty(Element element) {
      element.markNeedsBuild();
      element.visitChildren(markDirty);
    }

    root.visitChildren(markDirty);
  }

  @override
  void dispose() {
    _app?.removeListener(_handleAppChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
