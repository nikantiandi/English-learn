import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../domain/part_of_speech.dart';
import 'app_http_client.dart';

/// 英文句子切分后的片段，连续拼接可完全还原原句。
class SentenceToken {
  const SentenceToken({required this.text, required this.isWord});

  final String text;
  final bool isWord;
}

final _englishWordPattern = RegExp(
  r"[A-Za-z]+(?:['’][A-Za-z]+)*(?:-[A-Za-z]+)*",
);

/// 把英文句子拆成「普通标点/空白」与「可查词的英文单词」片段。
List<SentenceToken> tokenizeEnglishSentence(String text) {
  if (text.isEmpty) return const [];
  final tokens = <SentenceToken>[];
  var cursor = 0;
  for (final match in _englishWordPattern.allMatches(text)) {
    if (match.start > cursor) {
      tokens.add(
        SentenceToken(
          text: text.substring(cursor, match.start),
          isWord: false,
        ),
      );
    }
    tokens.add(SentenceToken(text: match.group(0)!, isWord: true));
    cursor = match.end;
  }
  if (cursor < text.length) {
    tokens.add(SentenceToken(text: text.substring(cursor), isWord: false));
  }
  return List<SentenceToken>.unmodifiable(tokens);
}

/// 查词用词形归一：去空白、小写、统一弯撇号、清理首尾撇号/连字符与 `'s` 所有格。
String normalizeLookupWord(String raw) {
  var value = raw.trim().toLowerCase().replaceAll('’', "'");
  value = value.replaceAll(RegExp(r"^['\-]+|['\-]+$"), '');
  if (value.endsWith("'s") && value.length > 3) {
    value = value.substring(0, value.length - 2);
  }
  return value.trim();
}

const _irregularLemmas = <String, String>{
  'went': 'go',
  'gone': 'go',
  'was': 'be',
  'were': 'be',
  'been': 'be',
  'am': 'be',
  'is': 'be',
  'are': 'be',
  'better': 'good',
  'best': 'good',
  'worse': 'bad',
  'worst': 'bad',
  'children': 'child',
  'spoke': 'speak',
  'spoken': 'speak',
  'thought': 'think',
  'caught': 'catch',
  'taught': 'teach',
  'bought': 'buy',
  'brought': 'bring',
  'understood': 'understand',
  'began': 'begin',
  'begun': 'begin',
  'wrote': 'write',
  'written': 'write',
  'came': 'come',
  'took': 'take',
  'taken': 'take',
  'made': 'make',
  'said': 'say',
  'saw': 'see',
  'seen': 'see',
  'knew': 'know',
  'known': 'know',
  'got': 'get',
  'gotten': 'get',
  'gave': 'give',
  'given': 'give',
  'found': 'find',
  'told': 'tell',
  'felt': 'feel',
  'left': 'leave',
  'kept': 'keep',
  'held': 'hold',
  'stood': 'stand',
  'heard': 'hear',
  'meant': 'mean',
  'met': 'meet',
  'ran': 'run',
  'paid': 'pay',
  'sat': 'sit',
  'grew': 'grow',
  'grown': 'grow',
  'lost': 'lose',
  'fell': 'fall',
  'fallen': 'fall',
  'sent': 'send',
  'built': 'build',
  'broke': 'break',
  'broken': 'break',
  'spent': 'spend',
  'wore': 'wear',
  'worn': 'wear',
  'chose': 'choose',
  'chosen': 'choose',
  'forgot': 'forget',
  'forgotten': 'forget',
  'men': 'man',
  'women': 'woman',
  'people': 'person',
  'feet': 'foot',
  'teeth': 'tooth',
  'mice': 'mouse',
};

