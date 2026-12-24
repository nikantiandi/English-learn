import 'package:audio_service/audio_service.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'screens/auth_screen.dart';
import 'screens/mobile_shell_screen.dart';
import 'services/listening_audio_handler.dart';
import 'services/mobile_auth_store.dart';
import 'services/mobile_cloud_client.dart';
import 'services/mobile_offline_dictionary.dart';
import 'services/mobile_url_article_fetcher.dart';
import 'state/mobile_app_state.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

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

  runApp(
    ChangeNotifierProvider<MobileAppState>.value(
      value: appState,
      child: const EnglishLearnMobileApp(),
    ),
  );
}

class EnglishLearnMobileApp extends StatelessWidget {
  const EnglishLearnMobileApp({super.key});

  @override
  Widget build(BuildContext context) {
    final seed = const Color(0xFF1B6499);
    return MaterialApp(
      title: 'English Learn',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.light,
        ),
        useMaterial3: true,
      ),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: seed,
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      themeMode: ThemeMode.system,
      home: Consumer<MobileAppState>(
        builder: (context, state, _) {
          if (!state.initialized) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          return state.isAuthenticated
              ? const MobileShellScreen()
              : const AuthScreen();
        },
      ),
    );
  }
}
