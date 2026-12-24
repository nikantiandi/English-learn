import 'package:english_learn_mobile/models/models.dart';
import 'package:english_learn_mobile/services/listening_audio_handler.dart';
import 'package:english_learn_mobile/services/mobile_tts_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const ttsChannel = MethodChannel('com.englishlearn.mobile/tts');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ttsChannel, null);
  });

  group('MobileTtsService', () {
    test('skips empty text and passes rate, locale, and onBeforeSpeak for valid speech', () async {
      final calls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ttsChannel, (call) async {
        calls.add(call);
        return true;
      });

      final tts = MobileTtsService();
      var beforeSpeakCount = 0;
      tts.onBeforeSpeak = () async {
        beforeSpeakCount++;
      };

      // Blank text should no-op
      expect(await tts.speak('   '), isNull);
      expect(beforeSpeakCount, 0);
      expect(calls, isEmpty);

      // US English speak
      final id1 = await tts.speak('Hello world', rate: 1.15, uk: false);
      expect(id1, isNotNull);
      expect(beforeSpeakCount, 1);
      expect(calls.length, 1);
      expect(calls.first.method, 'speak');
      final args1 = Map<String, dynamic>.from(calls.first.arguments as Map);
      expect(args1['text'], 'Hello world');
      expect(args1['rate'], 1.15);
      expect(args1['locale'], 'en-US');
      expect(args1['utteranceId'], id1);

      // UK English speakWord uses 0.92 rate
      await tts.speakWord('schedule', uk: true);
      expect(calls.length, 2);
      final args2 = Map<String, dynamic>.from(calls.last.arguments as Map);
      expect(args2['text'], 'schedule');
      expect(args2['rate'], 0.92);
      expect(args2['locale'], 'en-GB');

      // Stop forwards to native channel
      await tts.stop();
      expect(calls.last.method, 'stop');
    });

    test('returns null cleanly when native channel returns false or throws', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ttsChannel, (call) async => false);

      final tts = MobileTtsService();
      expect(await tts.speak('Should fail gracefully'), isNull);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ttsChannel, (call) async {
        throw PlatformException(code: 'TTS_UNAVAILABLE', message: 'Missing data');
      });
      expect(await tts.speak('Should catch exception'), isNull);
    });

    test('dispatches onDone and structured/legacy onError callbacks from native side', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ttsChannel, (call) async => true);

      final tts = MobileTtsService();
      String? doneId;
      final errors = <(String, String?)>[];
      tts.onDone = (id) => doneId = id;
      tts.onError = (id, reason) => errors.add((id, reason));

      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      const codec = StandardMethodCodec();

      // Native onDone
      await messenger.handlePlatformMessage(
        ttsChannel.name,
        codec.encodeMethodCall(const MethodCall('onDone', 'el_tts_1')),
        (_) {},
      );
      expect(doneId, 'el_tts_1');

      // Native structured Map onError
      await messenger.handlePlatformMessage(
        ttsChannel.name,
        codec.encodeMethodCall(
          const MethodCall('onError', {
            'utteranceId': 'el_tts_2',
            'reason': '未安装英语离线语音包',
          }),
        ),
        (_) {},
      );
      // Native legacy String onError
      await messenger.handlePlatformMessage(
        ttsChannel.name,
        codec.encodeMethodCall(const MethodCall('onError', 'el_tts_3')),
        (_) {},
      );

      expect(errors.length, 2);
      expect(errors[0], ('el_tts_2', '未安装英语离线语音包'));
      expect(errors[1], ('el_tts_3', null));
    });
  });

  group('ListeningAudioHandler subtitle & edge cases', () {
    const subs = [
      MobileSubtitleItem(index: 1, start: 1.0, end: 4.5, text: 'First', zh: '一'),
      MobileSubtitleItem(index: 2, start: 5.0, end: 9.0, text: 'Second', zh: '二'),
      MobileSubtitleItem(index: 3, start: 10.0, end: 14.0, text: 'Third', zh: '三'),
    ];

    test('resolveActiveSubtitleIndex handles empty, pre-start, gaps, boundaries, and post-end', () {
      expect(resolveActiveSubtitleIndex(const [], 3.0), 0);
      expect(resolveActiveSubtitleIndex(subs, -1.0), 0);
      expect(resolveActiveSubtitleIndex(subs, 0.4), 0);
      expect(resolveActiveSubtitleIndex(subs, 1.0), 0);
      // Gap between sentence 0 (ends 4.5) and sentence 1 (starts 5.0) stays on 0
      expect(resolveActiveSubtitleIndex(subs, 4.5), 0);
      expect(resolveActiveSubtitleIndex(subs, 4.75), 0);
      expect(resolveActiveSubtitleIndex(subs, 5.0), 1);
      // Gap between sentence 1 and 2 stays on 1
      expect(resolveActiveSubtitleIndex(subs, 9.6), 1);
      expect(resolveActiveSubtitleIndex(subs, 10.0), 2);
      // Past final subtitle end clamps to last subtitle
      expect(resolveActiveSubtitleIndex(subs, 99.0), 2);
    });

    test('shouldRewindForSingleLoop handles empty, invalid index, and exact boundary', () {
      expect(
        shouldRewindForSingleLoop(const [], activeIndex: 0, currentSeconds: 2.0),
        isFalse,
      );
      expect(
        shouldRewindForSingleLoop(subs, activeIndex: -1, currentSeconds: 5.0),
        isFalse,
      );
      expect(
        shouldRewindForSingleLoop(subs, activeIndex: 9, currentSeconds: 5.0),
        isFalse,
      );
      expect(
        shouldRewindForSingleLoop(subs, activeIndex: 0, currentSeconds: 4.49),
        isFalse,
      );
      expect(
        shouldRewindForSingleLoop(subs, activeIndex: 0, currentSeconds: 4.5),
        isTrue,
      );
      expect(
        shouldRewindForSingleLoop(subs, activeIndex: 1, currentSeconds: 9.2),
        isTrue,
      );
    });

    test('isEffectivelyPlaying and shouldRestartOnPlay handle ProcessingState.completed', () {
      expect(
        isEffectivelyPlaying(PlayerState(true, ProcessingState.ready)),
        isTrue,
      );
      expect(
        isEffectivelyPlaying(PlayerState(true, ProcessingState.completed)),
        isFalse,
      );
      expect(
        isEffectivelyPlaying(PlayerState(false, ProcessingState.ready)),
        isFalse,
      );

      expect(
        shouldRestartOnPlay(
          processingState: ProcessingState.completed,
          position: const Duration(seconds: 14),
          duration: const Duration(seconds: 14),
        ),
        isTrue,
      );
      expect(
        shouldRestartOnPlay(
          processingState: ProcessingState.ready,
          position: const Duration(seconds: 14),
          duration: const Duration(seconds: 14),
        ),
        isTrue,
      );
      expect(
        shouldRestartOnPlay(
          processingState: ProcessingState.ready,
          position: const Duration(seconds: 5),
          duration: const Duration(seconds: 14),
        ),
        isFalse,
      );
    });

    test('shouldStopForSleepAtEndOnSingleLoop stops loop at final sentence when sleep-at-end is set', () {
      expect(
        shouldStopForSleepAtEndOnSingleLoop(
          subs,
          activeIndex: 2,
          currentSeconds: 14.05,
          singleSentenceLoop: true,
          sleepAtEpisodeEnd: true,
        ),
        isTrue,
      );
      expect(
        shouldStopForSleepAtEndOnSingleLoop(
          subs,
          activeIndex: 2,
          currentSeconds: 13.5,
          singleSentenceLoop: true,
          sleepAtEpisodeEnd: true,
        ),
        isFalse,
      );
      expect(
        shouldStopForSleepAtEndOnSingleLoop(
          subs,
          activeIndex: 2,
          currentSeconds: 14.05,
          singleSentenceLoop: true,
          sleepAtEpisodeEnd: false,
        ),
        isFalse,
      );
      expect(
        shouldStopForSleepAtEndOnSingleLoop(
          subs,
          activeIndex: 0,
          currentSeconds: 4.6,
          singleSentenceLoop: true,
          sleepAtEpisodeEnd: true,
        ),
        isFalse,
      );
    });

    test('starred-only playback skips unstarred sentences and pauses after last starred sentence', () {
      const fiveSubs = [
        MobileSubtitleItem(index: 1, start: 0.0, end: 4.0, text: 'S0'),
        MobileSubtitleItem(index: 2, start: 4.5, end: 8.0, text: 'S1'),
        MobileSubtitleItem(index: 3, start: 8.5, end: 12.0, text: 'S2'),
        MobileSubtitleItem(index: 4, start: 12.5, end: 16.0, text: 'S3'),
        MobileSubtitleItem(index: 5, start: 16.5, end: 20.0, text: 'S4'),
      ];
      const stars = {0, 3};

      expect(findNextStarredIndex(stars, 0), 3);
      expect(findNextStarredIndex(stars, 3), isNull);
      expect(findPreviousStarredIndex(stars, 3), 0);
      expect(findPreviousStarredIndex(stars, 0), isNull);

      // Inside starred sentence 0 -> keep playing
      final mid0 = resolveStarredPlaybackStep(
        fiveSubs,
        activeIndex: 0,
        currentSeconds: 2.0,
        starredIndices: stars,
        onlyStarredPlayback: true,
      );
      expect(mid0.action, StarredBoundaryAction.none);

      // End of starred sentence 0 -> jump over 1 & 2 straight to 3
      final end0 = resolveStarredPlaybackStep(
        fiveSubs,
        activeIndex: 0,
        currentSeconds: 4.05,
        starredIndices: stars,
        onlyStarredPlayback: true,
      );
      expect(end0.action, StarredBoundaryAction.jumpToNextStarred);
      expect(end0.targetIndex, 3);

      // End of last starred sentence 3 -> pause instead of playing unstarred 4
      final end3 = resolveStarredPlaybackStep(
        fiveSubs,
        activeIndex: 3,
        currentSeconds: 16.05,
        starredIndices: stars,
        onlyStarredPlayback: true,
      );
      expect(end3.action, StarredBoundaryAction.pauseAtEnd);

      // Adjacent starred sentences {0, 1} flow smoothly without forced seek
      final adj = resolveStarredPlaybackStep(
        fiveSubs,
        activeIndex: 0,
        currentSeconds: 4.05,
        starredIndices: const {0, 1},
        onlyStarredPlayback: true,
      );
      expect(adj.action, StarredBoundaryAction.none);

      // Disabled -> always none
      final off = resolveStarredPlaybackStep(
        fiveSubs,
        activeIndex: 0,
        currentSeconds: 4.05,
        starredIndices: stars,
        onlyStarredPlayback: false,
      );
      expect(off.action, StarredBoundaryAction.none);
    });

    test('shouldPauseAfterSentence triggers at active sentence end only when shadowing mode is enabled', () {
      expect(
        shouldPauseAfterSentence(
          subs,
          activeIndex: 0,
          currentSeconds: 4.45,
          pauseAfterEachSentence: true,
        ),
        isFalse,
      );
      expect(
        shouldPauseAfterSentence(
          subs,
          activeIndex: 0,
          currentSeconds: 4.5,
          pauseAfterEachSentence: true,
        ),
        isTrue,
      );
      expect(
        shouldPauseAfterSentence(
          subs,
          activeIndex: 0,
          currentSeconds: 4.6,
          pauseAfterEachSentence: false,
        ),
        isFalse,
      );
    });

    test('shouldRewindForAbLoop rewinds when passing point B end and ignores incomplete ranges', () {
      expect(
        shouldRewindForAbLoop(
          subs,
          startIndex: 0,
          endIndex: null,
          currentSeconds: 12.0,
        ),
        isFalse,
      );
      expect(
        shouldRewindForAbLoop(
          subs,
          startIndex: 0,
          endIndex: 1,
          currentSeconds: 8.9,
        ),
        isFalse,
      );
      expect(
        shouldRewindForAbLoop(
          subs,
          startIndex: 0,
          endIndex: 1,
          currentSeconds: 9.0,
        ),
        isTrue,
      );
    });
  });
}
