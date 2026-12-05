import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/vocabulary/application/vocabulary_controller.dart';
import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:bilisub_studio/vocabulary/data/mappers/progress_mapper.dart';
import 'package:bilisub_studio/vocabulary/data/repositories/settings_repository.dart';
import 'package:bilisub_studio/vocabulary/domain/clock.dart';
import 'package:bilisub_studio/vocabulary/domain/local_date.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:bilisub_studio/vocabulary/presentation/vocabulary_view.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

const _seed = '''
{
  "version": 1,
  "name": "测试词书",
  "license": "original",
  "words": [
    {
      "lemma": "abandon",
      "pronunciation": "/əˈbændən/",
      "part_of_speech": "v.",
      "frequency_rank": 1000,
      "senses": [{"definition": "放弃", "example": "They abandon it.", "example_translation": "他们放弃它。"}]
    },
    {
      "lemma": "ability",
      "pronunciation": "/əˈbɪləti/",
      "part_of_speech": "n.",
      "frequency_rank": 800,
      "senses": [{"definition": "能力", "example": "She has ability.", "example_translation": "她有能力。"}]
    }
  ]
}
''';

final _now = DateTime(2026, 11, 21, 9);
final _today = const LocalDate(2026, 11, 21);

Future<VocabularyController> _controllerWithDue({
  Rating? lastRating = Rating.again,
  int intervalDays = 10,
  int dailyReviewLimit = 0,
}) async {
  final db = VocabularyDatabase(NativeDatabase.memory());
  await SettingsRepository(db).save(
    VocabularySettings.defaults().copyWith(dailyReviewLimit: dailyReviewLimit),
  );
  final controller = VocabularyController(db: db, clock: FixedClock(_now));
  await controller.init();
  await controller.importWordbook(
    fileName: '测试词书.json',
    content: _seed,
  );

  final words = await db.select(db.words).get();
  for (final word in words) {
    await db.into(db.wordProgressRows).insertOnConflictUpdate(
      progressToCompanion(
        WordProgress(
          wordId: word.id,
          curriculumState: CurriculumState.learned,
          consecutiveCorrect: 3,
          intervalDays: intervalDays,
          fsrsStability: intervalDays.toDouble(),
          fsrsDifficulty: 5.0,
          dueDate: _today,
          dueAt: _now.toUtc(),
          lastReviewedAt: _now.toUtc().subtract(Duration(days: intervalDays)),
          lastRating: lastRating,
          firstIntroducedAt: DateTime.utc(2026, 11, 1),
          updatedAt: DateTime.utc(2026, 11, 11),
        ),
      ),
    );
  }
  await controller.refreshToday();
  return controller;
}

Widget _app(VocabularyController controller) {
  return ChangeNotifierProvider<VocabularyController>.value(
    value: controller,
    child: MaterialApp(
      theme: buildAppTheme(),
      home: const Scaffold(body: VocabularyView()),
    ),
  );
}