const _contractionLemmas = <String, String>{
  "don't": 'do',
  "can't": 'can',
  "won't": 'will',
  "isn't": 'is',
  "aren't": 'are',
  "wasn't": 'was',
  "weren't": 'were',
  "haven't": 'have',
  "hasn't": 'has',
  "hadn't": 'had',
  "doesn't": 'does',
  "didn't": 'did',
  "i'm": 'i',
  "it's": 'it',
  "that's": 'that',
  "we're": 'we',
  "they're": 'they',
  "you're": 'you',
  "i've": 'i',
  "you've": 'you',
  "we've": 'we',
  "they've": 'they',
};

/// 按优先级生成原形候选列表（精确形式优先，随后不规则变形、缩略词与规则词尾还原）。
List<String> buildWordLookupCandidates(String raw) {
  final base = normalizeLookupWord(raw);
  if (base.isEmpty) return const [];

  final result = <String>[];
  void add(String candidate) {
    final cleaned = candidate.trim();
    if (cleaned.isNotEmpty && !result.contains(cleaned)) {
      result.add(cleaned);
    }
  }

  add(base);

  final irregular = _irregularLemmas[base];
  if (irregular != null) add(irregular);

  final contraction = _contractionLemmas[base];
  if (contraction != null) {
    add(contraction);
    final expandedIrregular = _irregularLemmas[contraction];
    if (expandedIrregular != null) add(expandedIrregular);
  }

  // 含连字符的复合词，附带拆开后的片段兜底。
  if (base.contains('-')) {
    for (final part in base.split('-')) {
      if (part.length >= 2) add(part);
    }
  }

  // 规则复数 / 第三人称单数 / 过去式 / 进行时 / 比较级 / 副词还原
  if (base.endsWith('ies') && base.length > 4) {
    add('${base.substring(0, base.length - 3)}y');
  }
  if (base.endsWith('ied') && base.length > 4) {
    add('${base.substring(0, base.length - 3)}y');
  }
  if (base.endsWith('es') && base.length > 3) {
    add(base.substring(0, base.length - 2));
    add(base.substring(0, base.length - 1));
  } else if (base.endsWith('s') && !base.endsWith('ss') && base.length > 2) {
    add(base.substring(0, base.length - 1));
  }

  if (base.endsWith('ing') && base.length > 5) {
    final stem = base.substring(0, base.length - 3);
    add(stem);
    add('${stem}e');
    if (stem.length >= 3 && stem[stem.length - 1] == stem[stem.length - 2]) {
      add(stem.substring(0, stem.length - 1));
    }
  }

  if (base.endsWith('ed') && base.length > 4) {
    final stem = base.substring(0, base.length - 2);
    add(stem);
    add(base.substring(0, base.length - 1));
    if (stem.length >= 3 && stem[stem.length - 1] == stem[stem.length - 2]) {
      add(stem.substring(0, stem.length - 1));
    }
  }

  if (base.endsWith('ier') && base.length > 4) {
    add('${base.substring(0, base.length - 3)}y');
  } else if (base.endsWith('er') && base.length > 4) {
    final stem = base.substring(0, base.length - 2);
    add(stem);
    add('${stem}e');
    if (stem.length >= 3 && stem[stem.length - 1] == stem[stem.length - 2]) {
      add(stem.substring(0, stem.length - 1));
    }
  }

  if (base.endsWith('iest') && base.length > 5) {
    add('${base.substring(0, base.length - 4)}y');
  } else if (base.endsWith('est') && base.length > 5) {
    final stem = base.substring(0, base.length - 3);
    add(stem);
    add('${stem}e');
    if (stem.length >= 3 && stem[stem.length - 1] == stem[stem.length - 2]) {
      add(stem.substring(0, stem.length - 1));
    }
  }

  if (base.endsWith('ily') && base.length > 4) {
    add('${base.substring(0, base.length - 3)}y');
  } else if (base.endsWith('ly') && base.length > 4) {
    add(base.substring(0, base.length - 2));
  }

  return List<String>.unmodifiable(result);
}

enum WordLookupSource { localWordbook, onlineYoudao, onlineDictionary }

