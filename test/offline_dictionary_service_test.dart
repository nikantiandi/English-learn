import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bilisub_studio/services/offline_dictionary_service.dart';
import 'package:bilisub_studio/services/word_lookup_service.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _gzipTsv(String tsv) {
  return Uint8List.fromList(gzip.encode(utf8.encode(tsv)));
}

void main() {
  group('OfflineDictionary', () {
    test('解析 gzipped TSV、支持词形重定向、音标格式化与换行反转义', () async {
      const tsv =
          'E\topen\tˈoʊpən\tv. 打开\\nadj. 开着的\n'
          'E\topens\t\topen的第三人称单数\n'
          'L\topens\topen\n'
          'E\tcombination\t/ˌkɒmbɪˈneɪʃn/\tn. 组合\n';
      final dict = OfflineDictionary(
        assetLoader: () async => _gzipTsv(tsv),
      );

      expect(dict.isLoaded, isFalse);
      expect(dict.lookupSync(['open']), isNull);

      final open = await dict.lookup(['open']);
      expect(open, isNotNull);
      expect(open!.lemma, 'open');
      expect(open.pronunciation, '/ˈoʊpən/');
      expect(open.definition, 'v. 打开\nadj. 开着的');
      expect(dict.isLoaded, isTrue);

      // 重定向应优先于存根词条
      final opens = dict.lookupSync(['opens']);
      expect(opens, isNotNull);
      expect(opens!.lemma, 'open');
      expect(opens.definition, 'v. 打开\nadj. 开着的');

      // 已有斜杠的音标不重复包裹
      final combo = dict.lookupSync(['combination']);
      expect(combo?.pronunciation, '/ˌkɒmbɪˈneɪʃn/');
    });

    test('资源缺失或损坏时静默降级为空索引', () async {
      final dict = OfflineDictionary(
        assetLoader: () async => throw Exception('missing asset'),
      );

      final hit = await dict.lookup(['open']);
      expect(hit, isNull);
      expect(dict.isLoaded, isTrue);
    });

    test('真实内置 ecdict_core.tsv.gz 冒烟测试', () async {
      final file = File('assets/dictionary/ecdict_core.tsv.gz');
      expect(file.existsSync(), isTrue);
      final bytes = await file.readAsBytes();
      final dict = OfflineDictionary(
        assetLoader: () async => bytes,
      );

      final opens = await dict.lookup(buildWordLookupCandidates('opens'));
      expect(opens, isNotNull);
      expect(opens!.lemma.toLowerCase(), 'open');
      expect(opens.pronunciation, isNotNull);
      expect(opens.definition, isNotEmpty);

      final worn = await dict.lookup(buildWordLookupCandidates('worn'));
      expect(worn, isNotNull);
      expect(worn!.definition, isNotEmpty);

      final combination = await dict.lookup(
        buildWordLookupCandidates('combination'),
      );
      expect(combination, isNotNull);
      expect(combination!.lemma.toLowerCase(), 'combination');

      final dials = await dict.lookup(buildWordLookupCandidates('dials'));
      expect(dials, isNotNull);
      expect(dials!.lemma.toLowerCase(), 'dial');

      final guarantee = await dict.lookup(
        buildWordLookupCandidates('guarantee'),
      );
      expect(guarantee, isNotNull);
      expect(guarantee!.lemma.toLowerCase(), 'guarantee');
    });
  });
}
