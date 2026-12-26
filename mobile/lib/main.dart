import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'screens/auth_screen.dart';
import 'screens/mobile_shell_screen.dart';
import 'services/listening_audio_handler.dart';
import 'services/mobile_auth_store.dart';
import 'services/mobile_cloud_client.dart';
import 'services/mobile_offline_dictionary.dart';
import 'services/mobile_url_article_fetcher.dart';
import 'state/mobile_app_state.dart';
import 'theme/mobile_theme.dart';
import 'widgets/mascot_art.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MobileBootstrapApp());
}

Future<MobileAppState> _defaultInitializeAppState() async {
  ListeningAudioHandler audioHandler;
  try {
    audioHandler = await AudioService.init(
      builder: () => ListeningAudioHandler(),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'com.englishlearn.mobile.audio',
        androidNotificationChannelName: 'English Learn 精听播放',
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
      ),
    );
  } catch (_) {
    audioHandler = ListeningAudioHandler();
  }

  final appState = MobileAppState(
    cloudClient: MobileCloudClient(),
    authStore: MobileAuthStore(),
    dictionary: MobileOfflineDictionary(),
    urlFetcher: MobileUrlArticleFetcher(),
    playback: audioHandler,
    ownsPlayback: true,
  );
  await appState.initialize();
  return appState;
}

/// Renders a branded splash screen on frame 1 while AudioService, secure storage,
/// and per-user SQLite finish initializing asynchronously.
class MobileBootstrapApp extends StatefulWidget {
  const MobileBootstrapApp({super.key, this.initializer});

  final Future<MobileAppState> Function()? initializer;

  @override
  State<MobileBootstrapApp> createState() => _MobileBootstrapAppState();
}

class _MobileBootstrapAppState extends State<MobileBootstrapApp> {
  MobileAppState? _appState;
  String? _bootError;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    if (widget.initializer == null) {
      _appState?.dispose();
    }
    super.dispose();
  }

  Future<void> _bootstrap() async {
    setState(() => _bootError = null);
    try {
      final state = await (widget.initializer ?? _defaultInitializeAppState)();
      if (!mounted) return;
      setState(() => _appState = state);
    } catch (e) {
      if (!mounted) return;
      setState(() => _bootError = '$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _appState;
    if (state != null) {
      return ChangeNotifierProvider<MobileAppState>.value(
        value: state,
        child: const EnglishLearnMobileApp(),
      );
    }
    return MaterialApp(
      title: 'English Learn',
      debugShowCheckedModeBanner: false,
      theme: buildMobileAppTheme(MobileAppThemeStyle.classic),
      darkTheme: buildMobileAppTheme(MobileAppThemeStyle.graphiteDark),
      themeMode: ThemeMode.system,
      home: _MobileSplashScreen(
        error: _bootError,
        onRetry: _bootstrap,
      ),
    );
  }
}

class _MobileSplashScreen extends StatefulWidget {
  const _MobileSplashScreen({this.error, this.onRetry});

  final String? error;
  final VoidCallback? onRetry;

  @override
  State<_MobileSplashScreen> createState() => _MobileSplashScreenState();
}

class _MobileSplashScreenState extends State<_MobileSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _floatCtrl;

  @override
  void initState() {
    super.initState();
    _floatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnim = MediaQuery.disableAnimationsOf(context) ||
        Platform.environment.containsKey('FLUTTER_TEST');
    if (disableAnim) {
      _floatCtrl.stop();
      _floatCtrl.value = 0;
    } else if (!_floatCtrl.isAnimating) {
      _floatCtrl.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _floatCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = MobileAppPalette.of(context);
    final disableAnim = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _floatCtrl,
                  builder: (context, child) {
                    final dy = disableAnim ? 0.0 : -5.0 * _floatCtrl.value;
                    return Transform.translate(
                      offset: Offset(0, dy),
                      child: child,
                    );
                  },
                  child: const MascotCatSticker(
                    size: 100,
                    showHalo: true,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'English Learn',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: palette.ink,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 18),
                if (widget.error != null) ...[
                  Text(
                    '启动初始化失败：${widget.error}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: palette.danger, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: widget.onRetry,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('重试启动'),
                  ),
                ] else ...[
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.4),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '正在准备学习环境…',
                    style: TextStyle(fontSize: 13, color: palette.muted),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class EnglishLearnMobileApp extends StatelessWidget {
  const EnglishLearnMobileApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeConfig = context.select<
        MobileAppState,
        ({
          MobileAppThemeStyle style,
          bool followSystem,
          MobileAppThemeStyle lightStyle,
          MobileAppThemeStyle darkStyle,
        })>(
      (s) => (
        style: s.themeStyle,
        followSystem: s.followSystemTheme,
        lightStyle: s.preferredLightTheme,
        darkStyle: s.preferredDarkTheme,
      ),
    );

    return MaterialApp(
      title: 'English Learn',
      debugShowCheckedModeBanner: false,
      theme: buildMobileAppTheme(
        themeConfig.followSystem ? themeConfig.lightStyle : themeConfig.style,
      ),
      darkTheme: buildMobileAppTheme(
        themeConfig.followSystem ? themeConfig.darkStyle : themeConfig.style,
      ),
      themeMode:
          themeConfig.followSystem ? ThemeMode.system : ThemeMode.light,
      home: Consumer<MobileAppState>(
        builder: (context, state, _) {
          if (!state.initialized) {
            return const _MobileSplashScreen();
          }
          return state.isAuthenticated
              ? const MobileShellScreen()
              : const AuthScreen();
        },
      ),
    );
  }
}
