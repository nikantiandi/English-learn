import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/presentation/recent_reading_sidebar.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('最近阅读侧栏支持右键重命名、删除与撤销，在线文章展示复制链接', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(db: db);
    addTearDown(reading.dispose);
    addTearDown(db.close);
    await reading.init();

    final article = await reading.importText(
      title: 'Kenya Wildlife Reserve',
      content: 'This is a readable online article imported from The Guardian.',
      sourceType: ReadingSourceType.web,
      sourceName: 'https://www.theguardian.com/environment/example',
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<ReadingController>.value(
        value: reading,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: SizedBox(width: 268, child: RecentReadingSidebar()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final rowFinder = find.byKey(ValueKey('recent-reading-row-${article.id}'));
    expect(rowFinder, findsOneWidget);

    Future<void> rightClickRow() async {
      final center = tester.getCenter(rowFinder);
      final gesture = await tester.startGesture(
        center,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await gesture.up();
      await tester.pumpAndSettle();
    }

    await rightClickRow();
    expect(find.text('重命名与分类'), findsOneWidget);
    expect(find.text('编辑正文'), findsOneWidget);
    expect(find.text('复制原文链接'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);

    await tester.tap(find.text('重命名与分类'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('article-metadata-title-field')),
      'Renamed Conservation Article',
    );
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();
    expect(find.text('Renamed Conservation Article'), findsOneWidget);

    await rightClickRow();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('删除这篇文章？'), findsOneWidget);
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(find.text('Renamed Conservation Article'), findsNothing);
    expect(reading.articles, isEmpty);
    expect(reading.deletedArticles, hasLength(1));
    expect(find.text('撤销'), findsOneWidget);

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(find.text('Renamed Conservation Article'), findsOneWidget);
    expect(reading.articles, hasLength(1));
    expect(reading.deletedArticles, isEmpty);
  });

  testWidgets('最近阅读侧栏悬停显示更多操作按钮并可打开菜单', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(db: db);
    addTearDown(reading.dispose);
    addTearDown(db.close);
    await reading.init();

    final article = await reading.importText(
      title: 'Local Paste Article',
      content: 'A pasted text article without an external web URL.',
      sourceType: ReadingSourceType.paste,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<ReadingController>.value(
        value: reading,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: SizedBox(width: 268, child: RecentReadingSidebar()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final rowFinder = find.byKey(ValueKey('recent-reading-row-${article.id}'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(rowFinder));
    await tester.pumpAndSettle();

    final moreFinder = find.byKey(
      ValueKey('recent-reading-more-${article.id}'),
    );
    expect(moreFinder, findsOneWidget);

    await tester.tap(moreFinder);
    await tester.pumpAndSettle();
    expect(find.text('重命名与分类'), findsOneWidget);
    expect(find.text('编辑正文'), findsOneWidget);
    expect(find.text('复制原文链接'), findsNothing);
    expect(find.text('删除'), findsOneWidget);
  });
}
