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

  testWidgets('批量管理支持移动文件夹、添加标签、删除与撤销', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(db: db);
    addTearDown(reading.dispose);
    addTearDown(db.close);
    await reading.init();
    for (final title in ['Batch A', 'Batch B', 'Batch C']) {
      await reading.importText(
        title: title,
        content: '$title has enough readable content for batch management.',
        folder: 'Old folder',
        tags: const ['base'],
      );
    }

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

    await tester.tap(find.byKey(const ValueKey('reading-batch-mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox).at(0));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pumpAndSettle();
    expect(find.text('已选 2 篇'), findsOneWidget);

    await tester.tap(find.text('移动文件夹'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'New folder',
    );
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(
      reading.articles.where((item) => item.article.folder == 'New folder'),
      hasLength(2),
    );

    await tester.tap(find.text('添加标签'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'batch, shared',
    );
    await tester.tap(find.text('确定'));
    await tester.pumpAndSettle();
    expect(
      reading.articles
          .where((item) => item.article.tags.contains('batch'))
          .length,
      2,
    );

    await tester.tap(find.text('全选当前'));
    await tester.pumpAndSettle();
    expect(find.text('已选 3 篇'), findsOneWidget);
    await tester.tap(find.text('批量删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除到回收站'));
    await tester.pumpAndSettle();
    expect(reading.articles, isEmpty);
    expect(reading.deletedArticles, hasLength(3));
    expect(find.byType(SnackBar), findsOneWidget);
    expect(tester.widget<SnackBar>(find.byType(SnackBar)).action?.label, '撤销');

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(reading.articles, hasLength(3));
    expect(reading.deletedArticles, isEmpty);
  });

  testWidgets('删除单篇文章后的撤销提示会自动消失', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(db: db);
    addTearDown(reading.dispose);
    addTearDown(db.close);
    await reading.init();
    await reading.importText(
      title: 'Auto dismiss article',
      content: 'A readable article used to verify snackbar auto dismissal.',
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

    await tester.tap(find.byTooltip('文章操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除文章'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('已移至回收站：Auto dismiss article'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('批量删除文章后的撤销提示会自动消失', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(db: db);
    addTearDown(reading.dispose);
    addTearDown(db.close);
    await reading.init();
    for (final title in ['Batch Dismiss A', 'Batch Dismiss B']) {
      await reading.importText(
        title: title,
        content: '$title has readable content for batch delete snackbar test.',
      );
    }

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

    await tester.tap(find.byKey(const ValueKey('reading-batch-mode')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('全选当前'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('批量删除'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除到回收站'));
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('已将 2 篇文章移至回收站'), findsOneWidget);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });
}
