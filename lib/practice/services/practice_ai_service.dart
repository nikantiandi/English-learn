import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../domain/models.dart';
import '../domain/scoring.dart';
import '../../services/ai_usage_store.dart';
import '../../services/app_http_client.dart';
import '../../services/config_repository.dart';
import '../../services/secret_store.dart';

class PracticeAiException implements Exception {
  PracticeAiException(this.message, {this.isConfigMissing = false});

  final String message;
  final bool isConfigMissing;

  @override
  String toString() => message;
}

class AiCancelledException implements Exception {
  const AiCancelledException([this.message = '已取消 AI 请求。']);

  final String message;

  @override
  String toString() => message;
}

class AiCancelToken {
  bool _cancelled = false;
  final List<void Function()> _listeners = [];

  bool get isCancelled => _cancelled;

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    final snapshot = List<void Function()>.of(_listeners);
    _listeners.clear();
    for (final listener in snapshot) {
      try {
        listener();
      } catch (_) {}
    }
  }

  void Function() addListener(void Function() listener) {
    if (_cancelled) {
      listener();
      return () {};
    }
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }
}

class ObjectiveExplainRequest {
  const ObjectiveExplainRequest({
    required this.questionKey,
    required this.examTitle,
    required this.sectionTitle,
    this.sectionKind,
    required this.contextParagraphs,
    required this.questionNumber,
    required this.stem,
    required this.options,
    required this.correctOption,
    required this.userOption,
  });

  final String questionKey;
  final String examTitle;
  final String sectionTitle;
  final SectionKind? sectionKind;
  final List<String> contextParagraphs;
  final int questionNumber;
  final String stem;
  final List<OptionItem> options;
  final String correctOption;
  final String userOption;
}

class SubjectiveGradeRequest {
  const SubjectiveGradeRequest({
    required this.questionKey,
    required this.examTitle,
    required this.sectionTitle,
    required this.directions,
    required this.promptText,
    this.visualContext,
    this.hasImagePrompt = false,
    this.wordTargetMin,
    this.wordTargetMax,
    required this.maxScore,
    required this.userAnswer,
  });

  final String questionKey;
  final String examTitle;
  final String sectionTitle;
  final String directions;
  final String promptText;
  final String? visualContext;
  final bool hasImagePrompt;
  final int? wordTargetMin;
  final int? wordTargetMax;
  final double maxScore;
  final String userAnswer;
}

class PracticeAiResponse {
  const PracticeAiResponse({
    required this.modelName,
    required this.contentMarkdown,
    this.suggestedScore,
  });

  final String modelName;
  final String contentMarkdown;
  final double? suggestedScore;
}

abstract interface class PracticeAiService {
  Future<String> activeModelName();
  Future<PracticeAiResponse> explainObjective(
    ObjectiveExplainRequest request, {
    void Function(String partial)? onPartial,
  });
  Future<PracticeAiResponse> gradeSubjective(SubjectiveGradeRequest request);
  void dispose();
}

class _ResolvedProvider {
  const _ResolvedProvider({
    required this.baseUrl,
    required this.model,
    required this.apiKey,
  });

  final String baseUrl;
  final String model;
  final String apiKey;
}

class OpenAiPracticeAiService implements PracticeAiService {
  OpenAiPracticeAiService({
    required this.configPath,
    this.timeout = const Duration(seconds: 60),
    this.maxRetries = 2,
    Future<void> Function(Duration delay)? retryDelay,
    this.usageStore,
    HttpClient? client,
    AppHttpClientFactory? httpClientFactory,
    SecretStore? secretStore,
    ConfigRepository? repository,
  }) : _retryDelay = retryDelay ?? Future<void>.delayed,
       _client =
           client ??
           (HttpClient()..connectionTimeout = const Duration(seconds: 15)),
       _httpClientFactory = client == null ? httpClientFactory : null,
       _secrets = secretStore ?? FlutterSecureSecretStore(),
       _repository = repository ?? ConfigRepository(configPath);

  static const Set<int> _retryableStatusCodes = {429, 502, 503, 504, 529};

  final String configPath;
  final Duration timeout;
  final int maxRetries;
  final Future<void> Function(Duration delay) _retryDelay;
  final AiUsageStore? usageStore;
  final HttpClient _client;
  final AppHttpClientFactory? _httpClientFactory;
  final SecretStore _secrets;
  final ConfigRepository _repository;
  HttpClient? _pooledClient;
  HttpProxyConfigSnapshot? _pooledProxyConfig;
  bool _disposed = false;