/// 本地积累本中已收藏词条的轻量查词数据。
class LocalWordEntry {
  const LocalWordEntry({
    required this.id,
    required this.lemma,
    required this.definition,
    this.pronunciation,
    this.partOfSpeech = 'other',
    this.example,
    this.exampleTranslation,
  });

  final String id;
  final String lemma;
  final String definition;
  final String? pronunciation;
  final String partOfSpeech;
  final String? example;
  final String? exampleTranslation;
}

class WordLookupNetworkException implements Exception {
  const WordLookupNetworkException(this.message);

  final String message;

  @override
  String toString() => message;
}

class WordLookupResult {
  const WordLookupResult({
    required this.query,
    required this.lemma,
    required this.definition,
    required this.source,
    this.pronunciation,
    this.partOfSpeech = 'other',
    this.example,
    this.exampleTranslation,
    this.localWordId,
  });

  final String query;
  final String lemma;
  final String definition;
  final WordLookupSource source;
  final String? pronunciation;
  final String partOfSpeech;
  final String? example;
  final String? exampleTranslation;
  final String? localWordId;

  WordLookupResult copyWith({
    String? query,
    String? lemma,
    String? definition,
    WordLookupSource? source,
    String? pronunciation,
    String? partOfSpeech,
    String? example,
    String? exampleTranslation,
    String? localWordId,
  }) {
    return WordLookupResult(
      query: query ?? this.query,
      lemma: lemma ?? this.lemma,
      definition: definition ?? this.definition,
      source: source ?? this.source,
      pronunciation: pronunciation ?? this.pronunciation,
      partOfSpeech: partOfSpeech ?? this.partOfSpeech,
      example: example ?? this.example,
      exampleTranslation: exampleTranslation ?? this.exampleTranslation,
      localWordId: localWordId ?? this.localWordId,
    );
  }
}

/// 解析有道 `jsonapi` 响应。
WordLookupResult? parseYoudaoJsonApi(
  String query,
  Map<String, dynamic> json,
) {
  final ec = _asMap(json['ec']);
  final rawWords = ec?['word'];
  if (rawWords is! List || rawWords.isEmpty) return null;
  final firstWord = _asMap(rawWords.first);
  if (firstWord == null) return null;

  final returnPhrase = _asMap(_asMap(firstWord['return-phrase'])?['l']);
  final lemma = _firstNonEmptyString(returnPhrase?['i']) ?? query.trim();
  final usphone = _firstNonEmptyString(firstWord['usphone']);
  final ukphone = _firstNonEmptyString(firstWord['ukphone']);
  final rawPhone = usphone ?? ukphone;
  final pronunciation = rawPhone == null ? null : _formatIpa(rawPhone);

  final defLines = <String>[];
  final rawTrs = firstWord['trs'];
  if (rawTrs is List) {
    for (final entry in rawTrs) {
      final trList = _asMap(entry)?['tr'];
      if (trList is! List || trList.isEmpty) continue;
      final firstTr = _asMap(trList.first);
      final iValue = _asMap(firstTr?['l'])?['i'];
      final text = _flattenStrings(iValue);
      if (text.isNotEmpty) defLines.add(text);
    }
  }
  if (defLines.isEmpty) return null;
  final definition = defLines.join('\n');

  String? example;
  String? exampleTranslation;
  final sentPairs = _asMap(json['blng_sents_part'])?['sentence-pair'];
  if (sentPairs is List && sentPairs.isNotEmpty) {
    final firstPair = _asMap(sentPairs.first);
    if (firstPair != null) {
      example = _stripHtmlTags(_firstNonEmptyString(firstPair['sentence']));
      exampleTranslation = _stripHtmlTags(
        _firstNonEmptyString(firstPair['sentence-translation']),
      );
    }
  }

  return WordLookupResult(
    query: query,
    lemma: lemma,
    definition: definition,
    source: WordLookupSource.onlineYoudao,
    pronunciation: pronunciation,
    partOfSpeech: canonicalPartOfSpeech(definition),
    example: example,
    exampleTranslation: exampleTranslation,
  );
}

