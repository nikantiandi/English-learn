import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/screens/shell_screen.dart';
import 'package:bilisub_studio/services/check_in_store.dart';
import 'package:bilisub_studio/services/overlay_guard_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/overlay_warning_banner.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _StubOverlayGuardService extends OverlayGuardService {
  _StubOverlayGuardService(this._responses) : super(enabled: true);

  final List<List<DetectedGameOverlay>> _responses;
  int calls = 0;

  @override
  Future<List<DetectedGameOverlay>> detectInjectedOverlays() async {
    final index = calls < _responses.length ? calls : _responses.length - 1;
    calls++;
    return _responses[index];
  }
}

class _MemoryCheckInStore extends CheckInStore {
  @override
  Future<Map<DateTime, Set<CheckInSource>>> loadRecords() async =>
      <DateTime, Set<CheckInSource>>{};

  @override
  Future<void> saveRecords(Map<DateTime, Set<CheckInSource>> records) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('OverlayGuardService', () {
    const channel = MethodChannel('bilisub_studio/test_runtime_diagnostics');

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('parses and deduplicates detected game overlays', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            expect(call.method, 'detectGameOverlays');
            return <Object?>[
              <String, Object?>{
                'id': 'gamepp',
                'name': '游戏加加 (GamePP)',
                'module': 'GamePP_DxHook.dll',
              },
              <String, Object?>{
                'id': 'gamepp',
                'name': '游戏加加 (GamePP)',
                'module': 'GPP_VKLayer64.dll',
              },
              <String, Object?>{
                'id': 'rtss',
                'name': 'RTSS (微星小飞机覆层)',
                'module': 'RTSSHooks64.dll',
              },
              'invalid-entry',
              <String, Object?>{'id': '', 'name': 'missing-id'},
            ];
          });

      final service = OverlayGuardService(channel: channel, enabled: true);
      final overlays = await service.detectInjectedOverlays();

      expect(overlays, const <DetectedGameOverlay>[
        DetectedGameOverlay(
          id: 'gamepp',
          name: '游戏加加 (GamePP)',
          module: 'GamePP_DxHook.dll',
        ),
        DetectedGameOverlay(
          id: 'rtss',
          name: 'RTSS (微星小飞机覆层)',
          module: 'RTSSHooks64.dll',
        ),
      ]);
      expect(
        OverlayGuardService.formatOverlayNames(overlays),
        '游戏加加 (GamePP)、RTSS (微星小飞机覆层)',
      );
    });

    test('returns empty list when disabled or channel is missing', () async {
      final disabledService = OverlayGuardService(
        channel: channel,
        enabled: false,
      );
      expect(await disabledService.detectInjectedOverlays(), isEmpty);

      final missingChannelService = OverlayGuardService(
        channel: const MethodChannel('bilisub_studio/missing_channel'),
        enabled: true,
      );
      expect(await missingChannelService.detectInjectedOverlays(), isEmpty);
    });
  });

  group('OverlayWarningBanner', () {
    testWidgets('copies executable name and dismisses cleanly', (tester) async {
      String? copiedText;
      var dismissed = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(AppThemeStyle.classic),
          home: Scaffold(
            body: OverlayWarningBanner(
              overlays: const <DetectedGameOverlay>[
                DetectedGameOverlay(
                  id: 'gamepp',
                  name: '游戏加加 (GamePP)',
                  module: 'GamePP_DxHook.dll',
                ),
              ],
              onCopyExecutable: (value) async => copiedText = value,
              onDismiss: () => dismissed = true,
            ),
          ),
        ),
      );

      expect(find.textContaining('游戏加加 (GamePP)'), findsOneWidget);
      expect(find.textContaining('bilisub_studio.exe'), findsOneWidget);

      await tester.tap(find.byKey(const Key('overlay-warning-copy-button')));
      await tester.pump();

      expect(copiedText, 'bilisub_studio.exe');
      expect(find.text('已复制'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      expect(find.text('复制进程名'), findsOneWidget);

      await tester.tap(find.byKey(const Key('overlay-warning-dismiss-button')));
      await tester.pump();
      expect(dismissed, isTrue);
    });
  });

  group('ShellScreen overlay detection', () {
    testWidgets('shows warning banner on delayed injection and allows dismiss', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final stubService = _StubOverlayGuardService(
        const <List<DetectedGameOverlay>>[
          <DetectedGameOverlay>[],
          <DetectedGameOverlay>[
            DetectedGameOverlay(
              id: 'gamepp',
              name: '游戏加加 (GamePP)',
              module: 'GamePP_DxHook.dll',
            ),
          ],
        ],
      );

      final appState = AppState(
        const AppConfig(
          bilisubRoot: AppConfig.defaultRoot,
          outputDir: r'D:\BiliSub\output',
          whisperModel: 'large-v3',
          chatModel: 'deepseek-chat',
        ),
        checkInStore: _MemoryCheckInStore(),
      );
      appState.libraryLoading = false;
      appState.checkInsLoading = false;

      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: appState,
          child: MaterialApp(
            theme: buildAppTheme(AppThemeStyle.classic),
            home: ShellScreen(
              overlayGuardService: stubService,
              overlayCheckInitialDelay: const Duration(milliseconds: 20),
              overlayCheckFollowUpDelay: const Duration(milliseconds: 40),
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('overlay-warning-banner')), findsNothing);

      // First check returns empty and schedules one follow-up check.
      await tester.pump(const Duration(milliseconds: 25));
      expect(stubService.calls, 1);
      expect(find.byKey(const Key('overlay-warning-banner')), findsNothing);

      // Follow-up check detects GamePP and displays the guidance banner.
      await tester.pump(const Duration(milliseconds: 45));
      expect(stubService.calls, 2);
      expect(find.byKey(const Key('overlay-warning-banner')), findsOneWidget);
      expect(find.textContaining('游戏加加 (GamePP)'), findsOneWidget);

      await tester.tap(find.byKey(const Key('overlay-warning-dismiss-button')));
      await tester.pump();
      expect(find.byKey(const Key('overlay-warning-banner')), findsNothing);
    });
  });
}