  Future<HttpClient> _acquireHttpClient() async {
    final factory = _httpClientFactory;
    if (factory == null) return _client;
    final snapshot = await factory.resolveProxyConfig();
    if (_disposed) {
      throw const AiCancelledException();
    }
    final existing = _pooledClient;
    if (existing != null && _pooledProxyConfig == snapshot) {
      return existing;
    }
    final created = factory.createFromSnapshot(
      snapshot,
      connectionTimeout: const Duration(seconds: 15),
    );
    _pooledClient = created;
    _pooledProxyConfig = snapshot;
    existing?.close(force: false);
    return created;
  }

  Future<HttpClientRequest> _openPostRequest(
    HttpClient client,
    Uri endpoint,
    AiCancelToken? cancelToken,
  ) {
    if (cancelToken?.isCancelled == true) {
      return Future<HttpClientRequest>.error(const AiCancelledException());
    }
    final postFuture = client.postUrl(endpoint).timeout(timeout);
    if (cancelToken == null) return postFuture;

    final completer = Completer<HttpClientRequest>();
    var settled = false;
    late final void Function() removeListener;
    removeListener = cancelToken.addListener(() {
      if (settled) return;
      settled = true;
      completer.completeError(const AiCancelledException());
    });
    postFuture.then(
      (req) {
        removeListener();
        if (settled || cancelToken.isCancelled) {
          unawaited(req.done.then<void>((_) {}, onError: (_) {}));
          try {
            req.abort(const AiCancelledException());
          } catch (_) {}
          if (!settled) {
            settled = true;
            completer.completeError(const AiCancelledException());
          }
          return;
        }
        settled = true;
        completer.complete(req);
      },
      onError: (Object error, StackTrace stackTrace) {
        removeListener();
        if (!settled) {
          settled = true;
          completer.completeError(error, stackTrace);
        }
      },
    );
    return completer.future;
  }

  @override
  Future<String> activeModelName() async {
    final provider = await _loadActiveProvider(requireApiKey: false);
    return provider.model;
  }

  Future<({bool available, String? modelName, String? issue})>
  checkProviderAvailability() async {
    try {
      final provider = await _loadActiveProvider(requireApiKey: true);
      return (available: true, modelName: provider.model, issue: null);
    } on PracticeAiException catch (error) {
      String? modelName;
      try {
        final partial = await _loadActiveProvider(requireApiKey: false);
        modelName = partial.model;
      } catch (_) {}
      return (available: false, modelName: modelName, issue: error.message);
    }
  }

  Future<String> completeText({
    required String systemPrompt,
    required String userPrompt,
    double temperature = 0.3,
    int? maxTokens,
    bool? rejectTruncated,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled == true) {
      throw const AiCancelledException();
    }
    final provider = await _loadActiveProvider(requireApiKey: true);
    if (cancelToken?.isCancelled == true) {
      throw const AiCancelledException();
    }
    return _chatCompletion(
      provider: provider,
      systemPrompt: systemPrompt,
      userPrompt: userPrompt,
      temperature: temperature,
      maxTokens: maxTokens,
      rejectTruncated: rejectTruncated ?? (maxTokens != null),
      onPartial: onPartial,
      cancelToken: cancelToken,
    );
  }

  @override
  Future<PracticeAiResponse> explainObjective(
    ObjectiveExplainRequest request, {
    void Function(String partial)? onPartial,
  }) async {
    final provider = await _loadActiveProvider(requireApiKey: true);
    final optionsText = request.options
        .map((o) => '[${o.label}] ${o.text}')
        .join('\n');
    final contextText = request.contextParagraphs.join('\n\n');
    final userChoice = request.userOption.trim().isEmpty
        ? '未作答'
        : request.userOption;
    final sectionFocus = _sectionFocusHint(
      request.sectionKind,
      request.sectionTitle,
    );

    final userPrompt =
        '''
试卷：${request.examTitle}
板块：${request.sectionTitle}
题号：${request.questionNumber}

【原文/上下文】
$contextText

【题干】
${request.stem.isEmpty ? '（完形填空 / 匹配空位）' : request.stem}

【选项】
$optionsText

【标准答案】${request.correctOption}
【用户答案】$userChoice

请用简洁的中文 Markdown 按以下结构讲解本题（直给要点，不复述题干，总字数尽量控制在 350 字内）：
1. **原文定位**：先逐字摘录 1–2 句最关键的原文依据句（严禁编造原文未出现的内容）
2. **正解依据**：基于上述定位句说明为什么选 ${request.correctOption}（$sectionFocus）
3. **干扰项排除**：逐项用 1 句话点破错误类型；若用户答错，优先剖析其所选项的误区
4. **核心词句**：提炼 1–2 个本题最关键的高频词/短语或长难句结构
''';

    final content = await _chatCompletion(
      provider: provider,
      systemPrompt:
          '你是一名严谨的考研英语名师，擅长基于原文依据用简洁准确的中文剖析真题定位句、干扰项陷阱与核心词句。严禁编造原文中不存在的内容。',
      userPrompt: userPrompt,
      maxTokens: 1200,
      onPartial: onPartial,
    );

    return PracticeAiResponse(
      modelName: provider.model,
      contentMarkdown: content.trim(),
    );
  }

