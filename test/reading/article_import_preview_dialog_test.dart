import 'dart:async';

import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart';
import 'package:bilisub_studio/reading/domain/article_organization.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/domain/paragraph_study.dart';
import 'package:bilisub_studio/reading/domain/reading_guide.dart';
import 'package:bilisub_studio/reading/presentation/article_import_preview_dialog.dart';
import 'package:bilisub_studio/reading/services/reading_ai_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _TestOrganizeAiService implements ReadingAiService {
  _TestOrganizeAiService(
    this.responses, {
    this.availability = const ReadingAiAvailability(
      available: true,
      modelName: 'test-model',
    ),
    this.onOrganize,
  });

  final List<String> responses;
  final ReadingAiAvailability availability;
  final Future<String> Function(
    String text, {
    required ArticleOrganizationMode mode,
    required ReadingSourceType sourceType,
    required bool manual,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  })?
  onOrganize;
  int calls = 0;
  final List<String> inputs = [];
  final List<ArticleOrganizationMode> modes = [];

  @override
  Future<ReadingAiAvailability> checkAvailability() async => availability;

  @override
  Future<String> organizeArticle(
    String text, {
    ArticleOrganizationMode mode = ArticleOrganizationMode.standard,
    ReadingSourceType sourceType = ReadingSourceType.web,
    bool manual = false,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async {
    calls++;
    inputs.add(text);
    modes.add(mode);
    if (onOrganize != null) {
      return onOrganize!(
        text,
        mode: mode,
        sourceType: sourceType,
        manual: manual,
        onPartial: onPartial,
        cancelToken: cancelToken,
      );
    }
    final index = calls - 1;
    final reply = index < responses.length ? responses[index] : 'UNCHANGED';
    if (reply != 'UNCHANGED') onPartial?.call(reply);
    return reply;
  }

  @override
  Future<String> translate(
    String text, {
    String? articleTitle,
    String? previousContext,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async => '';

  @override
  Future<String> analyzeSentence(
    String text, {
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async => '';

  @override
  Future<ParagraphStudyReport> analyzeParagraph({
    required String paragraph,
    String? articleTitle,
    String? previousContext,
    AiCancelToken? cancelToken,
  }) async => const ParagraphStudyReport(logicSummary: '');

  @override
  Future<String> askAboutParagraph({
    required String paragraph,
    required String question,
    String? articleTitle,
    String? previousContext,
    List<({String question, String answer})> history = const [],
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async => '';

  @override
  Future<String> explainWordInContext({
    required String word,
    required String sentence,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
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

  testWidgets('确认弹窗展示当前模型、按 PDF 预选仅修排版、拦截未配置 Key 并记忆收起说明', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    // 1. 缺少 API Key 时在确认弹窗内直接预检拦截
    final missingDb = ReadingDatabase(NativeDatabase.memory());
    final missingAi = _TestOrganizeAiService(
      const [],
      availability: const ReadingAiAvailability(
        available: false,
        modelName: 'deepseek-chat',
        issue: '当前 AI 服务尚未填写 API Key，请先在「设置 → AI 模型」中补充。',
      ),
    );
    final missingReading = ReadingController(
      db: missingDb,
      readingAiService: missingAi,
    );
    addTearDown(missingReading.dispose);
    addTearDown(missingDb.close);
    await missingReading.init();

    final pdfPreview = await missingReading.previewContent(
      content: 'Broken PDF\nline with infor-\nmation here.',
      title: 'Paper',
      sourceType: ReadingSourceType.pdf,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                showArticleImportPreviewDialog(
                  context,
                  pdfPreview,
                  reading: missingReading,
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
    await tester.tap(find.byKey(const ValueKey('reading-import-ai-organize')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('reading-import-ai-model')), findsOneWidget);
    expect(find.textContaining('deepseek-chat'), findsOneWidget);
    expect(find.textContaining('尚未填写 API Key'), findsOneWidget);
    final blockedBtn = tester.widget<FilledButton>(
      find.byKey(const ValueKey('reading-import-ai-organize-confirm')),
    );
    expect(blockedBtn.onPressed, isNull);
    await tester.tap(find.text('取消').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消').last);
    await tester.pumpAndSettle();

    // 2. 配置正常时预选 layoutOnly，勾选下次收起详细说明并持久化
    final okDb = ReadingDatabase(NativeDatabase.memory());
    final okAi = _TestOrganizeAiService([
      'Broken PDF line with information here.',
    ]);
    final okReading = ReadingController(db: okDb, readingAiService: okAi);
    addTearDown(okReading.dispose);
    addTearDown(okDb.close);
    await okReading.init();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                showArticleImportPreviewDialog(
                  context,
                  pdfPreview,
                  reading: okReading,
                );
              },
              child: const Text('open-ok'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open-ok'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reading-import-ai-organize')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('reading-import-ai-mode-layout_only')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('reading-import-ai-compact-toggle')),
    );
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('reading-import-ai-organize-confirm')),
    );
    await tester.pumpAndSettle();

    expect(okAi.modes.single, ArticleOrganizationMode.layoutOnly);
    expect(okReading.settings.compactAiOrganizeConfirm, isTrue);
  });

  testWidgets('流式整理实时展示词数并支持一键取消恢复原文', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = ReadingDatabase(NativeDatabase.memory());
    final completer = Completer<String>();
    AiCancelToken? capturedToken;
    final ai = _TestOrganizeAiService(
      const [],
      onOrganize: (
        text, {
        required mode,
        required sourceType,
        required manual,
        onPartial,
        cancelToken,
      }) async {
        capturedToken = cancelToken;
        onPartial?.call('Streaming one two three four');
        cancelToken?.addListener(() {
          if (!completer.isCompleted) {
            completer.completeError(const AiCancelledException());
          }
        });
        return completer.future;
      },
    );
    final reading = ReadingController(db: db, readingAiService: ai);
    addTearDown(reading.dispose);
    addTearDown(db.close);
    await reading.init();

    final preview = await reading.previewContent(
      content: 'The city opened a park today.\n\nFamilies visited all afternoon.',
      title: 'Park',
      sourceType: ReadingSourceType.paste,
    );

    ArticleImportResult? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showArticleImportPreviewDialog(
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
    await tester.tap(find.byKey(const ValueKey('reading-import-ai-organize')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('reading-import-ai-organize-confirm')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));

    expect(find.textContaining('已接收约 5'), findsOneWidget);
    expect(find.byKey(const ValueKey('reading-import-ai-cancel')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reading-import-ai-cancel')));
    await tester.pumpAndSettle();

    expect(capturedToken?.isCancelled, isTrue);
    expect(find.text('已取消 AI 整理，已保留原文。'), findsOneWidget);

    await tester.tap(find.text('导入并阅读'));
    await tester.pumpAndSettle();
    expect(result?.content, preview.content);
  });

  testWidgets('自动整理遇到 needsReview 默认停留在原始文稿，变更对比可验收采用且重新整理始终基于原稿', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1160, 880));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = ReadingDatabase(NativeDatabase.memory());
    const raw =
        '10:32 GMT The town opened a park for families.\n\n'
        '10:45 GMT The mayor spoke at the central gate.\n\n'
        '12 comments · Page 3 of 8';
    const cleaned =
        'At 10:32 GMT, the town opened a park for families. '
        'At 10:45 GMT, the mayor spoke at the central gate.';
    final ai = _TestOrganizeAiService([cleaned, cleaned]);
    final reading = ReadingController(db: db, readingAiService: ai);
    addTearDown(reading.dispose);
    addTearDown(db.close);
    await reading.init();

    final preview = await reading.previewContent(
      content: raw,
      title: 'City News',
      sourceType: ReadingSourceType.web,
    );

    ArticleImportResult? firstResult;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                firstResult = await showArticleImportPreviewDialog(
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

    // 第一次打开：自动整理触发 needsReview，默认停留在原始文稿，直接点导入会导入原文
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('原始文稿'), findsOneWidget);
    expect(find.text('AI 整理稿'), findsOneWidget);
    expect(find.text('变更对比'), findsOneWidget);
    expect(find.textContaining('请复核变更'), findsOneWidget);
    expect(find.textContaining('12 comments'), findsOneWidget);

    await tester.tap(find.text('导入并阅读'));
    await tester.pumpAndSettle();
    expect(firstResult?.content, raw);

    // 第二次打开：切到变更对比查看移除段，再在 AI 整理稿视图点重新整理，验证发送的仍是原稿而非整理稿
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('变更对比'));
    await tester.pumpAndSettle();
    expect(find.textContaining('已移除'), findsOneWidget);
    expect(find.textContaining('已合并'), findsOneWidget);

    await tester.tap(find.text('AI 整理稿'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reading-import-ai-organize')));
    await tester.pumpAndSettle();
    expect(find.textContaining('原始文稿'), findsWidgets);
    await tester.tap(
      find.byKey(const ValueKey('reading-import-ai-organize-confirm')),
    );
    await tester.pumpAndSettle();
    expect(ai.inputs.last, raw);

    await tester.tap(find.text('变更对比'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入并阅读'));
    await tester.pumpAndSettle();
    expect(firstResult?.content, cleaned);
  });

  testWidgets('透传具体超时和校验拦截原因，不再折叠为笼统报错', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = ReadingDatabase(NativeDatabase.memory());
    var attempt = 0;
    final ai = _TestOrganizeAiService(
      const [],
      onOrganize: (
        text, {
        required mode,
        required sourceType,
        required manual,
        onPartial,
        cancelToken,
      }) async {
        attempt++;
        if (attempt == 1) {
          throw PracticeAiException('AI 请求超时（60 秒），请检查网络或稍后重试。');
        }
        return text.replaceFirst('10:32', '12:12');
      },
    );
    final reading = ReadingController(db: db, readingAiService: ai);
    addTearDown(reading.dispose);
    addTearDown(db.close);
    await reading.init();

    final preview = await reading.previewContent(
      content: '10:32 GMT The town opened a park.',
      title: 'Timeout Test',
      sourceType: ReadingSourceType.paste,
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
    await tester.tap(find.byKey(const ValueKey('reading-import-ai-organize')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('reading-import-ai-organize-confirm')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('AI 请求超时（60 秒）'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reading-import-ai-organize')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('reading-import-ai-organize-confirm')),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('12:12'), findsOneWidget);
  });
}
