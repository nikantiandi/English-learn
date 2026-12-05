import 'dart:async';

import 'package:bilisub_studio/reading/application/reading_tts_controller.dart';
import 'package:bilisub_studio/reading/services/reading_speech_coordinator.dart';
import 'package:bilisub_studio/reading/services/reading_tts_service.dart';
import 'package:bilisub_studio/vocabulary/services/pronunciation_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePronunciationService implements PronunciationService {
  final List<String> events = [];

  @override
  Future<void> speak(String text) async {
    events.add('short:$text');
  }

  @override
  Future<void> stop() async {
    events.add('short:stop');
  }

  @override
  void dispose() {}
}

class _PendingTtsService implements ReadingTtsService {
  final List<String> events = [];
  Completer<ReadingTtsPlaybackResult>? _pending;

  @override
  Future<ReadingTtsPlaybackResult> speak(String text, {required double rate}) {
    events.add('tts:$text');
    final completer = Completer<ReadingTtsPlaybackResult>();
    _pending = completer;
    return completer.future;
  }

  @override
  Future<void> stop() async {
    events.add('tts:stop');
    final pending = _pending;
    _pending = null;
    if (pending != null && !pending.isCompleted) {
      pending.complete(ReadingTtsPlaybackResult.stopped);
    }
  }

  @override
  void dispose() {
    unawaited(stop());
  }
}

void main() {
  test('短朗读先暂停全文朗读且不会自动跳句', () async {
    final pronunciation = _FakePronunciationService();
    final ttsService = _PendingTtsService();
    final tts = ReadingTtsController(
      paragraphs: const ['First sentence. Second sentence.'],
      service: ttsService,
    );
    addTearDown(tts.dispose);
    final coordinator = ReadingSpeechCoordinator(
      pronunciationService: pronunciation,
      ttsController: tts,
    );

    await tts.playFrom(0, 0);
    await Future<void>.delayed(Duration.zero);
    expect(tts.isPlaying, isTrue);
    ttsService.events.clear();
    pronunciation.events.clear();

    await coordinator.speakShort('reader');

    expect(ttsService.events, ['tts:stop']);
    expect(pronunciation.events, ['short:reader']);
    expect(tts.isPlaying, isFalse);
    expect(tts.isPaused, isTrue);
    expect(tts.currentSentenceIndex, 0);
  });

  test('启动全文朗读前会停止短朗读', () async {
    final pronunciation = _FakePronunciationService();
    final ttsService = _PendingTtsService();
    final tts = ReadingTtsController(
      paragraphs: const ['First sentence.'],
      service: ttsService,
    );
    addTearDown(tts.dispose);
    final coordinator = ReadingSpeechCoordinator(
      pronunciationService: pronunciation,
      ttsController: tts,
    );

    await coordinator.speakShort('reader');
    pronunciation.events.clear();
    ttsService.events.clear();

    await coordinator.playFrom(0, 0);
    await Future<void>.delayed(Duration.zero);

    expect(pronunciation.events, ['short:stop']);
    expect(ttsService.events, ['tts:stop', 'tts:First sentence.']);
    expect(tts.isPlaying, isTrue);
  });
}