  String _sectionFocusHint(SectionKind? kind, String sectionTitle) {
    final lower = sectionTitle.toLowerCase();
    if (kind == SectionKind.cloze ||
        lower.contains('cloze') ||
        sectionTitle.contains('完形')) {
      return '侧重上下文语义逻辑、固定搭配与近义词辨析';
    }
    if (kind == SectionKind.partB ||
        lower.contains('part b') ||
        sectionTitle.contains('新题型') ||
        sectionTitle.contains('排序') ||
        sectionTitle.contains('匹配')) {
      return '侧重段落衔接词、指代词（this/they/such）与主题句呼应关系';
    }
    if (kind == SectionKind.reading ||
        lower.contains('reading') ||
        sectionTitle.contains('阅读')) {
      return '侧重同义替换、逻辑转折关系与偷换概念/过度推断陷阱';
    }
    return '侧重原文依据与选项语义对应关系';
  }

  @override
  Future<PracticeAiResponse> gradeSubjective(
    SubjectiveGradeRequest request,
  ) async {
    final provider = await _loadActiveProvider(requireApiKey: true);
    final targetRange =
        (request.wordTargetMin != null && request.wordTargetMax != null)
        ? '${request.wordTargetMin}-${request.wordTargetMax} 词'
        : '按真题要求作答';
    final visualSection =
        (request.visualContext != null &&
            request.visualContext!.trim().isNotEmpty)
        ? '\n【图表/图画文字信息】\n${request.visualContext}\n'
        : request.hasImagePrompt
        ? '\n【说明】当前为纯文本批改，未附原图视觉信息。请勿编造图画细节，重点围绕审题指令、语言准确性、篇章结构与论证逻辑进行批改。\n'
        : '';
    final isTranslation =
        request.sectionTitle.toLowerCase().contains('translation') ||
        request.sectionTitle.contains('翻译');
    final rubricHint = isTranslation
        ? '重点检查忠实度、长难句拆分准确度、专业词译法及中文通顺度'
        : '重点检查审题切题度、语法与搭配错误、句式多样性及段落逻辑衔接';

    final userPrompt =
        '''
试卷：${request.examTitle}
板块：${request.sectionTitle}
满分：${request.maxScore} 分
建议篇幅：$targetRange
批改侧重：$rubricHint

【题目要求】
${request.directions}
${request.promptText}
$visualSection
【考生作答】
${request.userAnswer}

请严格返回如下 JSON 格式（不要添加多余说明文字）：
{
  "suggested_score": 0.0,
  "summary": "总体评价（2-3句，直指得分档位与核心短板）",
  "strengths": ["具体亮点1（引用考生原句或词组）", "具体亮点2"],
  "issues": [
    "原句：... → 问题：... → 改写：...",
    "原句：... → 问题：... → 改写：..."
  ],
  "polished_version": "润色或高分参考版本"
}
注意：
1. suggested_score 必须是 0 到 ${request.maxScore} 之间的数字（建议以 0.5 分为步进）。
2. issues 必须给出 2-4 条具体的「原句 → 问题 → 改写」逐句修改意见，切忌空泛套话。
''';

    final rawContent = await _chatCompletion(
      provider: provider,
      systemPrompt: '你是考研英语阅卷与写作指导专家。请严格按题目满分标准客观评分，并给出可落地的逐句修改建议。',
      userPrompt: userPrompt,
      maxTokens: 1800,
    );

    return _parseSubjectiveResponse(
      rawContent: rawContent,
      modelName: provider.model,
      maxScore: request.maxScore,
    );
  }

