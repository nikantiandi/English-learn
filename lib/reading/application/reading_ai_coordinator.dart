// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../practice/services/practice_ai_service.dart';
import '../data/reading_repository.dart';
import '../domain/article_organization.dart';
import '../domain/models.dart';
import '../domain/paragraph_study.dart';
import '../domain/reading_guide.dart';
import '../domain/text_utils.dart';
import '../services/reading_ai_service.dart';

/// 负责 AI 缓存、段落翻译并发队列、流式增量与全文导读状态。
class ReadingAiCoordinator {
  ReadingAiCoordinator({
    required ReadingRepository repository,
    required ReadingAiService? service,
    required String? Function() activeArticleId,
    ReadingArticle? Function()? activeArticle,
    required void Function() notifyListeners,
    void Function()? onAiCacheChanged,
  }) : _repository = repository,
       _service = service,
       _activeArticleId = activeArticleId,
       _activeArticle = activeArticle,
       _notifyListeners = notifyListeners,
       _onAiCacheChanged = onAiCacheChanged;

  final ReadingRepository _repository;
  final ReadingAiService? _service;
  final String? Function() _activeArticleId;
  final ReadingArticle? Function()? _activeArticle;
  final void Function() _notifyListeners;
  final void Function()? _onAiCacheChanged;
  final Queue<_ParagraphTranslationTask> _pending = Queue();
  final Set<AiCancelToken> _activeTranslateTokens = <AiCancelToken>{};
  int _active = 0;
  int _generation = 0;
  bool _disposed = false;
  Timer? _streamNotifyTimer;
  DateTime? _lastStreamNotifyAt;
  bool _streamNotifyPending = false;

  void _scheduleStreamNotify() {
    if (_disposed) return;
    final now = DateTime.now();
    final last = _lastStreamNotifyAt;
    if (last == null ||
        now.difference(last) >= const Duration(milliseconds: 50)) {
      _streamNotifyTimer?.cancel();
      _streamNotifyTimer = null;
      _streamNotifyPending = false;
      _lastStreamNotifyAt = now;
      _notifyListeners();
      return;
    }
    _streamNotifyPending = true;
    _streamNotifyTimer ??= Timer(const Duration(milliseconds: 50), () {
      _streamNotifyTimer = null;
      if (_disposed || !_streamNotifyPending) return;
      _streamNotifyPending = false;
      _lastStreamNotifyAt = DateTime.now();
      _notifyListeners();
    });
  }

  void _cancelStreamNotify() {
    _streamNotifyTimer?.cancel();
    _streamNotifyTimer = null;
    _streamNotifyPending = false;
    _lastStreamNotifyAt = null;
  }

  final _draftsInFlight = <String, Future<ArticleOrganizationOutcome>>{};

  Future<ReadingAiAvailability> checkAvailability() async {
    final service = _service;
    if (_disposed || service == null) {
      return const ReadingAiAvailability(
        available: false,
        issue: '当前未连接 AI 服务，暂无法发起整理。',
      );
    }
    return service.checkAvailability();
  }

  Future<String> organizeArticle(
    String text, {
    ArticleOrganizationMode mode = ArticleOrganizationMode.standard,
    ReadingSourceType sourceType = ReadingSourceType.web,
    bool manual = false,
    bool forceRefresh = false,
  }) async {
    final outcome = await organizeArticleDetailed(
      text,
      mode: mode,
      sourceType: sourceType,
      manual: manual,
      forceRefresh: forceRefresh,
    );
    return outcome.content;
  }

