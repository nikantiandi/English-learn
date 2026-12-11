import 'dart:async';

import 'package:bilisub_studio/reading/application/reading_tts_controller.dart';
import 'package:bilisub_studio/reading/services/reading_tts_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeReadingTtsService implements ReadingTtsService {
  final List<({String text, double rate})> calls = [];
  final List<Completer<ReadingTtsPlaybackResult>> _pending = [];
  int stopCalls = 0;
  bool disposed = false;

  @override
  Future<ReadingTtsPlaybackResult> speak(String text, {required double rate}) {
    calls.add((text: text, rate: rate));
    final completer = Completer<ReadingTtsPlaybackResult>();
    _pending.add(completer);
    return completer.future;
  }

  void completeLast([
    ReadingTtsPlaybackResult result = ReadingTtsPlaybackResult.completed,
  ]) {
    final completer = _pending.removeLast();
    if (!completer.isCompleted) completer.complete(result);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    for (final completer in _pending) {
      if (!completer.isCompleted) {
        completer.complete(ReadingTtsPlaybackResult.stopped);
      }
    }
    _pending.clear();
  }

  @override
  void dispose() {
    disposed = true;
    unawaited(stop());
  }
}

Future<void> _flushMicrotasks() => Future<void>.delayed(Duration.zero);

void main() {
  late _FakeReadingTtsService service;
  late ReadingTtsController controller;

  setUp(() {
    service = _FakeReadingTtsService();
    controller = ReadingTtsController(
      paragraphs: const ['First sentence. Second sentence.', 'Third sentence.'],
      service: service,
    );
  });

  tearDown(() => controller.dispose());

  test('playFrom 按句串行播放并更新当前句状态', () async {
    await controller.playFrom(0, 0);

    expect(controller.isPlaying, isTrue);
    expect(controller.isPaused, isFalse);
    expect(controller.currentParagraphIndex, 0);
    expect(controller.currentSentenceIndex, 0);
    expect(controller.currentSentenceText, 'First sentence.');
    expect(service.calls, hasLength(1));
    expect(service.calls.single.text, 'First sentence.');
    expect(service.calls.single.rate, 1.0);

    service.completeLast();
    await _flushMicrotasks();

    expect(controller.currentSentenceIndex, 1);
    expect(controller.currentSentenceText, 'Second sentence.');
    expect(service.calls, hasLength(2));
    expect(service.calls.last.text, 'Second sentence.');
  });

  test('pause 立即中断当前句，resume 从当前句重播', () async {
    await controller.playFrom(0, 0);
    await controller.pause();

    expect(controller.isPlaying, isFalse);
    expect(controller.isPaused, isTrue);
    expect(controller.hasActiveSession, isTrue);
    expect(service.stopCalls, greaterThanOrEqualTo(1));

    await controller.resume();

    expect(controller.isPlaying, isTrue);
    expect(controller.isPaused, isFalse);
    expect(controller.currentSentenceText, 'First sentence.');
    expect(service.calls, hasLength(2));
    expect(service.calls.last.text, 'First sentence.');
  });

  test('stop 立即停止并结束朗读会话', () async {
    await controller.playFrom(0, 0);
    await controller.stop();

    expect(controller.isPlaying, isFalse);
    expect(controller.isPaused, isFalse);
    expect(controller.hasActiveSession, isFalse);
    expect(service.stopCalls, greaterThanOrEqualTo(1));
  });

  test('上一句和下一句跨段落导航并继续播放', () async {
    await controller.playFrom(0, 0);

    await controller.nextSentence();
    expect(controller.currentParagraphIndex, 0);
    expect(controller.currentSentenceIndex, 1);
    expect(service.calls, hasLength(2));
    expect(service.calls.last.text, 'Second sentence.');

    await controller.nextSentence();
    expect(controller.currentParagraphIndex, 1);
    expect(controller.currentSentenceIndex, 0);
    expect(service.calls.last.text, 'Third sentence.');

    await controller.previousSentence();
    expect(controller.currentParagraphIndex, 0);
    expect(controller.currentSentenceIndex, 1);
    expect(service.calls.last.text, 'Second sentence.');
  });

  test('播放中切换语速会以新语速重播当前句', () async {
    await controller.playFrom(0, 0);
    await controller.setRate(1.25);

    expect(controller.rate, 1.25);
    expect(service.calls, hasLength(2));
    expect(service.calls.last.text, 'First sentence.');
    expect(service.calls.last.rate, 1.25);
  });

  test('最后一句播放完成后自动停止', () async {
    await controller.playFrom(1, 0);
    service.completeLast();
    await _flushMicrotasks();

    expect(controller.currentSentenceText, 'Third sentence.');
    expect(controller.hasActiveSession, isFalse);
    expect(controller.isPlaying, isFalse);
  });

  test('语速归一化选择最接近的支持倍速', () {
    expect(normalizeReadingTtsRate(1.3), 1.25);
    expect(normalizeReadingTtsRate(0.8), 0.75);
    expect(normalizeReadingTtsRate(1.0), 1.0);
  });

  test('朗读文本清理 Markdown 标记', () async {
    final markdownController = ReadingTtsController(
      paragraphs: const ['# Heading\n\n- First **bold** item with `code`.'],
      service: service,
    );
    addTearDown(markdownController.dispose);

    await markdownController.playFrom(0, 0);

    expect(
      markdownController.currentSentenceText,
      'Heading First bold item with code.',
    );
    expect(service.calls.single.text, 'Heading First bold item with code.');
  });

  test('首句点击上一句保持朗读会话并重播，首段无朗读文本时自动跳到下一可朗读段', () async {
    await controller.playFrom(0, 0);
    await controller.previousSentence();
    expect(controller.hasActiveSession, isTrue);
    expect(controller.isPlaying, isTrue);
    expect(controller.currentParagraphIndex, 0);
    expect(controller.currentSentenceIndex, 0);
    expect(service.calls, hasLength(2));

    final skippingController = ReadingTtsController(
      paragraphs: const ['** **', 'Actual spoken sentence.'],
      service: service,
    );
    addTearDown(skippingController.dispose);

    await skippingController.playFrom(0, 0);
    expect(skippingController.isPlaying, isTrue);
    expect(skippingController.currentParagraphIndex, 1);
    expect(skippingController.currentSentenceText, 'Actual spoken sentence.');
  });
}
