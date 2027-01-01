import 'package:bilisub_studio/services/desktop_tray_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('DesktopTrayService policy helpers', () {
    test('shouldMinimizeToTrayOnClose requires setting, active task, and tray support', () {
      expect(
        shouldMinimizeToTrayOnClose(
          settingEnabled: true,
          hasRunningTask: true,
          isTraySupported: true,
        ),
        isTrue,
      );
      expect(
        shouldMinimizeToTrayOnClose(
          settingEnabled: false,
          hasRunningTask: true,
          isTraySupported: true,
        ),
        isFalse,
      );
      expect(
        shouldMinimizeToTrayOnClose(
          settingEnabled: true,
          hasRunningTask: false,
          isTraySupported: true,
        ),
        isFalse,
      );
      expect(
        shouldMinimizeToTrayOnClose(
          settingEnabled: true,
          hasRunningTask: true,
          isTraySupported: false,
        ),
        isFalse,
      );
    });

    test('shouldSendTaskNotification triggers when hidden, minimized, or unfocused', () {
      expect(
        shouldSendTaskNotification(
          isWindowVisible: true,
          isWindowMinimized: false,
          isWindowFocused: true,
        ),
        isFalse,
      );
      expect(
        shouldSendTaskNotification(
          isWindowVisible: false,
          isWindowMinimized: false,
          isWindowFocused: false,
        ),
        isTrue,
      );
      expect(
        shouldSendTaskNotification(
          isWindowVisible: true,
          isWindowMinimized: true,
          isWindowFocused: false,
        ),
        isTrue,
      );
      expect(
        shouldSendTaskNotification(
          isWindowVisible: true,
          isWindowMinimized: false,
          isWindowFocused: false,
        ),
        isTrue,
      );
    });
  });

  group('DesktopTrayService method channel', () {
    const channel = MethodChannel('test/desktop_tray');
    final recorded = <MethodCall>[];

    setUp(() {
      recorded.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            recorded.add(call);
            return true;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('sends showIcon, showNotification, and hideIcon calls', () async {
      final service = DesktopTrayService(
        channel: channel,
        supportedOverride: true,
      );
      addTearDown(service.dispose);

      expect(await service.showIcon(tooltip: '后台运行中'), isTrue);
      expect(
        await service.showNotification(
          title: '精听任务已完成',
          body: '点击查看剧集',
          isError: false,
        ),
        isTrue,
      );
      expect(await service.hideIcon(), isTrue);
      expect(await service.releaseSingleInstanceMutex(), isTrue);
      expect(await service.reacquireSingleInstanceMutex(), isTrue);

      expect(recorded.map((c) => c.method).toList(), [
        'showIcon',
        'showNotification',
        'hideIcon',
        'releaseSingleInstanceMutex',
        'reacquireSingleInstanceMutex',
      ]);
      expect(recorded[0].arguments, {'tooltip': '后台运行中'});
      expect(recorded[1].arguments, {
        'title': '精听任务已完成',
        'body': '点击查看剧集',
        'isError': false,
      });
    });

    test('broadcasts restore, notification click, and exit events from native', () async {
      final service = DesktopTrayService(
        channel: channel,
        supportedOverride: true,
      );
      addTearDown(service.dispose);

      final events = <String>[];
      final s1 = service.onRestoreRequested.listen((_) => events.add('restore'));
      final s2 = service.onNotificationClicked.listen(
        (_) => events.add('click'),
      );
      final s3 = service.onExitRequested.listen((_) => events.add('exit'));
      addTearDown(() async {
        await s1.cancel();
        await s2.cancel();
        await s3.cancel();
      });

      final codec = const StandardMethodCodec();
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      for (final method in [
        'onRestoreRequested',
        'onNotificationClicked',
        'onExitRequested',
      ]) {
        await messenger.handlePlatformMessage(
          channel.name,
          codec.encodeMethodCall(MethodCall(method)),
          (_) {},
        );
      }
      await pumpEventQueue();

      expect(events, ['restore', 'click', 'exit']);
    });
  });
}