  PracticeAiResponse _parseSubjectiveResponse({
    required String rawContent,
    required String modelName,
    required double maxScore,
  }) {
    final stripped = _extractJsonObject(rawContent);
    if (stripped != null) {
      try {
        final decoded = jsonDecode(stripped);
        if (decoded is Map<String, dynamic>) {
          final rawScore = decoded['suggested_score'];
          final parsedScore = _parseSuggestedScore(rawScore);
          final suggested = parsedScore != null
              ? clampSubjectiveScore(parsedScore, maxScore)
              : null;
          final summary = (decoded['summary'] as String? ?? '').trim();
          final strengths = (decoded['strengths'] as List<dynamic>? ?? const [])
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList();
          final issues = (decoded['issues'] as List<dynamic>? ?? const [])
              .map((e) => e.toString().trim())
              .where((e) => e.isNotEmpty)
              .toList();
          final polished = (decoded['polished_version'] as String? ?? '')
              .trim();

          final md = StringBuffer();
          if (summary.isNotEmpty) {
            md.writeln('### 总体评价');
            md.writeln(summary);
            md.writeln();
          }
          if (strengths.isNotEmpty) {
            md.writeln('### 亮点');
            for (final item in strengths) {
              md.writeln('- $item');
            }
            md.writeln();
          }
          if (issues.isNotEmpty) {
            md.writeln('### 问题与修改建议');
            for (final item in issues) {
              md.writeln('- $item');
            }
            md.writeln();
          }
          if (polished.isNotEmpty) {
            md.writeln('### 润色参考');
            md.writeln(polished);
          }

          final formatted = md.toString().trim();
          if (formatted.isNotEmpty) {
            return PracticeAiResponse(
              modelName: modelName,
              contentMarkdown: formatted,
              suggestedScore: suggested,
            );
          }
        }
      } catch (_) {
        // 降级为纯文本展示。
      }
    }

    return PracticeAiResponse(
      modelName: modelName,
      contentMarkdown: rawContent.trim(),
      suggestedScore: null,
    );
  }

  double? _parseSuggestedScore(Object? rawScore) {
    if (rawScore is num && rawScore.isFinite) {
      return rawScore.toDouble();
    }
    if (rawScore is String) {
      final trimmed = rawScore.trim();
      final direct = double.tryParse(trimmed);
      if (direct != null && direct.isFinite) return direct;
      final match = RegExp(r'-?\d+(?:\.\d+)?').firstMatch(trimmed);
      if (match != null) {
        final extracted = double.tryParse(match.group(0)!);
        if (extracted != null && extracted.isFinite) return extracted;
      }
    }
    return null;
  }

  String? _extractJsonObject(String raw) {
    final trimmed = raw.trim();
    final fenceMatch = RegExp(
      r'```(?:json)?\s*([\s\S]*?)\s*```',
      caseSensitive: false,
    ).firstMatch(trimmed);
    final candidate = fenceMatch != null
        ? fenceMatch.group(1)!.trim()
        : trimmed;
    final start = candidate.indexOf('{');
    final end = candidate.lastIndexOf('}');
    if (start < 0 || end <= start) return null;
    return candidate.substring(start, end + 1);
  }

  Future<_ResolvedProvider> _loadActiveProvider({
    required bool requireApiKey,
  }) async {
    final Map<String, dynamic> raw;
    try {
      raw = await _repository.read();
    } on ConfigRepositoryException catch (error) {
      throw PracticeAiException(error.message, isConfigMissing: true);
    }

    String? baseUrl;
    String? model;
    String? apiKey;
    String? providerId;

    final aiModels = raw['ai_models'];
    if (aiModels is Map<String, dynamic>) {
      final rawProviders = aiModels['providers'];
      final activeId = aiModels['active_provider'] is String
          ? aiModels['active_provider'] as String
          : null;
      if (rawProviders is List && rawProviders.isNotEmpty) {
        Map<String, dynamic>? chosen;
        for (var i = 0; i < rawProviders.length; i++) {
          final item = rawProviders[i];
          if (item is Map<String, dynamic> && item['id'] == activeId) {
            chosen = item;
            providerId = item['id'] is String
                ? item['id'] as String
                : 'provider-${i + 1}';
            break;
          }
        }
        chosen ??= rawProviders.first is Map<String, dynamic>
            ? rawProviders.first as Map<String, dynamic>
            : null;
        final chosenId = chosen?['id'];
        providerId ??= chosenId is String ? chosenId : 'provider-1';
        if (chosen != null) {
          baseUrl = (chosen['base_url'] as String?)?.trim();
          model = (chosen['model'] as String?)?.trim();
          apiKey = (chosen['api_key'] as String?)?.trim();
        }
      }
    }

    if (baseUrl == null || baseUrl.isEmpty || model == null || model.isEmpty) {
      final ds = raw['deepseek'];
      if (ds is Map<String, dynamic>) {
        baseUrl = (ds['base_url'] as String?)?.trim();
        model = (ds['model'] as String?)?.trim();
        apiKey = (ds['api_key'] as String?)?.trim();
        providerId = 'deepseek';
      }
    }

    if (baseUrl == null || baseUrl.isEmpty || model == null || model.isEmpty) {
      throw PracticeAiException(
        '尚未配置可用的 AI 模型服务，请先前往「设置 → AI 模型」添加。',
        isConfigMissing: true,
      );
    }

    if ((apiKey == null || apiKey.isEmpty) && providerId != null) {
      apiKey = await _secrets.read(aiProviderSecretKey(providerId));
    }
    final resolvedKey = apiKey?.trim() ?? '';
    if (requireApiKey) {
      final uri = Uri.tryParse(baseUrl);
      final local =
          uri != null &&
          (uri.host == 'localhost' ||
              uri.host == '127.0.0.1' ||
              uri.host == '::1');
      if (uri == null || (uri.scheme != 'https' && !local)) {
        throw PracticeAiException('非本机 AI 服务必须使用 HTTPS，以保护 API Key。');
      }
      if (!local && resolvedKey.isEmpty) {
        throw PracticeAiException(
          '当前 AI 服务尚未填写 API Key，请先在「设置 → AI 模型」中补充。',
          isConfigMissing: true,
        );
      }
    }

    return _ResolvedProvider(
      baseUrl: baseUrl,
      model: model,
      apiKey: resolvedKey,
    );
  }

