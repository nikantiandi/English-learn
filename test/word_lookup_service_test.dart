import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/services/app_http_client.dart';
import 'package:bilisub_studio/services/offline_dictionary_service.dart';
import 'package:bilisub_studio/services/word_lookup_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;

Future<Uint8List> _buildGzippedOfflineDict(Directory tempDir) async {
  final file = File(p.join(tempDir.path, 'fixture.sqlite'));
  if (file.existsSync()) file.deleteSync();
  final db = sqlite.sqlite3.open(file.path);
  db.execute('''
    CREATE TABLE entries (
      key TEXT PRIMARY KEY,
      word TEXT NOT NULL,
      phonetic TEXT,
      phonetic_uk TEXT,
      phonetic_us TEXT,
      translation TEXT NOT NULL,
      en_definition TEXT,
      tags TEXT,
      collins INTEGER NOT NULL DEFAULT 0,
      oxford INTEGER NOT NULL DEFAULT 0,
      exchange TEXT,
      example TEXT,
      example_zh TEXT
    ) WITHOUT ROWID
  ''');
  db.execute('''
    CREATE TABLE lemmas (
      inflected TEXT PRIMARY KEY,
      lemma TEXT NOT NULL
    ) WITHOUT ROWID
  ''');
  db.execute('''
    CREATE TABLE examples (
      id INTEGER PRIMARY KEY,
      entry_key TEXT NOT NULL,
      pos TEXT,
      sense TEXT,
      en TEXT NOT NULL,
      zh TEXT,
      source TEXT NOT NULL DEFAULT 'curated',
      sort_order INTEGER NOT NULL DEFAULT 0
    )
  ''');
  db.execute('''
    CREATE TABLE meta (
      key TEXT PRIMARY KEY,
      value TEXT NOT NULL
    ) WITHOUT ROWID
  ''');
  db.execute(
    "INSERT INTO meta (key, value) VALUES ('version', 'v1'), ('schema_version', '4')",
  );
  db.execute(
    'INSERT INTO entries '
    '(key, word, phonetic, phonetic_uk, phonetic_us, translation, en_definition, tags, collins, oxford, exchange, example, example_zh) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
    [
      'anchor',
      'anchor',
      'ˈæŋkə(r)',
      'ˈæŋkə(r)',
      'ˈæŋkər',
      'n. 锚',
      'n. a mechanical device that prevents a vessel from moving',
      'cet4 ky',
      3,
      1,
      's:anchors/p:anchored/d:anchored/i:anchoring/3:anchors',
      'Drop the anchor.',
      '抛锚。',
    ],
  );
  db.execute(
    'INSERT INTO examples '
    '(id, entry_key, pos, sense, en, zh, source, sort_order) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?), (?, ?, ?, ?, ?, ?, ?, ?)',
    [
      1,
      'anchor',
      'n.',
      '锚',
      'Drop the anchor.',
      '抛锚。',
      'curated',
      0,
      2,
      'anchor',
      'v.',
      '固定/支撑',
      'She anchored the news broadcast.',
      '她主持了新闻播报。',
      'curated',
      1,
    ],
  );
  db.close();
  return Uint8List.fromList(gzip.encode(file.readAsBytesSync()));
}

