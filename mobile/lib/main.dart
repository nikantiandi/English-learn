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

class _MobileSplashScreen extends StatelessWidget {
  const _MobileSplashScreen({this.error, this.onRetry});

  final String? error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final palette = MobileAppPalette.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Image.asset(
                    'assets/brand/app_mark.png',
                    width: 76,
                    height: 76,
                    errorBuilder: (_, _, _) => CircleAvatar(
                      radius: 38,
                      backgroundColor: palette.accent,
                      child: Text(
                        'EL',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: palette.onAccent,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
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
                if (error != null) ...[
                  Text(
                    '启动初始化失败：$error',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: palette.danger, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: onRetry,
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
