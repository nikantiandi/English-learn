import 'dart:async';

import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart' hide ReadingArticle;
import 'package:bilisub_studio/reading/domain/article_organization.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/domain/paragraph_study.dart';
import 'package:bilisub_studio/reading/domain/reading_guide.dart';
import 'package:bilisub_studio/reading/presentation/reading_screen.dart';
import 'package:bilisub_studio/reading/presentation/reading_tools_sheet.dart';
import 'package:bilisub_studio/reading/presentation/widgets/reader_navigation.dart';
import 'package:bilisub_studio/reading/services/reading_ai_service.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _StudyFakeAiService implements ReadingAiService {
  int analyzeParagraphCalls = 0;
  int askCalls = 0;
  String? lastQuestion;
  Completer<String>? pendingAsk;

  @override
  Future<ReadingAiAvailability> checkAvailability() async =>
      const ReadingAiAvailability(available: true, modelName: 'fake-model');

  @override
  Future<String> organizeArticle(
    String text, {
    ArticleOrganizationMode mode = ArticleOrganizationMode.standard,
    ReadingSourceType sourceType = ReadingSourceType.web,
    bool manual = false,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async => text;

  @override
  Future<String> translate(
    String text, {
    String? articleTitle,
    String? previousContext,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async => '译文：$text';

  @override
  Future<String> analyzeSentence(
    String text, {
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async => '分析：$text';

  @override
  Future<ParagraphStudyReport> analyzeParagraph({
    required String paragraph,
    String? articleTitle,
    String? previousContext,
    AiCancelToken? cancelToken,
  }) async {
    analyzeParagraphCalls++;
    return ParagraphStudyReport(
      discourseRole: '反证推导',
      logicSummary: '本段通过假设反例说明少于七次猜测无法覆盖全部组合。',
      difficultSentences: [
        DifficultSentenceBreakdown(
          sentence: paragraph.split('.').first.trim().isEmpty
              ? paragraph
              : '${paragraph.split('.').first.trim()}.',
          clauseTags: const ['宾语从句', '定语从句'],
          backbone: '主语 Someone + 谓语 proposes + 宾语 a set of six guesses',
          modifiers: const ['that they claim... 定语从句修饰 guesses'],
          translation: '假设有人提出了一组声称总能奏效的六个猜测。',
          examPoint: '注意嵌套定语从句中 claim 为插入式表达。',
        ),
      ],
      keyExpressions: const [
        ParagraphKeyExpression(
          phrase: 'cut it',
          tag: '熟词僻义',
          meaning: '管用；达到要求',
          usageNote: '常用于否定句 won\'t cut it',
        ),
      ],
    );
  }

  @override
  Future<String> askAboutParagraph({
    required String paragraph,
    required String question,
    String? articleTitle,
    String? previousContext,
    List<({String question, String answer})> history = const [],
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async {
    askCalls++;
    lastQuestion = question;
    if (pendingAsk != null) {
      onPartial?.call('正在梳理…');
      return pendingAsk!.future;
    }
    onPartial?.call('解答草稿：');
    return '1. 主干为 someone proposes a set。\n2. 它们指代前面的组合方案。';
  }

  @override
  Future<String> explainWordInContext({
    required String word,
    required String sentence,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async => '$word 语境义';

  @override
  Future<ReadingArticleGuide> generateArticleGuide({
    required String title,
    required List<String> paragraphs,
  }) async => const ReadingArticleGuide(
    paragraphSummaries: [],
    collocations: [],
    questions: [],
  );

  @override
  void dispose() {}
}

Future<ReadingController> _createController(ReadingAiService ai) async {
  final db = ReadingDatabase(NativeDatabase.memory());
  final controller = ReadingController(db: db, readingAiService: ai);
  addTearDown(db.close);
  addTearDown(controller.dispose);
  await controller.init();
  return controller;
}

Future<void> _pumpReader(
  WidgetTester tester,
  ReadingController controller,
  ReadingArticle article, {
  Size size = const Size(1280, 860),
}) async {
  await tester.binding.setSurfaceSize(size);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ChangeNotifierProvider<ReadingController>.value(
      value: controller,
      child: MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(body: ReadingScreen(article: article)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('ParagraphStudyReport.tryParse', () {
    test('解析裸 JSON 并清除 Markdown 残留符号', () {
      final report = ParagraphStudyReport.tryParse('''
{
  "discourse_role": "**让步转折**",
  "logic_summary": "### 先肯定效率提升，再指出隐忧。",
  "difficult_sentences": [
    {
      "sentence": "Although it works, it rarely scales.",
      "clause_tags": ["让步状语从句"],
      "backbone": "**it rarely scales**",
      "modifiers": ["*Although it works* 作让步状语"],
      "translation": "尽管它可行，但很难扩展。",
      "exam_point": "注意 although 引导让步状语从句，不与 but 连用。"
    }
  ],
  "key_expressions": [
    {
      "phrase": "cut it",
      "tag": "熟词僻义",
      "meaning": "达到要求",
      "usage_note": "常用于否定句"
    }
  ]
}
''');
      expect(report, isNotNull);
      expect(report!.discourseRole, '让步转折');
      expect(report.logicSummary, '先肯定效率提升，再指出隐忧。');
      expect(report.difficultSentences, hasLength(1));
      expect(report.difficultSentences.first.backbone, 'it rarely scales');
      expect(
        report.difficultSentences.first.modifiers.first,
        'Although it works 作让步状语',
      );
      expect(report.keyExpressions.single.phrase, 'cut it');
    });

    test('兼容代码围栏、camelCase 字段与字符串 modifiers', () {
      final report = ParagraphStudyReport.tryParse('''
说明文字：
```json
{
  "discourseRole": "举例论证",
  "logicSummary": "用实验案例支撑前文结论。",
  "difficultSentences": [
    {
      "sentence": "The study shows that practice works.",
      "clauseTags": ["宾语从句"],
      "backbone": "The study shows that...",
      "modifiers": "- that 从句作宾语\\n- 修饰简洁明了",
      "translation": "研究表明练习有效。",
      "examPoint": "that 可省略但写作建议保留。"
    }
  ],
  "keyExpressions": []
}
```
''');
      expect(report, isNotNull);
      expect(report!.discourseRole, '举例论证');
      expect(report.difficultSentences.single.modifiers, [
        'that 从句作宾语',
        '修饰简洁明了',
      ]);
      expect(report.keyExpressions, isEmpty);
    });

    test('简单段允许 difficult_sentences 为空数组，非法 JSON 返回 null', () {
      final simple = ParagraphStudyReport.tryParse(
        '{"logic_summary": "本段结构清晰。", "difficult_sentences": []}',
      );
      expect(simple, isNotNull);
      expect(simple!.difficultSentences, isEmpty);
      expect(ParagraphStudyReport.tryParse('不是 JSON 文本'), isNull);
      expect(ParagraphStudyReport.tryParse('{}'), isNull);
    });
  });

  group('resolveFocusedParagraphIndex', () {
    test('上一段仅露出末尾一行时不抢占当前焦点', () {
      final focused = resolveFocusedParagraphIndex(
        viewportTop: 100,
        viewportHeight: 600,
        offsets: const {0: 0, 1: 120, 2: 360},
        extents: const {0: 118, 1: 230, 2: 300},
        fallback: 0,
      );
      // anchorY = 100 + min(120, 150) = 220，落在第 1 段（120..350）内
      expect(focused, 1);
    });

    test('锚点落在段间距时取可视重叠面积最大的段落', () {
      final focused = resolveFocusedParagraphIndex(
        viewportTop: 100,
        viewportHeight: 400,
        offsets: const {0: 0, 1: 220, 2: 460},
        extents: const {0: 150, 1: 220, 2: 200},
        fallback: 0,
      );
      // anchorY = 200 落在第 0 与第 1 段的间隙中；
      // 第 0 段可视重叠 100..150 = 50px，第 1 段 220..440 = 220px
      expect(focused, 1);
    });

    test('滚动到顶部且标题较高把第 1 段推到锚点下方时仍聚焦第 1 段', () {
      final focused = resolveFocusedParagraphIndex(
        viewportTop: 0,
        viewportHeight: 800,
        offsets: const {0: 170, 1: 310, 2: 430},
        extents: const {0: 120, 1: 100, 2: 240},
        fallback: 0,
      );
      expect(focused, 0);
    });

    test('顶部轻微滚动且锚点仍在标题区内时聚焦第 1 段而非最长段', () {
      final focused = resolveFocusedParagraphIndex(
        viewportTop: 30,
        viewportHeight: 800,
        offsets: const {0: 170, 1: 310, 2: 430},
        extents: const {0: 120, 1: 100, 2: 240},
        fallback: 0,
      );
      expect(focused, 0);
    });

    test('顶部且标题和第 1 段都较短时仍聚焦第 1 段', () {
      final focused = resolveFocusedParagraphIndex(
        viewportTop: 0,
        viewportHeight: 800,
        offsets: const {0: 40, 1: 85},
        extents: const {0: 40, 1: 200},
        fallback: 0,
      );
      expect(focused, 0);
    });

    test('锚点落在段间距时优先取锚点下方首个可见段落', () {
      final focused = resolveFocusedParagraphIndex(
        viewportTop: 100,
        viewportHeight: 700,
        offsets: const {0: 0, 1: 240, 2: 340},
        extents: const {0: 160, 1: 80, 2: 320},
        fallback: 0,
      );
      // anchorY = 220 落在第 0 与第 1 段间隙中，首个位于锚点下方的段落是第 1 段
      expect(focused, 1);
    });
  });

  group('ReadingController paragraph study & Q&A', () {
    test('analyzeParagraph 持久化缓存并支持 forceRefresh', () async {
      final ai = _StudyFakeAiService();
      final controller = await _createController(ai);
      const paragraph = 'Someone proposes a set of six guesses that work.';

      final first = await controller.analyzeParagraph(paragraph);
      final cached = await controller.analyzeParagraph(paragraph);
      expect(ai.analyzeParagraphCalls, 1);
      expect(cached.discourseRole, first.discourseRole);

      await controller.analyzeParagraph(paragraph, forceRefresh: true);
      expect(ai.analyzeParagraphCalls, 2);
    });

    test('askAboutParagraph 支持流式回调与取消令牌', () async {
      final ai = _StudyFakeAiService();
      final controller = await _createController(ai);
      final partials = <String>[];

      final answer = await controller.askAboutParagraph(
        paragraph: 'Someone proposes a set of six guesses.',
        question: '这句话怎么理解？',
        onPartial: partials.add,
      );
      expect(partials, isNotEmpty);
      expect(answer, contains('主干'));

      final cancelled = AiCancelToken()..cancel();
      expect(
        () => controller.askAboutParagraph(
          paragraph: 'Someone proposes a set of six guesses.',
          question: '取消测试',
          cancelToken: cancelled,
        ),
        throwsA(isA<AiCancelledException>()),
      );
    });

    test('appendParagraphNote 追加内容且不覆盖已有笔记', () async {
      final ai = _StudyFakeAiService();
      final controller = await _createController(ai);
      final article = await controller.importText(
        title: 'Notes',
        content: 'First paragraph text.',
      );
      await controller.openArticle(article.id);
      await controller.saveNote(
        articleId: article.id,
        paragraphIndex: 0,
        paragraphText: 'First paragraph text.',
        note: '原有笔记',
      );
      await controller.appendParagraphNote(
        articleId: article.id,
        paragraphIndex: 0,
        paragraphText: 'First paragraph text.',
        content: '【精读追问】新解答',
      );
      final savedNote = controller.activeAnnotations
          .where((item) => item.kind == ReadingAnnotationKind.note)
          .single;
      expect(savedNote.note, '原有笔记\n\n【精读追问】新解答');
    });
  });

  group('ReadingToolsPanel 备考精读工作台', () {
    testWidgets('1080px 桌面窗口保持并排分栏不遮挡正文', (tester) async {
      final ai = _StudyFakeAiService();
      final controller = await _createController(ai);
      final article = await controller.importText(
        title: 'Split view',
        content: 'First paragraph with enough words.\n\nSecond paragraph here.',
      );
      await controller.openArticle(article.id);
      await _pumpReader(tester, controller, article, size: const Size(1080, 800));

      await tester.tap(find.byKey(const ValueKey('reading-toggle-tools')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('reading-tools-resizer')),
        findsOneWidget,
      );
      expect(find.byType(ReadingToolsPanel), findsOneWidget);
      final readerWidth = tester
          .getRect(find.byKey(const ValueKey('reader-scroll-view')))
          .width;
      expect(readerWidth, greaterThanOrEqualTo(580));
    });

    testWidgets('生成段落精读报告、缓存复用并一键收藏考点表达', (tester) async {
      final ai = _StudyFakeAiService();
      final controller = await _createController(ai);
      final article = await controller.importText(
        title: 'Exam study',
        content:
            'Someone proposes a set of six guesses that they claim will always work.\n\nSecond paragraph follows.',
      );
      await controller.openArticle(article.id);
      await _pumpReader(tester, controller, article);

      await tester.tap(find.byKey(const ValueKey('reading-toggle-tools')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('paragraph-study-generate-0')));
      await tester.pumpAndSettle();

      expect(ai.analyzeParagraphCalls, 1);
      expect(find.text('反证推导'), findsOneWidget);
      expect(find.text('宾语从句'), findsOneWidget);
      expect(find.text('定语从句'), findsOneWidget);
      expect(find.text('主干'), findsOneWidget);
      expect(find.text('cut it'), findsOneWidget);

      final saveExpr = find.byKey(const ValueKey('paragraph-expr-save-0-0'));
      final listScrollable = find
          .descendant(
            of: find.byKey(const ValueKey('reading-tools-analysis-0')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.drag(listScrollable, const Offset(0, -350));
      await tester.pumpAndSettle();
      await tester.ensureVisible(saveExpr);
      await tester.pumpAndSettle();
      await tester.tap(saveExpr);
      await tester.pumpAndSettle();
      expect(find.text('已收藏'), findsOneWidget);
      expect(controller.activeAnnotations.single.selectedText, 'cut it');
      expect(
        controller.activeAnnotations.single.meaning,
        contains('管用；达到要求'),
      );

      // 折叠重开后直接命中缓存，不重复调用 AI
      await tester.tap(find.byKey(const ValueKey('reading-tools-close')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('reading-toggle-tools')));
      await tester.pumpAndSettle();
      expect(ai.analyzeParagraphCalls, 1);
      expect(find.text('反证推导'), findsOneWidget);
    });

    testWidgets('支持上一段/下一段切换与锁定跟随切换', (tester) async {
      final ai = _StudyFakeAiService();
      final controller = await _createController(ai);
      final article = await controller.importText(
        title: 'Navigation',
        content: 'Paragraph one text.\n\nParagraph two text.',
      );
      await controller.openArticle(article.id);
      await _pumpReader(tester, controller, article);

      await tester.tap(find.byKey(const ValueKey('reading-toggle-tools')));
      await tester.pumpAndSettle();
      expect(find.text('第 1 / 2 段'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('reading-paragraph-focus-bar-0')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('reading-tools-next-paragraph')));
      await tester.pumpAndSettle();
      expect(find.text('第 2 / 2 段'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('reading-tools-toggle-pin')));
      await tester.pumpAndSettle();
      expect(find.byTooltip('切回跟随滚动'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('reading-tools-prev-paragraph')));
      await tester.pumpAndSettle();
      expect(find.text('第 1 / 2 段'), findsOneWidget);
    });

    testWidgets('快捷追问流式返回并支持一键存为本段笔记', (tester) async {
      final ai = _StudyFakeAiService();
      final controller = await _createController(ai);
      final article = await controller.importText(
        title: 'QA test',
        content: 'Someone proposes a set of six guesses that always work.',
      );
      await controller.openArticle(article.id);
      await _pumpReader(tester, controller, article);

      await tester.tap(find.byKey(const ValueKey('reading-toggle-tools')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('paragraph-qa-chip-0')));
      await tester.pumpAndSettle();
      expect(ai.askCalls, 1);
      expect(ai.lastQuestion, '拆解最难的一句');
      expect(find.textContaining('主干为 someone proposes a set'), findsOneWidget);

      final saveNote = find.byKey(const ValueKey('paragraph-qa-save-0'));
      await tester.ensureVisible(saveNote);
      await tester.pumpAndSettle();
      await tester.tap(saveNote);
      await tester.pumpAndSettle();
      expect(find.text('已存为笔记'), findsOneWidget);
      final note = controller.activeAnnotations
          .where((item) => item.kind == ReadingAnnotationKind.note)
          .single;
      expect(note.note, contains('【精读追问】拆解最难的一句'));
    });

    testWidgets('顶部打开精读栏聚焦第 1 段且绿色竖条不遮挡正文', (tester) async {
      final ai = _StudyFakeAiService();
      final controller = await _createController(ai);
      final article = await controller.importText(
        title:
            'ICC seeks arrest of two senior officials for crimes against humanity',
        content: [
          'The court unsealed arrest warrants on Thursday for two senior officials.',
          'Both men are accused of committing serious crimes over several years.',
          'The crimes were allegedly committed at a detention centre known as '
              'Boleita and other clandestine sites in the capital and surrounding '
              'areas, at a time when both men were key figures in the feared '
              'directorate general of military counterintelligence, regarded by '
              'many international organisations as one of the main arms of the '
              'repressive apparatus.',
        ].join('\n\n'),
      );
      await controller.openArticle(article.id);
      await _pumpReader(tester, controller, article, size: const Size(1080, 800));

      await tester.tap(find.byKey(const ValueKey('reading-toggle-tools')));
      await tester.pumpAndSettle();

      expect(find.text('第 1 / 3 段'), findsOneWidget);
      final barFinder = find.byKey(const ValueKey('reading-paragraph-focus-bar-0'));
      expect(barFinder, findsOneWidget);
      expect(
        find.byKey(const ValueKey('reading-paragraph-focus-bar-2')),
        findsNothing,
      );

      final readerRect = tester.getRect(
        find.byKey(const ValueKey('reader-scroll-view')),
      );
      final barRect = tester.getRect(barFinder);
      final textRect = tester.getRect(
        find
            .descendant(
              of: find.byKey(const ValueKey('reading-paragraph-0')),
              matching: find.byType(RichText),
            )
            .first,
      );
      expect(barRect.right, lessThanOrEqualTo(textRect.left - 6));
      expect(barRect.left, greaterThanOrEqualTo(readerRect.left));
    });

    testWidgets('窄屏打开精读栏时绿色竖条仍位于正文左侧且不遮挡文字', (tester) async {
      final ai = _StudyFakeAiService();
      final controller = await _createController(ai);
      final article = await controller.importText(
        title: 'Narrow layout focus indicator test',
        content: 'First paragraph text for narrow screen.\n\nSecond paragraph.',
      );
      await controller.openArticle(article.id);
      await _pumpReader(tester, controller, article, size: const Size(480, 800));

      await tester.tap(find.byKey(const ValueKey('reading-toggle-tools')));
      await tester.pumpAndSettle();

      final barFinder = find.byKey(const ValueKey('reading-paragraph-focus-bar-0'));
      expect(barFinder, findsOneWidget);

      final readerRect = tester.getRect(
        find.byKey(const ValueKey('reader-scroll-view')),
      );
      final barRect = tester.getRect(barFinder);
      final textRect = tester.getRect(
        find
            .descendant(
              of: find.byKey(const ValueKey('reading-paragraph-0')),
              matching: find.byType(RichText),
            )
            .first,
      );
      expect(barRect.right, lessThanOrEqualTo(textRect.left - 6));
      expect(barRect.left, greaterThanOrEqualTo(readerRect.left));
    });
  });
}