/// 解析有道 `suggest` 轻接口响应。
WordLookupResult? parseYoudaoSuggest(
  String query,
  Map<String, dynamic> json,
) {
  final rawEntries = _asMap(json['data'])?['entries'];
  if (rawEntries is! List || rawEntries.isEmpty) return null;

  final candidates = buildWordLookupCandidates(query);
  final normalizedQuery = normalizeLookupWord(query);

  Map<String, dynamic>? chosen;
  for (final item in rawEntries) {
    final map = _asMap(item);
    if (map == null) continue;
    final entry = normalizeLookupWord(_firstNonEmptyString(map['entry']) ?? '');
    final explain = _firstNonEmptyString(map['explain']);
    if (entry.isEmpty || explain == null) continue;
    if (entry == normalizedQuery) {
      chosen = map;
      break;
    }
    if (chosen == null && candidates.contains(entry)) {
      chosen = map;
    }
  }
  if (chosen == null) return null;

  final lemma = _firstNonEmptyString(chosen['entry']) ?? query.trim();
  final explain = _firstNonEmptyString(chosen['explain'])!;
  return WordLookupResult(
    query: query,
    lemma: lemma,
    definition: explain,
    source: WordLookupSource.onlineYoudao,
    partOfSpeech: canonicalPartOfSpeech(explain),
  );
}

const _freeDictPosMap = <String, String>{
  'noun': 'n.',
  'verb': 'v.',
  'adjective': 'adj.',
  'adverb': 'adv.',
  'preposition': 'prep.',
  'conjunction': 'conj.',
  'pronoun': 'pron.',
  'interjection': 'int.',
};

/// 解析 Free Dictionary API (`api.dictionaryapi.dev`) 响应。
WordLookupResult? parseFreeDictionaryApi(
  String query,
  List<dynamic> json,
) {
  if (json.isEmpty) return null;
  final first = _asMap(json.first);
  if (first == null) return null;

  final lemma = _firstNonEmptyString(first['word']) ?? query.trim();
  var pronunciation = _firstNonEmptyString(first['phonetic']);
  if (pronunciation == null && first['phonetics'] is List) {
    for (final item in first['phonetics'] as List) {
      final text = _firstNonEmptyString(_asMap(item)?['text']);
      if (text != null) {
        pronunciation = text;
        break;
      }
    }
  }

  final lines = <String>[];
  String? example;
  final meanings = first['meanings'];
  if (meanings is List) {
    for (final rawMeaning in meanings) {
      if (lines.length >= 4) break;
      final meaning = _asMap(rawMeaning);
      if (meaning == null) continue;
      final rawPos = (_firstNonEmptyString(meaning['partOfSpeech']) ?? '')
          .toLowerCase();
      final posTag = _freeDictPosMap[rawPos] ?? rawPos;
      final defs = meaning['definitions'];
      if (defs is! List) continue;
      var perMeaning = 0;
      for (final rawDef in defs) {
        if (perMeaning >= 2 || lines.length >= 4) break;
        final defMap = _asMap(rawDef);
        final text = _firstNonEmptyString(defMap?['definition']);
        if (text == null) continue;
        lines.add(posTag.isEmpty ? text : '$posTag $text');
        example ??= _firstNonEmptyString(defMap?['example']);
        perMeaning++;
      }
    }
  }
  if (lines.isEmpty) return null;

  final definition = lines.join('\n');
  return WordLookupResult(
    query: query,
    lemma: lemma,
    definition: definition,
    source: WordLookupSource.onlineDictionary,
    pronunciation: pronunciation == null ? null : _formatIpa(pronunciation),
    partOfSpeech: canonicalPartOfSpeech(definition),
    example: example,
  );
}

