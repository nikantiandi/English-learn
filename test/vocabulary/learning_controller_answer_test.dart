import 'package:bilisub_studio/vocabulary/application/vocabulary_controller.dart';
import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:bilisub_studio/vocabulary/data/repositories/learning_repository.dart';
import 'package:bilisub_studio/vocabulary/data/repositories/settings_repository.dart';
import 'package:bilisub_studio/vocabulary/domain/clock.dart';
import 'package:bilisub_studio/vocabulary/domain/learning/learning_models.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:bilisub_studio/vocabulary/services/pronunciation_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakePronunciationService implements PronunciationService {
  final List<String> spoken = [];
  int stopCount = 0;

  @override
  Future<void> speak(String text) async {
    spoken.add(text);
  }

  @override
  Future<void> stop() async {
    stopCount++;
  }

  @override
  void dispose() {}
}

const _seed = '''
{
  "version": 1,
  "name": "测试词书",
  "license": "original",
  "words": [
    {
      "lemma": "abandon",
      "part_of_speech": "v.",
      "frequency_rank": 1000,
      "senses": [{"definition": "放弃", "example": "They abandon it.", "example_translation": "他们放弃它。"}]
    },
    {
      "lemma": "ability",
      "part_of_speech": "n.",
      "frequency_rank": 800,
      "senses": [{"definition": "能力"}]
    }
  ]
}
''';

Future<LearningQueueItem> _advanceUntil(
  VocabularyController controller,
  LearningStepKind kind, {
  int maxSteps = 12,
}) async {
  for (var step = 0; step < maxSteps; step++) {
    final item = controller.currentLearningItem!;
    if (item.kind == kind) return item;
    switch (item.kind) {
      case LearningStepKind.meaningChoice:
        await controller.answerMeaningChoice(item.correctOptionIndex!);
      case LearningStepKind.wordCard:
        await controller.answerLearningCard(true);
      case LearningStepKind.lemmaRecall:
        await controller.answerLemmaRecall(true);
      case LearningStepKind.delayedRecall:
        await controller.answerDelayedRecall(true);
      case LearningStepKind.spelling:
        await controller.answerSpelling(controller.currentLearningWord!.lemma);
      case LearningStepKind.finalTest:
        await controller.answerFinalTest(true);
    }
    await controller.advanceLearning();
  }
  fail('没有在 $maxSteps 步内出现 $kind');
}

