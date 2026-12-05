import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart';
import 'package:bilisub_studio/reading/presentation/article_library_view.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:drift/native.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('删除筛选分组最后一篇文章不崩溃且支持撤销', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(db: db);
    addTearDown(reading.dispose);
    addTearDown(db.close);
    await reading.init();
    final article = await reading.importText(
      title: 'Filtered article',
      content: 'A readable article used to verify library filter recovery.',
      folder: 'Science',
      tags: const ['space'],
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<ReadingController>.value(
        value: reading,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: ArticleLibraryView(
              onImport: () {},
              onDiscover: () {},
              onOpen: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Finder filterDropdowns() =>
        find.byWidgetPredicate((widget) => widget is DropdownButton<String?>);
    expect(filterDropdowns(), findsNWidgets(2));
    await tester.tap(filterDropdowns().at(0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Science').last);
    await tester.pumpAndSettle();
    await tester.tap(filterDropdowns().at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('space').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('文章操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除文章'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(find.text('Filtered article'), findsNothing);
    expect(tester.takeException(), isNull);
    expect(
      tester
          .widgetList<DropdownButton<String?>>(filterDropdowns())
          .every((dropdown) => dropdown.value == null),
      isTrue,
    );
    expect(reading.deletedArticles, hasLength(1));

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(find.text('Filtered article'), findsOneWidget);
    expect(reading.articles.single.article.id, article.id);
    expect(reading.deletedArticles, isEmpty);
  });
}
