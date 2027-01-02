// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../services/pronunciation_service.dart';
import '../domain/text_utils.dart';
import '../services/reading_tts_service.dart';

/// 管理文章逐句朗读队列、播放状态与当前句导航。
class ReadingTtsController extends ChangeNotifier {
  ReadingTtsController({
    required List<String> paragraphs,
    required ReadingTtsService service,
    double initialRate = 1.0,
  }) : _paragraphs = List<String>.unmodifiable(paragraphs),
       _service = service,
       _rate = normalizeReadingTtsRate(initialRate),
       _sentences = _buildSentences(paragraphs);

  List<String> _paragraphs;
  final ReadingTtsService _service;
  List<List<String>> _sentences;

  bool _isPlaying = false;
  bool _isPaused = false;
  double _rate;
  PronunciationAccent _accent = PronunciationAccentPreference.current;
  int _currentParagraphIndex = 0;
  int _currentSentenceIndex = 0;
  int _generation = 0;
  bool _disposed = false;

  bool get isPlaying => _isPlaying;
  bool get isPaused => _isPaused;
  bool get hasActiveSession => _isPlaying || _isPaused;
  double get rate => _rate;
  PronunciationAccent get accent => _accent;
  int get currentParagraphIndex => _currentParagraphIndex;
  int get currentSentenceIndex => _currentSentenceIndex;
  int get paragraphCount => _paragraphs.length;
  int get sentenceCount => _sentences.fold(0, (sum, item) => sum + item.length);

  String? get currentSentenceText {
    if (_currentParagraphIndex < 0 ||
        _currentParagraphIndex >= _sentences.length) {
      return null;
    }
    final sentences = _sentences[_currentParagraphIndex];
    if (_currentSentenceIndex < 0 ||
        _currentSentenceIndex >= sentences.length) {
      return null;
    }
    return sentences[_currentSentenceIndex];
  }

  int get currentParagraphSentenceCount =>
      _currentParagraphIndex >= 0 && _currentParagraphIndex < _sentences.length
      ? _sentences[_currentParagraphIndex].length
      : 0;

  Future<void> updateParagraphs(List<String> paragraphs) async {
    await stop();
    if (_disposed) return;
    _paragraphs = List<String>.unmodifiable(paragraphs);
    _sentences = _buildSentences(paragraphs);
    _currentParagraphIndex = 0;
    _currentSentenceIndex = 0;
    _notify();
  }

  Future<void> playFrom(int paragraphIndex, int sentenceIndex) async {
    await stop();
    if (_disposed ||
        paragraphIndex < 0 ||
        paragraphIndex >= _sentences.length ||
        sentenceIndex < 0) {
      return;
    }
    var targetParagraph = paragraphIndex;
    var targetSentence = sentenceIndex;
    if (targetSentence >= _sentences[targetParagraph].length) {
      if (sentenceIndex != 0) return;
      targetParagraph++;
      while (targetParagraph < _sentences.length &&
          _sentences[targetParagraph].isEmpty) {
        targetParagraph++;
      }
      if (targetParagraph >= _sentences.length) return;
      targetSentence = 0;
    }
    _currentParagraphIndex = targetParagraph;
    _currentSentenceIndex = targetSentence;
    _isPlaying = true;
    _isPaused = false;
    final generation = ++_generation;
    _notify();
    unawaited(_runQueue(generation));
  }

  Future<void> pause() async {
    if (!_isPlaying || _disposed) return;
    _generation++;
    _isPlaying = false;
    _isPaused = true;
    _notify();
    await _service.stop();
  }

  Future<void> resume() async {
    if (!_isPaused || _disposed) return;
    _isPlaying = true;
    _isPaused = false;
    final generation = ++_generation;
    _notify();
    unawaited(_runQueue(generation));
  }

  Future<void> stop() async {
    if (_disposed && !hasActiveSession) return;
    _generation++;
    final wasActive = hasActiveSession;
    _isPlaying = false;
    _isPaused = false;
    if (wasActive) _notify();
    await _service.stop();
  }

  Future<void> nextSentence() => _moveBy(1);

  Future<void> previousSentence() => _moveBy(-1);

