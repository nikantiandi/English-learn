// ignore_for_file: prefer_initializing_formals

import '../application/reading_tts_controller.dart';
import '../../vocabulary/services/pronunciation_service.dart';

/// 协调查词、选区和全文朗读，避免它们同时占用系统发音通道。
class ReadingSpeechCoordinator {
  ReadingSpeechCoordinator({
    required PronunciationService pronunciationService,
    required ReadingTtsController ttsController,
  }) : _pronunciationService = pronunciationService,
       _ttsController = ttsController;

  final PronunciationService _pronunciationService;
  final ReadingTtsController _ttsController;

  Future<void> speakShort(String text) async {
    if (text.trim().isEmpty) return;
    if (_ttsController.isPlaying) {
      await _ttsController.pause();
    }
    await _pronunciationService.speak(text);
  }

  Future<void> playFrom(int paragraphIndex, int sentenceIndex) async {
    await _pronunciationService.stop();
    await _ttsController.playFrom(paragraphIndex, sentenceIndex);
  }
}
