import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart';
import 'package:bilisub_studio/reading/domain/article_organization.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/domain/reading_guide.dart';
import 'package:bilisub_studio/reading/presentation/article_import_preview_dialog.dart';
import 'package:bilisub_studio/reading/services/reading_ai_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _TestOrganizeAiService implements ReadingAiService {
  _TestOrganizeAiService(this.responses);

  final List<String> responses;
  int calls = 0;

  @override
  Future<ReadingAiAvailability> checkAvailability() async =>
      const ReadingAiAvailability(available: true, modelName: 'test-model');

  @override
  Future<String> organizeArticle(
    String text, {
    ArticleOrganizationMode mode = ArticleOrganizationMode.standard,
    ReadingSourceType sourceType = ReadingSourceType.web,
    bool manual = false,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async {
    final index = calls++;
    return index < responses.length ? responses[index] : 'UNCHANGED';
  }

  @override
  Future<String> translate(
    String text, {
    String? articleTitle,
    String? previousContext,
    void Function(String partial)? onPartial,
  }) async => '';

  @override
  Future<String> analyzeSentence(
    String text, {
    void Function(String partial)? onPartial,
  }) async => '';

  @override
  Future<String> explainWordInContext({
    required String word,
    required String sentence,
    void Function(String partial)? onPartial,
  }) async => '';

  @override
  Future<ReadingArticleGuide> generateArticleGuide({
    required String title,
    required List<String> paragraphs,
  }) => throw UnimplementedError();

  @override
  void dispose() {}
}

void main() {
  testWidgets('导入预览可修改标题并删除噪音段落，且始终展示用 AI 整理按钮及提示', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    ArticleImportResult? result;
    final preview = ArticleImportPreview(
      title: 'Original title',
      content:
          'First useful paragraph.\n\nSubscribe to our newsletter for more noise.\n\nThird useful paragraph.',
      sourceUrl: 'https://example.com/article',
      wordCount: 18,
      difficulty: ArticleDifficulty.intermediate,
      author: '   ',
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

    expect(find.byKey(const ValueKey('reading-import-ai-organize')), findsOneWidget);
    expect(find.text('用 AI 整理该文章'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reading-import-ai-organize')));
    await tester.pumpAndSettle();
    expect(find.textContaining('AI 将会'), findsOneWidget);
    expect(find.textContaining('衔接碎片与修复排版'), findsOneWidget);
    expect(find.textContaining('当前未连接 AI 服务'), findsOneWidget);
    await tester.tap(find.text('取消').last);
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

  testWidgets('自动判定无需整理后仍保留 AI 整理按钮，点击提示并确认后可重新请求 AI', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = ReadingDatabase(NativeDatabase.memory());
    const raw = '10:32 GMT The town opened a park.\n\n10:45 GMT The mayor spoke.';
    const organized =
        'At 10:32 GMT, the town opened a park. At 10:45 GMT, the mayor spoke.';
    final ai = _TestOrganizeAiService(['UNCHANGED', organized]);
    final reading = ReadingController(db: db, readingAiService: ai);
    addTearDown(reading.dispose);
    addTearDown(db.close);
    await reading.init();

    final preview = await reading.previewContent(
      content: raw,
      title: 'City Update',
      sourceType: ReadingSourceType.web,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                showArticleImportPreviewDialog(
                  context,
                  preview,
                  reading: reading,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('无需整理，已保留原文。'), findsOneWidget);
    expect(find.byKey(const ValueKey('reading-import-ai-organize')), findsOneWidget);
    expect(ai.calls, 1);

    await tester.tap(find.byKey(const ValueKey('reading-import-ai-organize')));
    await tester.pumpAndSettle();
    expect(find.textContaining('AI 将会'), findsOneWidget);
    expect(find.textContaining('不复用上次缓存结果'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('reading-import-ai-organize-confirm')),
    );
    await tester.pumpAndSettle();

    expect(ai.calls, 2);
    expect(find.text('AI 整理稿'), findsOneWidget);
    expect(find.byKey(const ValueKey('reading-import-ai-organize')), findsOneWidget);
  });

  testWidgets('超长文章仍显示 AI 整理按钮，点击后提示超限原因，取消勾选后可正常整理', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 820));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = ReadingDatabase(NativeDatabase.memory());
    const shortParagraph =
        '10:32 GMT The town opened a park.\n\n10:45 GMT The mayor spoke.';
    final longParagraph = List.filled(4500, 'word').join(' ');
    const organized =
        'At 10:32 GMT, the town opened a park. At 10:45 GMT, the mayor spoke.';
    final ai = _TestOrganizeAiService([organized]);
    final reading = ReadingController(db: db, readingAiService: ai);
    addTearDown(reading.dispose);
    addTearDown(db.close);
    await reading.init();

    final preview = await reading.previewContent(
      content: '$shortParagraph\n\n$longParagraph',
      title: 'Long Report',
      sourceType: ReadingSourceType.web,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                showArticleImportPreviewDialog(
                  context,
                  preview,
                  reading: reading,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('reading-import-ai-organize')), findsOneWidget);
    expect(ai.calls, 0);

    await tester.tap(find.byKey(const ValueKey('reading-import-ai-organize')));
    await tester.pumpAndSettle();
    expect(find.textContaining('超过 3,000 词或 20,000 字符上限'), findsOneWidget);
    final disabledConfirm = tester.widget<FilledButton>(
      find.byKey(const ValueKey('reading-import-ai-organize-confirm')),
    );
    expect(disabledConfirm.onPressed, isNull);
    await tester.tap(find.text('取消').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('reading-import-paragraph-2')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('reading-import-ai-organize')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('reading-import-ai-organize-confirm')),
    );
    await tester.pumpAndSettle();

    expect(ai.calls, 1);
    expect(find.text('AI 整理稿'), findsOneWidget);
  });
}