  Future<String> _chatCompletion({
    required _ResolvedProvider provider,
    required String systemPrompt,
    required String userPrompt,
    double temperature = 0.3,
    int? maxTokens,
    bool rejectTruncated = false,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async {
    final totalAttempts = maxRetries < 0 ? 1 : maxRetries + 1;
    for (var attempt = 0; attempt < totalAttempts; attempt++) {
      var emittedPartial = false;
      final wrappedOnPartial = onPartial == null
          ? null
          : (String partial) {
              emittedPartial = true;
              onPartial(partial);
            };
      try {
        final outcome = await _chatCompletionOnce(
          provider: provider,
          systemPrompt: systemPrompt,
          userPrompt: userPrompt,
          temperature: temperature,
          maxTokens: maxTokens,
          rejectTruncated: rejectTruncated,
          onPartial: wrappedOnPartial,
          cancelToken: cancelToken,
        );
        _recordUsageAsync(
          model: provider.model,
          usage:
              outcome.usage ??
              AiTokenUsage.estimateFromText(
                promptText: '$systemPrompt\n$userPrompt',
                completionText: outcome.content,
              ),
        );
        return outcome.content;
      } on _RetryableHttpException catch (retryable) {
        final canRetry =
            attempt + 1 < totalAttempts &&
            !emittedPartial &&
            cancelToken?.isCancelled != true;
        if (!canRetry) {
          throw PracticeAiException(
            'AI 服务返回错误（HTTP ${retryable.statusCode}）：${retryable.snippet}',
          );
        }
        final delay =
            retryable.retryAfter ?? Duration(seconds: 1 << attempt);
        await _sleepCancellable(delay, cancelToken);
      }
    }
    throw PracticeAiException('AI 请求重试失败，请稍后再试。');
  }

  void _recordUsageAsync({
    required String model,
    required AiTokenUsage usage,
  }) {
    final store = usageStore;
    if (store == null) return;
    unawaited(
      store.record(model: model, usage: usage).catchError((_) {
        // 用量统计写入失败不影响正常 AI 结果返回。
      }),
    );
  }

  Future<void> _sleepCancellable(
    Duration delay,
    AiCancelToken? cancelToken,
  ) async {
    if (cancelToken?.isCancelled == true) {
      throw const AiCancelledException();
    }
    if (cancelToken == null) {
      await _retryDelay(delay);
      return;
    }
    final completer = Completer<void>();
    var settled = false;
    late final void Function() removeListener;
    removeListener = cancelToken.addListener(() {
      if (!settled) {
        settled = true;
        completer.completeError(const AiCancelledException());
      }
    });
    _retryDelay(delay).then(
      (_) {
        removeListener();
        if (!settled) {
          settled = true;
          completer.complete();
        }
      },
      onError: (Object err, StackTrace st) {
        removeListener();
        if (!settled) {
          settled = true;
          completer.completeError(err, st);
        }
      },
    );
    return completer.future;
  }

  Duration? _parseRetryAfter(HttpHeaders headers) {
    final raw = headers.value(HttpHeaders.retryAfterHeader)?.trim();
    if (raw == null || raw.isEmpty) return null;
    final seconds = int.tryParse(raw);
    if (seconds != null) {
      final ms = (seconds * 1000).clamp(500, 10000);
      return Duration(milliseconds: ms);
    }
    try {
      final parsedDate = HttpDate.parse(raw).toUtc();
      final diffMs = parsedDate.difference(DateTime.now().toUtc()).inMilliseconds;
      if (diffMs > 0) {
        return Duration(milliseconds: diffMs.clamp(500, 10000));
      }
    } catch (_) {}
    return null;
  }

  Future<({String content, AiTokenUsage? usage})> _chatCompletionOnce({
    required _ResolvedProvider provider,
    required String systemPrompt,
    required String userPrompt,
    double temperature = 0.3,
    int? maxTokens,
    bool rejectTruncated = false,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled == true) {
      throw const AiCancelledException();
    }
    final normalizedBase = provider.baseUrl.replaceAll(RegExp(r'/+$'), '');
    final endpoint = normalizedBase.endsWith('/chat/completions')
        ? Uri.parse(normalizedBase)
        : Uri.parse('$normalizedBase/chat/completions');
    final useStream = onPartial != null;

    HttpClientRequest? activeRequest;
    void Function()? removeCancelListener;
    try {
      final client = await _acquireHttpClient();
      if (cancelToken?.isCancelled == true) {
        throw const AiCancelledException();
      }
      final req = await _openPostRequest(client, endpoint, cancelToken);
      activeRequest = req;
      removeCancelListener = cancelToken?.addListener(() {
        try {
          final currentReq = activeRequest;
          if (currentReq != null) {
            unawaited(currentReq.done.then<void>((_) {}, onError: (_) {}));
            currentReq.abort(const AiCancelledException());
          }
        } catch (_) {}
      });
      if (cancelToken?.isCancelled == true) {
        unawaited(req.done.then<void>((_) {}, onError: (_) {}));
        req.abort(const AiCancelledException());
        throw const AiCancelledException();
      }
      req.headers.contentType = ContentType.json;
      if (useStream) {
        req.headers.set(
          HttpHeaders.acceptHeader,
          'text/event-stream, application/json',
        );
      }
      if (provider.apiKey.isNotEmpty) {
        req.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer ${provider.apiKey}',
        );
      }
      final payload = <String, dynamic>{
        'model': provider.model,
        'temperature': temperature,
        'max_tokens': ?maxTokens,
        'messages': [
          {'role': 'system', 'content': systemPrompt},
          {'role': 'user', 'content': userPrompt},
        ],
        if (useStream) 'stream': true,
      };
      req.write(jsonEncode(payload));

      final res = await req.close().timeout(timeout);
      if (cancelToken?.isCancelled == true) {
        throw const AiCancelledException();
      }

      if (res.statusCode < 200 || res.statusCode >= 300) {
        final body = await utf8.decoder.bind(res).join().timeout(timeout);
        final safeBody = _redactKey(body, provider.apiKey);
        final snippet = _shortSnippet(safeBody);
        if (_retryableStatusCodes.contains(res.statusCode)) {
          throw _RetryableHttpException(
            statusCode: res.statusCode,
            snippet: snippet,
            retryAfter: _parseRetryAfter(res.headers),
          );
        }
        throw PracticeAiException(
          'AI 服务返回错误（HTTP ${res.statusCode}）：$snippet',
        );
      }

      if (useStream) {
        final mimeType = res.headers.contentType?.mimeType.toLowerCase();
        if (mimeType == 'text/event-stream') {
          return await _consumeSseStream(
            res,
            onPartial,
            rejectTruncated: rejectTruncated,
            cancelToken: cancelToken,
          );
        }
        // 部分兼容代理开启 stream 后仍可能返回 SSE（未标 mime）或直接返回 JSON。
        final body = await utf8.decoder.bind(res).join().timeout(timeout);
        if (cancelToken?.isCancelled == true) {
          throw const AiCancelledException();
        }
        if (_looksLikeSseBody(body)) {
          return _parseSseText(
            body,
            onPartial,
            rejectTruncated: rejectTruncated,
            cancelToken: cancelToken,
          );
        }
        final parsed = _extractCompletionOutcome(
          body,
          rejectTruncated: rejectTruncated,
        );
        if (cancelToken?.isCancelled == true) {
          throw const AiCancelledException();
        }
        onPartial(parsed.content);
        return parsed;
      }

      final body = await utf8.decoder.bind(res).join().timeout(timeout);
      if (cancelToken?.isCancelled == true) {
        throw const AiCancelledException();
      }
      return _extractCompletionOutcome(
        body,
        rejectTruncated: rejectTruncated,
      );
    } on AiCancelledException {
      rethrow;
    } on _RetryableHttpException {
      rethrow;
    } on PracticeAiException catch (e) {
      if (cancelToken?.isCancelled == true) {
        throw const AiCancelledException();
      }
      final safeMessage = _redactKey(e.message, provider.apiKey);
      if (safeMessage != e.message) {
        throw PracticeAiException(
          safeMessage,
          isConfigMissing: e.isConfigMissing,
        );
      }
      rethrow;
    } on TimeoutException {
      if (cancelToken?.isCancelled == true) {
        throw const AiCancelledException();
      }
      throw PracticeAiException('AI 请求超时（60 秒），请检查网络或稍后重试。');
    } on SocketException catch (e) {
      if (cancelToken?.isCancelled == true) {
        throw const AiCancelledException();
      }
      throw PracticeAiException(
        '无法连接到 AI 服务：${_redactKey(e.message, provider.apiKey)}',
      );
    } catch (e) {
      if (cancelToken?.isCancelled == true) {
        throw const AiCancelledException();
      }
      throw PracticeAiException(
        '调用 AI 服务失败：${_redactKey(e.toString(), provider.apiKey)}',
      );
    } finally {
      removeCancelListener?.call();
    }
  }

  bool _looksLikeSseBody(String body) {
    for (final rawLine in const LineSplitter().convert(body)) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith(':')) continue;
      return line.startsWith('data:');
    }
    return false;
  }

  Future<({String content, AiTokenUsage? usage})> _consumeSseStream(
    HttpClientResponse response,
    void Function(String partial) onPartial, {
    bool rejectTruncated = false,
    AiCancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled == true) {
      throw const AiCancelledException();
    }
    final buffer = StringBuffer();
    AiTokenUsage? reportedUsage;
    final completer = Completer<({String content, AiTokenUsage? usage})>();
    final lines = utf8.decoder
        .bind(response)
        .transform(const LineSplitter())
        .timeout(timeout);
    late final StreamSubscription<String> subscription;
    void Function()? removeCancelListener;

    void finishError(Object error, [StackTrace? stackTrace]) {
      if (!completer.isCompleted) {
        completer.completeError(error, stackTrace);
      }
    }

    void finishSuccess() {
      if (completer.isCompleted) return;
      final content = buffer.toString();
      if (content.trim().isEmpty) {
        completer.completeError(PracticeAiException('AI 返回内容为空。'));
      } else {
        completer.complete((content: content, usage: reportedUsage));
      }
    }

    subscription = lines.listen(
      (rawLine) {
        if (cancelToken?.isCancelled == true) {
          unawaited(subscription.cancel());
          finishError(const AiCancelledException());
          return;
        }
        try {
          final done = _handleSseLine(
            rawLine,
            buffer,
            onPartial,
            rejectTruncated: rejectTruncated,
            onUsage: (u) => reportedUsage = u,
          );
          if (cancelToken?.isCancelled == true) {
            unawaited(subscription.cancel());
            finishError(const AiCancelledException());
            return;
          }
          if (done) {
            unawaited(subscription.cancel());
            finishSuccess();
          }
        } catch (error, stackTrace) {
          unawaited(subscription.cancel());
          finishError(error, stackTrace);
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        if (cancelToken?.isCancelled == true) {
          finishError(const AiCancelledException());
        } else {
          finishError(error, stackTrace);
        }
      },
      onDone: () {
        if (cancelToken?.isCancelled == true) {
          finishError(const AiCancelledException());
        } else {
          finishSuccess();
        }
      },
      cancelOnError: true,
    );

    removeCancelListener = cancelToken?.addListener(() {
      unawaited(subscription.cancel());
      finishError(const AiCancelledException());
    });

    try {
      return await completer.future;
    } finally {
      removeCancelListener?.call();
    }
  }

  ({String content, AiTokenUsage? usage}) _parseSseText(
    String body,
    void Function(String partial) onPartial, {
    bool rejectTruncated = false,
    AiCancelToken? cancelToken,
  }) {
    final buffer = StringBuffer();
    AiTokenUsage? reportedUsage;
    for (final rawLine in const LineSplitter().convert(body)) {
      if (cancelToken?.isCancelled == true) {
        throw const AiCancelledException();
      }
      final done = _handleSseLine(
        rawLine,
        buffer,
        onPartial,
        rejectTruncated: rejectTruncated,
        onUsage: (u) => reportedUsage = u,
      );
      if (cancelToken?.isCancelled == true) {
        throw const AiCancelledException();
      }
      if (done) break;
    }
    final content = buffer.toString();
    if (content.trim().isEmpty) {
      throw PracticeAiException('AI 返回内容为空。');
    }
    return (content: content, usage: reportedUsage);
  }

  /// 解析单行 SSE；遇到 `[DONE]` 时返回 `true`。
  bool _handleSseLine(
    String rawLine,
    StringBuffer buffer,
    void Function(String partial) onPartial, {
    bool rejectTruncated = false,
    void Function(AiTokenUsage usage)? onUsage,
  }) {
    final line = rawLine.trim();
    if (line.isEmpty || line.startsWith(':') || !line.startsWith('data:')) {
      return false;
    }
    final payload = line.substring(5).trim();
    if (payload.isEmpty) return false;
    if (payload == '[DONE]') return true;
    final dynamic decoded;
    try {
      decoded = jsonDecode(payload);
    } on FormatException {
      return false;
    }
    if (decoded is! Map<String, dynamic>) return false;
    final error = decoded['error'];
    if (error is Map<String, dynamic>) {
      final msg = (error['message'] as String?)?.trim();
      throw PracticeAiException(
        msg != null && msg.isNotEmpty ? 'AI 服务返回错误：$msg' : 'AI 流式响应返回错误。',
      );
    }
    final parsedUsage = _parseUsageMap(decoded['usage']);
    if (parsedUsage != null) {
      onUsage?.call(parsedUsage);
    }
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) return false;
    final first = choices.first;
    if (first is! Map<String, dynamic>) return false;
    if (rejectTruncated && first['finish_reason'] == 'length') {
      throw PracticeAiException('AI 输出达到上限，未返回完整正文。');
    }
    final delta = first['delta'];
    String? piece;
    if (delta is Map<String, dynamic> && delta['content'] is String) {
      piece = delta['content'] as String;
    } else {
      final msg = first['message'];
      if (msg is Map<String, dynamic> && msg['content'] is String) {
        piece = msg['content'] as String;
      }
    }
    if (piece != null && piece.isNotEmpty) {
      buffer.write(piece);
      onPartial(buffer.toString());
    }
    return false;
  }

  ({String content, AiTokenUsage? usage}) _extractCompletionOutcome(
    String body, {
    bool rejectTruncated = false,
  }) {
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw PracticeAiException('AI 返回格式异常，无法解析响应。');
    }
    final usage = _parseUsageMap(decoded['usage']);
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) {
      throw PracticeAiException('AI 未返回有效内容。');
    }
    final first = choices.first;
    if (rejectTruncated && first is Map && first['finish_reason'] == 'length') {
      throw PracticeAiException('AI 输出达到上限，未返回完整正文。');
    }
    final msg = first is Map<String, dynamic> ? first['message'] : null;
    final content = msg is Map<String, dynamic> ? msg['content'] : null;
    if (content is! String || content.trim().isEmpty) {
      throw PracticeAiException('AI 返回内容为空。');
    }
    return (content: content, usage: usage);
  }

  AiTokenUsage? _parseUsageMap(Object? raw) {
    if (raw is! Map) return null;
    final prompt = (raw['prompt_tokens'] as num?)?.toInt();
    final completion = (raw['completion_tokens'] as num?)?.toInt();
    final total = (raw['total_tokens'] as num?)?.toInt();
    if (prompt == null && completion == null && total == null) return null;
    final p = (prompt ?? 0).clamp(0, 1 << 30);
    final c = (completion ?? 0).clamp(0, 1 << 30);
    final t = (total ?? (p + c)).clamp(0, 1 << 30);
    return AiTokenUsage(
      promptTokens: p,
      completionTokens: c,
      totalTokens: t,
      estimated: false,
    );
  }

  String _redactKey(String text, String key) {
    if (key.isEmpty) return text;
    return text.replaceAll(key, '***');
  }

  String _shortSnippet(String text) {
    final compact = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (compact.length <= 120) return compact;
    return '${compact.substring(0, 120)}…';
  }

  @override
  void dispose() {
    _disposed = true;
    _client.close(force: true);
    _pooledClient?.close(force: true);
    _pooledClient = null;
    _pooledProxyConfig = null;
  }
}

class _RetryableHttpException implements Exception {
  const _RetryableHttpException({
    required this.statusCode,
    required this.snippet,
    this.retryAfter,
  });

  final int statusCode;
  final String snippet;
  final Duration? retryAfter;
}
