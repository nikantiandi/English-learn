// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import '../data/reading_repository.dart';
import '../domain/models.dart';
import '../domain/reading_guide.dart';
import '../domain/text_utils.dart';
import '../services/reading_ai_service.dart';

/// 负责 AI 缓存、段落翻译并发队列与全文导读状态。
class ReadingAiCoordinator {
  ReadingAiCoordinator({
    required ReadingRepository repository,
    required ReadingAiService? service,
    required String? Function() activeArticleId,
    required void Function() notifyListeners,
  }) : _repository = repository,
       _service = service,
       _activeArticleId = activeArticleId,
       _notifyListeners = notifyListeners;

  final ReadingRepository _repository;
  final ReadingAiService? _service;
  final String? Function() _activeArticleId;
  final void Function() _notifyListeners;
  final Queue<_ParagraphTranslationTask> _pending = Queue();
  int _active = 0;
  int _generation = 0;
  bool _disposed = false;

  Map<int, String> translations = const {};
  Set<int> translationLoading = const {};
  Map<int, String> translationErrors = const {};
  ReadingArticleGuide? guide;
  bool guideLoading = false;
  String? guideError;
  Future<ReadingArticleGuide>? _inFlightGuide;
  String? _inFlightGuideKey;

  Future<String> translateText(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) throw ArgumentError('没有可翻译的内容');
    final cached = await _repository.getCachedAi('translate', trimmed);
    if (cached != null) return cached;
    final service = _service;
    if (service == null) {
      throw StateError('请先在「设置 → 基础设置」配置 AI 模型');
    }
    final result = await service.translate(trimmed);
    await _repository.cacheAi('translate', trimmed, result);
    return result;
  }

  Future<String> analyzeSentence(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) throw ArgumentError('没有可分析的句子');
    final cached = await _repository.getCachedAi('analyze', trimmed);
    if (cached != null) return cached;
    final service = _service;
    if (service == null) {
      throw StateError('请先在「设置 → 基础设置」配置 AI 模型');
    }
    final result = await service.analyzeSentence(trimmed);
    await _repository.cacheAi('analyze', trimmed, result);
    return result;
  }

  Future<String?> getCachedTranslation(String text) =>
      _repository.getCachedAi('translate', text.trim());

  Future<String?> getCachedSentenceAnalysis(String text) =>
      _repository.getCachedAi('analyze', text.trim());

  Future<Map<String, String>> getCachedTranslationsBatch(
    Iterable<String> texts,
  ) => _repository.getCachedAiBatch(
    'translate',
    texts.map((item) => item.trim()).where((item) => item.isNotEmpty),
  );

  Future<Map<String, String>> getCachedSentenceAnalysesBatch(
    Iterable<String> texts,
  ) => _repository.getCachedAiBatch(
    'analyze',
    texts.map((item) => item.trim()).where((item) => item.isNotEmpty),
  );

  Future<void> loadCachedArticleTranslations(ReadingArticle article) async {
    final paragraphs = splitReadingParagraphs(article.content);
    final cachedByText = await _repository.getCachedAiBatch(
      'translate',
      paragraphs,
    );
    final cached = <int, String>{
      for (var i = 0; i < paragraphs.length; i++)
        i: ?cachedByText[paragraphs[i]],
    };
    if (!_isCurrentArticle(article.id)) return;
    translations = Map.unmodifiable(cached);
    translationErrors = const {};
    _notifyListeners();
  }

  Future<void> translateParagraph(
    int index,
    String text, {
    bool auto = false,
  }) async {
    final articleId = _activeArticleId();
    if (articleId == null || translationLoading.contains(index)) return;
    if (translations.containsKey(index)) return;
    if (auto) {
      final alreadyQueued = _pending.any(
        (task) =>
            task.articleId == articleId &&
            task.index == index &&
            task.generation == _generation,
      );
      if (alreadyQueued) return;
      _pending.add(
        _ParagraphTranslationTask(
          articleId: articleId,
          index: index,
          text: text,
          generation: _generation,
        ),
      );
      _drain();
      return;
    }
    await _execute(
      articleId: articleId,
      index: index,
      text: text,
      generation: _generation,
    );
  }

  void _drain() {
    while (!_disposed && _active < 2 && _pending.isNotEmpty) {
      final task = _pending.removeFirst();
      if (task.generation != _generation ||
          _activeArticleId() != task.articleId) {
        continue;
      }
      _active++;
      unawaited(_runQueued(task));
    }
  }

  Future<void> _runQueued(_ParagraphTranslationTask task) async {
    try {
      await _execute(
        articleId: task.articleId,
        index: task.index,
        text: task.text,
        generation: task.generation,
      );
    } finally {
      _active--;
      _drain();
    }
  }

  Future<void> _execute({
    required String articleId,
    required int index,
    required String text,
    required int generation,
  }) async {
    bool isCurrent() =>
        !_disposed &&
        generation == _generation &&
        _activeArticleId() == articleId;
    translationLoading = {...translationLoading, index};
    translationErrors = {...translationErrors}..remove(index);
    _notifyListeners();
    try {
      final result = await translateText(text);
      if (!isCurrent()) return;
      translations = {...translations, index: result};
    } catch (error) {
      if (!isCurrent()) return;
      translationErrors = {...translationErrors, index: '$error'};
    } finally {
      if (isCurrent()) {
        translationLoading = {...translationLoading}..remove(index);
        _notifyListeners();
      }
    }
  }

  void clearQueue() {
    _generation++;
    _pending.clear();
    translationLoading = const {};
  }

  void resetForArticle() {
    clearQueue();
    translations = const {};
    translationErrors = const {};
    guide = null;
    guideLoading = false;
    guideError = null;
  }

  Future<String> explainWordInContext({
    required String word,
    required String sentence,
  }) async {
    final normalizedWord = normalizeReadingLemma(word);
    final trimmedSentence = sentence.trim();
    if (normalizedWord.isEmpty || trimmedSentence.isEmpty) {
      throw ArgumentError('缺少单词或所在句子');
    }
    final cacheKey = '$normalizedWord|$trimmedSentence';
    final cached = await _repository.getCachedAi('context', cacheKey);
    if (cached != null) return cached;
    final service = _service;
    if (service == null) {
      throw StateError('请先在「设置 → 基础设置」配置 AI 模型');
    }
    final result = await service.explainWordInContext(
      word: normalizedWord,
      sentence: trimmedSentence,
    );
    await _repository.cacheAi('context', cacheKey, result);
    return result;
  }

  String _guideCacheKey(ReadingArticle article) =>
      '${article.id}|${article.updatedAt.toUtc().toIso8601String()}';

  Future<ReadingArticleGuide?> loadCachedArticleGuide(
    ReadingArticle article,
  ) async {
    final cached = await _repository.getCachedAi(
      'guide',
      _guideCacheKey(article),
    );
    if (cached == null) return null;
    try {
      final decoded = jsonDecode(cached);
      if (decoded is! Map<String, dynamic>) return null;
      return ReadingArticleGuide.fromJson(decoded);
    } on FormatException {
      return null;
    }
  }

  Future<void> loadCachedGuideIntoState(ReadingArticle article) async {
    final cached = await loadCachedArticleGuide(article);
    if (!_isCurrentArticle(article.id) || cached == null) return;
    guide = cached;
    guideError = null;
    _notifyListeners();
  }

  Future<ReadingArticleGuide> generateArticleGuide(
    ReadingArticle article,
  ) async {
    if (_activeArticleId() == article.id && guide != null) return guide!;
    final cacheKey = _guideCacheKey(article);
    final existingInFlight = _inFlightGuide;
    if (existingInFlight != null && _inFlightGuideKey == cacheKey) {
      return existingInFlight;
    }
    final cached = await loadCachedArticleGuide(article);
    if (cached != null) {
      if (_isCurrentArticle(article.id)) {
        guide = cached;
        guideError = null;
        _notifyListeners();
      }
      return cached;
    }
    final service = _service;
    if (service == null) {
      throw StateError('请先在「设置 → 基础设置」配置 AI 模型');
    }
    if (_isCurrentArticle(article.id)) {
      guideLoading = true;
      guideError = null;
      _notifyListeners();
    }
    final future = () async {
      try {
        final paragraphs = _trimParagraphsForGuide(
          splitReadingParagraphs(article.content),
        );
        final generated = await service.generateArticleGuide(
          title: article.title,
          paragraphs: paragraphs,
        );
        await _repository.cacheAi(
          'guide',
          cacheKey,
          jsonEncode(generated.toJson()),
        );
        if (_isCurrentArticle(article.id)) {
          guide = generated;
          guideLoading = false;
          _notifyListeners();
        }
        return generated;
      } catch (error) {
        if (_isCurrentArticle(article.id)) {
          guideError = '$error';
          guideLoading = false;
          _notifyListeners();
        }
        rethrow;
      } finally {
        if (_inFlightGuideKey == cacheKey) {
          _inFlightGuide = null;
          _inFlightGuideKey = null;
        }
      }
    }();
    _inFlightGuideKey = cacheKey;
    _inFlightGuide = future;
    return future;
  }

  static List<String> _trimParagraphsForGuide(List<String> paragraphs) {
    const maxParagraphs = 60;
    const maxChars = 18000;
    final selected = <String>[];
    var totalChars = 0;
    for (final paragraph in paragraphs) {
      if (selected.length >= maxParagraphs) break;
      if (totalChars + paragraph.length > maxChars && selected.isNotEmpty) {
        final remaining = maxChars - totalChars;
        if (remaining > 200) {
          selected.add('${paragraph.substring(0, remaining)}…');
        }
        break;
      }
      selected.add(paragraph);
      totalChars += paragraph.length;
    }
    return selected;
  }

  bool _isCurrentArticle(String articleId) =>
      !_disposed && _activeArticleId() == articleId;

  void dispose() {
    _disposed = true;
    clearQueue();
    _service?.dispose();
  }
}

class _ParagraphTranslationTask {
  const _ParagraphTranslationTask({
    required this.articleId,
    required this.index,
    required this.text,
    required this.generation,
  });

  final String articleId;
  final int index;
  final String text;
  final int generation;
}
