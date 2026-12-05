import 'dart:math' as math;

import 'learning_models.dart';

/// 四选一的出题器。
///
/// 干扰项不再随机抽词：优先挑**拼写相近**的词（`object` / `objection` /
/// `objectify`），这样四个选项才是真正的辨析题；找不到足够形近词时
/// 再退回「同词性 + 字母序」兜底，保证永远是四选一。
abstract final class LearningQuestionFactory {
  /// 四选一：正确释义 + 3 个干扰项。
  static LearningQueueItem? meaningChoice({
    required String sessionId,
    required String itemId,
    required LearningCandidate word,
    required List<LearningCandidate> distractorPool,
    int round = 1,
  }) {
    final choice = choiceOptions(
      seed: '$sessionId:$itemId',
      word: word,
      pool: distractorPool,
    );
    if (choice == null) return null;
    return LearningQueueItem(
      id: itemId,
      wordId: word.word.id,
      kind: LearningStepKind.meaningChoice,
      round: round,
      options: choice.options,
      optionLemmas: choice.lemmas,
      correctOptionIndex: choice.correctIndex,
    );
  }

  /// 生成一组四选一的选项。学习与复习共用。
  ///
  /// 返回的 `lemmas` 与 `options` 一一对应，答错后用来显示每个选项
  /// 对应的英文单词。
  static ({
    List<String> options,
    int correctIndex,
    List<String> lemmas,
  })?
  choiceOptions({
    required String seed,
    required LearningCandidate word,
    required List<LearningCandidate> pool,
  }) {
    final correct = word.sense.definition.trim();
    if (correct.isEmpty) return null;

    final distractors = _pickDistractors(
      target: word,
      pool: pool,
      count: 3,
      excludeDefinition: _normalize(correct),
    );
    if (distractors.isEmpty) return null;

    final options = <String>[
      correct,
      ...distractors.map((candidate) => candidate.sense.definition.trim()),
    ];
    final lemmas = <String>[
      word.word.lemma,
      ...distractors.map((candidate) => candidate.word.lemma),
    ];

    final indices = List<int>.generate(options.length, (index) => index);
    final shuffleSeed = _fnv1a(seed) & 0x7fffffff;
    indices.shuffle(math.Random(shuffleSeed));

    return (
      options: List<String>.unmodifiable([
        for (final index in indices) options[index],
      ]),
      correctIndex: indices.indexOf(0),
      lemmas: List<String>.unmodifiable([
        for (final index in indices) lemmas[index],
      ]),
    );
  }