/// 实时查词服务：先查本地积累本，未命中再走在线词典兜底并缓存结果。
class WordLookupService {
  WordLookupService({
    this.localLookup,
    this.httpGet,
    this.httpClientFactory,
    bool? disableNetwork,
  }) : _disableNetwork =
           disableNetwork ??
           (Platform.environment.containsKey('FLUTTER_TEST') &&
               httpGet == null);

  final Future<LocalWordEntry?> Function(List<String> normalizedCandidates)?
  localLookup;
  final Future<String?> Function(Uri uri)? httpGet;
  final AppHttpClientFactory? httpClientFactory;
  final bool _disableNetwork;
  static const _maxResponseBytes = 1024 * 1024;

  HttpClient? _client;
  final Map<String, WordLookupResult> _cache = {};
  final Map<String, Future<WordLookupResult?>> _inFlight = {};

  Future<WordLookupResult?> lookup(String rawWord) {
    final key = normalizeLookupWord(rawWord);
    if (key.isEmpty) return Future.value(null);

    final cached = _cache[key];
    if (cached != null) return Future.value(cached);

    final pending = _inFlight[key];
    if (pending != null) return pending;

    final future = _performLookup(rawWord, key).whenComplete(() {
      _inFlight.remove(key);
    });
    _inFlight[key] = future;
    return future;
  }

  /// 更新缓存，例如将刚收藏到本地词库的单词刷新为本地词库来源。
  void putCache(WordLookupResult result) {
    final queryKey = normalizeLookupWord(result.query);
    if (queryKey.isNotEmpty) {
      _cache[queryKey] = result;
    }
    final lemmaKey = normalizeLookupWord(result.lemma);
    if (lemmaKey.isNotEmpty) {
      _cache[lemmaKey] = result;
    }
  }

  Future<WordLookupResult?> _performLookup(String rawWord, String key) async {
    final candidates = buildWordLookupCandidates(rawWord);
    if (candidates.isEmpty) return null;

    if (localLookup != null) {
      final detail = await localLookup!(candidates);
      if (detail != null) {
        final mapped = _fromLocalDetail(rawWord, detail);
        _cache[key] = mapped;
        return mapped;
      }
    }

    if (_disableNetwork) return null;

    var hadNetworkError = false;

    Future<String?> safeGet(Uri uri) async {
      try {
        return await _performGet(uri);
      } on WordLookupNetworkException {
        hadNetworkError = true;
        return null;
      } on SocketException {
        hadNetworkError = true;
        return null;
      } on TimeoutException {
        hadNetworkError = true;
        return null;
      } on HttpException {
        hadNetworkError = true;
        return null;
      }
    }

    // 1. 有道完整词典（音标 + 中文释义 + 例句）
    final jsonApiBody = await safeGet(
      Uri.https('dict.youdao.com', '/jsonapi', {'q': key}),
    );
    if (jsonApiBody != null) {
      final decoded = _tryDecodeMap(jsonApiBody);
      if (decoded != null) {
        final parsed = parseYoudaoJsonApi(rawWord, decoded);
        if (parsed != null) {
          _cache[key] = parsed;
          return parsed;
        }
      }
    }

    // 2. 有道联想轻量接口
    final suggestBody = await safeGet(
      Uri.https('dict.youdao.com', '/suggest', {
        'num': '5',
        'ver': '3.0',
        'doctype': 'json',
        'cache': 'false',
        'le': 'en',
        'q': key,
      }),
    );
    if (suggestBody != null) {
      final decoded = _tryDecodeMap(suggestBody);
      if (decoded != null) {
        final parsed = parseYoudaoSuggest(rawWord, decoded);
        if (parsed != null) {
          _cache[key] = parsed;
          return parsed;
        }
      }
    }

    // 3. Free Dictionary API 英文词典兜底（按需尝试原形与第二候选词形）
    final dictTargets = <String>[
      key,
      if (candidates.length > 1 && candidates[1] != key) candidates[1],
    ];
    for (final target in dictTargets) {
      final dictBody = await safeGet(
        Uri.https(
          'api.dictionaryapi.dev',
          '/api/v2/entries/en/${Uri.encodeComponent(target)}',
        ),
      );
      if (dictBody == null) continue;
      final decoded = _tryDecodeList(dictBody);
      if (decoded == null) continue;
      final parsed = parseFreeDictionaryApi(rawWord, decoded);
      if (parsed != null) {
        _cache[key] = parsed;
        return parsed;
      }
    }

    if (hadNetworkError) {
      throw const WordLookupNetworkException('在线词典暂不可用，请检查网络连接');
    }
    return null;
  }

