import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/presentation/article_import_preview_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('导入预览可修改标题并删除噪音段落', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    ArticleImportResult? result;
    final preview = ArticleImportPreview(
      title: 'Original title',
      content: 'First useful paragraph.\n\nSubscribe to our newsletter for more noise.\n\nThird useful paragraph.',
      sourceUrl: 'https://example.com/article',
      wordCount: 18,
      difficulty: ArticleDifficulty.intermediate,
      warnings: const ['请检查首尾段落'],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showArticleImportPreviewDialog(context, preview);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('reading-import-title')),
      'Edited title',
    );
    await tester.tap(find.byKey(const ValueKey('reading-import-paragraph-1')));
    await tester.pump();
    await tester.tap(find.text('导入并阅读'));
    await tester.pumpAndSettle();

    expect(result?.action, ArticleImportAction.import);
    expect(result?.title, 'Edited title');
    expect(result?.content, contains('First useful paragraph.'));
    expect(result?.content, isNot(contains('Subscribe to our newsletter')));
    expect(result?.content, contains('Third useful paragraph.'));
  });
}
