import 'package:flutter_test/flutter_test.dart';

import 'package:bilisub_studio/vocabulary/domain/definition_lines.dart';

void main() {
  group('splitDefinitionByPartOfSpeech', () {
    test('没有词性标记时原样返回一行', () {
      final lines = splitDefinitionByPartOfSpeech('放弃；抛弃');
      expect(lines, hasLength(1));
      expect(lines.single.partOfSpeech, '');
      expect(lines.single.text, '放弃；抛弃');
      expect(lines.single.hasPartOfSpeech, isFalse);
    });

    test('单个词性把标记与释义分开', () {
      final lines = splitDefinitionByPartOfSpeech('adj. 容光焕发的；灿烂的；辐射的');
      expect(lines, hasLength(1));
      expect(lines.single.partOfSpeech, 'adj.');
      expect(lines.single.text, '容光焕发的；灿烂的；辐射的');
    });

    test('多个词性各自成行', () {
      final lines = splitDefinitionByPartOfSpeech(
        'adj. 鲜为⼈知的；难以理解的 vt. 掩盖，使模糊，使隐晦',
      );
      expect(lines, hasLength(2));
      expect(lines[0].partOfSpeech, 'adj.');
      expect(lines[0].text, '鲜为⼈知的；难以理解的');
      expect(lines[1].partOfSpeech, 'vt.');
      expect(lines[1].text, '掩盖，使模糊，使隐晦');
    });

    test('连写的 vt. vi. 归为同一组词性', () {
      final lines = splitDefinitionByPartOfSpeech(
        'vt. vi. 散发，流露；发出 (光、辐射等) vi. 呈辐射状发散 (或伸展)',
      );
      expect(lines, hasLength(2));
      expect(lines[0].partOfSpeech, 'vt. vi.');
      expect(lines[0].text, '散发，流露；发出 (光、辐射等)');
      expect(lines[1].partOfSpeech, 'vi.');
      expect(lines[1].text, '呈辐射状发散 (或伸展)');
    });

    test('三个以上词性按顺序拆分', () {
      final lines = splitDefinitionByPartOfSpeech(
        'n. 物体，物品；⽬标；对象；宾语 vi. 不同意，反对 vt. 提出…作为反对的理由',
      );
      expect(lines.map((line) => line.partOfSpeech).toList(), [
        'n.',
        'vi.',
        'vt.',
      ]);
      expect(lines[1].text, '不同意，反对');
    });

    test('不是词性的缩写不会被切开', () {
      final lines = splitDefinitionByPartOfSpeech('U.S. 美国的；etc. 等等');
      expect(lines, hasLength(1));
      expect(lines.single.partOfSpeech, '');
    });

    test('词性标记前的残留正文单独成行', () {
      final lines = splitDefinitionByPartOfSpeech('用法 n. 名词用法');
      expect(lines, hasLength(2));
      expect(lines[0].partOfSpeech, '');
      expect(lines[0].text, '用法');
      expect(lines[1].partOfSpeech, 'n.');
      expect(lines[1].text, '名词用法');
    });

    test('去掉释义首尾的分隔标点', () {
      final lines = splitDefinitionByPartOfSpeech('n. ；物品，；');
      expect(lines.single.text, '物品');
    });

    test('空字符串返回空列表', () {
      expect(splitDefinitionByPartOfSpeech('   '), isEmpty);
    });

    test('真实词书样本逐条可拆', () {
      const samples = {
        'radiate': 'vt. vi. 散发，流露；发出 (光、辐射等) vi. 呈辐射状发散 (或伸展)',
        'radical': 'adj. 根本的，彻底的；激进的 n. 激进分⼦；游离基',
        'obscure': 'adj. 鲜为⼈知的；难以理解的 vt. 掩盖，使模糊，使隐晦',
        'oblige': 'vt. (因法律或义务) 强迫，迫使 vi. vt. 帮忙，效劳',
        'according to': 'usage. 据…所说，按…所报道 usage. 依照，按照，根据',
      };
      expect(splitDefinitionByPartOfSpeech(samples['radiate']!), hasLength(2));
      expect(splitDefinitionByPartOfSpeech(samples['radical']!), hasLength(2));
      expect(splitDefinitionByPartOfSpeech(samples['obscure']!), hasLength(2));
      expect(splitDefinitionByPartOfSpeech(samples['oblige']!), hasLength(2));
      // `usage.` 不在词性表里，整段保持一行。
      expect(
        splitDefinitionByPartOfSpeech(samples['according to']!),
        hasLength(1),
      );
    });
  });
}