  Future<ArticleOrganizationOutcome> organizeArticleDetailed(
    String text, {
    ArticleOrganizationMode mode = ArticleOrganizationMode.standard,
    ReadingSourceType sourceType = ReadingSourceType.web,
    bool manual = false,
    bool forceRefresh = false,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) {
    if (cancelToken?.isCancelled == true) {
      return Future<ArticleOrganizationOutcome>.error(
        const AiCancelledException(),
      );
    }
    final textHash = sha256.convert(utf8.encode(text)).toString();
    final cacheKey = '${mode.code}|${manual ? 'manual' : 'auto'}|$textHash';
    if (onPartial != null || cancelToken != null) {
      return _loadOrOrganize(
        cacheKey,
        text,
        mode: mode,
        sourceType: sourceType,
        manual: manual,
        forceRefresh: forceRefresh,
        onPartial: onPartial,
        cancelToken: cancelToken,
      );
    }
    final flightKey = forceRefresh ? '$cacheKey:refresh' : cacheKey;
    return _draftsInFlight.putIfAbsent(
      flightKey,
      () => _loadOrOrganize(
        cacheKey,
        text,
        mode: mode,
        sourceType: sourceType,
        manual: manual,
        forceRefresh: forceRefresh,
      ).whenComplete(() {
        _draftsInFlight.remove(flightKey);
      }),
    );
  }

  OrganizationValidationResult _unchangedValidation(String text) {
    final words = countEnglishWords(text);
    return OrganizationValidationResult(
      status: OrganizationValidationStatus.passed,
      reasons: const [],
      addedNumbers: const {},
      removedNumbers: const {},
      inputWordCount: words,
      outputWordCount: words,
      retainedInputRatio: 1,
      retainedOutputRatio: 1,
    );
  }

  Future<ArticleOrganizationOutcome> _loadOrOrganize(
    String cacheKey,
    String text, {
    required ArticleOrganizationMode mode,
    required ReadingSourceType sourceType,
    required bool manual,
    bool forceRefresh = false,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async {
    const kind = 'organize-v2';
    if (cancelToken?.isCancelled == true) {
      throw const AiCancelledException();
    }
    if (!forceRefresh) {
      final cached = await _repository.getCachedAi(kind, cacheKey);
      if (cancelToken?.isCancelled == true) {
        throw const AiCancelledException();
      }
      if (cached != null) {
        if (cached == 'UNCHANGED') {
          return ArticleOrganizationOutcome(
            content: text,
            unchanged: true,
            mode: mode,
            validation: _unchangedValidation(text),
            fromCache: true,
          );
        }
        return ArticleOrganizationOutcome(
          content: cached,
          unchanged: false,
          mode: mode,
          validation: evaluateOrganizedDraft(text, cached, mode: mode),
          fromCache: true,
        );
      }
    }
    final service = _service;
    if (_disposed || service == null) {
      throw PracticeAiException('当前未连接 AI 服务，暂无法发起整理。', isConfigMissing: true);
    }
    final raw = await service.organizeArticle(
      text,
      mode: mode,
      sourceType: sourceType,
      manual: manual,
      onPartial: onPartial,
      cancelToken: cancelToken,
    );
    if (cancelToken?.isCancelled == true) {
      throw const AiCancelledException();
    }
    final draft = sanitizeOrganizedDraft(raw);
    final unchanged = draft == 'UNCHANGED' || draft == text;
    if (unchanged) {
      if (!_disposed && cancelToken?.isCancelled != true) {
        await _repository.cacheAi(kind, cacheKey, 'UNCHANGED');
        _onAiCacheChanged?.call();
      }
      return ArticleOrganizationOutcome(
        content: text,
        unchanged: true,
        mode: mode,
        validation: _unchangedValidation(text),
      );
    }
    final validation = evaluateOrganizedDraft(text, draft, mode: mode);
    if (validation.isRejected) {
      throw ArticleOrganizationException(
        validation.reasons.join('；'),
        validation: validation,
      );
    }
    if (validation.isPassed && !_disposed && cancelToken?.isCancelled != true) {
      await _repository.cacheAi(kind, cacheKey, draft);
      _onAiCacheChanged?.call();
    }
    return ArticleOrganizationOutcome(
      content: draft,
      unchanged: false,
      mode: mode,
      validation: validation,
    );
  }

  Map<int, String> translations = const {};
  Map<int, String> streamingTranslations = const {};
  Set<int> translationLoading = const {};
  Map<int, String> translationErrors = const {};
  ReadingArticleGuide? guide;
  bool guideLoading = false;
  String? guideError;
  Future<ReadingArticleGuide>? _inFlightGuide;
  String? _inFlightGuideKey;

  /// 提取前文末尾 1–2 句作为翻译参考语境，控制长度避免额外消耗过多 Token。
  static String? extractTrailingContext(
    String? previousText, {
    int maxSentences = 2,
    int maxChars = 240,
  }) {
    final raw = previousText?.trim() ?? '';
    if (raw.isEmpty) return null;
    final sentences = splitReadingSentences(raw);
    final selected = sentences.length <= maxSentences
        ? sentences.join(' ')
        : sentences.sublist(sentences.length - maxSentences).join(' ');
    final compact = selected.trim();
    if (compact.isEmpty) return null;
    if (compact.length <= maxChars) return compact;
    return '…${compact.substring(compact.length - maxChars).trimLeft()}';
  }

  Future<String> translateText(
    String text, {
    String? articleTitle,
    String? previousContext,
    bool forceRefresh = false,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) throw ArgumentError('没有可翻译的内容');
    if (cancelToken?.isCancelled == true) {
      throw const AiCancelledException();
    }
    if (!forceRefresh) {
      final cached = await _repository.getCachedAi('translate', trimmed);
      if (cancelToken?.isCancelled == true) {
        throw const AiCancelledException();
      }
      if (cached != null) return cached;
    }
    final service = _service;
    if (service == null) {
      throw StateError('请先在「设置 → 基础设置」配置 AI 模型');
    }
    final resolvedTitle =
        articleTitle?.trim().isNotEmpty == true
            ? articleTitle!.trim()
            : _activeArticle?.call()?.title;
    final result = await service.translate(
      trimmed,
      articleTitle: resolvedTitle,
      previousContext: previousContext,
      onPartial: onPartial,
      cancelToken: cancelToken,
    );
    if (cancelToken?.isCancelled == true) {
      throw const AiCancelledException();
    }
    await _repository.cacheAi('translate', trimmed, result);
    _onAiCacheChanged?.call();
    return result;
  }

  Future<String> analyzeSentence(
    String text, {
    bool forceRefresh = false,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) throw ArgumentError('没有可分析的句子');
    if (cancelToken?.isCancelled == true) {
      throw const AiCancelledException();
    }
    if (!forceRefresh) {
      final cached = await _repository.getCachedAi('analyze', trimmed);
      if (cancelToken?.isCancelled == true) {
        throw const AiCancelledException();
      }
      if (cached != null) return cached;
    }
    final service = _service;
    if (service == null) {
      throw StateError('请先在「设置 → 基础设置」配置 AI 模型');
    }
    final result = await service.analyzeSentence(
      trimmed,
      onPartial: onPartial,
      cancelToken: cancelToken,
    );
    if (cancelToken?.isCancelled == true) {
      throw const AiCancelledException();
    }
    await _repository.cacheAi('analyze', trimmed, result);
    _onAiCacheChanged?.call();
    return result;
  }

  Future<String?> getCachedTranslation(String text) =>
      _repository.getCachedAi('translate', text.trim());

  Future<String?> getCachedSentenceAnalysis(String text) =>
      _repository.getCachedAi('analyze', text.trim());

  Future<ParagraphStudyReport?> getCachedParagraphStudy(
    String paragraph,
  ) async {
    final trimmed = paragraph.trim();
    if (trimmed.isEmpty) return null;
    final cached = await _repository.getCachedAi('paragraph-study-v1', trimmed);
    if (cached == null) return null;
    return ParagraphStudyReport.tryParse(cached);
  }

  Future<Map<String, ParagraphStudyReport>> getCachedParagraphStudiesBatch(
    Iterable<String> paragraphs,
  ) async {
    final cachedMap = await _repository.getCachedAiBatch(
      'paragraph-study-v1',
      paragraphs.map((item) => item.trim()).where((item) => item.isNotEmpty),
    );
    final result = <String, ParagraphStudyReport>{};
    for (final entry in cachedMap.entries) {
      final parsed = ParagraphStudyReport.tryParse(entry.value);
      if (parsed != null) {
        result[entry.key] = parsed;
      }
    }
    return result;
  }

  Future<ParagraphStudyReport> analyzeParagraph(
    String paragraph, {
    String? articleTitle,
    String? previousContext,
    bool forceRefresh = false,
    AiCancelToken? cancelToken,
  }) async {
    final trimmed = paragraph.trim();
    if (trimmed.isEmpty) throw ArgumentError('没有可精读的段落');
    if (cancelToken?.isCancelled == true) {
      throw const AiCancelledException();
    }
    if (!forceRefresh) {
      final cached = await getCachedParagraphStudy(trimmed);
      if (cancelToken?.isCancelled == true) {
        throw const AiCancelledException();
      }
      if (cached != null) return cached;
    }
    final service = _service;
    if (service == null) {
      throw StateError('请先在「设置 → 基础设置」配置 AI 模型');
    }
    final resolvedTitle =
        articleTitle?.trim().isNotEmpty == true
            ? articleTitle!.trim()
            : _activeArticle?.call()?.title;
    final result = await service.analyzeParagraph(
      paragraph: trimmed,
      articleTitle: resolvedTitle,
      previousContext: previousContext,
      cancelToken: cancelToken,
    );
    if (cancelToken?.isCancelled == true) {
      throw const AiCancelledException();
    }
    await _repository.cacheAi(
      'paragraph-study-v1',
      trimmed,
      jsonEncode(result.toJson()),
    );
    _onAiCacheChanged?.call();
    return result;
  }

  Future<String> askAboutParagraph({
    required String paragraph,
    required String question,
    String? articleTitle,
    String? previousContext,
    List<({String question, String answer})> history = const [],
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async {
    final trimmedParagraph = paragraph.trim();
    final trimmedQuestion = question.trim();
    if (trimmedParagraph.isEmpty || trimmedQuestion.isEmpty) {
      throw ArgumentError('请输入想追问的问题');
    }
    if (cancelToken?.isCancelled == true) {
      throw const AiCancelledException();
    }
    final service = _service;
    if (service == null) {
      throw StateError('请先在「设置 → 基础设置」配置 AI 模型');
    }
    final resolvedTitle =
        articleTitle?.trim().isNotEmpty == true
            ? articleTitle!.trim()
            : _activeArticle?.call()?.title;
    final result = await service.askAboutParagraph(
      paragraph: trimmedParagraph,
      question: trimmedQuestion,
      articleTitle: resolvedTitle,
      previousContext: previousContext,
      history: history,
      onPartial: onPartial,
      cancelToken: cancelToken,
    );
    if (cancelToken?.isCancelled == true) {
      throw const AiCancelledException();
    }
    return result;
  }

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
    bool forceRefresh = false,
  }) async {
    final articleId = _activeArticleId();
    if (articleId == null || translationLoading.contains(index)) return;
    if (!forceRefresh && translations.containsKey(index)) return;
    if (auto && !forceRefresh) {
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
      forceRefresh: forceRefresh,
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

  String? _previousParagraphContext(int index) {
    if (index <= 0) return null;
    final article = _activeArticle?.call();
    if (article == null) return null;
    final paragraphs = splitReadingParagraphs(article.content);
    if (index - 1 >= paragraphs.length) return null;
    return extractTrailingContext(paragraphs[index - 1]);
  }

  Future<void> _execute({
    required String articleId,
    required int index,
    required String text,
    required int generation,
    bool forceRefresh = false,
  }) async {
    bool isCurrent() =>
        !_disposed &&
        generation == _generation &&
        _activeArticleId() == articleId;
    final cancelToken = AiCancelToken();
    _activeTranslateTokens.add(cancelToken);
    translationLoading = {...translationLoading, index};
    streamingTranslations = {...streamingTranslations}..remove(index);
    translationErrors = {...translationErrors}..remove(index);
    _notifyListeners();
    try {
      final article = _activeArticle?.call();
      final result = await translateText(
        text,
        articleTitle: article?.title,
        previousContext: _previousParagraphContext(index),
        forceRefresh: forceRefresh,
        cancelToken: cancelToken,
        onPartial: (partial) {
          if (!isCurrent()) return;
          streamingTranslations = {...streamingTranslations, index: partial};
          _scheduleStreamNotify();
        },
      );
      if (!isCurrent()) return;
      _cancelStreamNotify();
      translations = {...translations, index: result};
    } on AiCancelledException {
      return;
    } catch (error) {
      if (!isCurrent()) return;
      _cancelStreamNotify();
      translationErrors = {...translationErrors, index: '$error'};
    } finally {
      _activeTranslateTokens.remove(cancelToken);
      if (isCurrent()) {
        _cancelStreamNotify();
        translationLoading = {...translationLoading}..remove(index);
        streamingTranslations = {...streamingTranslations}..remove(index);
        _notifyListeners();
      }
    }
  }

  void clearQueue() {
    _generation++;
    _cancelStreamNotify();
    _pending.clear();
    final tokens = List<AiCancelToken>.from(_activeTranslateTokens);
    _activeTranslateTokens.clear();
    for (final token in tokens) {
      token.cancel();
    }
    translationLoading = const {};
    streamingTranslations = const {};
  }

  void resetForArticle() {
    clearQueue();
    translations = const {};
    streamingTranslations = const {};
    translationErrors = const {};
    guide = null;
    guideLoading = false;
    guideError = null;
  }

  Future<String> explainWordInContext({
    required String word,
    required String sentence,
    bool forceRefresh = false,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async {
    final normalizedWord = normalizeReadingLemma(word);
    final trimmedSentence = sentence.trim();
    if (normalizedWord.isEmpty || trimmedSentence.isEmpty) {
      throw ArgumentError('缺少单词或所在句子');
    }
    if (cancelToken?.isCancelled == true) {
      throw const AiCancelledException();
    }
    final cacheKey = '$normalizedWord|$trimmedSentence';
    if (!forceRefresh) {
      final cached = await _repository.getCachedAi('context-v2', cacheKey);
      if (cancelToken?.isCancelled == true) {
        throw const AiCancelledException();
      }
      if (cached != null) return cached;
    }
    final service = _service;
    if (service == null) {
      throw StateError('请先在「设置 → 基础设置」配置 AI 模型');
    }
    final result = await service.explainWordInContext(
      word: word.trim(),
      sentence: trimmedSentence,
      onPartial: onPartial,
      cancelToken: cancelToken,
    );
    if (cancelToken?.isCancelled == true) {
      throw const AiCancelledException();
    }
    await _repository.cacheAi('context-v2', cacheKey, result);
    _onAiCacheChanged?.call();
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
    ReadingArticle article, {
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _activeArticleId() == article.id && guide != null) {
      return guide!;
    }
    final cacheKey = _guideCacheKey(article);
    final existingInFlight = _inFlightGuide;
    if (existingInFlight != null && _inFlightGuideKey == cacheKey) {
      return existingInFlight;
    }
    if (!forceRefresh) {
      final cached = await loadCachedArticleGuide(article);
      if (cached != null) {
        if (_isCurrentArticle(article.id)) {
          guide = cached;
          guideError = null;
          _notifyListeners();
        }
        return cached;
      }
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
        _onAiCacheChanged?.call();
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
