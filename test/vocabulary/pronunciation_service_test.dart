import 'dart:io';

import 'package:bilisub_studio/vocabulary/services/pronunciation_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('bilisub_studio/pronunciation_test');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          return true;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('speaks multiple words sequentially via native channel on Windows',
      () async {
    if (!Platform.isWindows) return;
    final service = SystemPronunciationService(
      forceDisabled: false,
      channel: channel,
      allowProcessFallback: false,
    );

    await service.speak('abandon');
    await service.speak('ability');
    await service.speak('  abstract  ');
    await service.speak('   ');
    await service.stop();

    expect(calls.map((c) => '${c.method}:${c.arguments}').toList(), [
      'speak:abandon',
      'speak:ability',
      'speak:abstract',
      'stop:null',
    ]);

    service.dispose();
    final afterDisposeCount = calls.length;
    await service.speak('academic');
    expect(calls.length, afterDisposeCount);
  });

  test('caches MissingPluginException without throwing when fallback disabled',
      () async {
    if (!Platform.isWindows) return;
    var attempts = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          attempts++;
          throw MissingPluginException('not registered');
        });

    final service = SystemPronunciationService(
      forceDisabled: false,
      channel: channel,
      allowProcessFallback: false,
    );

    await service.speak('abandon');
    await service.speak('ability');
    await service.stop();

    // 首次 MissingPluginException 后即标记通道不可用，不再反复抛异常。
    expect(attempts, 1);
    service.dispose();
  });

  test('disabled service stays silent without invoking channel', () async {
    final service = SystemPronunciationService(
      forceDisabled: true,
      channel: channel,
    );
    await service.speak('abandon');
    await service.stop();
    service.dispose();
    expect(calls, isEmpty);
  });
}
