import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../domain/part_of_speech.dart';
import 'app_http_client.dart';
import 'offline_dictionary_service.dart';

/// 英文句子切分后的片段，连续拼接可完全还原原句。
class SentenceToken {
  const SentenceToken({required this.text, required this.isWord});

  final String text;
  final bool isWord;
}

final _englishWordPattern = RegExp(
  // Dotted abbreviations (U.S., e.g., a.m., Ph.D.) first, then words that may
  // contain digits or hyphens but must include at least one letter
  // (3D, MP3, 5G, COVID-19, Wi-Fi). Pure numbers are left as plain text.
  r"(?:[A-Za-z]{1,3}\.){2,}|[A-Za-z0-9]*[A-Za-z][A-Za-z0-9]*(?:['’][A-Za-z]+)*(?:-[A-Za-z0-9]+)*",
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
///
/// 已知缩略词（it's / that's / there's ...）保留 `'s`，以便命中独立词条；
/// 其他 `'s` 形式（student's、mother's）仍按所有格剥离。
String normalizeLookupWord(String raw) {
  var value = raw
      .trim()
      .toLowerCase()
      .replaceAll('’', "'")
      .replaceAll(RegExp(r'\s+'), ' ');
  value = value.replaceAll(RegExp(r"^['\-]+|['\-]+$"), '');
  if (value.endsWith("'s") &&
      value.length > 3 &&
      !_contractionLemmas.containsKey(value)) {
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
  "couldn't": 'could',
  "wouldn't": 'would',
  "shouldn't": 'should',
  "mustn't": 'must',
  "needn't": 'need',
  "mightn't": 'might',
  "oughtn't": 'ought',
  "shan't": 'shall',
  "i'm": 'i',
  "it's": 'it',
  "that's": 'that',
  "he's": 'he',
  "she's": 'she',
  "what's": 'what',
  "who's": 'who',
  "there's": 'there',
  "here's": 'here',
  "how's": 'how',
  "where's": 'where',
  "let's": 'let',
  "we're": 'we',
  "they're": 'they',
  "you're": 'you',
  "i've": 'i',
  "you've": 'you',
  "we've": 'we',
  "they've": 'they',
  "i'll": 'i',
  "you'll": 'you',
  "we'll": 'we',
  "they'll": 'they',
  "he'll": 'he',
  "she'll": 'she',
  "it'll": 'it',
  "i'd": 'i',
  "you'd": 'you',
  "we'd": 'we',
  "they'd": 'they',
  "he'd": 'he',
  "she'd": 'she',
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

enum WordLookupSource {
  localWordbook,
  offlineDictionary,
  onlineYoudao,
  onlineDictionary,
}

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
    this.pronunciationUk,
    this.pronunciationUs,
    this.partOfSpeech = 'other',
    this.example,
    this.exampleTranslation,
    this.examples = const [],
    this.localWordId,
    this.englishDefinition,
    this.examTags = const [],
    this.collinsStars = 0,
    this.isOxford3000 = false,
    this.wordForms = const [],
  });

  final String query;
  final String lemma;
  final String definition;
  final WordLookupSource source;
  final String? pronunciation;
  final String? pronunciationUk;
  final String? pronunciationUs;
  final String partOfSpeech;
  final String? example;
  final String? exampleTranslation;
  final List<DictionaryExample> examples;
  final String? localWordId;
  final String? englishDefinition;
  final List<String> examTags;
  final int collinsStars;
  final bool isOxford3000;
  final List<String> wordForms;

  bool get hasDualPronunciation =>
      pronunciationUk != null &&
      pronunciationUs != null &&
      pronunciationUk!.trim().isNotEmpty &&
      pronunciationUs!.trim().isNotEmpty &&
      pronunciationUk!.trim() != pronunciationUs!.trim();

  WordLookupResult copyWith({
    String? query,
    String? lemma,
    String? definition,
    WordLookupSource? source,
    String? pronunciation,
    String? pronunciationUk,
    String? pronunciationUs,
    String? partOfSpeech,
    String? example,
    String? exampleTranslation,
    List<DictionaryExample>? examples,
    String? localWordId,
    String? englishDefinition,
    List<String>? examTags,
    int? collinsStars,
    bool? isOxford3000,
    List<String>? wordForms,
  }) {
    return WordLookupResult(
      query: query ?? this.query,
      lemma: lemma ?? this.lemma,
      definition: definition ?? this.definition,
      source: source ?? this.source,
      pronunciation: pronunciation ?? this.pronunciation,
      pronunciationUk: pronunciationUk ?? this.pronunciationUk,
      pronunciationUs: pronunciationUs ?? this.pronunciationUs,
      partOfSpeech: partOfSpeech ?? this.partOfSpeech,
      example: example ?? this.example,
      exampleTranslation: exampleTranslation ?? this.exampleTranslation,
      examples: examples ?? this.examples,
      localWordId: localWordId ?? this.localWordId,
      englishDefinition: englishDefinition ?? this.englishDefinition,
      examTags: examTags ?? this.examTags,
      collinsStars: collinsStars ?? this.collinsStars,
      isOxford3000: isOxford3000 ?? this.isOxford3000,
      wordForms: wordForms ?? this.wordForms,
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
  final formattedUs = usphone == null ? null : formatIpa(usphone);
  final formattedUk = ukphone == null ? null : formatIpa(ukphone);
  final pronunciation = formattedUs ?? formattedUk;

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

  final examples = <DictionaryExample>[];
  final sentPairs = _asMap(json['blng_sents_part'])?['sentence-pair'];
  if (sentPairs is List) {
    for (final rawPair in sentPairs) {
      if (examples.length >= 3) break;
      final pair = _asMap(rawPair);
      if (pair == null) continue;
      final en = _stripHtmlTags(_firstNonEmptyString(pair['sentence']));
      if (en == null) continue;
      final zh = _stripHtmlTags(
        _firstNonEmptyString(pair['sentence-translation']),
      );
      examples.add(DictionaryExample(en: en, zh: zh, source: 'youdao'));
    }
  }
  final example = examples.isNotEmpty ? examples.first.en : null;
  final exampleTranslation = examples.isNotEmpty ? examples.first.zh : null;

  return WordLookupResult(
    query: query,
    lemma: lemma,
    definition: definition,
    source: WordLookupSource.onlineYoudao,
    pronunciation: pronunciation,
    pronunciationUk: formattedUk,
    pronunciationUs: formattedUs,
    partOfSpeech: canonicalPartOfSpeech(definition),
    example: example,
    exampleTranslation: exampleTranslation,
    examples: examples.isEmpty
        ? const []
        : List<DictionaryExample>.unmodifiable(examples),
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
    pronunciation: pronunciation == null ? null : formatIpa(pronunciation),
    partOfSpeech: canonicalPartOfSpeech(definition),
    example: example,
  );
}

enum _OnlineSource { youdaoJsonApi, youdaoSuggest, freeDictionary }

class _CircuitState {
  int consecutiveFailures = 0;
  DateTime? openUntil;

  bool isOpen(DateTime now) {
    final until = openUntil;
    if (until == null) return false;
    if (!now.isBefore(until)) {
      openUntil = null;
      consecutiveFailures = 0;
      return false;
    }
    return true;
  }

  void recordSuccess() {
    consecutiveFailures = 0;
    openUntil = null;
  }

  void recordFailure(DateTime now, Duration cooldown) {
    consecutiveFailures++;
    if (consecutiveFailures >= 2) {
      openUntil = now.add(cooldown);
    }
  }
}

/// 实时查词服务：积累本 -> 内置离线词典 -> SQLite 持久化缓存 -> 在线词典竞速兜底。
class WordLookupService {
  WordLookupService({
    this.localLookup,
    this.localLookupSync,
    this.offlineDictionary,
    this.offlineLookup,
    this.persistentCacheRead,
    this.persistentCacheWrite,
    this.httpGet,
    this.httpClientFactory,
    DateTime Function()? clock,
    this.requestTimeout = const Duration(milliseconds: 2500),
    this.hedgeDelay = const Duration(milliseconds: 900),
    this.circuitBreakerCooldown = const Duration(seconds: 60),
    this.cacheCapacity = 256,
    bool? disableNetwork,
  }) : _clock = clock ?? DateTime.now,
       _disableNetwork =
           disableNetwork ??
           (Platform.environment.containsKey('FLUTTER_TEST') &&
               httpGet == null);

  final Future<LocalWordEntry?> Function(List<String> normalizedCandidates)?
  localLookup;
  final LocalWordEntry? Function(List<String> normalizedCandidates)?
  localLookupSync;
  final OfflineDictionary? offlineDictionary;
  final Future<OfflineDictionaryEntry?> Function(
    List<String> normalizedCandidates,
  )?
  offlineLookup;
  final Future<WordLookupResult?> Function(List<String> normalizedCandidates)?
  persistentCacheRead;
  final Future<void> Function(String key, WordLookupResult result)?
  persistentCacheWrite;
  final Future<String?> Function(Uri uri)? httpGet;
  final AppHttpClientFactory? httpClientFactory;
  final DateTime Function() _clock;
  final Duration requestTimeout;
  final Duration hedgeDelay;
  final Duration circuitBreakerCooldown;

  /// 内存查词缓存的 LRU 容量上限。
  final int cacheCapacity;
  final bool _disableNetwork;
  static const _maxResponseBytes = 1024 * 1024;
  static const _proxyConfigCacheTtl = Duration(seconds: 5);

  HttpClient? _client;
  HttpClient? _pooledClient;
  HttpProxyConfigSnapshot? _pooledProxyConfig;
  DateTime? _pooledProxyConfigAt;
  bool _disposed = false;

  final Map<_OnlineSource, _CircuitState> _circuits = {
    for (final source in _OnlineSource.values) source: _CircuitState(),
  };
  final Map<String, WordLookupResult> _cache = {};
  final Map<String, Future<WordLookupResult?>> _inFlight = {};

  WordLookupResult? _cacheGet(String key) {
    final value = _cache.remove(key);
    if (value != null) {
      _cache[key] = value;
    }
    return value;
  }

  void _cachePut(String key, WordLookupResult value) {
    if (cacheCapacity <= 0) return;
    _cache.remove(key);
    _cache[key] = value;
    while (_cache.length > cacheCapacity) {
      _cache.remove(_cache.keys.first);
    }
  }

  /// 同步快速查词：命中内存缓存、积累本或已加载的离线词典时立即返回，避免加载闪烁。
  WordLookupResult? peekSync(String rawWord) {
    final key = normalizeLookupWord(rawWord);
    if (key.isEmpty) return null;

    final cached = _cacheGet(key);
    if (cached != null) return cached;

    final candidates = buildWordLookupCandidates(rawWord);
    if (candidates.isEmpty) return null;

    if (localLookupSync != null) {
      final detail = localLookupSync!(candidates);
      if (detail != null) {
        final dict = offlineDictionary;
        if (dict != null && !dict.isLoaded) {
          // 离线词典尚未加载：交给异步 lookup 等待加载并补全音标/例句/词形，
          // 避免把未补全的结果写入缓存。
          return null;
        }
        final mapped = _fromLocalDetail(rawWord, detail);
        _cachePut(key, mapped);
        return mapped;
      }
    }

    final dict = offlineDictionary;
    if (dict != null && dict.isLoaded) {
      final entry = dict.lookupSync(candidates);
      if (entry != null) {
        final mapped = _fromOfflineEntry(rawWord, entry);
        _cachePut(key, mapped);
        return mapped;
      }
    }

    return null;
  }

  /// 当生词收藏或取消收藏后，清除对应词条的内存缓存。
  void invalidateWords(Iterable<String> lemmas) {
    final targets = <String>{
      for (final lemma in lemmas)
        if (normalizeLookupWord(lemma).isNotEmpty) normalizeLookupWord(lemma),
    };
    if (targets.isEmpty) return;
    _cache.removeWhere(
      (key, value) =>
          targets.contains(key) ||
          targets.contains(normalizeLookupWord(value.lemma)),
    );
  }

  Future<WordLookupResult?> lookup(String rawWord) {
    final key = normalizeLookupWord(rawWord);
    if (key.isEmpty) return Future.value(null);

    final cached = _cacheGet(key);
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
      _cachePut(queryKey, result);
    }
    final lemmaKey = normalizeLookupWord(result.lemma);
    if (lemmaKey.isNotEmpty) {
      _cachePut(lemmaKey, result);
    }
  }

  Future<WordLookupResult?> _performLookup(String rawWord, String key) async {
    final candidates = buildWordLookupCandidates(rawWord);
    if (candidates.isEmpty) return null;

    // 1. 本地积累本（最高优先级）
    if (localLookup != null) {
      final detail = await localLookup!(candidates);
      if (detail != null) {
        final mapped = await _fromLocalDetailAsync(rawWord, detail);
        _cachePut(key, mapped);
        return mapped;
      }
    } else if (localLookupSync != null) {
      final detail = localLookupSync!(candidates);
      if (detail != null) {
        final mapped = await _fromLocalDetailAsync(rawWord, detail);
        _cachePut(key, mapped);
        return mapped;
      }
    }

    // 2. 内置离线词典
    if (offlineLookup != null) {
      final entry = await offlineLookup!(candidates);
      if (entry != null) {
        final mapped = _fromOfflineEntry(rawWord, entry);
        _cachePut(key, mapped);
        return mapped;
      }
    } else if (offlineDictionary != null) {
      final entry = await offlineDictionary!.lookup(candidates);
      if (entry != null) {
        final mapped = _fromOfflineEntry(rawWord, entry);
        _cachePut(key, mapped);
        return mapped;
      }
    }

    // 3. SQLite 持久化在线查词缓存
    if (persistentCacheRead != null) {
      try {
        final persisted = await persistentCacheRead!(candidates);
        if (persisted != null) {
          final mapped = persisted.copyWith(query: rawWord);
          _cachePut(key, mapped);
          return mapped;
        }
      } catch (_) {
        // 持久化缓存读取失败时不阻断查词流程。
      }
    }

    if (_disableNetwork) return null;

    // 4. 在线词典兜底（带对冲竞速、原形候选并行与按源熔断）
    var hadNetworkError = false;
    final now = _clock();
    final allOpen = _OnlineSource.values.every(
      (source) => _circuits[source]!.isOpen(now),
    );

    bool isEligible(_OnlineSource source) {
      if (allOpen) return true;
      return !_circuits[source]!.isOpen(_clock());
    }

    Future<String?> safeGet(_OnlineSource source, Uri uri) async {
      try {
        final body = await _performGet(uri);
        _circuits[source]!.recordSuccess();
        return body;
      } on WordLookupNetworkException {
        hadNetworkError = true;
        _circuits[source]!.recordFailure(_clock(), circuitBreakerCooldown);
        return null;
      } on SocketException {
        hadNetworkError = true;
        _circuits[source]!.recordFailure(_clock(), circuitBreakerCooldown);
        return null;
      } on TimeoutException {
        hadNetworkError = true;
        _circuits[source]!.recordFailure(_clock(), circuitBreakerCooldown);
        return null;
      } on HttpException {
        hadNetworkError = true;
        _circuits[source]!.recordFailure(_clock(), circuitBreakerCooldown);
        return null;
      }
    }

    Future<WordLookupResult?> fetchYoudaoJsonApi(String target) async {
      final body = await safeGet(
        _OnlineSource.youdaoJsonApi,
        Uri.https('dict.youdao.com', '/jsonapi', {'q': target}),
      );
      if (body == null) return null;
      final decoded = _tryDecodeMap(body);
      if (decoded == null) return null;
      return parseYoudaoJsonApi(rawWord, decoded);
    }

    Future<WordLookupResult?> fetchYoudaoSuggest(String target) async {
      final body = await safeGet(
        _OnlineSource.youdaoSuggest,
        Uri.https('dict.youdao.com', '/suggest', {
          'num': '5',
          'ver': '3.0',
          'doctype': 'json',
          'cache': 'false',
          'le': 'en',
          'q': target,
        }),
      );
      if (body == null) return null;
      final decoded = _tryDecodeMap(body);
      if (decoded == null) return null;
      return parseYoudaoSuggest(rawWord, decoded);
    }

    Future<WordLookupResult?> fetchFreeDictionary(String target) async {
      final body = await safeGet(
        _OnlineSource.freeDictionary,
        Uri.https(
          'api.dictionaryapi.dev',
          '/api/v2/entries/en/${Uri.encodeComponent(target)}',
        ),
      );
      if (body == null) return null;
      final decoded = _tryDecodeList(body);
      if (decoded == null) return null;
      return parseFreeDictionaryApi(rawWord, decoded);
    }

    WordLookupResult? storeAndReturn(WordLookupResult parsed) {
      _cachePut(key, parsed);
      unawaited(_writePersistentCache(key, parsed));
      return parsed;
    }

    final secondCandidate =
        candidates.length > 1 && candidates[1] != key ? candidates[1] : null;

    // Tier A: 有道中文优先（jsonapi 超过 hedgeDelay 未返回时并行对冲 suggest）
    final tierAResult = await _lookupTierA(
      key: key,
      secondCandidate: secondCandidate,
      canUseJsonApi: isEligible(_OnlineSource.youdaoJsonApi),
      canUseSuggest: isEligible(_OnlineSource.youdaoSuggest),
      fetchJsonApi: fetchYoudaoJsonApi,
      fetchSuggest: fetchYoudaoSuggest,
    );
    if (tierAResult != null) {
      return storeAndReturn(tierAResult);
    }

    // Tier B: Free Dictionary 英文词典兜底（多个候选词形并行查询，优先 exact key）
    if (isEligible(_OnlineSource.freeDictionary)) {
      final dictTargets = <String>[
        key,
        ?secondCandidate,
      ];
      final dictResult = await _lookupFreeDictTargets(
        dictTargets,
        fetchFreeDictionary,
      );
      if (dictResult != null) {
        return storeAndReturn(dictResult);
      }
    }

    if (hadNetworkError) {
      throw const WordLookupNetworkException('在线词典暂不可用，请检查网络连接');
    }
    return null;
  }

  Future<WordLookupResult?> _lookupTierA({
    required String key,
    required String? secondCandidate,
    required bool canUseJsonApi,
    required bool canUseSuggest,
    required Future<WordLookupResult?> Function(String target) fetchJsonApi,
    required Future<WordLookupResult?> Function(String target) fetchSuggest,
  }) async {
    if (!canUseJsonApi && !canUseSuggest) return null;
    if (!canUseJsonApi) {
      return fetchSuggest(key);
    }

    final completer = Completer<WordLookupResult?>();
    Timer? hedgeTimer;
    var suggestStarted = false;
    var pending = 0;

    void finish(WordLookupResult? value) {
      hedgeTimer?.cancel();
      hedgeTimer = null;
      if (!completer.isCompleted) {
        completer.complete(value);
      }
    }

    void track(Future<WordLookupResult?> future, {bool onMissLaunch = false}) {
      pending++;
      future.then(
        (result) {
          pending--;
          if (completer.isCompleted) return;
          if (result != null) {
            finish(result);
            return;
          }
          if (onMissLaunch) {
            hedgeTimer?.cancel();
            hedgeTimer = null;
            if (canUseSuggest && !suggestStarted) {
              suggestStarted = true;
              track(fetchSuggest(key));
            }
            if (secondCandidate != null) {
              track(fetchJsonApi(secondCandidate));
            }
          }
          if (pending == 0) {
            finish(null);
          }
        },
        onError: (Object _, StackTrace _) {
          pending--;
          if (!completer.isCompleted && pending == 0) {
            finish(null);
          }
        },
      );
    }

    if (canUseSuggest) {
      hedgeTimer = Timer(hedgeDelay, () {
        if (completer.isCompleted || suggestStarted) return;
        suggestStarted = true;
        track(fetchSuggest(key));
      });
    }

    track(fetchJsonApi(key), onMissLaunch: true);
    return completer.future;
  }

  Future<WordLookupResult?> _lookupFreeDictTargets(
    List<String> targets,
    Future<WordLookupResult?> Function(String target) fetch,
  ) async {
    if (targets.isEmpty) return null;
    if (targets.length == 1) {
      return fetch(targets.first);
    }

    final completer = Completer<WordLookupResult?>();
    var remaining = targets.length;
    for (final target in targets) {
      fetch(target).then(
        (result) {
          remaining--;
          if (completer.isCompleted) return;
          if (result != null) {
            completer.complete(result);
          } else if (remaining == 0) {
            completer.complete(null);
          }
        },
        onError: (Object _, StackTrace _) {
          remaining--;
          if (!completer.isCompleted && remaining == 0) {
            completer.complete(null);
          }
        },
      );
    }
    return completer.future;
  }

  Future<void> _writePersistentCache(
    String key,
    WordLookupResult result,
  ) async {
    final writer = persistentCacheWrite;
    if (writer == null) return;
    try {
      await writer(key, result);
    } catch (_) {
      // 写入缓存失败不影响本次查词结果。
    }
  }

  Future<HttpClient> _acquireHttpClient() async {
    final factory = httpClientFactory;
    if (factory == null) {
      return _client ??= HttpClient()..connectionTimeout = requestTimeout;
    }
    final now = _clock();
    final existing = _pooledClient;
    final lastChecked = _pooledProxyConfigAt;
    if (existing != null &&
        lastChecked != null &&
        now.difference(lastChecked) < _proxyConfigCacheTtl) {
      return existing;
    }
    final snapshot = await factory.resolveProxyConfig();
    if (_disposed) {
      throw const WordLookupNetworkException('查词服务已关闭');
    }
    _pooledProxyConfigAt = _clock();
    if (existing != null && _pooledProxyConfig == snapshot) {
      return existing;
    }
    final created = factory.createFromSnapshot(
      snapshot,
      connectionTimeout: requestTimeout,
    );
    _pooledClient = created;
    _pooledProxyConfig = snapshot;
    existing?.close(force: false);
    return created;
  }

  Future<String?> _performGet(Uri uri) async {
    if (httpGet != null) {
      return httpGet!(uri);
    }
    final deadline = DateTime.now().add(requestTimeout);
    Duration remaining() {
      final left = deadline.difference(DateTime.now());
      if (left <= Duration.zero) {
        throw TimeoutException('Word lookup timed out');
      }
      return left;
    }

    final client = await _acquireHttpClient();
    try {
      final request = await client.getUrl(uri).timeout(remaining());
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'EnglishLearn/1.0',
      );
      final response = await request.close().timeout(remaining());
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
      await for (final chunk in response.timeout(remaining())) {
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
    }
  }

  WordLookupResult _fromLocalDetail(String query, LocalWordEntry entry) {
    final candidates = buildWordLookupCandidates(entry.lemma);
    final dict = offlineDictionary;
    final enrichment = (dict != null && dict.isLoaded)
        ? dict.lookupSync(candidates)
        : null;
    return _buildLocalResult(query, entry, enrichment);
  }

  /// 异步丰富本地收藏词条：离线词典尚未加载时等待一次加载，避免启动初期字段缺失。
  Future<WordLookupResult> _fromLocalDetailAsync(
    String query,
    LocalWordEntry entry,
  ) async {
    final candidates = buildWordLookupCandidates(entry.lemma);
    OfflineDictionaryEntry? enrichment;
    final dict = offlineDictionary;
    if (dict != null) {
      enrichment = dict.isLoaded
          ? dict.lookupSync(candidates)
          : await dict.lookup(candidates);
    } else if (offlineLookup != null) {
      try {
        enrichment = await offlineLookup!(candidates);
      } catch (_) {
        enrichment = null;
      }
    }
    return _buildLocalResult(query, entry, enrichment);
  }

  WordLookupResult _buildLocalResult(
    String query,
    LocalWordEntry entry,
    OfflineDictionaryEntry? enrichment,
  ) {
    final hasSavedExample = entry.example?.trim().isNotEmpty == true;
    final examples = hasSavedExample
        ? const <DictionaryExample>[]
        : (enrichment?.examples ?? const <DictionaryExample>[]);
    return WordLookupResult(
      query: query,
      lemma: entry.lemma,
      definition: entry.definition.trim(),
      source: WordLookupSource.localWordbook,
      pronunciation: entry.pronunciation ?? enrichment?.pronunciation,
      pronunciationUk: enrichment?.pronunciationUk,
      pronunciationUs: enrichment?.pronunciationUs,
      partOfSpeech: entry.partOfSpeech,
      example: hasSavedExample ? entry.example : enrichment?.example,
      exampleTranslation: hasSavedExample
          ? entry.exampleTranslation
          : enrichment?.exampleTranslation,
      examples: examples,
      localWordId: entry.id,
      englishDefinition: enrichment?.englishDefinition,
      examTags: enrichment?.examTags ?? const [],
      collinsStars: enrichment?.collinsStars ?? 0,
      isOxford3000: enrichment?.isOxford3000 ?? false,
      wordForms: enrichment?.wordForms ?? const [],
    );
  }

  WordLookupResult _fromOfflineEntry(
    String query,
    OfflineDictionaryEntry entry,
  ) {
    final def = entry.definition.trim();
    return WordLookupResult(
      query: query,
      lemma: entry.lemma,
      definition: def,
      source: WordLookupSource.offlineDictionary,
      pronunciation: entry.pronunciation,
      pronunciationUk: entry.pronunciationUk,
      pronunciationUs: entry.pronunciationUs,
      partOfSpeech: canonicalPartOfSpeech(def),
      example: entry.example,
      exampleTranslation: entry.exampleTranslation,
      examples: entry.examples,
      englishDefinition: entry.englishDefinition,
      examTags: entry.examTags,
      collinsStars: entry.collinsStars,
      isOxford3000: entry.isOxford3000,
      wordForms: entry.wordForms,
    );
  }

  void dispose() {
    _disposed = true;
    _pooledClient?.close(force: true);
    _pooledClient = null;
    _pooledProxyConfig = null;
    _pooledProxyConfigAt = null;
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

