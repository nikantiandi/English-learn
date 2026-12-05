import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/vocabulary/application/vocabulary_controller.dart';
import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:bilisub_studio/vocabulary/domain/clock.dart';
import 'package:bilisub_studio/vocabulary/presentation/vocabulary_view.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

const _seed = '''
{
  "version": 1,
  "name": "测试词书",
  "description": "test",
  "license": "original",
  "words": [
    {
      "lemma": "abandon",
      "pronunciation": "/əˈbændən/",
      "part_of_speech": "v.",
      "frequency_rank": 1200,
      "senses": [{"definition": "放弃", "example": "They abandon it.", "example_translation": "他们放弃它。"}]
    },
    {
      "lemma": "ability",
      "pronunciation": "/əˈbɪləti/",
      "part_of_speech": "n.",
      "frequency_rank": 700,
      "senses": [{"definition": "能力", "example": "She has ability.", "example_translation": "她有能力。"}]
    }
  ]
}
''';

Future<VocabularyController> _controller() async {
  final db = VocabularyDatabase(NativeDatabase.memory());
  final controller = VocabularyController(
    db: db,
    clock: FixedClock(DateTime(2026, 11, 21, 9)),
  );
  await controller.init();
  await controller.importWordbook(fileName: '测试词书.json', content: _seed);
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
  testWidgets('shows today summary, deck counts and 7-day forecast', (
    tester,
  ) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    expect(find.text('今日任务'), findsWidgets);
    expect(find.text('今日新词'), findsWidgets);
    expect(find.text('0 / 10'), findsOneWidget);
    expect(find.text('测试词书'), findsWidgets);
    expect(
      find.byKey(const ValueKey('vocabulary-forecast-7d')),
      findsOneWidget,
    );
  });

  testWidgets('shows a start-learning action on Today', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('vocabulary-start-learning')),
      findsOneWidget,
    );
    expect(find.text('开始学习'), findsOneWidget);
  });

  testWidgets('switches to wordbook and searches words', (tester) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('词库'));
    await tester.pumpAndSettle();
    expect(find.text('abandon'), findsWidgets);
    expect(find.text('ability'), findsWidgets);

    await tester.enterText(
      find.byKey(const ValueKey('vocabulary-search-field')),
      'aban',
    );
    await tester.pumpAndSettle();
    expect(find.text('abandon'), findsWidgets);
    expect(find.text('ability'), findsNothing);
  });

  testWidgets('opens vocabulary data actions from the wordbook', (
    tester,
  ) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('词库'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('vocabulary-data-button')));
    await tester.pumpAndSettle();

    expect(find.text('词库数据'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('vocabulary-backup-button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('vocabulary-restore-button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('vocabulary-export-csv-button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('vocabulary-export-json-button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('vocabulary-enrich-100-button')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('vocabulary-enrich-all-button')),
      findsOneWidget,
    );
  });

  testWidgets('word detail supports mark-known and status changes', (
    tester,
  ) async {
    final controller = await _controller();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_app(controller));
    await tester.pumpAndSettle();

    await tester.tap(find.text('词库'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('abandon').first);
    await tester.pumpAndSettle();

    expect(find.text('放弃'), findsWidgets);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('/əˈbændən/'),
      ),
      findsOneWidget,
    );

    // 在词库弹窗内可以直接「标熟」。
    await tester.tap(find.byKey(const ValueKey('word-detail-mark-known')));
    await tester.pumpAndSettle();

    expect(controller.today!.knownCount, 1);
    expect(find.text('标熟'), findsWidgets);
  });

  testWidgets(
    'renders 2x2 metrics on Today and split filter rows on Wordbook at 1024x680',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1024, 680));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = await _controller();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        ChangeNotifierProvider<VocabularyController>.value(
          value: controller,
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const Scaffold(
              body: Row(
                children: [
                  SizedBox(width: 268),
                  Expanded(child: VocabularyView()),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final newCardTop = tester.getTopLeft(find.text('今日新词')).dy;
      final dueCardTop = tester.getTopLeft(find.text('待复习')).dy;
      final learnedCardTop = tester.getTopLeft(find.text('在学词')).dy;
      final masteredCardTop = tester.getTopLeft(find.text('已掌握')).dy;

      expect(newCardTop, closeTo(dueCardTop, 0.5));
      expect(learnedCardTop, closeTo(masteredCardTop, 0.5));
      expect(learnedCardTop, greaterThan(newCardTop));

      await tester.tap(find.text('词库'));
      await tester.pumpAndSettle();

      expect(find.text('状态'), findsOneWidget);
      expect(find.text('词性'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('全部词性')).dy,
        greaterThan(tester.getBottomLeft(find.text('全部状态')).dy),
      );
    },
  );
}
