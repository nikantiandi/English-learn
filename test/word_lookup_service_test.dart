import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/services/word_lookup_service.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:bilisub_studio/vocabulary/domain/read_models.dart';
import 'package:flutter_test/flutter_test.dart';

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
          ],
        },
      });

      expect(parsed, isNotNull);
      expect(parsed!.lemma, 'beautiful');
      expect(parsed.pronunciation, "/'bjutɪfl/");
      expect(parsed.definition, 'adj. 美丽的，漂亮的；极好的');
      expect(parsed.partOfSpeech, 'adj.');
      expect(parsed.example, 'What a beautiful day!');
      expect(parsed.exampleTranslation, '多么美好的一天！');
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
            return const WordDetail(
              word: Word(
                id: 'w:run',
                lemma: 'run',
                normalizedLemma: 'run',
                pronunciation: '/rʌn/',
                partOfSpeech: 'v.',
                sourceId: 'local',
                contentLicense: 'user',
              ),
              senses: [
                Sense(
                  id: 's1',
                  wordId: 'w:run',
                  definition: 'v. 跑；运行',
                  example: 'Run fast.',
                  exampleTranslation: '快跑。',
                ),
              ],
              family: [],
              progress: null,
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
  });
}
