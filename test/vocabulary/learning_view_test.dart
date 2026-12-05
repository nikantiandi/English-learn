import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/vocabulary/application/vocabulary_controller.dart';
import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:bilisub_studio/vocabulary/data/repositories/settings_repository.dart';
import 'package:bilisub_studio/vocabulary/domain/clock.dart';
import 'package:bilisub_studio/vocabulary/domain/learning/learning_models.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:bilisub_studio/vocabulary/presentation/vocabulary_view.dart';
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

const _singleSeed = '''
{
  "version": 1,
  "name": "单词测试",
  "license": "original",
  "words": [
    {
      "lemma": "abandon",
      "pronunciation": "/əˈbændən/",
      "part_of_speech": "v.",
      "frequency_rank": 1000,
      "senses": [{"definition": "放弃", "example": "They abandon it.", "example_translation": "他们放弃它。"}]
    }
  ]
}
''';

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
      "senses": [{"definition": "能力"}]
    }
  ]
}
''';

Future<VocabularyController> _controller({
  bool startImmediately = false,
  String seed = _seed,
  int goal = 2,
  int batch = 2,
}) async {
  final db = VocabularyDatabase(NativeDatabase.memory());
  await SettingsRepository(db).save(
    VocabularySettings.defaults().copyWith(
      dailyNewGoal: goal,
      learnBatchSize: batch,
    ),
  );
  final controller = VocabularyController(
    db: db,
    clock: FixedClock(DateTime(2026, 11, 21, 9)),
  );
  await controller.init();
  await controller.importWordbook(fileName: '测试词书.json', content: seed);
  if (startImmediately) {
    await controller.startLearning();
  }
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

Future<void> _answerCurrent(
  WidgetTester tester,
  VocabularyController controller,
) async {
  final item = controller.currentLearningItem!;
  switch (item.kind) {
    case LearningStepKind.meaningChoice:
      await tester.tap(
        find.byKey(
          ValueKey('learning-option-${item.correctOptionIndex}'),
        ),
      );
    case LearningStepKind.wordCard:
      await tester.tap(find.byKey(const ValueKey('learning-card-known')));
    case LearningStepKind.lemmaRecall:
      await tester.tap(find.byKey(const ValueKey('learning-lemma-remember')));
    case LearningStepKind.delayedRecall:
      await tester.tap(find.byKey(const ValueKey('learning-recall-remember')));
    case LearningStepKind.spelling:
      await tester.enterText(
        find.byKey(const ValueKey('learning-spelling-field')),
        controller.currentLearningWord!.lemma,
      );
      await tester.tap(
        find.byKey(const ValueKey('learning-spelling-submit')),
      );
    case LearningStepKind.finalTest:
      await tester.tap(find.byKey(const ValueKey('learning-final-known')));
  }
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('starts from Today on a level-0 choice and shows feedback',
      (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('vocabulary-start-learning')),
    );
    await tester.pumpAndSettle();

    expect(controller.learningSession, isNotNull);
    expect(
      controller.currentLearningItem!.kind,
      LearningStepKind.meaningChoice,
    );
    expect(find.text('释义选择'), findsOneWidget);
    expect(find.text('abandon'), findsOneWidget);
    expect(find.text('已学完 0/2 · 当前第 1 关'), findsOneWidget);

    final correct = controller.currentLearningItem!.correctOptionIndex!;
    await tester.tap(find.byKey(ValueKey('learning-option-$correct')));
    await tester.pumpAndSettle();

    expect(find.text('答对了'), findsOneWidget);
    expect(find.text('连续正确 +1。'), findsOneWidget);
    expect(find.text('连续正确 1/3'), findsOneWidget);
    expect(controller.learningFeedback!.consecutiveCorrect, 1);

    await tester.tap(find.byKey(const ValueKey('learning-continue')));
    await tester.pumpAndSettle();
    expect(controller.currentLearningWord!.lemma, 'ability');
    expect(find.text('ability'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('learning-exit')));
    await tester.pumpAndSettle();
    expect(find.text('今日任务'), findsWidgets);
    expect(find.text('继续学习'), findsOneWidget);
  });

  testWidgets('supports number keys on choice card and unified 1=known on card',
      (tester) async {
    final controller = await _controller(startImmediately: true);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    final correct = controller.currentLearningItem!.correctOptionIndex!;
    final key = switch (correct) {
      0 => LogicalKeyboardKey.digit1,
      1 => LogicalKeyboardKey.digit2,
      2 => LogicalKeyboardKey.digit3,
      _ => LogicalKeyboardKey.digit4,
    };
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
    expect(find.text('答对了'), findsOneWidget);
    expect(controller.learningFeedback!.wasCorrect, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(controller.currentLearningWord!.lemma, 'ability');

    // 答对 ability -> 接下来会遇到 abandon (delayedRecall) 和 ability (lemmaRecall)。
    await tester.sendKeyEvent(
      controller.currentLearningItem!.correctOptionIndex == 0
          ? LogicalKeyboardKey.digit1
          : LogicalKeyboardKey.digit2,
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    // 所有自评卡统一 1=认识/想起，2=记错了/没想起。
    expect(
      controller.currentLearningItem!.kind,
      LearningStepKind.delayedRecall,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.pumpAndSettle();
    expect(controller.learningFeedback!.wasCorrect, isTrue);
    expect(controller.learningFeedback!.consecutiveCorrect, 2);
  });

  testWidgets('unknown button on meaningChoice reveals definition directly',
      (tester) async {
    final controller = await _controller(startImmediately: true);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('learning-choice-unknown')));
    await tester.pumpAndSettle();
    expect(find.text('答错了'), findsOneWidget);
    expect(find.text('放弃'), findsWidgets);
    expect(controller.learningFeedback!.consecutiveCorrect, 0);
  });

  testWidgets('mark-known button skips word out of queue', (tester) async {
    final controller = await _controller(startImmediately: true);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('learning-mark-known')));
    await tester.pumpAndSettle();
    expect(controller.currentLearningWord!.lemma, 'ability');
    expect(controller.learningSession!.knownWordIds, hasLength(1));
  });

  testWidgets('revealing the definition marks the answer as hinted',
      (tester) async {
    final controller = await _controller(
      startImmediately: true,
      seed: _singleSeed,
      goal: 1,
      batch: 1,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    expect(controller.currentLearningItem!.kind, LearningStepKind.wordCard);
    expect(find.text('词卡'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('learning-reveal')));
    await tester.pumpAndSettle();
    expect(find.text('放弃'), findsWidgets);
    expect(
      find.text('已查看释义，本次答对不计入连续正确。'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('learning-card-known')));
    await tester.pumpAndSettle();
    expect(find.text('答对了'), findsOneWidget);
    expect(find.text('使用提示，本次不计入连续正确。'), findsOneWidget);
    expect(controller.learningFeedback!.consecutiveCorrect, 0);
  });

  testWidgets('completes a one-word session and shows FSRS summary',
      (tester) async {
    final controller = await _controller(
      startImmediately: true,
      seed: _singleSeed,
      goal: 1,
      batch: 1,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    for (var step = 0; step < 3; step++) {
      await _answerCurrent(tester, controller);
      expect(find.text('答对了'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('learning-continue')));
      await tester.pumpAndSettle();
    }

    expect(controller.learningSession, isNull);
    expect(controller.learningSummary, isNotNull);
    expect(find.text('学习小结'), findsOneWidget);
    expect(find.text('本次 3/3 正确'), findsOneWidget);
    expect(find.text('基础学习已完成'), findsOneWidget);
    final interval = controller.learningSummary!.entries.single.intervalDays!;
    expect(find.text('稳定性 $interval 天'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('summary-return')));
    await tester.pumpAndSettle();
    expect(find.text('今日任务'), findsWidgets);
    expect(find.text('1 / 1'), findsOneWidget);
    expect(controller.learningSummary, isNull);
    expect(controller.dueReviewCount, 0);
  });

  testWidgets('答错后每个选项都补上对应的英文单词', (tester) async {
    final controller = await _controller(startImmediately: true);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    final item = controller.currentLearningItem!;
    final options = item.options;
    final lemmas = item.optionLemmas;
    expect(lemmas, hasLength(options.length));

    expect(_optionText(tester, 0), options[0]);
    expect(_optionText(tester, 1), options[1]);

    final correct = item.correctOptionIndex!;
    final wrong = correct == 0 ? 1 : 0;
    await tester.tap(find.byKey(ValueKey('learning-option-$wrong')));
    await tester.pumpAndSettle();

    for (var i = 0; i < options.length; i++) {
      final rendered = _optionText(tester, i);
      expect(rendered, startsWith(options[i]));
      expect(rendered, contains(lemmas[i]));
    }
  });

  testWidgets('答对时不显示干扰项的英文', (tester) async {
    final controller = await _controller(startImmediately: true);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    final item = controller.currentLearningItem!;
    await tester.tap(
      find.byKey(ValueKey('learning-option-${item.correctOptionIndex}')),
    );
    await tester.pumpAndSettle();

    for (var i = 0; i < item.options.length; i++) {
      expect(_optionText(tester, i), item.options[i]);
    }
  });

  testWidgets('多词会话展示滑动窗口标签并在答错/答对后提示渐进间隔', (tester) async {
    final wordsJson = [
      for (var i = 1; i <= 6; i++)
        '{"lemma": "alpha$i", "part_of_speech": "n.", "frequency_rank": ${i * 100}, '
            '"senses": [{"definition": "释义$i"}]}',
    ].join(',');
    final sixSeed =
        '{"version":1,"name":"六词测试","license":"original","words":[$wordsJson]}';
    final controller = await _controller(
      startImmediately: true,
      seed: sixSeed,
      goal: 6,
      batch: 6,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('learning-window-pill')), findsOneWidget);
    expect(find.text('窗口 4 词 · 待入 2'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('learning-choice-unknown')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('learning-next-gap')), findsOneWidget);
    expect(find.text('约 2 张卡后抢救重现'), findsOneWidget);

    final continueBtn = find.byKey(const ValueKey('learning-continue'));
    await tester.ensureVisible(continueBtn);
    await tester.pumpAndSettle();
    await tester.tap(continueBtn);
    await tester.pumpAndSettle();

    final correct = controller.currentLearningItem!.correctOptionIndex!;
    final optionBtn = find.byKey(ValueKey('learning-option-$correct'));
    await tester.ensureVisible(optionBtn);
    await tester.pumpAndSettle();
    await tester.tap(optionBtn);
    await tester.pumpAndSettle();
    expect(find.textContaining('张卡后进入第 2 关'), findsOneWidget);

    // 标熟当前或下一词后，顶栏立即出现「结算小结」，无需把整组全刷完才能看小结。
    await tester.ensureVisible(continueBtn);
    await tester.pumpAndSettle();
    await tester.tap(continueBtn);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('learning-mark-known')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('learning-finish-early')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('learning-finish-early')));
    await tester.pumpAndSettle();
    expect(find.text('学习小结'), findsOneWidget);
  });
}

String _optionText(WidgetTester tester, int index) {
  final texts = tester
      .widgetList<Text>(
        find.descendant(
          of: find.byKey(ValueKey('learning-option-$index')),
          matching: find.byType(Text),
        ),
      )
      .map((widget) => widget.textSpan?.toPlainText() ?? widget.data ?? '')
      .toList();
  return texts.firstWhere((text) => text != '${index + 1}');
}
