import 'dart:io';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart';
import 'package:bilisub_studio/reading/presentation/reading_composer.dart';
import 'package:bilisub_studio/reading/services/document_import_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';

AppConfig _testConfig(String dir) => AppConfig(
  bilisubRoot: dir,
  outputDir: p.join(dir, 'output'),
  whisperModel: 'large-v3',
  chatModel: 'deepseek-chat',
  configFilePath: p.join(dir, 'config.json'),
);

void main() {
  test('本地导入拒绝超过 50MB 的文件并允许边界大小', () {
    expect(
      () => validateLocalReadingFileSize(maxLocalReadingFileBytes),
      returnsNormally,
    );
    expect(
      () => validateLocalReadingFileSize(maxLocalReadingFileBytes + 1),
      throwsArgumentError,
    );
  });

  test('DocumentImportService.extractHtml 提取标题与正文并忽略脚本和样式', () {
    const rawHtml = '''
<!doctype html>
<html>
  <head>
    <title>Climate Adaptation</title>
    <style>body { color: red; }</style>
  </head>
  <body>
    <script>console.log("ignore me");</script>
    <h1>Climate Adaptation</h1>
    <p>Cities around the world are investing in resilient infrastructure.</p>
    <p>Early warning systems save thousands of lives every year.</p>
  </body>
</html>
''';
    final extracted = DocumentImportService.extractHtml(rawHtml.codeUnits);
    expect(extracted.title, 'Climate Adaptation');
    expect(extracted.content, contains('resilient infrastructure'));
    expect(extracted.content, contains('Early warning systems'));
    expect(extracted.content, isNot(contains('ignore me')));
    expect(extracted.content, isNot(contains('color: red')));
  });

  test('AppState.acceptDroppedDocumentFiles 保留队列、自动去重并切到阅读页', () {
    final tempDir = Directory.systemTemp.createTempSync('doc-drop-state-');
    addTearDown(() => tempDir.deleteSync(recursive: true));
    final app = AppState(_testConfig(tempDir.path));
    addTearDown(app.dispose);

    app.acceptDroppedDocumentFiles([
      r'C:\docs\a.txt',
      r'C:\docs\b.md',
      r'C:\docs\A.TXT',
    ]);
    expect(app.view, AppView.reading);
    expect(app.pendingDroppedDocumentPath, r'C:\docs\a.txt');
    expect(app.pendingDroppedDocumentQueueCount, 1);

    app.acceptDroppedDocumentFile(r'C:\docs\c.html');
    expect(app.takeAllPendingDroppedDocumentPaths(), [
      r'C:\docs\a.txt',
      r'C:\docs\b.md',
      r'C:\docs\c.html',
    ]);
    expect(app.pendingDroppedDocumentPath, isNull);
    expect(app.pendingDroppedDocumentQueueCount, 0);
  });

  testWidgets('ReadingComposer 支持批量拖入多份文档并一键顺序导入且跳过重复文章', (tester) async {
    final tempDir = Directory.systemTemp.createTempSync('reading-batch-');
    addTearDown(() => tempDir.deleteSync(recursive: true));

    final file1 = File(p.join(tempDir.path, 'essay_one.txt'))
      ..writeAsStringSync(
        'Reading deeply improves vocabulary retention over long periods of time.',
      );
    final file2 = File(p.join(tempDir.path, 'notes_two.md'))
      ..writeAsStringSync(
        '# Deep Focus\n\nSustained attention is a rare skill in the digital age.',
      );
    final file3 = File(p.join(tempDir.path, 'page_three.html'))
      ..writeAsStringSync(
        '<html><head><title>Web Notes</title></head><body><p>Structured summaries make review effortless.</p></body></html>',
      );
    final subDir = Directory(p.join(tempDir.path, 'backup'))..createSync();
    final duplicateFile = File(p.join(subDir.path, 'essay_one.txt'))
      ..writeAsStringSync(
        'Reading deeply improves vocabulary retention over long periods of time.',
      );

    final db = ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(db: db);
    final app = AppState(_testConfig(tempDir.path));
    addTearDown(reading.dispose);
    addTearDown(db.close);
    addTearDown(app.dispose);
    await reading.init();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: app),
          ChangeNotifierProvider<ReadingController>.value(value: reading),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(
            body: Padding(
              padding: EdgeInsets.all(16),
              child: ReadingComposer(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 模拟一次拖入 4 份文档（其中 1 份正文重复）
    app.acceptDroppedDocumentFiles([
      file1.path,
      file2.path,
      file3.path,
      duplicateFile.path,
    ]);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('reading-composer-batch-count')), findsOneWidget);
    expect(find.text('已选 4 份本地文档'), findsOneWidget);
    expect(find.text('批量导入 (4)'), findsOneWidget);
    expect(find.text('essay_one.txt'), findsNWidgets(2));
    expect(find.text('notes_two.md'), findsOneWidget);
    expect(find.text('page_three.html'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reading-composer-submit')));
    // 批量导入涉及真实文件读取与 SQLite 写入，交替释放真实事件循环与泵帧直到完成。
    for (var i = 0; i < 60; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
      if (find.textContaining('批量导入完成').evaluate().isNotEmpty) {
        break;
      }
    }
    await tester.pump(const Duration(milliseconds: 200));

    expect(reading.articles.length, 3);
    expect(
      reading.articles.map((item) => item.article.title),
      containsAll(<String>['essay_one', 'notes_two', 'Web Notes']),
    );
    expect(find.textContaining('成功导入 3 篇'), findsOneWidget);
    expect(find.textContaining('跳过重复 1 篇'), findsOneWidget);
  });
}