void main() {
  late VocabularyDatabase db;
  late _FakePronunciationService speaker;
  late VocabularyController controller;
  final now = DateTime(2026, 11, 21, 9);

  setUp(() async {
    db = VocabularyDatabase(NativeDatabase.memory());
    speaker = _FakePronunciationService();
    await SettingsRepository(db).save(
      VocabularySettings.defaults().copyWith(
        dailyNewGoal: 2,
        learnBatchSize: 2,
      ),
    );
    controller = VocabularyController(
      db: db,
      clock: FixedClock(now),
      pronunciation: speaker,
    );
    await controller.init();
    await controller.importWordbook(
      fileName: '测试词书.json',
      content: _seed,
    );
    await controller.startLearning();
  });

  tearDown(() {
    controller.dispose();
  });

  test('a hint suppresses the streak but not correctness', () async {
    await controller.revealLearningHint();
    expect(controller.currentLearningItem!.hintUsed, isTrue);

    final item = controller.currentLearningItem!;
    await controller.answerMeaningChoice(item.correctOptionIndex!);

    expect(controller.learningFeedback, isNotNull);
    expect(controller.learningFeedback!.wasCorrect, isTrue);
    expect(controller.learningFeedback!.counted, isFalse);
    expect(controller.learningFeedback!.consecutiveCorrect, 0);
    final progress = await LearningRepository(
      db,
    ).loadProgressFor({item.wordId});
    expect(progress[item.wordId]!.consecutiveCorrect, 0);

    await controller.closeLearning();
    await controller.startLearning();
    expect(controller.currentLearningItem!.id, item.id);
    expect(controller.learningFeedback!.counted, isFalse);
  });

  test('an unhinted correct choice increments and unknown clears the streak',
      () async {
    final item = controller.currentLearningItem!;
    await controller.answerMeaningChoice(item.correctOptionIndex!);

    expect(controller.learningFeedback!.counted, isTrue);
    expect(controller.learningFeedback!.consecutiveCorrect, 1);

    await controller.advanceLearning();
    final next = controller.currentLearningItem!;
    expect(next.kind, LearningStepKind.meaningChoice);
    expect(next.wordId, isNot(item.wordId));

    // 点「不认识，先看释义」一样算作答错并展示答案。
    await controller.answerMeaningUnknown();
    expect(controller.learningFeedback!.wasCorrect, isFalse);
    expect(controller.learningFeedback!.consecutiveCorrect, 0);
    expect(controller.currentLearningItem!.answeredWrong, isTrue);
  });

  test('word without example uses lemmaRecall at level 1', () async {
    final lemmaCard = await _advanceUntil(
      controller,
      LearningStepKind.lemmaRecall,
    );
    expect(controller.currentLearningWord!.lemma, 'ability');
    expect(lemmaCard.round, 2);

    await controller.answerLemmaRecall(false);
    final after = await LearningRepository(
      db,
    ).loadProgressFor({lemmaCard.wordId});
    expect(after[lemmaCard.wordId]!.consecutiveCorrect, 0);
  });

  test('spelling accepts trimmed case-insensitive input and honors hints',
      () async {
    controller.settings = controller.settings.copyWith(
      learnSpellingEnabled: true,
    );
    await controller.closeLearning();
    await controller.abandonLearning();
    await controller.startLearning();

    final spellingItem = await _advanceUntil(
      controller,
      LearningStepKind.spelling,
    );
    final wordId = spellingItem.wordId;
    final before = await LearningRepository(db).loadProgressFor({wordId});
    final priorCorrect = before[wordId]!.consecutiveCorrect;
    expect(priorCorrect, greaterThan(0));

    await controller.revealLearningHint();
    await controller.answerSpelling(' Abandon ');
    expect(controller.learningFeedback!.wasCorrect, isTrue);
    expect(controller.learningFeedback!.counted, isFalse);
    expect(controller.learningFeedback!.consecutiveCorrect, priorCorrect);
  });

  test('markCurrentLearningWordKnown exits queue and records known state',
      () async {
    final firstWordId = controller.currentLearningWord!.wordId;
    await controller.markCurrentLearningWordKnown();

    final progress = await LearningRepository(db).loadProgressFor({firstWordId});
    expect(progress[firstWordId]!.curriculumState, CurriculumState.known);
    expect(controller.currentLearningWord!.lemma, 'ability');
    expect(controller.today!.knownCount, 1);
  });

  test('autoPlayPronunciation skips meaning-to-word prompts until answered',
      () async {
    await controller.closeLearning();
    await controller.abandonLearning();
    await controller.updateSettings(
      controller.settings.copyWith(autoPlayPronunciation: true),
    );
    speaker.spoken.clear();

    await controller.startLearning();
    // Level 0 (meaningChoice) 自动朗读 abandon。
    expect(speaker.spoken, ['abandon']);

    // 答对 abandon -> 进入 ability (meaningChoice) -> 自动朗读 ability。
    await controller.answerMeaningChoice(
      controller.currentLearningItem!.correctOptionIndex!,
    );
    await controller.advanceLearning();
    expect(speaker.spoken, ['abandon', 'ability']);

    // 答对 ability -> 下一题是 abandon (delayedRecall，有英文) -> 自动朗读。
    await controller.answerMeaningChoice(
      controller.currentLearningItem!.correctOptionIndex!,
    );
    await controller.advanceLearning();
    expect(speaker.spoken.last, 'abandon');

    // 答对 abandon -> 下一题是 ability (lemmaRecall，看中想英！绝不能提前播音！)。
    await controller.answerDelayedRecall(true);
    await controller.advanceLearning();
    expect(controller.currentLearningItem!.kind, LearningStepKind.lemmaRecall);
    expect(speaker.spoken.length, 3);

    // 作答 lemmaRecall 后才朗读 ability 答案。
    await controller.answerLemmaRecall(true);
    expect(speaker.spoken, ['abandon', 'ability', 'abandon', 'ability']);
  });

  test('answering every card correctly completes both words with FSRS',
      () async {
    var guard = 0;
    while (controller.learningSession != null && guard < 40) {
      guard++;
      final item = controller.currentLearningItem!;
      switch (item.kind) {
        case LearningStepKind.meaningChoice:
          await controller.answerMeaningChoice(item.correctOptionIndex!);
        case LearningStepKind.wordCard:
          await controller.answerLearningCard(true);
        case LearningStepKind.lemmaRecall:
          await controller.answerLemmaRecall(true);
        case LearningStepKind.delayedRecall:
          await controller.answerDelayedRecall(true);
        case LearningStepKind.spelling:
          await controller.answerSpelling(
            controller.currentLearningWord!.lemma,
          );
        case LearningStepKind.finalTest:
          await controller.answerFinalTest(true);
      }
      await controller.advanceLearning();
    }

    expect(controller.learningSession, isNull);
    expect(controller.learningSummary, isNotNull);
    final summary = controller.learningSummary!;
    expect(summary.entries.length, 2);
    expect(summary.scoredCount, 6);
    expect(summary.correctCount, 6);
    for (final entry in summary.entries) {
      expect(entry.scoredCount, 3);
      expect(entry.correctCount, 3);
      expect(entry.consecutiveCorrect, 3);
      expect(entry.baseLearningComplete, isTrue);
      expect(entry.intervalDays, greaterThanOrEqualTo(1));
      expect(entry.dueAt, isNotNull);
    }

    final progressMap = await LearningRepository(
      db,
    ).loadProgressFor(summary.entries.map((e) => e.wordId).toSet());
    for (final p in progressMap.values) {
      expect(p.fsrsStability, greaterThan(0));
      expect(p.fsrsDifficulty, inInclusiveRange(1.0, 10.0));
      expect(p.fsrsState, FsrsState.review);
    }

    expect(controller.dueReviewCount, 0);
    expect(controller.today!.learnedCount, 2);
  });

  test(
    '10-word session runs through 4-5 word sliding window, refills on markKnown, '
    'filters external known words on resume, and completes all words',
    () async {
      final wordsJson = [
        for (var i = 1; i <= 10; i++)
          '{"lemma": "word$i", "part_of_speech": "n.", "frequency_rank": ${i * 100}, '
              '"senses": [{"definition": "释义$i"}]}',
      ].join(',');
      final tenSeed =
          '{"version":1,"name":"十词测试","license":"original","words":[$wordsJson]}';

      await controller.closeLearning();
      await controller.abandonLearning();
      await controller.updateSettings(
        controller.settings.copyWith(dailyNewGoal: 10, learnBatchSize: 10),
      );
      await controller.importWordbook(fileName: '十词测试.json', content: tenSeed);
      await controller.startLearning();

      final initial = controller.learningSession!;
      expect(initial.targetCount, 10);
      expect(initial.queue.length, 4);
      expect(initial.pendingWordIds.length, 6);
      // 只有真正滑到队首的词才计入今日已引入，待入队词不会提前消耗额度。
      expect(controller.today!.introducedToday, 1);

      // 第 1 词标熟 → 立刻从待入队池补进第 5 词。
      await controller.markCurrentLearningWordKnown();
      expect(controller.learningSession!.knownWordIds.length, 1);
      expect(controller.learningSession!.queue.length, 4);
      expect(controller.learningSession!.pendingWordIds.length, 5);

      // 暂停会话，在词库里把待入队池里的最后一个词也标熟，再恢复会话。
      final pendingLastId = controller.learningSession!.pendingWordIds.last;
      await controller.closeLearning();
      await controller.setWordStatus(pendingLastId, CurriculumState.known);

      await controller.startLearning();
      expect(
        controller.learningSession!.pendingWordIds.contains(pendingLastId),
        isFalse,
      );

      // 答错当前词（点「不认识」）→ 返回 nextGapCards 落在 2–3。
      await controller.answerMeaningUnknown();
      expect(controller.learningFeedback!.wasCorrect, isFalse);
      expect(
        controller.learningFeedback!.nextGapCards,
        inInclusiveRange(2, 3),
      );
      await controller.advanceLearning();

      // 跑完剩余全部词，验证顺利结算。
      var guard = 0;
      while (controller.learningSession != null && guard < 80) {
        guard++;
        final item = controller.currentLearningItem!;
        switch (item.kind) {
          case LearningStepKind.meaningChoice:
            await controller.answerMeaningChoice(item.correctOptionIndex!);
          case LearningStepKind.wordCard:
            await controller.answerLearningCard(true);
          case LearningStepKind.lemmaRecall:
            await controller.answerLemmaRecall(true);
          case LearningStepKind.delayedRecall:
            await controller.answerDelayedRecall(true);
          case LearningStepKind.spelling:
            await controller.answerSpelling(
              controller.currentLearningWord!.lemma,
            );
          case LearningStepKind.finalTest:
            await controller.answerFinalTest(true);
        }
        await controller.advanceLearning();
      }

      expect(controller.learningSession, isNull);
      expect(controller.learningSummary, isNotNull);
      expect(controller.learningSummary!.completedCount, 8);
      expect(controller.learningSummary!.knownCount, 2);
    },
  );

  test(
    'continuous daily stream loads full dailyNewGoal beyond learnBatchSize, '
    'supports mid-stream append and early summary without losing untouched words',
    () async {
      final wordsJson = [
        for (var i = 1; i <= 18; i++)
          '{"lemma": "stream$i", "part_of_speech": "n.", "frequency_rank": ${i * 100}, '
              '"senses": [{"definition": "连流释义$i"}]}',
      ].join(',');
      final streamSeed =
          '{"version":1,"name":"连续流词书","license":"original","words":[$wordsJson]}';

      await controller.closeLearning();
      await controller.abandonLearning();
      // 每日目标 15，但 learnBatchSize 仍是 10 → 常规学习不再被 10 词截断！
      await controller.updateSettings(
        controller.settings.copyWith(dailyNewGoal: 15, learnBatchSize: 10),
      );
      await controller.importWordbook(
        fileName: '连续流词书.json',
        content: streamSeed,
      );
      await controller.startLearning();

      expect(controller.learningSession!.targetCount, 15);
      expect(controller.learningSession!.queue.length, 4);
      expect(controller.learningSession!.pendingWordIds.length, 11);

      // 标熟 1 词后即可随时点「结算小结」，只总结碰过的词，其余 14 词保持未学！
      await controller.markCurrentLearningWordKnown();
      expect(controller.learningSession!.finishedCount, 1);

      await controller.finishLearningEarly();
      expect(controller.learningSession, isNull);
      expect(controller.learningSummary, isNotNull);
      expect(controller.learningSummary!.entries.length, 1);
      expect(controller.learningSummary!.knownCount, 1);
      // 剩余未触碰的词仍可继续学习。
      controller.closeLearningSummary();
      await controller.startLearning();
      expect(controller.learningSession, isNotNull);

      // 测试「流内直接追加新词」：缩小目标使 pendingWordIds 为空，再原地追加 3 词。
      await controller.abandonLearning();
      await controller.updateSettings(
        controller.settings.copyWith(dailyNewGoal: 4, learnBatchSize: 3),
      );
      await controller.startLearning();
      expect(controller.learningSession!.pendingWordIds, isEmpty);
      expect(controller.canAppendMoreLearning, isTrue);

      final beforeTarget = controller.learningSession!.targetCount;
      final beforeQueueLen = controller.learningSession!.queue.length;
      await controller.appendMoreLearningWords();
      final afterSession = controller.learningSession!;
      expect(afterSession.targetCount, beforeTarget + 3);
      // 新增的 3 个词优先补满 4 词窗口，其余留在 pendingWordIds。
      expect(
        (afterSession.queue.length - beforeQueueLen) +
            afterSession.pendingWordIds.length,
        3,
      );
    },
  );
}
