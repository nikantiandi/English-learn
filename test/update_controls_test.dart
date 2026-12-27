import 'dart:async';
import 'dart:io';

import 'package:bilisub_studio/services/update_controller.dart';
import 'package:bilisub_studio/services/update_service.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/update_controls.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:pub_semver/pub_semver.dart';

class _FakeUpdateService extends UpdateService {
  _FakeUpdateService({
    required this.update,
    required this.onDownload,
    required this.onLaunch,
  });

  final UpdateInfo? update;
  final Future<File> Function() onDownload;
  final Future<void> Function(File installer) onLaunch;

  @override
  Future<UpdateInfo?> checkForUpdate(String currentVersionText) async => update;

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
    expect(controller.message, contains('安装程序已启动'));
  });
}