  Future<void> _moveBy(int delta) async {
    if (!hasActiveSession || _disposed) return;
    final wasPlaying = _isPlaying;
    final generation = ++_generation;
    await _service.stop();
    if (_disposed || generation != _generation) return;
    if (!_moveTo(delta)) {
      if (delta < 0) {
        _notify();
        if (wasPlaying) unawaited(_runQueue(generation));
        return;
      }
      _isPlaying = false;
      _isPaused = false;
      _notify();
      return;
    }
    _notify();
    if (wasPlaying) unawaited(_runQueue(generation));
  }

  bool _moveTo(int delta) {
    var paragraphIndex = _currentParagraphIndex;
    var sentenceIndex = _currentSentenceIndex + delta;
    while (paragraphIndex >= 0 && paragraphIndex < _sentences.length) {
      final sentences = _sentences[paragraphIndex];
      if (sentenceIndex >= sentences.length) {
        paragraphIndex++;
        sentenceIndex = 0;
        continue;
      }
      if (sentenceIndex < 0) {
        paragraphIndex--;
        if (paragraphIndex < 0) return false;
        sentenceIndex = _sentences[paragraphIndex].length - 1;
        continue;
      }
      _currentParagraphIndex = paragraphIndex;
      _currentSentenceIndex = sentenceIndex;
      return true;
    }
    return false;
  }

  Future<void> setRate(double rate) async {
    final normalized = normalizeReadingTtsRate(rate);
    if (normalized == _rate || _disposed) return;
    final wasPlaying = _isPlaying;
    _rate = normalized;
    final generation = ++_generation;
    if (wasPlaying) await _service.stop();
    if (_disposed || generation != _generation) return;
    _notify();
    if (wasPlaying) unawaited(_runQueue(generation));
  }

  Future<void> setAccent(PronunciationAccent accent) async {
    if (accent == _accent || _disposed) return;
    final wasPlaying = _isPlaying;
    _accent = accent;
    PronunciationAccentPreference.set(accent);
    final generation = ++_generation;
    if (wasPlaying) await _service.stop();
    if (_disposed || generation != _generation) return;
    _notify();
    if (wasPlaying) unawaited(_runQueue(generation));
  }

  Future<void> _runQueue(int generation) async {
    while (!_disposed && _isPlaying && generation == _generation) {
      final sentence = currentSentenceText;
      if (sentence == null) {
        await stop();
        return;
      }
      try {
        final result = await _service.speak(sentence, rate: _rate);
        if (_disposed || generation != _generation) return;
        if (result == ReadingTtsPlaybackResult.stopped) return;
        if (!_moveTo(1)) {
          await stop();
          return;
        }
        _notify();
      } catch (_) {
        if (!_disposed && generation == _generation) await stop();
        return;
      }
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _generation++;
    _isPlaying = false;
    _isPaused = false;
    unawaited(_service.stop());
    _service.dispose();
    super.dispose();
  }
}

List<List<String>> _buildSentences(List<String> paragraphs) =>
    List<List<String>>.unmodifiable([
      for (final paragraph in paragraphs)
        List<String>.unmodifiable(
          splitReadingSentences(paragraph)
              .map(_plainSpeechText)
              .where((sentence) => sentence.isNotEmpty),
        ),
    ]);

double normalizeReadingTtsRate(double rate) {
  if (readingTtsRates.contains(rate)) return rate;
  var nearest = readingTtsRates.first;
  for (final candidate in readingTtsRates) {
    if ((candidate - rate).abs() < (nearest - rate).abs()) {
      nearest = candidate;
    }
  }
  return nearest;
}

String _plainSpeechText(String value) {
  final lines = value
      .split('\n')
      .map(
        (line) => line
            .replaceAll(RegExp(r'^\s{0,3}#{1,4}\s+'), '')
            .replaceAll(RegExp(r'^\s*>\s?'), '')
            .replaceAll(RegExp(r'^\s*(?:[-*+]|\d+\.)\s+'), ''),
      )
      .join(' ');
  return lines
      .replaceAll('**', '')
      .replaceAll('`', '')
      .replaceAll('*', '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
