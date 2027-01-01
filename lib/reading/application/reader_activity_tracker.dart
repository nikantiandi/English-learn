// ignore_for_file: prefer_initializing_formals

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/models.dart';
import '../domain/reading_activity.dart';
import '../domain/text_utils.dart';
import 'reading_controller.dart';

/// 管理阅读进度防抖保存与活跃时长统计，避免主屏承载数据库写入细节。
class ReaderActivityTracker {
  ReaderActivityTracker({
    required ReadingController controller,
    required this.articleId,
    required List<String> paragraphs,
    required ReadingProgress? progress,
    required ValueNotifier<double> progressNotifier,
    DateTime Function()? clock,
  }) : _controller = controller,
       _paragraphs = List<String>.unmodifiable(paragraphs),
       _progressNotifier = progressNotifier,
       _clock = clock ?? DateTime.now,
       _progressPercent = progress?.percent ?? 0,
       _latestParagraphIndex = (progress?.paragraphIndex ?? 0).clamp(
         0,
         paragraphs.isEmpty ? 0 : paragraphs.length - 1,
       ),
       _maxParagraphIndex = (progress?.paragraphIndex ?? 0).clamp(
         0,
         paragraphs.isEmpty ? 0 : paragraphs.length - 1,
       ),
       _countedCompletion = progress?.completedAt != null,
       _lastSavedPercent = progress?.percent ?? -1,
       _lastSavedParagraph = progress?.paragraphIndex ?? -1 {
    _lastActivityTick = _clock();
    _prefixWordCounts = _buildPrefixWordCounts(_paragraphs);
    _countedWords = _cumulativeWordsUpTo(_maxParagraphIndex);
    _progressNotifier.value = _progressPercent;
  }

  final ReadingController _controller;
  final String articleId;
  final ValueNotifier<double> _progressNotifier;
  final DateTime Function() _clock;
  List<String> _paragraphs;
  late List<int> _prefixWordCounts;

  static List<int> _buildPrefixWordCounts(List<String> paragraphs) {
    if (paragraphs.isEmpty) return const <int>[];
    final result = List<int>.filled(paragraphs.length, 0);
    var running = 0;
    for (var i = 0; i < paragraphs.length; i++) {
      running += countEnglishWords(paragraphs[i]);
      result[i] = running;
    }
    return result;
  }

  int _cumulativeWordsUpTo(int paragraphIndex) {
    if (_prefixWordCounts.isEmpty) return 0;
    final clamped = paragraphIndex.clamp(0, _prefixWordCounts.length - 1);
    return _prefixWordCounts[clamped];
  }
  Timer? _saveTimer;
  Timer? _activityTimer;
  Future<void> _saveChain = Future<void>.value();
  Future<void> _activityChain = Future<void>.value();
  late DateTime _lastActivityTick;
  bool _appActive = true;
  bool _disposed = false;
  int _maxParagraphIndex = 0;
  int _countedWords = 0;
  bool _countedCompletion = false;
  double _progressPercent = 0;
  double _lastSavedPercent = -1;
  int _lastSavedParagraph = -1;
  int _latestParagraphIndex = 0;

  double get progressPercent => _progressPercent;
  int get latestParagraphIndex => _latestParagraphIndex;

