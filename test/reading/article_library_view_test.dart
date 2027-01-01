import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart';
import 'package:bilisub_studio/reading/presentation/article_library_view.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/ui_primitives.dart';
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

    final folderMenu = find.byKey(const ValueKey('reading-filter-folder'));
    final tagMenu = find.byKey(const ValueKey('reading-filter-tag'));
    expect(folderMenu, findsOneWidget);
    expect(tagMenu, findsOneWidget);
    await tester.tap(folderMenu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Science').last);
    await tester.pumpAndSettle();
    await tester.tap(tagMenu);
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
    expect(folderMenu, findsNothing);
    expect(tagMenu, findsNothing);
    expect(reading.deletedArticles, hasLength(1));

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(find.text('Filtered article'), findsOneWidget);
    expect(reading.articles.single.article.id, article.id);
    expect(reading.deletedArticles, isEmpty);
    expect(
      tester
          .widget<AppDropdownTrigger>(
            find.descendant(
              of: folderMenu,
              matching: find.byType(AppDropdownTrigger),
            ),
          )
          .label,
      'Science',
    );
    expect(
      tester
          .widget<AppDropdownTrigger>(
            find.descendant(
              of: tagMenu,
              matching: find.byType(AppDropdownTrigger),
            ),
          )
          .label,
      'space',
    );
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

  testWidgets('难度与排序筛选菜单与标签同行且支持筛选及重置', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(db: db);
    addTearDown(reading.dispose);
    addTearDown(db.close);
    await reading.init();
    await reading.importText(
      title: 'Easy article',
      content:
          'This is a simple story. The cat sat on the mat. It is a sunny day.',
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

    final allChipRect = tester.getRect(find.text('有笔记'));
    final difficultyMenu = find.byKey(const ValueKey('reading-filter-difficulty'));
    final sortMenu = find.byKey(const ValueKey('reading-filter-sort'));
    final difficultyRect = tester.getRect(difficultyMenu);
    final sortRect = tester.getRect(sortMenu);

    expect(difficultyRect.width, lessThan(200));
    expect(sortRect.width, lessThan(200));
    expect((difficultyRect.center.dy - allChipRect.center.dy).abs(), lessThan(4));
    expect((sortRect.center.dy - allChipRect.center.dy).abs(), lessThan(4));

    await tester.tap(difficultyMenu);
    await tester.pumpAndSettle();
    expect(find.text('四级基础'), findsOneWidget);
    expect(find.text('四级 / 六级'), findsOneWidget);
    expect(find.text('六级 / 考研'), findsOneWidget);
    expect(find.text('考研 / 雅思'), findsOneWidget);
    expect(find.text('难度待评估'), findsOneWidget);

    await tester.tap(find.text('基础').last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<AppDropdownTrigger>(
            find.descendant(
              of: difficultyMenu,
              matching: find.byType(AppDropdownTrigger),
            ),
          )
          .active,
      isTrue,
    );

    await tester.tap(difficultyMenu);
    await tester.pumpAndSettle();
    await tester.tap(find.text('全部难度').last);
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<AppDropdownTrigger>(
            find.descendant(
              of: difficultyMenu,
              matching: find.byType(AppDropdownTrigger),
            ),
          )
          .active,
      isFalse,
    );
    expect(
      tester
          .widget<AppDropdownTrigger>(
            find.descendant(
              of: difficultyMenu,
              matching: find.byType(AppDropdownTrigger),
            ),
          )
          .label,
      '全部难度',
    );
  });

  testWidgets('文章库搜索通过 FTS5 检索超过 800 字符预览之外的正文', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(db: db);
    addTearDown(reading.dispose);
    addTearDown(db.close);
    await reading.init();

    final filler = List<String>.filled(240, 'background').join(' ');
    await reading.importText(
      title: 'Deep Tail Article',
      content: '$filler hidden xylophone conclusion.',
    );
    await reading.importText(
      title: 'Unrelated Article',
      content: 'Completely different short paragraph.',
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

    await tester.enterText(find.byType(TextField).first, 'xylophone');
    await tester.pump(const Duration(milliseconds: 260));
    await tester.pumpAndSettle();

    expect(find.text('Deep Tail Article'), findsOneWidget);
    expect(find.text('Unrelated Article'), findsNothing);
  });
}
