import 'package:bilisub_studio/vocabulary/domain/learning/learning_models.dart';
import 'package:bilisub_studio/vocabulary/domain/learning/learning_question_factory.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

LearningCandidate _candidate(
  String lemma,
  String definition, {
  String pos = 'n.',
}) {
  return LearningCandidate(
    word: Word(
      id: 'w:$lemma',
      lemma: lemma,
      normalizedLemma: lemma,
      partOfSpeech: pos,
      sourceId: 'test',
      contentLicense: 'original',
    ),
    sense: Sense(id: 's:$lemma', wordId: 'w:$lemma', definition: definition),
    deckPosition: 0,
  );
}

void main() {
  group('choiceOptions 干扰项', () {
    test('优先挑拼写相近的词，而不是字母序相邻的词', () {
      final target = _candidate('objective', 'n. 目标，目的');
      final pool = [
        target,
        _candidate('object', 'n. 物体，物品'),
        _candidate('objection', 'n. 反对，异议'),
        _candidate('adjective', 'n. 形容词'),
        _candidate('banana', 'n. 香蕉'),
        _candidate('table', 'n. 桌子'),
      ];

      final choice = LearningQuestionFactory.choiceOptions(
        seed: 'session:item',
        word: target,
        pool: pool,
      );
      expect(choice, isNotNull);

      final picked = {
        for (var i = 0; i < choice!.options.length; i++)
          if (i != choice.correctIndex) choice.lemmas[i],
      };
      expect(picked, {'object', 'objection', 'adjective'});
      expect(picked, isNot(contains('banana')));
      expect(picked, isNot(contains('table')));
    });

    test('选项与英文词形一一对应，正确项指向目标词', () {
      final target = _candidate('radiate', 'vt. vi. 散发，流露');
      final pool = [
        target,
        _candidate('radiant', 'adj. 容光焕发的', pos: 'adj.'),
        _candidate('radical', 'adj. 根本的', pos: 'adj.'),
        _candidate('radiation', 'n. 辐射'),
      ];

      final choice = LearningQuestionFactory.choiceOptions(
        seed: 'session:item',
        word: target,
        pool: pool,
      )!;
      expect(choice.options, hasLength(4));
      expect(choice.lemmas, hasLength(4));
      expect(choice.options[choice.correctIndex], 'vt. vi. 散发，流露');
      expect(choice.lemmas[choice.correctIndex], 'radiate');
      expect(choice.lemmas.toSet(), hasLength(4));
    });

    test('形近词不够时用同词性的词补齐，仍然是四选一', () {
      final target = _candidate('xylophone', 'n. 木琴');
      final pool = [
        target,
        _candidate('banana', 'n. 香蕉'),
        _candidate('table', 'n. 桌子'),
        _candidate('window', 'n. 窗户'),
        _candidate('elephant', 'n. 大象'),
      ];

      final choice = LearningQuestionFactory.choiceOptions(
        seed: 'session:item',
        word: target,
        pool: pool,
      )!;
      expect(choice.options, hasLength(4));
      expect(choice.options.toSet(), hasLength(4));
      expect(choice.lemmas[choice.correctIndex], 'xylophone');
    });

    test('释义完全相同的词不会被选成干扰项', () {
      final target = _candidate('objective', 'n. 目标，目的');
      final pool = [
        target,
        _candidate('object', 'n. 目标，目的'),
        _candidate('objection', 'n. 反对，异议'),
        _candidate('adjective', 'n. 形容词'),
      ];

      final choice = LearningQuestionFactory.choiceOptions(
        seed: 'session:item',
        word: target,
        pool: pool,
      )!;
      expect(
        choice.options.where((option) => option == 'n. 目标，目的'),
        hasLength(1),
      );
    });

    test('同一个种子生成的选项稳定', () {
      final target = _candidate('objective', 'n. 目标，目的');
      final pool = [
        target,
        _candidate('object', 'n. 物体，物品'),
        _candidate('objection', 'n. 反对，异议'),
        _candidate('adjective', 'n. 形容词'),
      ];

      final first = LearningQuestionFactory.choiceOptions(
        seed: 'same-seed',
        word: target,
        pool: pool,
      )!;
      final second = LearningQuestionFactory.choiceOptions(
        seed: 'same-seed',
        word: target,
        pool: pool,
      )!;
      expect(second.options, first.options);
      expect(second.lemmas, first.lemmas);
      expect(second.correctIndex, first.correctIndex);
    });
  });

  group('optionLemmas 快照兼容', () {
    test('旧快照没有 optionLemmas 时解析为空列表', () {
      final item = LearningQueueItem.fromJson({
        'id': 'i1',
        'wordId': 'w1',
        'kind': 'meaningChoice',
        'round': 1,
        'options': ['甲', '乙'],
        'correctOptionIndex': 0,
        'submitted': true,
        'selectedOptionIndex': 1,
      });
      expect(item.optionLemmas, isEmpty);
      expect(item.answeredWrong, isTrue);
    });

    test('往返序列化保留英文词形', () {
      final item = LearningQueueItem(
        id: 'i1',
        wordId: 'w1',
        kind: LearningStepKind.meaningChoice,
        round: 1,
        options: const ['甲', '乙'],
        optionLemmas: const ['alpha', 'beta'],
        correctOptionIndex: 0,
      );
      final decoded = LearningQueueItem.fromJson(item.toJson());
      expect(decoded.optionLemmas, ['alpha', 'beta']);
    });

    test('answeredWrong 只在选错时为真', () {
      const base = LearningQueueItem(
        id: 'i1',
        wordId: 'w1',
        kind: LearningStepKind.meaningChoice,
        round: 1,
        options: ['甲', '乙'],
        correctOptionIndex: 0,
      );
      expect(base.answeredWrong, isFalse);
      expect(
        base.copyWith(submitted: true, selectedOptionIndex: 0).answeredWrong,
        isFalse,
      );
      expect(
        base.copyWith(submitted: true, selectedOptionIndex: 1).answeredWrong,
        isTrue,
      );
    });
  });
}