  /// 挑 [count] 个与目标词拼写相近的干扰项。
  static List<LearningCandidate> _pickDistractors({
    required LearningCandidate target,
    required List<LearningCandidate> pool,
    required int count,
    required String excludeDefinition,
  }) {
    final targetLemma = target.word.lemma.trim().toLowerCase();
    final cutoff = _cutoffFor(targetLemma.length);
    final seenDefinitions = <String>{excludeDefinition};
    final scored = <_Scored>[];

    for (final candidate in pool) {
      if (candidate.word.id == target.word.id) continue;
      final definition = candidate.sense.definition.trim();
      if (definition.isEmpty) continue;
      final lemma = candidate.word.lemma.trim().toLowerCase();
      if (lemma.isEmpty || lemma == targetLemma) continue;
      if ((lemma.length - targetLemma.length).abs() > cutoff) continue;

      final distance = _editDistance(lemma, targetLemma, cutoff);
      if (distance > cutoff) continue;
      if (!seenDefinitions.add(_normalize(definition))) continue;

      scored.add(
        _Scored(
          candidate: candidate,
          distance: distance,
          commonPrefix: _commonPrefixLength(lemma, targetLemma),
        ),
      );
    }

    scored.sort((a, b) {
      // 拼写距离最近 → 公共前缀更长 → 同词性 → 稳定 id 顺序。
      final byDistance = a.distance.compareTo(b.distance);
      if (byDistance != 0) return byDistance;
      final byPrefix = b.commonPrefix.compareTo(a.commonPrefix);
      if (byPrefix != 0) return byPrefix;
      final aSamePos =
          a.candidate.word.partOfSpeech == target.word.partOfSpeech ? 0 : 1;
      final bSamePos =
          b.candidate.word.partOfSpeech == target.word.partOfSpeech ? 0 : 1;
      if (aSamePos != bSamePos) return aSamePos.compareTo(bSamePos);
      return a.candidate.word.id.compareTo(b.candidate.word.id);
    });

    final picked = scored.take(count).map((item) => item.candidate).toList();

    // 形近词不够（短词、生僻词）时用同词性的词补齐，避免凑不满四个选项。
    if (picked.length < count) {
      final pickedIds = {
        target.word.id,
        for (final candidate in picked) candidate.word.id,
      };
      final fallback = pool
          .where(
            (candidate) =>
                !pickedIds.contains(candidate.word.id) &&
                candidate.sense.definition.trim().isNotEmpty,
          )
          .toList()
        ..sort((a, b) {
          final aSamePos =
              a.word.partOfSpeech == target.word.partOfSpeech ? 0 : 1;
          final bSamePos =
              b.word.partOfSpeech == target.word.partOfSpeech ? 0 : 1;
          if (aSamePos != bSamePos) return aSamePos.compareTo(bSamePos);
          return a.word.id.compareTo(b.word.id);
        });
      for (final candidate in fallback) {
        if (picked.length >= count) break;
        if (!seenDefinitions.add(_normalize(candidate.sense.definition))) {
          continue;
        }
        picked.add(candidate);
      }
    }

    return List<LearningCandidate>.unmodifiable(picked);
  }

  /// 搜索形近词的编辑距离上限，只用来控制计算量。
  ///
  /// 宁可比「严格形近」放宽一点：只要池子里有更近的词，排序会先取到它；
  /// 阈值定太死会让 `abandon` 这种词一个候选都没有，反而退回字母序兜底。
  static int _cutoffFor(int length) {
    if (length <= 4) return 2;
    if (length <= 7) return 3;
    return 4;
  }

  /// 带上限的编辑距离；超过 [cutoff] 直接返回 `cutoff + 1`。
  static int _editDistance(String a, String b, int cutoff) {
    if (a == b) return 0;
    final la = a.length;
    final lb = b.length;
    if ((la - lb).abs() > cutoff) return cutoff + 1;

    var previous = List<int>.generate(lb + 1, (index) => index);
    var current = List<int>.filled(lb + 1, 0);
    for (var i = 1; i <= la; i++) {
      current[0] = i;
      var rowMin = i;
      for (var j = 1; j <= lb; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        var value = previous[j - 1] + cost;
        final deleteCost = previous[j] + 1;
        if (deleteCost < value) value = deleteCost;
        final insertCost = current[j - 1] + 1;
        if (insertCost < value) value = insertCost;
        current[j] = value;
        if (value < rowMin) rowMin = value;
      }
      if (rowMin > cutoff) return cutoff + 1;
      final swap = previous;
      previous = current;
      current = swap;
    }
    return previous[lb];
  }

  static int _commonPrefixLength(String a, String b) {
    final limit = math.min(a.length, b.length);
    var index = 0;
    while (index < limit && a.codeUnitAt(index) == b.codeUnitAt(index)) {
      index++;
    }
    return index;
  }

  static int _fnv1a(String value) {
    var hash = 0x811c9dc5;
    for (final codeUnit in value.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return hash;
  }

  static String _normalize(String value) {
    return value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }
}

class _Scored {
  const _Scored({
    required this.candidate,
    required this.distance,
    required this.commonPrefix,
  });

  final LearningCandidate candidate;
  final int distance;
  final int commonPrefix;
}