void main() {
  testWidgets('due words surface on Today and run through FSRS review',
      (tester) async {
    final controller = await _controllerWithDue();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    expect(controller.dueReviewCount, 2);
    expect(find.text('今日复习'), findsOneWidget);
    expect(find.text('开始复习'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('vocabulary-start-review')));
    await tester.pumpAndSettle();

    expect(controller.reviewSession, isNotNull);
    expect(find.text('已通过 0/2'), findsOneWidget);
    expect(find.text('abandon'), findsOneWidget);

    // 点击「核对答案」在评分前先查看释义。
    await tester.tap(find.byKey(const ValueKey('review-reveal')));
    await tester.pumpAndSettle();
    expect(find.text('放弃'), findsWidgets);

    final previewGood = controller.previewInterval(Rating.good)!;
    await tester.tap(find.byKey(const ValueKey('review-grade-good')));
    await tester.pumpAndSettle();
    expect(find.text('本轮通过'), findsOneWidget);
    final actualInterval = controller.reviewFeedback!.intervalDays!;
    expect(actualInterval, greaterThanOrEqualTo(10));
    expect(previewGood, greaterThanOrEqualTo(10));
    expect(find.text('稳定性 $actualInterval 天'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('review-continue')));
    await tester.pumpAndSettle();
    expect(controller.currentReviewWord!.lemma, 'ability');
    expect(find.text('已通过 1/2'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('review-grade-good')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('review-continue')));
    await tester.pumpAndSettle();

    expect(controller.reviewSession, isNull);
    expect(controller.reviewSummary, isNotNull);
    expect(find.text('复习小结 · 到期词'), findsOneWidget);
    expect(find.text('本次复习 2 词'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('review-summary-return')));
    await tester.pumpAndSettle();
    expect(find.text('今日任务'), findsWidgets);
    expect(controller.reviewSummary, isNull);
    expect(controller.dueReviewCount, 0);
  });

  testWidgets('undo restores the review card so accidental good can be fixed',
      (tester) async {
    final controller = await _controllerWithDue();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('vocabulary-start-review')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('review-grade-good')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('review-undo')), findsOneWidget);

    // 手滑点错「认识」，撤回后直接展示释义且可以重评为「忘记了」。
    await tester.tap(find.byKey(const ValueKey('review-undo')));
    await tester.pumpAndSettle();
    expect(controller.currentReviewItem!.submitted, isFalse);
    expect(controller.reviewAnswerRevealed, isTrue);
    expect(find.text('放弃'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('review-grade-again')));
    await tester.pumpAndSettle();
    expect(find.text('再练一次'), findsOneWidget);
  });

  testWidgets('forgetting once locks effective grade even after retry passes',
      (tester) async {
    final controller = await _controllerWithDue();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('vocabulary-start-review')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('review-grade-again')));
    await tester.pumpAndSettle();
    expect(find.text('再练一次'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('review-continue')));
    await tester.pumpAndSettle();
    expect(controller.currentReviewWord!.lemma, 'ability');

    await tester.tap(find.byKey(const ValueKey('review-grade-good')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('review-continue')));
    await tester.pumpAndSettle();

    // 队列收尾穿插了 ability 巩固卡，再遇到 abandon 时即使点认识也只排到明天。
    if (controller.currentReviewItem!.isFiller) {
      await tester.tap(find.byKey(const ValueKey('review-grade-good')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('review-continue')));
      await tester.pumpAndSettle();
    }

    expect(controller.currentReviewWord!.lemma, 'abandon');
    // 按钮上的预览也诚实反映首答定排期：选认识仍显示明天！
    expect(controller.previewInterval(Rating.good), 1);

    await tester.tap(find.byKey(const ValueKey('review-grade-good')));
    await tester.pumpAndSettle();
    expect(controller.reviewFeedback!.effectiveGrade, Rating.again);
    expect(controller.reviewFeedback!.intervalDays, 1);
    expect(find.textContaining('按首次记忆表现排期'), findsOneWidget);
  });

  testWidgets('mature good card triggers real spelling question in review',
      (tester) async {
    final controller = await _controllerWithDue(
      lastRating: Rating.good,
      intervalDays: 20,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('vocabulary-start-review')));
    await tester.pumpAndSettle();

    expect(controller.currentReviewItem!.kind, QuestionType.spelling);
    expect(find.text('看义拼写'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('review-spelling-field')),
      'abandon',
    );
    await tester.tap(find.byKey(const ValueKey('review-spelling-submit')));
    await tester.pumpAndSettle();

    expect(find.text('本轮通过'), findsOneWidget);
    expect(find.textContaining('拼写正确：abandon'), findsOneWidget);
  });

  testWidgets('mark-known in review retires the word immediately',
      (tester) async {
    final controller = await _controllerWithDue();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('vocabulary-start-review')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('review-mark-known')));
    await tester.pumpAndSettle();
    expect(controller.currentReviewWord!.lemma, 'ability');
    expect(controller.reviewSession!.done.single.markedKnown, isTrue);
  });

  testWidgets('exiting a review keeps it resumable from Today', (tester) async {
    final controller = await _controllerWithDue();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('vocabulary-start-review')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('review-exit')));
    await tester.pumpAndSettle();

    expect(controller.reviewSession, isNull);
    expect(controller.hasActiveReviewSession, isTrue);
    expect(find.text('继续复习'), findsOneWidget);
  });
}
