import 'dart:convert';

import 'package:bilisub_studio/vocabulary/application/vocabulary_controller.dart';
import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:bilisub_studio/vocabulary/data/mappers/progress_mapper.dart';
import 'package:bilisub_studio/vocabulary/data/repositories/settings_repository.dart';
import 'package:bilisub_studio/vocabulary/domain/clock.dart';
import 'package:bilisub_studio/vocabulary/domain/learning/learning_models.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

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
      "senses": [{"definition": "放弃", "example": "They abandon it."}]
    },
    {
      "lemma": "ability",
      "part_of_speech": "n.",
      "frequency_rank": 800,
      "senses": [{"definition": "能力"}]
    },
    {
      "lemma": "able",
      "part_of_speech": "adj.",
      "frequency_rank": 500,
      "senses": [{"definition": "能够的"}]
    }
  ]
}
''';

void main() {
  late VocabularyDatabase db;
  late VocabularyController controller;
  final now = DateTime(2026, 11, 21, 9);

  setUp(() async {
    db = VocabularyDatabase(NativeDatabase.memory());
    await SettingsRepository(db).save(
      VocabularySettings.defaults().copyWith(
        dailyNewGoal: 2,
        learnBatchSize: 2,
      ),
    );
    controller = VocabularyController(db: db, clock: FixedClock(now));
    await controller.init();
    await controller.importWordbook(
      fileName: '测试词书.json',
      content: _seed,
    );
  });

  tearDown(() {
    controller.dispose();
  });

  test('start queues one level-0 choice per word and introduces only the head',
      () async {
    await controller.startLearning();

    expect(controller.learningError, isNull);
    expect(controller.learningSession, isNotNull);
    expect(controller.learningSession!.targetCount, 2);
    expect(controller.learningSession!.queue.length, 2);
    expect(
      controller.currentLearningItem!.kind,
      LearningStepKind.meaningChoice,
    );
    expect(controller.currentLearningItem!.round, 1);
    expect(controller.currentLearningWord!.lemma, 'abandon');
    expect(controller.today!.introducedToday, 1);
    expect(controller.hasActiveLearningSession, isTrue);
    expect(controller.pendingLearningCount, 1);

    final sessions = await db.select(db.studySessions).get();
    expect(sessions.single.status, SessionStatus.active.name);
    expect(sessions.single.cursor, 0);
    final events = await db.select(db.studyEvents).get();
    expect(events.single.eventType, 'introduced');
  });

  test('answering pushes level-1 card (delayedRecall when example exists)',
      () async {
    await controller.startLearning();
    final first = controller.currentLearningItem!;
    await controller.answerMeaningChoice(first.correctOptionIndex!);

    expect(controller.currentLearningItem!.id, first.id);
    expect(controller.currentLearningItem!.submitted, isTrue);
    final tail = controller.learningSession!.queue.last;
    expect(tail.wordId, first.wordId);
    expect(tail.round, 2);
    expect(tail.kind, LearningStepKind.delayedRecall);
    expect(tail.submitted, isFalse);

    await controller.advanceLearning();
    expect(controller.currentLearningWord!.lemma, 'ability');
    expect(controller.currentLearningItem!.round, 1);
  });

  test('advancing to the next word introduces it on the next summary refresh',
      () async {
    await controller.startLearning();
    final first = controller.currentLearningItem!;
    await controller.answerMeaningChoice(first.correctOptionIndex!);
    await controller.advanceLearning();

    expect(controller.currentLearningWord!.lemma, 'ability');
    expect(controller.today!.introducedToday, 1);

    await controller.closeLearning();
    expect(controller.today!.introducedToday, 2);
    expect(controller.pendingLearningCount, 2);
  });

  test('closing saves locally and starting resumes the same active session',
      () async {
    await controller.startLearning();
    final sessionId = controller.learningSession!.id;
    final headId = controller.currentLearningItem!.id;
    await controller.closeLearning();

    expect(controller.learningSession, isNull);
    expect(controller.hasActiveLearningSession, isTrue);
    await controller.startLearning();
    expect(controller.learningSession!.id, sessionId);
    expect(controller.currentLearningItem!.id, headId);
  });

  test('resuming an answered card rebuilds the feedback panel', () async {
    await controller.startLearning();
    final item = controller.currentLearningItem!;
    await controller.answerMeaningChoice(item.correctOptionIndex!);
    await controller.closeLearning();

    await controller.startLearning();
    expect(controller.currentLearningItem!.submitted, isTrue);
    expect(controller.learningFeedback, isNotNull);
    expect(controller.learningFeedback!.itemId, item.id);
    expect(controller.learningFeedback!.wasCorrect, isTrue);
    expect(controller.learningFeedback!.consecutiveCorrect, 1);
  });

  test('continuation preserves consecutiveCorrect level when rebuilding session',
      () async {
    final words = await db.select(db.words).get();
    final abandon = words.firstWhere((w) => w.lemma == 'abandon');
    await db.into(db.wordProgressRows).insertOnConflictUpdate(
      progressToCompanion(
        WordProgress(
          wordId: abandon.id,
          curriculumState: CurriculumState.learning,
          consecutiveCorrect: 2,
          firstIntroducedAt: now.toUtc(),
          updatedAt: now.toUtc(),
        ),
      ),
    );

    await controller.startLearning();
    expect(controller.currentLearningWord!.lemma, 'abandon');
    expect(controller.currentLearningItem!.kind, LearningStepKind.finalTest);
    expect(controller.currentLearningItem!.round, 3);
  });

  test('extraBatch lets user learn beyond dailyNewGoal without changing settings',
      () async {
    final words = await db.select(db.words).get();
    for (final w in words.take(2)) {
      await db.into(db.wordProgressRows).insertOnConflictUpdate(
        progressToCompanion(
          WordProgress(
            wordId: w.id,
            curriculumState: CurriculumState.learned,
            consecutiveCorrect: 3,
            firstIntroducedAt: now.toUtc(),
            baseLearningCompleteAt: now.toUtc(),
            updatedAt: now.toUtc(),
          ),
        ),
      );
    }
    await controller.refreshToday();

    // 正常开始被今日目标拦截。
    await controller.startLearning();
    expect(controller.learningSession, isNull);
    expect(controller.learningNotice, contains('加学一组'));

    // 加学一组可以顺利拉起剩余新词。
    await controller.startLearning(extraBatch: true);
    expect(controller.learningSession, isNotNull);
    expect(controller.currentLearningWord!.lemma, 'able');
  });

  test('frequency mode picks higher-frequency words first', () async {
    await controller.updateSettings(
      controller.settings.copyWith(
        wordOrder: WordOrderMode.frequency,
        learnBatchSize: 1,
        dailyNewGoal: 1,
      ),
    );
    await controller.startLearning();
    expect(controller.currentLearningWord!.lemma, 'able');
  });

  test('abandon keeps introduced words in the continuation pool', () async {
    await controller.startLearning();
    final firstId = controller.learningSession!.id;
    await controller.abandonLearning();

    expect(controller.learningSession, isNull);
    expect(controller.pendingLearningCount, 1);
    final sessions = await db.select(db.studySessions).get();
    expect(sessions.single.status, SessionStatus.abandoned.name);

    await controller.startLearning();
    expect(controller.learningSession!.id, isNot(firstId));
    expect(controller.today!.introducedToday, 1);
    expect(
      controller.learningSession!.words.map((word) => word.lemma),
      containsAll(['abandon', 'ability']),
    );
  });

  test('forceNew abandons the previous active session', () async {
    await controller.startLearning();
    final firstId = controller.learningSession!.id;
    await controller.startLearning(forceNew: true);
    expect(controller.learningSession!.id, isNot(firstId));
    final sessions = await db.select(db.studySessions).get();
    final abandoned = sessions.where(
      (row) => row.status == SessionStatus.abandoned.name,
    );
    expect(abandoned, hasLength(1));
  });

  test('no available words produces a notice instead of an empty session',
      () async {
    final words = await db.select(db.words).get();
    for (final word in words) {
      await db.into(db.wordProgressRows).insertOnConflictUpdate(
        progressToCompanion(
          WordProgress(
            wordId: word.id,
            curriculumState: CurriculumState.learned,
            firstIntroducedAt: now.toUtc(),
            updatedAt: now.toUtc(),
          ),
        ),
      );
    }

    await controller.startLearning();
    expect(controller.learningSession, isNull);
    expect(controller.learningNotice, isNotNull);
  });

  test('resuming an old snapshot backfills the option lemmas', () async {
    await controller.startLearning();
    final fresh = controller.learningSession!.queue.first;
    expect(fresh.optionLemmas, hasLength(fresh.options.length));
    await controller.closeLearning();

    final row = (await db.select(db.studySessions).get()).single;
    final decoded = jsonDecode(row.queueJson) as Map<String, dynamic>;
    for (final item in (decoded['queue'] as List<dynamic>)) {
      (item as Map<String, dynamic>).remove('optionLemmas');
    }
    await db.customStatement(
      'UPDATE study_sessions SET queue_json = ? WHERE id = ?',
      [jsonEncode(decoded), row.id],
    );

    await controller.startLearning();
    final session = controller.learningSession!;
    final choices = session.queue.where((item) => item.options.isNotEmpty);
    expect(choices, isNotEmpty);
    for (final item in choices) {
      expect(item.optionLemmas, hasLength(item.options.length));
      expect(
        item.optionLemmas[item.correctOptionIndex!].toLowerCase(),
        session.wordFor(item.wordId)!.lemma.toLowerCase(),
      );
      expect(
        item.optionLemmas.where((lemma) => lemma.isEmpty),
        isEmpty,
      );
    }
  });
}
