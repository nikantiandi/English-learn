import 'dart:async';
import 'dart:io';

import 'package:bilisub_studio/services/pronunciation_audio_cache.dart';
import 'package:bilisub_studio/services/pronunciation_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _fakeMp3Bytes([int length = 1024]) {
  final bytes = Uint8List(length);
  bytes[0] = 0x49; // I
  bytes[1] = 0x44; // D
  bytes[2] = 0x33; // 3
  return bytes;
}

class _FakeFallbackPronunciation implements PronunciationService {
  final List<String> spoken = <String>[];
  int stopCount = 0;
  bool disposed = false;

  @override
  Future<void> speak(String text) async {
    spoken.add(text);
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  void dispose() {
    disposed = true;
  }
}

class _FakeAudioPlayer implements PronunciationAudioPlayer {
  final List<String> playedPaths = <String>[];
  int stopCount = 0;
  bool throwOnPlay = false;
  bool disposed = false;

  @override
  Future<void> playFile(String path) async {
    if (throwOnPlay) {
      throw StateError('audio decode failed');
    }
    playedPaths.add(path);
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  void dispose() {
    disposed = true;
  }
}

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

  group('CachedHumanPronunciationService & PronunciationAudioCache', () {
    setUp(() {
      PronunciationAccentPreference.set(PronunciationAccent.us);
      HumanPronunciationPreference.set(true);
    });

    tearDown(() {
      PronunciationAccentPreference.set(PronunciationAccent.us);
      HumanPronunciationPreference.set(true);
    });

    test('downloads once, reuses local cache by accent, and supports clear()',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('pron-cache-');
      addTearDown(() => tempDir.delete(recursive: true));

      final fetchedUris = <Uri>[];
      final cache = PronunciationAudioCache(
        cacheDir: tempDir.path,
        fetcher: (uri, timeout) async {
          fetchedUris.add(uri);
          return (bytes: _fakeMp3Bytes(), contentType: 'audio/mpeg');
        },
      );
      final player = _FakeAudioPlayer();
      final fallback = _FakeFallbackPronunciation();
      final service = CachedHumanPronunciationService(
        fallback: fallback,
        cache: cache,
        audioPlayer: player,
        forceDisabled: false,
      );
      addTearDown(service.dispose);

      // 首次播放美音：在线拉取并落盘
      await service.speak('Resilient');
      expect(fetchedUris, hasLength(1));
      expect(fetchedUris.first.queryParameters['audio'], 'resilient');
      expect(fetchedUris.first.queryParameters['type'], '2');
      expect(player.playedPaths, hasLength(1));
      expect(await File(player.playedPaths.first).exists(), isTrue);
      expect(fallback.spoken, isEmpty);

      // 再次播放同一词同一口音：直接命中本地缓存，不再请求网络
      await service.speak('  resilient ');
      expect(fetchedUris, hasLength(1));
      expect(player.playedPaths, hasLength(2));
      expect(player.playedPaths[1], player.playedPaths[0]);

      // 切换到英音：分开缓存（type=1）
      PronunciationAccentPreference.set(PronunciationAccent.uk);
      await service.speak('resilient');
      expect(fetchedUris, hasLength(2));
      expect(fetchedUris.last.queryParameters['type'], '1');
      expect(player.playedPaths, hasLength(3));
      expect(player.playedPaths[2], isNot(player.playedPaths[0]));

      final statsBefore = await cache.stats();
      expect(statsBefore.fileCount, 2);
      expect(statsBefore.totalBytes, 2048);

      final deleted = await cache.clear();
      expect(deleted, 2);
      final statsAfter = await cache.stats();
      expect(statsAfter.fileCount, 0);
    });

    test('falls back to system TTS for long sentences, disabled toggle, invalid HTML, or player errors',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('pron-fallback-');
      addTearDown(() => tempDir.delete(recursive: true));

      var fetchCount = 0;
      var returnHtml = false;
      final cache = PronunciationAudioCache(
        cacheDir: tempDir.path,
        fetcher: (uri, timeout) async {
          fetchCount++;
          if (returnHtml) {
            return (
              bytes: Uint8List.fromList('<html>404</html>'.codeUnits),
              contentType: 'text/html',
            );
          }
          return (bytes: _fakeMp3Bytes(), contentType: 'audio/mpeg');
        },
      );
      final player = _FakeAudioPlayer();
      final fallback = _FakeFallbackPronunciation();
      final service = CachedHumanPronunciationService(
        fallback: fallback,
        cache: cache,
        audioPlayer: player,
        forceDisabled: false,
      );
      addTearDown(service.dispose);

      // 超过 4 个词的长句直接走系统语音，不请求词典接口
      await service.speak('This is a relatively long English sentence.');
      expect(fetchCount, 0);
      expect(fallback.spoken, ['This is a relatively long English sentence.']);

      // 关闭真人发音开关时直接走系统语音
      HumanPronunciationPreference.set(false);
      await service.speak('apple');
      expect(fetchCount, 0);
      expect(fallback.spoken.last, 'apple');

      // 开启后若接口返回 HTML 错误页，拒绝缓存并回退系统语音，且进入负缓存冷却
      HumanPronunciationPreference.set(true);
      returnHtml = true;
      await service.speak('broken');
      expect(fetchCount, 1);
      expect(player.playedPaths, isEmpty);
      expect(fallback.spoken.last, 'broken');

      // 负缓存期内不重复请求网络，直接回退
      await service.speak('broken');
      expect(fetchCount, 1);
      expect(fallback.spoken.last, 'broken');

      // 播放器抛错时无缝回退系统语音
      returnHtml = false;
      player.throwOnPlay = true;
      await service.speak('banana');
      expect(fetchCount, 2);
      expect(fallback.spoken.last, 'banana');
    });

    test('newer speak() preempts stale in-flight download without double playback',
        () async {
      final tempDir = await Directory.systemTemp.createTemp('pron-epoch-');
      addTearDown(() => tempDir.delete(recursive: true));

      final firstGate = Completer<({Uint8List bytes, String? contentType})?>();
      final cache = PronunciationAudioCache(
        cacheDir: tempDir.path,
        fetcher: (uri, timeout) {
          if (uri.queryParameters['audio'] == 'first') {
            return firstGate.future;
          }
          return Future.value((
            bytes: _fakeMp3Bytes(),
            contentType: 'audio/mpeg',
          ));
        },
      );
      final player = _FakeAudioPlayer();
      final fallback = _FakeFallbackPronunciation();
      final service = CachedHumanPronunciationService(
        fallback: fallback,
        cache: cache,
        audioPlayer: player,
        forceDisabled: false,
      );
      addTearDown(service.dispose);

      final firstSpeak = service.speak('first');
      await service.speak('second');
      firstGate.complete((bytes: _fakeMp3Bytes(), contentType: 'audio/mpeg'));
      await firstSpeak;

      // 只应播放后点击的 second，但 first 的音频文件仍应写入缓存备用
      expect(player.playedPaths, hasLength(1));
      expect(player.playedPaths.single, contains('second'));
      expect(
        await File(
          cache.cacheFilePathFor('first', PronunciationAccent.us),
        ).exists(),
        isTrue,
      );
    });
  });
}