void main() {
  group('tokenizeEnglishSentence', () {
    test('切分英文单词与标点且无缝还原原句', () {
      const sentence =
          "Don't worry—it's a well-known, fast-paced example! (OK?)";
      final tokens = tokenizeEnglishSentence(sentence);

      expect(tokens.map((t) => t.text).join(), sentence);
      expect(
        tokens.where((t) => t.isWord).map((t) => t.text).toList(),
        ["Don't", 'worry', "it's", 'a', 'well-known', 'fast-paced', 'example', 'OK'],
      );
    });

    test('识别数字字母混合词与点分缩写，纯数字仍作普通文本', () {
      const sentence =
          'In 2024, 3D printing, MP3 files and 5G phones spread across the U.S. '
          'and the U.K. (e.g. today).';
      final tokens = tokenizeEnglishSentence(sentence);

      expect(tokens.map((t) => t.text).join(), sentence);
      expect(
        tokens.where((t) => t.isWord).map((t) => t.text).toList(),
        [
          'In',
          '3D',
          'printing',
          'MP3',
          'files',
          'and',
          '5G',
          'phones',
          'spread',
          'across',
          'the',
          'U.S.',
          'and',
          'the',
          'U.K.',
          'e.g.',
          'today',
        ],
      );
      expect(
        tokens.where((t) => t.isWord).map((t) => t.text),
        isNot(contains('2024')),
      );

      const hyphenated = 'COVID-19 and Wi-Fi are common terms.';
      expect(
        tokenizeEnglishSentence(hyphenated)
            .where((t) => t.isWord)
            .map((t) => t.text)
            .toList(),
        ['COVID-19', 'and', 'Wi-Fi', 'are', 'common', 'terms'],
      );
    });
  });

  group('buildWordLookupCandidates', () {
    test('支持常见屈折变化、不规则变形、所有格与缩略词还原', () {
      expect(buildWordLookupCandidates('stories'), contains('story'));
      expect(buildWordLookupCandidates('running'), contains('run'));
      expect(buildWordLookupCandidates('making'), contains('make'));
      expect(buildWordLookupCandidates('studied'), contains('study'));
      expect(buildWordLookupCandidates('went'), contains('go'));
      expect(buildWordLookupCandidates('children'), contains('child'));
      expect(buildWordLookupCandidates("Alice’s"), contains('alice'));
      expect(buildWordLookupCandidates("don't"), contains('do'));
      expect(buildWordLookupCandidates('  take   off  '), contains('take off'));
      expect(normalizeLookupWord('Look\tForward   To'), 'look forward to');
    });

    test('保留 it\'s / that\'s 等缩略词本身并补全缺失缩略词映射', () {
      expect(normalizeLookupWord("it's"), "it's");
      expect(normalizeLookupWord("That’s"), "that's");
      expect(normalizeLookupWord("student's"), 'student');
      expect(
        buildWordLookupCandidates("it's"),
        containsAllInOrder(["it's", 'it']),
      );
      expect(
        buildWordLookupCandidates("that's"),
        containsAllInOrder(["that's", 'that']),
      );
      expect(
        buildWordLookupCandidates("there's"),
        containsAllInOrder(["there's", 'there']),
      );
      expect(buildWordLookupCandidates("mustn't"), contains('must'));
      expect(buildWordLookupCandidates("needn't"), contains('need'));
      expect(buildWordLookupCandidates("mightn't"), contains('might'));
      expect(buildWordLookupCandidates("oughtn't"), contains('ought'));
      expect(buildWordLookupCandidates("shan't"), contains('shall'));
    });

    test('现代词与点分缩写归一为小写词条 key', () {
      expect(buildWordLookupCandidates('3D').first, '3d');
      expect(buildWordLookupCandidates('MP3').first, 'mp3');
      expect(buildWordLookupCandidates('5G').first, '5g');
      expect(buildWordLookupCandidates('COVID-19').first, 'covid-19');
      expect(buildWordLookupCandidates('U.S.').first, 'u.s.');
      expect(buildWordLookupCandidates('e.g.').first, 'e.g.');
    });
  });

  group('在线词典解析', () {
    test('parseYoudaoJsonApi 解析音标、多条释义与双语例句', () {
      final parsed = parseYoudaoJsonApi('beautiful', {
        'ec': {
          'word': [
            {
              'return-phrase': {
                'l': {'i': 'beautiful'},
              },
              'ukphone': 'ˈbjuːtɪfl',
              'usphone': "'bjutɪfl",
              'trs': [
                {
                  'tr': [
                    {
                      'l': {
                        'i': ['adj. 美丽的，漂亮的；极好的'],
                      },
                    },
                  ],
                },
              ],
            },
          ],
        },
        'blng_sents_part': {
          'sentence-pair': [
            {
              'sentence': 'What a <b>beautiful</b> day!',
              'sentence-translation': '多么美好的一天！',
            },
            {
              'sentence': 'She sang a beautiful song.',
              'sentence-translation': '她唱了一首动听的歌。',
            },
          ],
        },
      });

      expect(parsed, isNotNull);
      expect(parsed!.lemma, 'beautiful');
      expect(parsed.pronunciation, "/'bjutɪfl/");
      expect(parsed.pronunciationUk, '/ˈbjuːtɪfl/');
      expect(parsed.pronunciationUs, "/'bjutɪfl/");
      expect(parsed.definition, 'adj. 美丽的，漂亮的；极好的');
      expect(parsed.partOfSpeech, 'adj.');
      expect(parsed.example, 'What a beautiful day!');
      expect(parsed.exampleTranslation, '多么美好的一天！');
      expect(parsed.examples.length, 2);
      expect(parsed.examples[1].en, 'She sang a beautiful song.');
      expect(parsed.examples[1].zh, '她唱了一首动听的歌。');
      expect(parsed.source, WordLookupSource.onlineYoudao);
    });

    test('parseYoudaoSuggest 优先精确匹配词条', () {
      final parsed = parseYoudaoSuggest('accent', {
        'data': {
          'entries': [
            {'entry': 'accents', 'explain': 'n. 口音（复数）'},
            {'entry': 'accent', 'explain': 'n. 口音；重音 vt. 强调'},
          ],
        },
      });

      expect(parsed, isNotNull);
      expect(parsed!.lemma, 'accent');
      expect(parsed.definition, 'n. 口音；重音 vt. 强调');
      expect(parsed.partOfSpeech, 'n.');
    });

    test('parseFreeDictionaryApi 映射词性并提取例句', () {
      final parsed = parseFreeDictionaryApi('approach', [
        {
          'word': 'approach',
          'phonetic': '/əˈproʊtʃ/',
          'meanings': [
            {
              'partOfSpeech': 'verb',
              'definitions': [
                {
                  'definition': 'Come near or nearer to something.',
                  'example': 'We are approaching the city.',
                },
              ],
            },
          ],
        },
      ]);

      expect(parsed, isNotNull);
      expect(parsed!.lemma, 'approach');
      expect(parsed.pronunciation, '/əˈproʊtʃ/');
      expect(parsed.definition, 'v. Come near or nearer to something.');
      expect(parsed.partOfSpeech, 'v.');
      expect(parsed.example, 'We are approaching the city.');
      expect(parsed.source, WordLookupSource.onlineDictionary);
    });
  });

  group('WordLookupService', () {
    test('本地词库命中时不触发在线请求并支持缓存', () async {
      var httpCalls = 0;
      var localCalls = 0;
      final service = WordLookupService(
        localLookup: (candidates) async {
          localCalls++;
          if (candidates.contains('run')) {
            return const LocalWordEntry(
              id: 'w:run',
              lemma: 'run',
              definition: 'v. 跑；运行',
              pronunciation: '/rʌn/',
              partOfSpeech: 'v.',
              example: 'Run fast.',
              exampleTranslation: '快跑。',
            );
          }
          return null;
        },
        httpGet: (_) async {
          httpCalls++;
          return null;
        },
      );

      final first = await service.lookup('Running');
      final second = await service.lookup('running');

      expect(first, isNotNull);
      expect(first!.lemma, 'run');
      expect(first.source, WordLookupSource.localWordbook);
      expect(second?.lemma, 'run');
      expect(localCalls, 1);
      expect(httpCalls, 0);
    });

    test('本地未命中时依次降级有道与 Free Dictionary 并缓存', () async {
      final requestedHosts = <String>[];
      final service = WordLookupService(
        localLookup: (_) async => null,
        httpGet: (uri) async {
          requestedHosts.add('${uri.host}${uri.path}');
          if (uri.host == 'dict.youdao.com' && uri.path == '/jsonapi') {
            return jsonEncode({});
          }
          if (uri.host == 'dict.youdao.com' && uri.path == '/suggest') {
            return jsonEncode({'data': {'entries': []}});
          }
          if (uri.host == 'api.dictionaryapi.dev') {
            return jsonEncode([
              {
                'word': 'serendipity',
                'phonetic': '/ˌsɛrənˈdɪpɪti/',
                'meanings': [
                  {
                    'partOfSpeech': 'noun',
                    'definitions': [
                      {'definition': 'Finding good things by chance.'},
                    ],
                  },
                ],
              },
            ]);
          }
          return null;
        },
      );

      final result = await service.lookup('serendipity');
      expect(result, isNotNull);
      expect(result!.source, WordLookupSource.onlineDictionary);
      expect(result.definition, 'n. Finding good things by chance.');
      expect(requestedHosts, [
        'dict.youdao.com/jsonapi',
        'dict.youdao.com/suggest',
        'api.dictionaryapi.dev/api/v2/entries/en/serendipity',
      ]);

      final cached = await service.lookup('serendipity');
      expect(cached?.definition, result.definition);
      expect(requestedHosts.length, 3);
    });

    test('在线词典网络不可用时抛出 WordLookupNetworkException', () async {
      final service = WordLookupService(
        localLookup: (_) async => null,
        httpGet: (_) async => throw const SocketException('offline'),
      );

      expect(
        () => service.lookup('offlineword'),
        throwsA(isA<WordLookupNetworkException>()),
      );
    });

    test('离线词典优先于持久化缓存与在线请求', () async {
      var cacheReads = 0;
      var httpCalls = 0;
      final service = WordLookupService(
        localLookup: (_) async => null,
        offlineLookup: (candidates) async => candidates.contains('open')
            ? const OfflineDictionaryEntry(
                lemma: 'open',
                definition: 'v. 打开',
                pronunciation: '/ˈoʊpən/',
              )
            : null,
        persistentCacheRead: (_) async {
          cacheReads++;
          return null;
        },
        httpGet: (_) async {
          httpCalls++;
          return null;
        },
      );

      final result = await service.lookup('opens');
      expect(result, isNotNull);
      expect(result!.source, WordLookupSource.offlineDictionary);
      expect(result.lemma, 'open');
      expect(result.pronunciation, '/ˈoʊpən/');
      expect(cacheReads, 0);
      expect(httpCalls, 0);
    });

    test('离线词典丰富字段透传且可为已收藏积累本词条补全元数据', () async {
      final db = sqlite.sqlite3.openInMemory();
      db.execute('''
        CREATE TABLE entries (
          key TEXT PRIMARY KEY,
          word TEXT NOT NULL,
          phonetic TEXT,
          phonetic_uk TEXT,
          phonetic_us TEXT,
          translation TEXT NOT NULL,
          en_definition TEXT,
          tags TEXT,
          collins INTEGER NOT NULL DEFAULT 0,
          oxford INTEGER NOT NULL DEFAULT 0,
          exchange TEXT,
          example TEXT,
          example_zh TEXT
        ) WITHOUT ROWID
      ''');
      db.execute('''
        CREATE TABLE examples (
          id INTEGER PRIMARY KEY,
          entry_key TEXT NOT NULL,
          pos TEXT,
          sense TEXT,
          en TEXT NOT NULL,
          zh TEXT,
          source TEXT NOT NULL DEFAULT 'curated',
          sort_order INTEGER NOT NULL DEFAULT 0
        )
      ''');
      db.execute('''
        CREATE TABLE lemmas (
          inflected TEXT PRIMARY KEY,
          lemma TEXT NOT NULL
        ) WITHOUT ROWID
      ''');
      db.execute(
        'INSERT INTO entries '
        '(key, word, phonetic, phonetic_uk, phonetic_us, translation, en_definition, tags, collins, oxford, exchange, example, example_zh) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        [
          'anchor',
          'anchor',
          'ˈæŋkə(r)',
          'ˈæŋkə(r)',
          'ˈæŋkər',
          'n. 锚',
          'n. a mechanical device that prevents a vessel from moving',
          'cet4 ky',
          3,
          1,
          's:anchors/p:anchored/d:anchored/i:anchoring/3:anchors',
          'Drop the anchor.',
          '抛锚。',
        ],
      );
      db.execute(
        'INSERT INTO examples '
        '(id, entry_key, pos, sense, en, zh, source, sort_order) '
        'VALUES (?, ?, ?, ?, ?, ?, ?, ?), (?, ?, ?, ?, ?, ?, ?, ?)',
        [
          1,
          'anchor',
          'n.',
          '锚',
          'Drop the anchor.',
          '抛锚。',
          'curated',
          0,
          2,
          'anchor',
          'v.',
          '固定/支撑',
          'She anchored the news broadcast.',
          '她主持了新闻播报。',
          'curated',
          1,
        ],
      );
      final dict = OfflineDictionary.fromDatabase(db);
      addTearDown(() {
        dict.dispose();
        db.close();
      });

      final serviceOffline = WordLookupService(
        localLookup: (_) async => null,
        offlineDictionary: dict,
      );
      final offlineRes = await serviceOffline.lookup('anchor');
      expect(offlineRes, isNotNull);
      expect(offlineRes!.source, WordLookupSource.offlineDictionary);
      expect(offlineRes.pronunciationUk, '/ˈæŋkə(r)/');
      expect(offlineRes.pronunciationUs, '/ˈæŋkər/');
      expect(offlineRes.hasDualPronunciation, isTrue);
      expect(offlineRes.examples.length, 2);
      expect(offlineRes.examples[1].senseLabel, 'v. 固定/支撑');
      expect(
        offlineRes.englishDefinition,
        'n. a mechanical device that prevents a vessel from moving',
      );
      expect(offlineRes.examTags, ['四级', '考研']);
      expect(offlineRes.collinsStars, 3);
      expect(offlineRes.isOxford3000, isTrue);
      expect(offlineRes.wordForms, contains('复数 anchors'));
      expect(offlineRes.example, 'Drop the anchor.');
      expect(offlineRes.exampleTranslation, '抛锚。');

      final serviceLocal = WordLookupService(
        localLookup: (_) async => const LocalWordEntry(
          id: 'saved-1',
          lemma: 'anchor',
          definition: 'n. 我的自定义释义',
        ),
        offlineDictionary: dict,
      );
      final localRes = await serviceLocal.lookup('anchor');
      expect(localRes, isNotNull);
      expect(localRes!.source, WordLookupSource.localWordbook);
      expect(localRes.localWordId, 'saved-1');
      expect(localRes.definition, 'n. 我的自定义释义');
      expect(localRes.pronunciationUk, '/ˈæŋkə(r)/');
      expect(localRes.pronunciationUs, '/ˈæŋkər/');
      expect(localRes.examples.length, 2);
      expect(localRes.examTags, ['四级', '考研']);
      expect(localRes.collinsStars, 3);
      expect(localRes.isOxford3000, isTrue);
      expect(localRes.wordForms, contains('复数 anchors'));
      expect(
        localRes.englishDefinition,
        'n. a mechanical device that prevents a vessel from moving',
      );
      expect(localRes.example, 'Drop the anchor.');
      expect(localRes.exampleTranslation, '抛锚。');
    });

    test('本地收藏词条在离线词典未加载时异步补全字段', () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'word-lookup-enrich-',
      );
      final gzBytes = await _buildGzippedOfflineDict(tempDir);
      final dict = OfflineDictionary(
        assetLoader: () async => gzBytes,
        storageDirectory: tempDir.path,
        versionTag: 'v1',
      );
      addTearDown(() async {
        dict.dispose();
        await tempDir.delete(recursive: true);
      });
      expect(dict.isLoaded, isFalse);

      final service = WordLookupService(
        localLookup: (_) async => const LocalWordEntry(
          id: 'saved-anchor',
          lemma: 'anchor',
          definition: 'n. 我的自定义释义',
        ),
        offlineDictionary: dict,
      );
      // 词典未加载时 peekSync 不返回未补全结果，交给异步 lookup 补全。
      expect(service.peekSync('anchor'), isNull);
      final result = await service.lookup('anchor');
      expect(result, isNotNull);
      expect(result!.source, WordLookupSource.localWordbook);
      expect(result.definition, 'n. 我的自定义释义');
      expect(dict.isLoaded, isTrue);
      expect(service.peekSync('anchor')?.source, WordLookupSource.localWordbook);
      expect(result.pronunciationUk, '/ˈæŋkə(r)/');
      expect(result.pronunciationUs, '/ˈæŋkər/');
      expect(result.examTags, ['四级', '考研']);
      expect(result.examples, hasLength(2));
      expect(result.wordForms, contains('复数 anchors'));
    });

    test('内存缓存按 LRU 淘汰超出容量的词条', () async {
      final calls = <String, int>{};
      final service = WordLookupService(
        cacheCapacity: 2,
        localLookup: (candidates) async {
          final word = candidates.first;
          calls[word] = (calls[word] ?? 0) + 1;
          return LocalWordEntry(
            id: 'w:$word',
            lemma: word,
            definition: 'n. $word',
          );
        },
      );

      await service.lookup('alpha');
      await service.lookup('beta');
      // 再次访问 alpha，使其成为最近使用；beta 成为最久未使用
      await service.lookup('alpha');
      expect(calls['alpha'], 1);

      await service.lookup('gamma');
      expect(calls['gamma'], 1);

      // alpha 仍在缓存中
      await service.lookup('alpha');
      expect(calls['alpha'], 1);
      // beta 已被淘汰，需要重新查询
      await service.lookup('beta');
      expect(calls['beta'], 2);
    });

    test('持久化缓存命中跳过联网，在线命中时异步回写持久化缓存', () async {
      var httpCalls = 0;
      final written = <String, WordLookupResult>{};
      final service = WordLookupService(
        localLookup: (_) async => null,
        persistentCacheRead: (candidates) async {
          if (candidates.contains('persisted')) {
            return const WordLookupResult(
              query: 'persisted',
              lemma: 'persisted',
              definition: 'adj. 持久化的',
              source: WordLookupSource.onlineYoudao,
            );
          }
          return null;
        },
        persistentCacheWrite: (key, result) async {
          written[key] = result;
        },
        httpGet: (uri) async {
          httpCalls++;
          if (uri.host == 'dict.youdao.com' && uri.path == '/jsonapi') {
            return jsonEncode({
              'ec': {
                'word': [
                  {
                    'return-phrase': {
                      'l': {'i': 'nebulous'},
                    },
                    'trs': [
                      {
                        'tr': [
                          {
                            'l': {
                              'i': ['adj. 模糊的'],
                            },
                          },
                        ],
                      },
                    ],
                  },
                ],
              },
            });
          }
          return null;
        },
      );

      final fromCache = await service.lookup('Persisted');
      expect(fromCache, isNotNull);
      expect(fromCache!.query, 'Persisted');
      expect(fromCache.source, WordLookupSource.onlineYoudao);
      expect(httpCalls, 0);

      final fromOnline = await service.lookup('nebulous');
      expect(fromOnline?.definition, 'adj. 模糊的');
      expect(httpCalls, 1);
      await Future<void>.delayed(Duration.zero);
      expect(written['nebulous']?.definition, 'adj. 模糊的');
    });

    test('peekSync 即时命中积累本或已加载离线词典，且 invalidateWords 清除缓存', () async {
      var saved = true;
      final service = WordLookupService(
        localLookupSync: (candidates) =>
            saved && candidates.contains('focus')
                ? const LocalWordEntry(
                    id: 'w1',
                    lemma: 'focus',
                    definition: 'n. 焦点',
                  )
                : null,
        offlineLookup: (candidates) async => candidates.contains('focus')
            ? const OfflineDictionaryEntry(
                lemma: 'focus',
                definition: 'v. 聚焦（离线词典）',
              )
            : null,
      );

      final first = service.peekSync('focus');
      expect(first?.source, WordLookupSource.localWordbook);
      expect(first?.definition, 'n. 焦点');

      saved = false;
      // 未失效前仍命中内存缓存
      expect(service.peekSync('focus')?.source, WordLookupSource.localWordbook);

      service.invalidateWords(['focus']);
      expect(service.peekSync('focus'), isNull);

      final afterInvalidate = await service.lookup('focus');
      expect(afterInvalidate?.source, WordLookupSource.offlineDictionary);
      expect(afterInvalidate?.definition, 'v. 聚焦（离线词典）');
    });

    test('jsonapi 超过 hedgeDelay 未返回时并行对冲 suggest 并提前返回', () async {
      final jsonApiCompleter = Completer<String?>();
      final requestedPaths = <String>[];
      final service = WordLookupService(
        localLookup: (_) async => null,
        hedgeDelay: const Duration(milliseconds: 30),
        httpGet: (uri) {
          requestedPaths.add('${uri.host}${uri.path}');
          if (uri.path == '/jsonapi') {
            return jsonApiCompleter.future;
          }
          if (uri.path == '/suggest') {
            return Future.value(
              jsonEncode({
                'data': {
                  'entries': [
                    {'entry': 'swift', 'explain': 'adj. 迅速的'},
                  ],
                },
              }),
            );
          }
          return Future.value(null);
        },
      );

      final result = await service.lookup('swift');
      expect(result, isNotNull);
      expect(result!.definition, 'adj. 迅速的');
      expect(requestedPaths, [
        'dict.youdao.com/jsonapi',
        'dict.youdao.com/suggest',
      ]);
      jsonApiCompleter.complete(null);
    });

    test('连续失败 2 次触发按源熔断并在冷却期后恢复', () async {
      var now = DateTime.utc(2026, 12, 20, 12);
      var jsonApiCalls = 0;
      var suggestCalls = 0;
      final service = WordLookupService(
        localLookup: (_) async => null,
        clock: () => now,
        circuitBreakerCooldown: const Duration(seconds: 60),
        httpGet: (uri) async {
          if (uri.path == '/jsonapi') {
            jsonApiCalls++;
            if (now.isBefore(DateTime.utc(2026, 12, 20, 12, 2))) {
              throw const SocketException('jsonapi down');
            }
            return jsonEncode({
              'ec': {
                'word': [
                  {
                    'return-phrase': {
                      'l': {'i': uri.queryParameters['q']},
                    },
                    'trs': [
                      {
                        'tr': [
                          {
                            'l': {
                              'i': ['n. 已恢复'],
                            },
                          },
                        ],
                      },
                    ],
                  },
                ],
              },
            });
          }
          if (uri.path == '/suggest') {
            suggestCalls++;
            return jsonEncode({
              'data': {
                'entries': [
                  {
                    'entry': uri.queryParameters['q'],
                    'explain': 'n. 联想兜底',
                  },
                ],
              },
            });
          }
          return null;
        },
      );

      await service.lookup('alpha');
      await service.lookup('beta');
      expect(jsonApiCalls, 2);
      expect(suggestCalls, 2);

      // 冷却期内应跳过 jsonapi
      final duringCooldown = await service.lookup('gamma');
      expect(duringCooldown?.definition, 'n. 联想兜底');
      expect(jsonApiCalls, 2);
      expect(suggestCalls, 3);

      // 冷却期结束后恢复请求 jsonapi
      now = now.add(const Duration(minutes: 2));
      final afterCooldown = await service.lookup('delta');
      expect(afterCooldown?.definition, 'n. 已恢复');
      expect(jsonApiCalls, 3);
    });

    test('全部在线源熔断时仍强制探测以支持网络恢复', () async {
      var calls = 0;
      final now = DateTime.utc(2026, 12, 20, 12);
      final service = WordLookupService(
        localLookup: (_) async => null,
        clock: () => now,
        httpGet: (_) async {
          calls++;
          throw const SocketException('offline');
        },
      );

      await expectLater(
        () => service.lookup('one'),
        throwsA(isA<WordLookupNetworkException>()),
      );
      await expectLater(
        () => service.lookup('two'),
        throwsA(isA<WordLookupNetworkException>()),
      );
      final callsAfterTwo = calls;
      await expectLater(
        () => service.lookup('three'),
        throwsA(isA<WordLookupNetworkException>()),
      );
      expect(calls, greaterThan(callsAfterTwo));
    });

    test('Free Dictionary 对变形词并行查询原形与变形候选', () async {
      final seenUrls = <String>[];
      final service = WordLookupService(
        localLookup: (_) async => null,
        httpGet: (uri) async {
          seenUrls.add('${uri.host}${uri.path}');
          if (uri.host == 'dict.youdao.com') return '{}';
          if (uri.path.endsWith('/walks')) {
            await Future<void>.delayed(const Duration(milliseconds: 25));
            return null;
          }
          if (uri.path.endsWith('/walk')) {
            return jsonEncode([
              {
                'word': 'walk',
                'meanings': [
                  {
                    'partOfSpeech': 'verb',
                    'definitions': [
                      {'definition': 'Move at a regular pace by lifting feet.'},
                    ],
                  },
                ],
              },
            ]);
          }
          return null;
        },
      );

      final result = await service.lookup('walks');
      expect(result, isNotNull);
      expect(result!.lemma, 'walk');
      expect(
        seenUrls,
        containsAll([
          'api.dictionaryapi.dev/api/v2/entries/en/walks',
          'api.dictionaryapi.dev/api/v2/entries/en/walk',
        ]),
      );
      service.dispose();
    });

    test('池化 HttpClient 在代理配置不变时复用并在变更后重建', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((req) async {
        req.response.statusCode = HttpStatus.notFound;
        await req.response.close();
      });

      var proxyMode = ProxyMode.custom;
      var proxyUrl = 'http://127.0.0.1:${server.port}';
      var createCalls = 0;
      var resolveCalls = 0;
      var now = DateTime.utc(2026, 12, 20, 12);
      final factory = _CountingHttpClientFactory(
        onResolve: () {
          resolveCalls++;
          return (
            proxyMode: proxyMode,
            rawProxyUrl: proxyUrl,
            bypassCnDirect: false,
          );
        },
        onCreate: (snapshot, timeout) {
          createCalls++;
          final client = HttpClient()..connectionTimeout = timeout;
          client.findProxy = (_) => 'PROXY 127.0.0.1:${server.port}';
          return client;
        },
      );

      final service = WordLookupService(
        httpClientFactory: factory,
        clock: () => now,
        disableNetwork: false,
        requestTimeout: const Duration(seconds: 2),
        circuitBreakerCooldown: Duration.zero,
      );
      addTearDown(service.dispose);

      Future<void> probe(String word) async {
        try {
          await service.lookup(word);
        } on WordLookupNetworkException {
          // 本地mock server 对 HTTPS CONNECT 返回 404 会触发隧道异常，仅用于验证池化行为。
        }
      }

      await probe('alphaonly');
      expect(createCalls, 1);

      // 5s TTL 内应直接复用同一个 HttpClient，不重新读取配置
      await probe('betaonly');
      expect(createCalls, 1);
      expect(resolveCalls, 1);

      // 超过 TTL 但代理配置未变：重新检查快照但仍复用旧 HttpClient
      now = now.add(const Duration(seconds: 10));
      await probe('gammaonly');
      expect(resolveCalls, 2);
      expect(createCalls, 1);

      // 超过 TTL 且代理配置变化：重建 HttpClient
      now = now.add(const Duration(seconds: 10));
      proxyMode = ProxyMode.none;
      proxyUrl = '';
      await probe('deltaonly');
      expect(resolveCalls, 3);
      expect(createCalls, 2);
    });
  });
}

class _CountingHttpClientFactory extends AppHttpClientFactory {
  _CountingHttpClientFactory({
    required this.onResolve,
    required this.onCreate,
  }) : super(
         downloadSettingsLoader: () async => const DownloadSettings(
           proxyMode: ProxyMode.none,
           proxyUrl: '',
           bypassCnDirect: false,
           cookieMode: CookieMode.none,
           cookieBrowser: 'edge',
           cookieFile: '',
         ),
         rawProxyUrlLoader: () async => '',
       );

  final HttpProxyConfigSnapshot Function() onResolve;
  final HttpClient Function(
    HttpProxyConfigSnapshot snapshot,
    Duration connectionTimeout,
  )
  onCreate;

  @override
  Future<HttpProxyConfigSnapshot> resolveProxyConfig() async => onResolve();

  @override
  HttpClient createFromSnapshot(
    HttpProxyConfigSnapshot snapshot, {
    Duration connectionTimeout = const Duration(seconds: 15),
  }) {
    return onCreate(snapshot, connectionTimeout);
  }
}
