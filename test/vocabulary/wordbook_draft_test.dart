import 'package:bilisub_studio/vocabulary/data/import/wordbook_draft.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('扁平词表 JSON（红宝书导出格式）', () {
    const json = '''
[
  {"page": 1, "index": 1, "word": "radiate", "meaning": "vt. vi. 散发，流露；发出"},
  {"page": 1, "index": 2, "word": "radiant", "meaning": "adj. 容光焕发的"},
  {"page": 9, "index": 3, "word": "march", "meaning": "v. 行进，齐步走"},
  {"page": 9, "index": 4, "word": "March", "meaning": "n. 三月"}
]
''';

    test('parses words, meanings and part of speech', () {
      final draft = parseWordbook(content: json, fileName: '红宝书2027_原始数据.json');

      expect(draft.name, '红宝书2027');
      expect(draft.format, 'json');
      expect(draft.wordCount, 3);
      expect(draft.mergedDuplicates, 1);
      expect(draft.skipped, 0);

      final radiate = draft.words.first;
      expect(radiate.lemma, 'radiate');
      expect(radiate.partOfSpeech, 'v.');
      expect(radiate.senses.single.definition, 'vt. vi. 散发，流露；发出');
    });

    test('merges repeated lemmas into one multi-sense entry', () {
      final draft = parseWordbook(content: json, fileName: '红宝书2027_原始数据.json');
      final march = draft.words.firstWhere(
        (word) => word.normalizedLemma == 'march',
      );
      expect(march.normalizedLemma, 'march');
      expect(march.partOfSpeech, 'v.');
      expect(march.senses.map((sense) => sense.definition), [
        'v. 行进，齐步走',
        'n. 三月',
      ]);
    });

    test(
      'cleans radical characters and splits multi-part-of-spepeech meanings',
      () {
        final draft = parseWordbook(
          content: '''
        [{"word": "object", "meaning": "n. ⽬标；对象 vi. 不同意，反对"}]
        ''',
          fileName: 'book.json',
        );
        final word = draft.words.single;
        expect(word.partOfSpeech, 'n.');
        expect(word.senses.map((sense) => sense.definition), [
          'n. 目标；对象',
          'vi. 不同意，反对',
        ]);
        expect(word.senses.map((sense) => sense.partOfSpeech), ['n.', 'v.']);
      },
    );

    test('name override wins over the file name', () {
      final draft = parseWordbook(
        content: json,
        fileName: '红宝书2027_原始数据.json',
        nameOverride: '考研红宝书',
      );
      expect(draft.name, '考研红宝书');
    });
  });

  group('结构化词书 JSON', () {
    const json = '''
{
  "name": "内置格式",
  "words": [
    {
      "lemma": "adapt",
      "part_of_speech": "v.",
      "family": ["adaptation"],
      "senses": [{"definition": "适应", "example": "Adapt to it."}]
    },
    {"lemma": "adaptation", "part_of_speech": "n.", "senses": [{"definition": "改编本"}]}
  ]
}
''';

    test('keeps senses, examples and family links', () {
      final draft = parseWordbook(content: json, fileName: 'book.json');
      expect(draft.name, '内置格式');
      expect(draft.wordCount, 2);
      final adapt = draft.words.first;
      expect(adapt.senses.single.example, 'Adapt to it.');
      expect(adapt.family, ['adaptation']);
    });

    test('skips entries without a definition', () {
      final draft = parseWordbook(
        content: '{"words": [{"lemma": "void", "senses": []}, {"lemma": "keep", "senses": [{"definition": "保持"}]}]}',
        fileName: 'book.json',
      );
      expect(draft.wordCount, 1);
      expect(draft.skipped, 1);
    });
  });

  group('CSV', () {
    test('reads a UTF-8 BOM header and maps 单词 / 释义', () {
      const csv = '\uFEFF单词,释义\r\nradiate,"vt. 散发"\r\nradiant,adj. 灿烂的\r\n';
      final draft = parseWordbook(content: csv, fileName: '红宝书词表.csv');
      expect(draft.format, 'csv');
      expect(draft.wordCount, 2);
      expect(draft.words.first.lemma, 'radiate');
      expect(draft.words.first.partOfSpeech, 'v.');
      expect(draft.words.first.senses.single.definition, 'vt. 散发');
    });

    test('reads frequency, pronunciation and examples from columns', () {
      const csv =
          'word,meaning,pos,phonetic,frequency_rank,example,example_translation\n'
          'abandon,vt. 放弃,v.,/əˈbændən/,42,They abandoned the plan.,他们放弃了计划。\n';
      final draft = parseWordbook(content: csv, fileName: 'list.csv');
      final word = draft.words.single;
      expect(word.frequencyRank, 42);
      expect(word.pronunciation, '/əˈbændən/');
      expect(word.senses.single.example, 'They abandoned the plan.');
      expect(word.senses.single.exampleTranslation, '他们放弃了计划。');
    });

    test('falls back to the first two columns without a header', () {
      const csv = 'alpha,第一个\nbeta,第二个\n';
      final draft = parseWordbook(content: csv, fileName: 'list.csv');
      expect(draft.wordCount, 2);
      expect(draft.words.first.lemma, 'alpha');
      expect(draft.words.first.partOfSpeech, 'other');
    });

    test('reads tab separated files', () {
      const tsv = 'word\tmeaning\nabandon\t放弃\n';
      final draft = parseWordbook(content: tsv, fileName: 'list.tsv');
      expect(draft.format, 'tsv');
      expect(draft.words.single.lemma, 'abandon');
    });
  });

  test('throws a readable error for an empty file', () {
    expect(
      () => parseWordbook(content: '   ', fileName: 'empty.json'),
      throwsA(isA<WordbookParseException>()),
    );
  });

  test('throws a readable error for broken JSON', () {
    expect(
      () => parseWordbook(content: '[{"word": ', fileName: 'broken.json'),
      throwsA(isA<WordbookParseException>()),
    );
  });

  test('canonical part of speech groups variants together', () {
    expect(canonicalPartOfSpeech('vt. vi. 散发'), 'v.');
    expect(canonicalPartOfSpeech('n. 物体'), 'n.');
    expect(canonicalPartOfSpeech('adj. 明显的'), 'adj.');
    expect(canonicalPartOfSpeech('adv. 完全地'), 'adv.');
    expect(canonicalPartOfSpeech('det. pron. 每个'), 'det.');
    expect(canonicalPartOfSpeech('（人名）汤姆'), 'other');
  });
}