  Future<String?> _performGet(Uri uri) async {
    if (httpGet != null) {
      return httpGet!(uri);
    }
    HttpClient? ephemeralClient;
    final client = httpClientFactory != null
        ? (ephemeralClient = await httpClientFactory!.create(
            connectionTimeout: const Duration(seconds: 4),
          ))
        : (_client ??= HttpClient()
            ..connectionTimeout = const Duration(seconds: 4));
    try {
      final request = await client
          .getUrl(uri)
          .timeout(const Duration(seconds: 4));
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'EnglishLearn/1.0',
      );
      final response = await request.close().timeout(
        const Duration(seconds: 4),
      );
      if (response.statusCode == HttpStatus.notFound) {
        await response.drain<void>();
        return null;
      }
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw WordLookupNetworkException(
          '在线词典返回状态码 ${response.statusCode}',
        );
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 4))) {
        builder.add(chunk);
        if (builder.length > _maxResponseBytes) {
          throw const WordLookupNetworkException('在线词典响应内容过大');
        }
      }
      return utf8.decode(builder.takeBytes(), allowMalformed: true);
    } on TimeoutException {
      throw const WordLookupNetworkException('查询超时，请检查网络连接');
    } on SocketException {
      throw const WordLookupNetworkException('网络连接不可用，无法查询在线词典');
    } on HttpException catch (error) {
      throw WordLookupNetworkException('网络请求失败：${error.message}');
    } finally {
      ephemeralClient?.close(force: true);
    }
  }

  WordLookupResult _fromLocalDetail(String query, LocalWordEntry entry) {
    return WordLookupResult(
      query: query,
      lemma: entry.lemma,
      definition: entry.definition.trim(),
      source: WordLookupSource.localWordbook,
      pronunciation: entry.pronunciation,
      partOfSpeech: entry.partOfSpeech,
      example: entry.example,
      exampleTranslation: entry.exampleTranslation,
      localWordId: entry.id,
    );
  }

  void dispose() {
    _client?.close(force: true);
    _client = null;
  }
}

Map<String, dynamic>? _asMap(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return null;
}

Map<String, dynamic>? _tryDecodeMap(String body) {
  try {
    final decoded = jsonDecode(body);
    return _asMap(decoded);
  } catch (_) {
    return null;
  }
}

List<dynamic>? _tryDecodeList(String body) {
  try {
    final decoded = jsonDecode(body);
    return decoded is List ? decoded : null;
  } catch (_) {
    return null;
  }
}

String? _firstNonEmptyString(Object? value) {
  if (value is String) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
  if (value is List) {
    for (final item in value) {
      final text = _firstNonEmptyString(item);
      if (text != null) return text;
    }
  }
  return null;
}

String _flattenStrings(Object? value) {
  if (value is String) return value.trim();
  if (value is List) {
    return value
        .map(_flattenStrings)
        .where((text) => text.isNotEmpty)
        .join('；');
  }
  return '';
}

String? _stripHtmlTags(String? value) {
  if (value == null) return null;
  final stripped = value.replaceAll(RegExp(r'<[^>]*>'), '').trim();
  return stripped.isEmpty ? null : stripped;
}

String _formatIpa(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return trimmed;
  if ((trimmed.startsWith('/') && trimmed.endsWith('/')) ||
      (trimmed.startsWith('[') && trimmed.endsWith(']'))) {
    return trimmed;
  }
  return '/$trimmed/';
}
