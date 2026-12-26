import 'dart:io';

import 'package:english_learn_mobile/data/mobile_local_store.dart';
import 'package:english_learn_mobile/data/mobile_profile_store.dart';
import 'package:english_learn_mobile/models/models.dart';
import 'package:english_learn_mobile/screens/profile_tab.dart';
import 'package:english_learn_mobile/services/listening_audio_handler.dart';
import 'package:english_learn_mobile/services/mobile_audio_cache.dart';
import 'package:english_learn_mobile/services/mobile_cloud_client.dart';
import 'package:english_learn_mobile/services/mobile_offline_dictionary.dart';
import 'package:english_learn_mobile/state/mobile_app_state.dart';
import 'package:english_learn_mobile/theme/mobile_theme.dart';
import 'package:english_learn_mobile/widgets/account_avatar.dart';
import 'package:english_learn_mobile/widgets/daily_companion_card.dart';
import 'package:english_learn_mobile/widgets/mascot_art.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _StubPlayback extends ChangeNotifier implements ListeningPlaybackController {
  @override
  int activeSentenceIndex = 0;
  @override
  MobileListeningEpisode? currentEpisode;
  @override
  Duration duration = Duration.zero;
  @override
  bool isPlaying = false;
  @override
  Duration position = Duration.zero;
  @override
  bool singleSentenceLoop = false;
  @override
  bool pauseAfterEachSentence = false;
  @override
  int? abLoopStartIndex;
  @override
  int? abLoopEndIndex;
  @override
  bool onlyStarredPlayback = false;
  @override
  double speed = 1.0;
  @override
  Set<int> starredIndices = {};
  @override
  List<MobileSubtitleItem> subtitles = const [];
  @override
  Duration? sleepTimerRemaining;
  final ValueNotifier<Duration?> _sleepTimerNotifier =
      ValueNotifier<Duration?>(null);
  @override
  ValueNotifier<Duration?> get sleepTimerListenable => _sleepTimerNotifier;
  @override
  bool sleepAtEpisodeEnd = false;

  @override
  Future<void> jumpToSentence(int index, {bool autoPlay = true}) async {}
  @override
  Future<void> loadEpisode({
    required MobileListeningEpisode episode,
    required File localAudioFile,
    required List<MobileSubtitleItem> subtitles,
    MobileEpisodeProgress? initialProgress,
    ProgressPersistCallback? onPersistProgress,
    Uri? artUri,
  }) async {}
  @override
  Future<void> nextSentence() async {}
  @override
  Future<void> pausePlayback() async {}
  @override
  Future<void> previousSentence() async {}
  @override
  Future<void> replayCurrentSentence() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> seekRelative(Duration delta) async {}
  @override
  void setSleepTimer(Duration? duration, {bool stopAtEpisodeEnd = false}) {}
  @override
  Future<void> setSpeed(double speed) async {}
  @override
  Future<void> stopAndClear() async {}
  @override
  Future<void> togglePlayPause() async {}
  @override
  void toggleSingleLoop() {}
  @override
  void togglePauseAfterEachSentence() {}
  @override
  void cycleAbLoop() {}
  @override
  void clearAbLoop() {}
  @override
  void setOnlyStarredPlayback(bool enabled) {}
  @override
  Future<void> toggleStar(int sentenceIndex) async {}
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('MobileUserProfileStore saves, reloads, and imports avatar images', () async {
    final tempDir = await Directory.systemTemp.createTemp('el_mobile_prof_store_');
    try {
      final srcAvatar = File('${tempDir.path}/source_photo.png')
        ..writeAsBytesSync([137, 80, 78, 71, 13, 10, 26, 10]);
      final store = MobileUserProfileStore(
        baseDir: tempDir.path,
        userId: 'user/123',
      );
      final imported = await store.importAvatarImage(srcAvatar.path);
      expect(File(imported).existsSync(), isTrue);

      await store.save(
        MobileUserProfile(
          nickname: '小北',
          bio: '每日精听 30 分钟',
          avatarColorIndex: 3,
          avatarImagePath: imported,
        ),
      );

      final loaded = await store.load();
      expect(loaded.nickname, '小北');
      expect(loaded.bio, '每日精听 30 分钟');
      expect(loaded.avatarColorIndex, 3);
      expect(loaded.avatarImagePath, imported);

      await store.deleteManagedAvatar(imported);
      expect(File(imported).existsSync(), isFalse);
      final afterMissing = await store.load();
      expect(afterMissing.avatarImagePath, isNull);
    } finally {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets(
    'ProfileTab edits profile, checks in, toggles auto-sync, and adjusts listening defaults',
    (tester) async {
      late Directory tempDir;
      late MobileLocalStore store;
      late MobileAppState state;

      await tester.runAsync(() async {
        tempDir = await Directory.systemTemp.createTemp('el_prof_sync_parity_');
        store = await MobileLocalStore.openForUser(tempDir.path, 'u-parity');
        state = MobileAppState.forTesting(
          store: store,
          audioCache: MobileAudioCache(tempDir),
          cloudClient: MobileCloudClient(),
          dictionary: MobileOfflineDictionary(),
          playback: _StubPlayback(),
          dbBaseDirOverride: tempDir.path,
        );
        await state.reloadLocalData();
      });

      await tester.pumpWidget(
        ChangeNotifierProvider<MobileAppState>.value(
          value: state,
          child: MaterialApp(
            theme: buildMobileAppTheme(MobileAppThemeStyle.classic),
            home: const ProfileTab(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Account hero avatar & status pill
      expect(find.byType(MobileAccountAvatar), findsOneWidget);
      expect(find.text('已开启自动同步'), findsOneWidget);

      // Edit profile sheet saves nickname, bio, and color
      await tester.tap(find.byKey(const ValueKey('mobile_profile_edit_button')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('edit_profile_nickname_field')),
        '林栖',
      );
      await tester.enterText(
        find.byKey(const ValueKey('edit_profile_bio_field')),
        '坚持晨读英文原版',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('edit_profile_save_button')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('edit_profile_save_button')));
      final deadline = DateTime.now().add(const Duration(seconds: 5));
      while (state.displayName != '林栖' && DateTime.now().isBefore(deadline)) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(state.displayName, '林栖');
      await tester.pumpAndSettle();

      expect(state.displayName, '林栖');
      expect(state.profile.effectiveBio, '坚持晨读英文原版');
      expect(find.text('林栖'), findsOneWidget);

      // Daily companion check-in switches mascot to cheer pose
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('daily_check_in_button')),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('daily_check_in_button')));
      await tester.pumpAndSettle();
      expect(state.isCheckedInToday, isTrue);
      expect(state.currentStreakDays, 1);
      expect(find.textContaining('已打卡 · 1 天'), findsOneWidget);
      final cheerArt = tester.widget<MascotPoseArt>(find.byType(MascotPoseArt));
      expect(cheerArt.pose, MascotPose.cheer);

      // Listening default preferences
      await tester.scrollUntilVisible(
        find.text('盲听模式'),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('盲听模式'));
      await tester.pumpAndSettle();
      expect(state.listeningDisplayMode, 'blind');

      // Auto-sync toggle pauses background sync
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('mobile_auto_sync_toggle')),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('mobile_auto_sync_toggle')));
      await tester.pumpAndSettle();
      expect(state.autoSyncEnabled, isFalse);
      expect(state.syncState, MobileAccountSyncState.paused);

      await tester.runAsync(() async {
        state.dispose();
        await store.close();
        await tempDir.delete(recursive: true);
      });
    },
  );

  testWidgets(
    'DailyCompanionCard shows night mascot at night and renders cleanly in dark theme on 360dp',
    (tester) async {
      late Directory tempDir;
      late MobileLocalStore store;
      late MobileAppState state;

      await tester.runAsync(() async {
        tempDir = await Directory.systemTemp.createTemp('el_companion_dark_');
        store = await MobileLocalStore.openForUser(tempDir.path, 'u-night');
        state = MobileAppState.forTesting(
          store: store,
          audioCache: MobileAudioCache(tempDir),
          cloudClient: MobileCloudClient(),
          dictionary: MobileOfflineDictionary(),
          playback: _StubPlayback(),
        );
      });

      await tester.pumpWidget(
        ChangeNotifierProvider<MobileAppState>.value(
          value: state,
          child: MaterialApp(
            theme: buildMobileAppTheme(MobileAppThemeStyle.graphiteDark),
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 740),
                textScaler: TextScaler.linear(1.5),
                disableAnimations: true,
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: DailyCompanionCard(
                    nowOverride: DateTime(2026, 12, 25, 22, 30),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('夜深了'), findsOneWidget);
      final nightArt = tester.widget<MascotPoseArt>(find.byType(MascotPoseArt));
      expect(nightArt.pose, MascotPose.night);

      await tester.runAsync(() async {
        state.dispose();
        await store.close();
        await tempDir.delete(recursive: true);
      });
    },
  );
}
