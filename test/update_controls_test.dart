import 'dart:async';
import 'dart:io';

import 'package:bilisub_studio/services/update_controller.dart';
import 'package:bilisub_studio/services/update_service.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/sidebar_widgets.dart';
import 'package:bilisub_studio/widgets/update_controls.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:pub_semver/pub_semver.dart';

class _FakeUpdateService extends UpdateService {
  _FakeUpdateService({
    required this.update,
    required this.onDownload,
    required this.onLaunch,
  });

  UpdateInfo? update;
  Object? errorOnCheck;
  int checkCount = 0;
  final Future<File> Function() onDownload;
  final Future<void> Function(File installer) onLaunch;

  @override
  Future<UpdateInfo?> checkForUpdate(String currentVersionText) async {
    checkCount++;
    if (errorOnCheck != null) throw errorOnCheck!;
    return update;
  }

  @override
  Future<File> downloadInstaller(
    UpdateInfo info, {
    void Function(int received, int? total)? onProgress,
    Duration progressInterval = const Duration(milliseconds: 100),
    Directory? downloadDir,
  }) => onDownload();

  @override
  Future<void> launchInstaller(File installer) => onLaunch(installer);
}

void main() {
  testWidgets('UpdateControls 销毁后后台下载仍可完成启动安装，且下载期显示「下载中…」', (tester) async {
    final downloadGate = Completer<File>();
    var launchedPath = '';
    var afterLaunchCount = 0;
    final fakeService = _FakeUpdateService(
      update: UpdateInfo(
        version: Version.parse('2.0.0'),
        notes: 'Fix update lifecycle',
        downloadUrl: Uri.parse('https://github.com/org/repo/setup.exe'),
        sha256: 'a' * 64,
      ),
      onDownload: () => downloadGate.future,
      onLaunch: (file) async => launchedPath = file.path,
    );
    final controller = UpdateController(
      service: fakeService,
      ownsService: false,
      versionLoader: () async => '1.0.0',
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<UpdateController>.value(
        value: controller,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: UpdateControls(
              onAfterLaunchInstaller: () => afterLaunchCount++,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('检查更新'));
    await tester.pumpAndSettle();
    expect(find.text('发现新版本 2.0.0'), findsOneWidget);

    await tester.tap(find.text('下载并安装'));
    await tester.pump();
    expect(find.text('下载中…'), findsOneWidget);

    // 模拟切换设置标签或关闭设置弹窗：卸载 UpdateControls
    await tester.pumpWidget(
      ChangeNotifierProvider<UpdateController>.value(
        value: controller,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(body: SizedBox.shrink()),
        ),
      ),
    );
    await tester.pump();

    // 后台下载完成后，即使原 Widget 已卸载，仍应正常启动安装包并执行收尾回调
    downloadGate.complete(File(r'C:\temp\english-learn-setup-2.0.0.exe'));
    await tester.pumpAndSettle();

    expect(launchedPath, r'C:\temp\english-learn-setup-2.0.0.exe');
    expect(afterLaunchCount, 1);
    expect(controller.downloading, isFalse);
    expect(controller.availableUpdate, isNull);
    expect(controller.message, contains('安装程序已启动'));
  });

  test('UpdateController 静默更新检查遵守 24 小时节流、持久化状态且出错不打扰', () async {
    final tempDir = await Directory.systemTemp.createTemp('update-state-test-');
    addTearDown(() => tempDir.delete(recursive: true));
    final statePath = p.join(tempDir.path, 'update_state.json');

    var now = DateTime.utc(2027, 1, 1, 10);
    final updateInfo = UpdateInfo(
      version: Version.parse('2.1.0'),
      notes: 'Silent check release',
      downloadUrl: Uri.parse('https://github.com/org/repo/setup-2.1.0.exe'),
      sha256: 'b' * 64,
    );
    final fakeService = _FakeUpdateService(
      update: updateInfo,
      onDownload: () async => File(p.join(tempDir.path, 'setup.exe')),
      onLaunch: (_) async {},
    );

    final controller = UpdateController(
      service: fakeService,
      ownsService: false,
      versionLoader: () async => '1.2.0',
      clock: () => now,
      stateFilePath: statePath,
    );
    addTearDown(controller.dispose);

    // 关闭自动检查时不触发网络请求
    expect(await controller.checkForUpdateSilently(enabled: false), isNull);
    expect(fakeService.checkCount, 0);

    // 首次静默检查发现新版本，但不写入打扰消息
    final found = await controller.checkForUpdateSilently(enabled: true);
    expect(found?.version, Version.parse('2.1.0'));
    expect(controller.hasAvailableUpdate, isTrue);
    expect(controller.message, isNull);
    expect(controller.messageIsError, isFalse);
    expect(fakeService.checkCount, 1);

    // 12 小时内再次触发应命中 24 小时节流
    now = now.add(const Duration(hours: 12));
    await controller.checkForUpdateSilently(enabled: true);
    expect(fakeService.checkCount, 1);

    // 重建控制器后仍能从磁盘读取上次检查时间并继续节流
    final reloaded = UpdateController(
      service: fakeService,
      ownsService: false,
      versionLoader: () async => '1.2.0',
      clock: () => now,
      stateFilePath: statePath,
    );
    addTearDown(reloaded.dispose);
    await reloaded.checkForUpdateSilently(enabled: true);
    expect(fakeService.checkCount, 1);

    // 超过 24 小时且网络异常时：完全静默（不置错）并进入 2 小时错误冷却
    now = now.add(const Duration(hours: 13));
    fakeService.errorOnCheck = const UpdateServiceException('网络不可达');
    await reloaded.checkForUpdateSilently(enabled: true);
    expect(fakeService.checkCount, 2);
    expect(reloaded.message, isNull);
    expect(reloaded.messageIsError, isFalse);

    now = now.add(const Duration(minutes: 30));
    await reloaded.checkForUpdateSilently(enabled: true);
    expect(fakeService.checkCount, 2);
  });

  testWidgets('静默检查发现新版本后 UpdateControls 直接展示更新按钮且 FooterIcon 显示红点', (
    tester,
  ) async {
    final fakeService = _FakeUpdateService(
      update: UpdateInfo(
        version: Version.parse('2.2.0'),
        notes: 'New features',
        downloadUrl: Uri.parse('https://github.com/org/repo/setup-2.2.0.exe'),
        sha256: 'c' * 64,
      ),
      onDownload: () async => File(r'C:\temp\setup.exe'),
      onLaunch: (_) async {},
    );
    final controller = UpdateController(
      service: fakeService,
      ownsService: false,
      versionLoader: () async => '1.2.0',
    );
    addTearDown(controller.dispose);
    await controller.checkForUpdateSilently(enabled: true);

    await tester.pumpWidget(
      ChangeNotifierProvider<UpdateController>.value(
        value: controller,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Column(
              children: [
                const UpdateControls(),
                FooterIcon(
                  icon: Icons.settings_outlined,
                  tooltip: '设置中心',
                  showBadge: controller.hasAvailableUpdate,
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('更新到 v2.2.0'), findsOneWidget);
    expect(find.byKey(const ValueKey('footer-icon-badge')), findsOneWidget);

    // 直接点击更新按钮即可打开更新说明弹窗，无需再次请求网络
    expect(fakeService.checkCount, 1);
    await tester.tap(find.text('更新到 v2.2.0'));
    await tester.pumpAndSettle();
    expect(find.text('发现新版本 2.2.0'), findsOneWidget);
    expect(fakeService.checkCount, 1);
  });

  test('UpdateController 升级前先执行清理与释放单实例锁，失败时回滚锁且不退出', () async {
    final events = <String>[];
    var shouldFailLaunch = false;
    final updateInfo = UpdateInfo(
      version: Version.parse('2.3.0'),
      notes: 'Installer mutex handshake',
      downloadUrl: Uri.parse('https://github.com/org/repo/setup-2.3.0.exe'),
      sha256: 'd' * 64,
    );
    final fakeService = _FakeUpdateService(
      update: updateInfo,
      onDownload: () async => File(r'C:\temp\setup-2.3.0.exe'),
      onLaunch: (_) async {
        events.add('launch');
        if (shouldFailLaunch) {
          throw const UpdateServiceException('用户取消了安装启动');
        }
      },
    );
    final controller = UpdateController(
      service: fakeService,
      ownsService: false,
      versionLoader: () async => '1.2.0',
    );
    addTearDown(controller.dispose);

    controller.setInstallerLifecycleHandlers(
      beforeLaunchInstaller: () async => events.add('beforeLaunch'),
      onLaunchInstallerFailed: () async => events.add('reacquireMutex'),
      onAfterLaunchInstaller: () => events.add('afterLaunch'),
    );

    await controller.downloadAndInstall(updateInfo);
    expect(events, ['beforeLaunch', 'launch', 'afterLaunch']);

    events.clear();
    shouldFailLaunch = true;
    await controller.downloadAndInstall(updateInfo);
    expect(events, ['beforeLaunch', 'launch', 'reacquireMutex']);
    expect(controller.messageIsError, isTrue);
    expect(controller.message, contains('用户取消了安装启动'));
  });
}