  void start() {
    if (_disposed) return;
    _lastActivityTick = _clock();
    _activityTimer?.cancel();
    _activityTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => unawaited(_recordActivityTick().catchError((Object _) {})),
    );
  }

  void updatePosition(int paragraphIndex, double percent) {
    if (_disposed) return;
    _latestParagraphIndex = paragraphIndex;
    if (paragraphIndex > _maxParagraphIndex) {
      _maxParagraphIndex = paragraphIndex;
    }
    if (percent != _progressPercent) {
      _progressPercent = percent;
      _progressNotifier.value = percent;
    }
    _saveTimer?.cancel();
    _saveTimer = Timer(
      const Duration(milliseconds: 1200),
      () => unawaited(_commitProgress().catchError((Object _) {})),
    );
  }

  void updateParagraphs(List<String> paragraphs, ReadingProgress? progress) {
    _saveTimer?.cancel();
    _paragraphs = List<String>.unmodifiable(paragraphs);
    _prefixWordCounts = _buildPrefixWordCounts(_paragraphs);
    final lastIndex = paragraphs.isEmpty ? 0 : paragraphs.length - 1;
    _maxParagraphIndex = (progress?.paragraphIndex ?? 0).clamp(0, lastIndex);
    _latestParagraphIndex = _maxParagraphIndex;
    _countedWords = _cumulativeWordsUpTo(_maxParagraphIndex);
    _countedCompletion = progress?.completedAt != null;
    _progressPercent = progress?.percent ?? 0;
    _progressNotifier.value = _progressPercent;
    _lastSavedPercent = progress?.percent ?? -1;
    _lastSavedParagraph = progress?.paragraphIndex ?? -1;
  }

  void setAppActive(bool active) {
    if (_disposed || _appActive == active) return;
    if (active) {
      _appActive = true;
      _lastActivityTick = _clock();
    } else {
      // 先结算失焦前的活跃时长，再切为非活跃状态，避免每次切窗丢失阅读秒数。
      unawaited(
        _recordActivityTick(forceActive: true).catchError((Object _) {}),
      );
      _appActive = false;
    }
  }

  Future<void> _commitProgress({
    bool force = false,
    bool triggerCompletionCheck = true,
  }) {
    final operation = _saveChain.then(
      (_) => _commitProgressNow(
        force: force,
        triggerCompletionCheck: triggerCompletionCheck,
      ),
    );
    _saveChain = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> _commitProgressNow({
    bool force = false,
    bool triggerCompletionCheck = true,
  }) async {
    if (_paragraphs.isEmpty) return;
    final percent = _progressPercent;
    final paragraphIndex = _latestParagraphIndex.clamp(
      0,
      _paragraphs.length - 1,
    );
    if (!force &&
        (percent - _lastSavedPercent).abs() < 0.01 &&
        paragraphIndex == _lastSavedParagraph) {
      return;
    }
    await _controller.saveProgress(
      articleId: articleId,
      paragraphIndex: paragraphIndex,
      percent: percent,
    );
    _lastSavedPercent = percent;
    _lastSavedParagraph = paragraphIndex;
    if (triggerCompletionCheck &&
        !_disposed &&
        !_countedCompletion &&
        percent >= 0.95) {
      unawaited(_recordActivityTick().catchError((Object _) {}));
    }
  }

  Future<void> _recordActivityTick({
    bool allowDisposed = false,
    bool forceActive = false,
  }) {
    final operation = _activityChain.then(
      (_) => _recordActivityTickNow(
        allowDisposed: allowDisposed,
        forceActive: forceActive,
      ),
    );
    _activityChain = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> _recordActivityTickNow({
    bool allowDisposed = false,
    bool forceActive = false,
  }) async {
    if (_disposed && !allowDisposed) return;
    final now = _clock();
    final seconds = (_appActive || forceActive)
        ? now.difference(_lastActivityTick).inSeconds
        : 0;
    _lastActivityTick = now;
    final cumulativeWords = _cumulativeWordsUpTo(_maxParagraphIndex);
    final delta = calculateReadingActivityDelta(
      activeSeconds: seconds,
      cumulativeWords: cumulativeWords,
      countedWords: _countedWords,
      progress: _progressPercent,
      previouslyCompleted: _countedCompletion,
    );
    _countedWords += delta.wordsRead;
    if (delta.articlesCompleted > 0) {
      _countedCompletion = true;
      await _commitProgress(force: true, triggerCompletionCheck: false);
    }
    if (delta.activeSeconds <= 0 &&
        delta.wordsRead <= 0 &&
        delta.articlesCompleted <= 0) {
      return;
    }
    await _controller.recordReadingActivity(
      activeSeconds: delta.activeSeconds,
      wordsRead: delta.wordsRead,
      articlesCompleted: delta.articlesCompleted,
    );
  }

  Future<void> flush() async {
    try {
      await _commitProgress(triggerCompletionCheck: false);
    } catch (_) {
      // 页面销毁时数据库可能正在关闭，保留最后一次已完成的写入。
    }
    try {
      await _recordActivityTick(allowDisposed: true);
    } catch (_) {
      // 活动统计失败不应影响阅读器销毁。
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _saveTimer?.cancel();
    _activityTimer?.cancel();
  }
}
