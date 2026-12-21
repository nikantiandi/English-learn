import 'dart:async';

import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart' hide ReadingArticle;
import 'package:bilisub_studio/reading/domain/article_organization.dart';
import 'package:bilisub_studio/reading/domain/article_source.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/domain/paragraph_study.dart';
import 'package:bilisub_studio/reading/domain/reading_guide.dart';
import 'package:bilisub_studio/reading/presentation/article_import_preview_dialog.dart';
import 'package:bilisub_studio/reading/presentation/reader_colors.dart';
import 'package:bilisub_studio/reading/presentation/reading_screen.dart';
import 'package:bilisub_studio/reading/presentation/reading_tools_sheet.dart';
import 'package:bilisub_studio/reading/presentation/reading_view.dart';
import 'package:bilisub_studio/reading/presentation/saved_words_view.dart';
import 'package:bilisub_studio/reading/services/article_fetch_service.dart';
import 'package:bilisub_studio/reading/services/reading_ai_service.dart';
import 'package:bilisub_studio/reading/services/reading_tts_service.dart';
import 'package:bilisub_studio/services/word_lookup_service.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/study_word_popover.dart';
import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

Future<ReadingController> _createReading({
  ArticleFetchService? fetchService,
  ReadingAiService? readingAiService,
}) async {
  final readingDb = ReadingDatabase(NativeDatabase.memory());
  final reading = ReadingController(
    db: readingDb,
    articleFetchService: fetchService,
    readingAiService: readingAiService,
  );
  addTearDown(readingDb.close);
  addTearDown(reading.dispose);
  await reading.init();
  return reading;
}

Widget _wrap(ReadingController reading) {
  return ChangeNotifierProvider<ReadingController>.value(
    value: reading,
    child: MaterialApp(
      theme: buildAppTheme(),
      home: const Scaffold(body: ReadingView()),
    ),
  );
}

WordLookupService _lookupServiceFor(String word) {
  final detail = LocalWordEntry(
    id: 'word-$word',
    lemma: word,
    definition: 'n. 测试释义',
    partOfSpeech: 'n.',
  );
  return WordLookupService(
    localLookup: (candidates) async =>
        candidates.contains(word) ? detail : null,
    disableNetwork: true,
  );
}

class _FakeReadingAiService implements ReadingAiService {
  int organizeCalls = 0;
  String? organizeInput;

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
  }) async {
    organizeCalls++;
    organizeInput = text;
    return text
        .replaceAll('\n\n', ' ')
        .replaceFirst('10:32 GMT', 'At 10:32 GMT,');
  }

  int translateCalls = 0;
  int guideCalls = 0;

  @override
  Future<String> translate(
    String text, {
    String? articleTitle,
    String? previousContext,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async {
    translateCalls++;
    return '译文：$text';
  }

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
  }) async => ParagraphStudyReport(
    logicSummary: '逻辑：$paragraph',
    discourseRole: '观点提出',
  );

  @override
  Future<String> askAboutParagraph({
    required String paragraph,
    required String question,
    String? articleTitle,
    String? previousContext,
    List<({String question, String answer})> history = const [],
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async => '解答：$question';

  @override
  Future<String> explainWordInContext({
    required String word,
    required String sentence,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async => '$word 的语境义';

  @override
  Future<ReadingArticleGuide> generateArticleGuide({
    required String title,
    required List<String> paragraphs,
  }) async {
    guideCalls++;
    return const ReadingArticleGuide(
      paragraphSummaries: [
        ReadingParagraphSummary(
          paragraphIndex: 0,
          mainIdea: '第一段介绍阅读场景。',
          structureRole: '引入',
        ),
      ],
      collocations: [
        ReadingCollocation(phrase: 'opened the window', meaning: '打开窗户'),
      ],
      questions: [
        ReadingComprehensionQuestion(
          question: '谁打开了窗户？',
          options: ['读者', '老师', '学生', '作者'],
          correctOptionIndex: 0,
          answer: '读者',
          explanation: '原文明确提到 reader。',
        ),
      ],
    );
  }

  @override
  void dispose() {}
}

class _FakeReadingTtsService implements ReadingTtsService {
  final List<String> calls = [];
  Completer<ReadingTtsPlaybackResult>? _pending;
  int stopCalls = 0;

  @override
  Future<ReadingTtsPlaybackResult> speak(String text, {required double rate}) {
    calls.add(text);
    final completer = Completer<ReadingTtsPlaybackResult>();
    _pending = completer;
    return completer.future;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    final completer = _pending;
    _pending = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete(ReadingTtsPlaybackResult.stopped);
    }
  }

  @override
  void dispose() {
    unawaited(stop());
  }
}

Future<void> _pumpReader(
  WidgetTester tester,
  ReadingController reading,
  ReadingArticle article, {
  WordLookupService? lookupService,
  ReadingTtsService? ttsService,
  Size surfaceSize = const Size(1280, 860),
}) async {
  await tester.binding.setSurfaceSize(surfaceSize);
  addTearDown(() => tester.binding.setSurfaceSize(null));
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
  await tester.pumpWidget(
    ChangeNotifierProvider<ReadingController>.value(
      value: reading,
      child: MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: ReadingScreen(
            article: article,
            lookupService: lookupService,
            ttsService: ttsService,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

int _readerPercent(WidgetTester tester) {
  for (final text in tester.widgetList<Text>(find.byType(Text))) {
    final data = text.data;
    final match = data == null ? null : RegExp(r'^(\d+)%$').firstMatch(data);
    if (match != null) return int.parse(match.group(1)!);
  }
  fail('未找到阅读进度百分比');
}

Future<void> _tapWord(WidgetTester tester, String word) async {
  final sentence = find.byWidgetPredicate(
    (widget) => widget is InteractiveSentenceText && widget.text.contains(word),
  );
  expect(sentence, findsOneWidget);
  final textFinder = find.descendant(of: sentence, matching: find.byType(Text));
  final text = tester.widget<Text>(textFinder);
  final richTextFinder = find.descendant(
    of: textFinder,
    matching: find.byType(RichText),
  );
  final paragraph = tester.renderObject<RenderParagraph>(richTextFinder);
  final plainText = text.textSpan!.toPlainText();
  final start = plainText.indexOf(word);
  expect(start, greaterThanOrEqualTo(0));
  final boxes = paragraph.getBoxesForSelection(
    TextSelection(baseOffset: start, extentOffset: start + word.length),
  );
  expect(boxes, isNotEmpty);
  await tester.tapAt(paragraph.localToGlobal(boxes.first.toRect().center));
  await tester.pumpAndSettle();
}

Future<void> _controlShortcut(
  WidgetTester tester,
  LogicalKeyboardKey key,
) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 40; i++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump();
  }
  expect(finder, findsOneWidget);
}

void main() {
  testWidgets('段落笔记可取消删除，确认删除后可重新添加且保留收藏', (tester) async {
    final reading = await _createReading();
    final article = await reading.importText(
      title: 'Paragraph notes',
      content: 'This paragraph has a bookmark and a note.',
    );
    await reading.openArticle(article.id);
    await _pumpReader(tester, reading, article);

    Future<void> tap(Finder target) async {
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap(find.byTooltip('收藏段落'));
    await tap(find.byTooltip('添加笔记'));
    expect(find.text('删除笔记'), findsNothing);
    await tester.enterText(find.byType(TextField), '原笔记');
    await tap(find.text('保存'));
    await tap(find.byTooltip('编辑笔记'));
    await tester.enterText(find.byType(TextField), '   ');
    await tap(find.text('保存'));
    expect(find.text('删除段落笔记？'), findsOneWidget);
    await tap(find.text('取消').last);
    await tester.enterText(find.byType(TextField), '未保存的修改');
    await tap(find.text('删除笔记'));
    await tap(find.text('取消').last);
    expect(find.text('未保存的修改'), findsOneWidget);
    await tap(find.text('取消'));
    await tap(find.byTooltip('编辑笔记'));
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '原笔记',
    );
    await tap(find.text('删除笔记'));
    await tap(find.text('确认删除'));
    expect(find.byTooltip('添加笔记'), findsOneWidget);
    expect(
      reading.activeAnnotations.single.kind,
      ReadingAnnotationKind.bookmark,
    );
    await tap(find.byTooltip('添加笔记'));
    await tester.enterText(find.byType(TextField), '新笔记');
    await tap(find.text('保存'));
    expect(reading.activeAnnotations.map((item) => item.note), contains('新笔记'));
  });

  testWidgets('段落按钮固定在侧边空白且悬停不改变正文宽度', (tester) async {
    final reading = await _createReading();
    final article = await reading.importText(
      title: 'Hover layout',
      content:
          'Justin Heath’s detention comes amid audit of Ol Pejeta after '
          '17 black rhinos die at leading conservation site this year',
    );
    await reading.openArticle(article.id);
    await _pumpReader(tester, reading, article);

    final paragraph = find.byKey(const ValueKey('reading-paragraph-0'));
    final text = find.descendant(
      of: paragraph,
      matching: find.byType(SelectionArea),
    );
    expect(text, findsOneWidget);
    final beforeHover = tester.getRect(text);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(2, 2));
    await mouse.moveTo(tester.getCenter(paragraph));
    await tester.pumpAndSettle();

    final duringHover = tester.getRect(text);
    expect(duringHover.width, closeTo(beforeHover.width, 0.01));
    expect(duringHover.left, closeTo(beforeHover.left, 0.01));

    final bookmark = find.descendant(
      of: paragraph,
      matching: find.byTooltip('收藏段落'),
    );
    expect(bookmark, findsOneWidget);
    expect(
      tester.getRect(bookmark).left,
      greaterThanOrEqualTo(duringHover.right),
    );

    await mouse.moveTo(const Offset(2, 2));
    await tester.pumpAndSettle();
    final afterHover = tester.getRect(text);
    expect(afterHover.width, closeTo(beforeHover.width, 0.01));
    expect(afterHover.left, closeTo(beforeHover.left, 0.01));
  });

  testWidgets('宽阅读宽度与窄窗口下段落操作始终固定在正文右侧且不遮挡正文', (tester) async {
    final reading = await _createReading();
    await reading.updateSettings(
      reading.settings.copyWith(contentWidth: 920),
    );
    final article = await reading.importText(
      title: 'Wide layout',
      content:
          'A wide reader keeps the paragraph actions aligned to the right '
          'of the article body instead of floating over the text.',
    );
    await reading.openArticle(article.id);
    await _pumpReader(
      tester,
      reading,
      article,
      surfaceSize: const Size(1100, 700),
    );

    final paragraph = find.byKey(const ValueKey('reading-paragraph-0'));
    final text = find.descendant(
      of: paragraph,
      matching: find.byType(SelectionArea),
    );
    final bookmark = find.descendant(
      of: paragraph,
      matching: find.byTooltip('收藏段落'),
    );
    final title = find.text('Wide layout').last;
    expect(text, findsOneWidget);
    expect(bookmark, findsOneWidget);
    final beforeHover = tester.getRect(text);
    final paragraphRect = tester.getRect(paragraph);
    final bookmarkRect = tester.getRect(bookmark);
    final titleRect = tester.getRect(title);
    expect(bookmarkRect.left, greaterThanOrEqualTo(beforeHover.right));
    expect(bookmarkRect.right, lessThanOrEqualTo(paragraphRect.right));
    expect(titleRect.left, closeTo(beforeHover.left, 0.5));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(2, 2));
    await mouse.moveTo(tester.getCenter(paragraph));
    await tester.pumpAndSettle();
    final duringHover = tester.getRect(text);
    expect(duringHover.width, closeTo(beforeHover.width, 0.01));
    expect(duringHover.left, closeTo(beforeHover.left, 0.01));

    await mouse.moveTo(const Offset(2, 2));
    await tester.pumpAndSettle();
    final afterHover = tester.getRect(text);
    expect(afterHover.width, closeTo(beforeHover.width, 0.01));
    expect(afterHover.left, closeTo(beforeHover.left, 0.01));

    await tester.binding.setSurfaceSize(const Size(900, 700));
    await tester.pumpAndSettle();
    final narrowTextRect = tester.getRect(text);
    final narrowParagraphRect = tester.getRect(paragraph);
    final narrowBookmarkRect = tester.getRect(bookmark);
    expect(narrowBookmarkRect.left, greaterThanOrEqualTo(narrowTextRect.right));
    expect(
      narrowBookmarkRect.right,
      lessThanOrEqualTo(narrowParagraphRect.right),
    );
  });

  testWidgets('划词选区可通过外部点击、关闭按钮与 Esc 一键取消且不残留高亮', (tester) async {
    final reading = await _createReading();
    const content =
        'The remains of the elephant showed cut marks from stone tools.';
    final article = await reading.importText(
      title: 'Selection clear',
      content: content,
    );
    await reading.openArticle(article.id);
    await _pumpReader(tester, reading, article);

    RenderParagraph paragraphRender() {
      final sentence = find.byWidgetPredicate(
        (widget) => widget is InteractiveSentenceText && widget.text == content,
      );
      final textFinder = find.descendant(
        of: sentence,
        matching: find.byType(Text),
      );
      final richTextFinder = find.descendant(
        of: textFinder,
        matching: find.byType(RichText),
      );
      return tester.renderObject<RenderParagraph>(richTextFinder);
    }

    Future<void> dragSelectPhrase() async {
      final renderParagraph = paragraphRender();
      final start = content.indexOf('remains');
      final end = content.indexOf('elephant') + 'elephant'.length;
      final boxes = renderParagraph.getBoxesForSelection(
        TextSelection(baseOffset: start, extentOffset: end),
      );
      expect(boxes, isNotEmpty);
      final from = renderParagraph.localToGlobal(
        Offset(boxes.first.left + 1, boxes.first.toRect().center.dy),
      );
      final to = renderParagraph.localToGlobal(
        Offset(boxes.last.right - 1, boxes.last.toRect().center.dy),
      );
      final gesture = await tester.startGesture(
        from,
        kind: PointerDeviceKind.mouse,
      );
      await gesture.moveTo(to);
      await tester.pump();
      // 拖拽未松手时不提前弹出工具栏遮挡框选过程。
      expect(find.byType(ReadingSelectionToolbar), findsNothing);
      await gesture.up();
      await tester.pumpAndSettle();
    }

    // 1. 点击空白处立即关闭工具栏并清空底层选区，再点段落也不会复弹工具栏。
    await dragSelectPhrase();
    expect(find.byType(ReadingSelectionToolbar), findsOneWidget);
    expect(paragraphRender().selections, isNotEmpty);

    await tester.tapAt(const Offset(12, 120));
    await tester.pumpAndSettle();
    expect(find.byType(ReadingSelectionToolbar), findsNothing);
    expect(paragraphRender().selections, isEmpty);

    // 2. 点击工具栏关闭按钮同样清空选区。
    await dragSelectPhrase();
    expect(find.byType(ReadingSelectionToolbar), findsOneWidget);
    expect(paragraphRender().selections, isNotEmpty);
    await tester.tap(
      find.descendant(
        of: find.byType(ReadingSelectionToolbar),
        matching: find.byTooltip('关闭'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ReadingSelectionToolbar), findsNothing);
    expect(paragraphRender().selections, isEmpty);

    // 3. 按 Esc 同样清空选区。
    await dragSelectPhrase();
    expect(find.byType(ReadingSelectionToolbar), findsOneWidget);
    expect(paragraphRender().selections, isNotEmpty);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(ReadingSelectionToolbar), findsNothing);
    expect(paragraphRender().selections, isEmpty);
  });

  testWidgets('积累本作为一级 Tab 使用完整工作区', (tester) async {
    final reading = await _createReading();
    await tester.pumpWidget(_wrap(reading));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('reading-tab-saved-words')));
    await tester.pumpAndSettle();

    expect(find.text('文本阅读 · 积累本'), findsOneWidget);
    expect(find.byType(SavedWordsView), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
  });

  testWidgets('精读栏窄屏浮层且宽屏可拖拽持久化', (tester) async {
    final reading = await _createReading();
    final article = await reading.importText(
      title: 'Resizable tools',
      content: 'A readable paragraph with enough text for the tools panel.',
    );
    await reading.openArticle(article.id);
    await _pumpReader(tester, reading, article);

    await tester.tap(find.byKey(const ValueKey('reading-toggle-tools')));
    await tester.pumpAndSettle();
    final resizer = find.byKey(const ValueKey('reading-tools-resizer'));
    expect(resizer, findsOneWidget);
    expect(find.byType(ReadingToolsPanel), findsOneWidget);
    final beforeWidth = reading.settings.toolsPanelWidth;

    await tester.drag(resizer, const Offset(-60, 0));
    await tester.pumpAndSettle();
    expect(reading.settings.toolsPanelWidth, greaterThan(beforeWidth));

    await tester.binding.setSurfaceSize(const Size(1024, 680));
    await tester.pumpAndSettle();
    expect(resizer, findsNothing);
    expect(find.byType(ReadingToolsPanel), findsOneWidget);
    expect(
      tester.getRect(find.byKey(const ValueKey('reader-scroll-view'))).width,
      greaterThan(900),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('粘贴正文可导入并进入阅读器', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final reading = await _createReading();
    await tester.pumpWidget(_wrap(reading));
    await tester.pumpAndSettle();

    expect(find.text('文本阅读 · 文章库'), findsOneWidget);
    expect(find.text('还没有阅读文章'), findsOneWidget);
    expect(find.text('发现精选文章'), findsOneWidget);
    expect(find.text('导入第一篇文章'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reading-tab-import')));
    await tester.pumpAndSettle();
    expect(find.text('文本阅读 · 在线导入'), findsOneWidget);
    expect(find.text('导入新的阅读材料'), findsOneWidget);
    expect(find.text('导入来源'), findsOneWidget);
    expect(find.text('本机解析'), findsOneWidget);
    expect(find.text('开始阅读'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('reading-composer-field')),
      'A Quiet Morning\n\nThe sun rose over the quiet town.\n\nA reader opened the window.',
    );
    await tester.pump();
    final submit = find.byKey(const ValueKey('reading-composer-submit'));
    expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
    await tester.runAsync(() async {
      await tester.tap(submit);
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    for (var i = 0; i < 20 && !reading.hasActiveArticle; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();

    expect(reading.error, isNull);
    expect(reading.hasActiveArticle, isTrue);
    expect(find.text('A Quiet Morning'), findsWidgets);
    expect(
      find.textContaining('The sun rose over the quiet town.'),
      findsOneWidget,
    );
  });

  testWidgets('碎片新闻自动整理一次，可切换、编辑并导入所选稿件', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1180, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ai = _FakeReadingAiService();
    final reading = await _createReading(
      readingAiService: ai,
      fetchService: ArticleFetchService(
        httpGet: (_) async => const ArticleHttpResponse(
          statusCode: 200,
          contentType: 'text/html',
          body:
              '<html><head><title>Today in town</title></head><body><article>'
              '<p>10:32 GMT The town opened its first public library today with a celebration in the main square attended by the mayor and local school children.</p>'
              '<p>10:45 GMT The library offers free books and workshops to all residents and plans to start a series of evening classes later this month.</p>'
              '</article></body></html>',
        ),
      ),
    );
    await tester.pumpWidget(_wrap(reading));
    await tester.tap(find.byKey(const ValueKey('reading-tab-import')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('reading-composer-field')),
      'https://example.com/news',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('reading-composer-submit')));
    await _pumpUntilFound(tester, find.text('AI 整理稿'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.textContaining('At 10:32 GMT,'), findsOneWidget);
    await tester.tap(find.text('原始文稿'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.textContaining('At 10:32 GMT,'), findsNothing);
    expect(find.textContaining('10:45 GMT The library'), findsOneWidget);
    await tester.tap(find.text('AI 整理稿'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('编辑正文'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.enterText(
      find.byKey(const ValueKey('reading-import-body')),
      'The library opened today.',
    );
    await tester.tap(find.text('导入并阅读'));
    await tester.pumpAndSettle();
    expect(reading.activeArticle?.content, 'The library opened today.');
    expect(reading.activeArticle?.wordCount, 4);
    expect(ai.organizeCalls, 1);
  });

  testWidgets('粘贴正文仅在主动选择 AI 整理时发送，可改用原文', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1180, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ai = _FakeReadingAiService();
    final reading = await _createReading(readingAiService: ai);
    await tester.pumpWidget(_wrap(reading));
    await tester.tap(find.byKey(const ValueKey('reading-tab-import')));
    await tester.pumpAndSettle();
    const raw =
        '10:32 GMT The city opened the park.\n\n10:45 GMT The mayor spoke.';
    await tester.enterText(
      find.byKey(const ValueKey('reading-composer-field')),
      raw,
    );
    await tester.pump();
    expect(ai.organizeCalls, 0);
    await tester.tap(find.text('预览与整理'));
    await tester.pumpAndSettle();
    expect(ai.organizeCalls, 0);
    await tester.tap(find.byKey(const ValueKey('reading-import-ai-organize')));
    await tester.pumpAndSettle();
    expect(ai.organizeCalls, 0);
    await tester.tap(
      find.byKey(const ValueKey('reading-import-ai-organize-confirm')),
    );
    await _pumpUntilFound(tester, find.text('AI 整理稿'));
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.text('变更对比'), findsOneWidget);
    await tester.tap(find.text('原始文稿'));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.tap(find.text('导入并阅读'));
    await tester.pumpAndSettle();
    expect(reading.activeArticle?.content, raw);
    expect(reading.activeArticle?.sourceName, isNull);
    expect(ai.organizeCalls, 1);
  });

  testWidgets('本地导入仅在手动整理时发送勾选的正文', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 870));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final ai = _FakeReadingAiService();
    final reading = await _createReading(readingAiService: ai);
    await tester.pumpWidget(_wrap(reading));
    const raw = '10:32 GMT The park opened.\n\nPrivate note.\n\nThe council spoke.';
    final preview = await reading.previewContent(
      content: raw,
      title: 'Notes',
      sourceType: ReadingSourceType.txt,
    );
    final dialog = showArticleImportPreviewDialog(
      tester.element(find.byType(ReadingView)), preview, reading: reading,
    );
    await tester.pumpAndSettle();
    expect(ai.organizeCalls, 0);
    await tester.tap(find.byKey(const ValueKey('reading-import-paragraph-1')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('reading-import-ai-organize')));
    await tester.pumpAndSettle();
    expect(find.textContaining('AI 将会'), findsOneWidget);
    expect(find.textContaining('已排除 1 个未勾选段落'), findsOneWidget);
    expect(ai.organizeCalls, 0);
    await tester.tap(
      find.byKey(const ValueKey('reading-import-ai-organize-confirm')),
    );
    await tester.pumpAndSettle();
    expect(ai.organizeInput, '10:32 GMT The park opened.\n\nThe council spoke.');
    await tester.tap(find.text('导入并阅读'));
    await tester.pumpAndSettle();
    expect((await dialog).content, 'At 10:32 GMT, The park opened. The council spoke.');
  });

  testWidgets('未配置 AI 时提示失败并允许导入原稿', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final reading = await _createReading();
    await tester.pumpWidget(_wrap(reading));
    await tester.tap(find.byKey(const ValueKey('reading-tab-import')));
    await tester.pumpAndSettle();
    const raw = 'Host: Are you ready?\n\nGuest: Yes, I am.';
    await tester.enterText(
      find.byKey(const ValueKey('reading-composer-field')),
      raw,
    );
    await tester.pump();
    await tester.tap(find.text('预览与整理'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reading-import-ai-organize')));
    await tester.pumpAndSettle();
    expect(find.textContaining('当前未连接 AI 服务'), findsOneWidget);
    final confirmBtn = tester.widget<FilledButton>(
      find.byKey(const ValueKey('reading-import-ai-organize-confirm')),
    );
    expect(confirmBtn.onPressed, isNull);
    await tester.tap(find.text('取消').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('导入并阅读'));
    await tester.pumpAndSettle();
    expect(reading.activeArticle?.content, raw);
  });

  testWidgets('发现文章可读取 RSS 并抓取正文导入', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final service = ArticleFetchService(
      httpGet: (uri) async {
        if (uri.path == '/feed.xml') {
          return const ArticleHttpResponse(
            statusCode: 200,
            contentType: 'application/rss+xml',
            body: '''<?xml version="1.0"?>
<rss version="2.0"><channel>
<title>English Reading Feed</title><link>https://example.com</link>
<item><title>A Useful Article</title><link>https://example.com/article</link>
<description>Read this article.</description><pubDate>Fri, 04 Dec 2026</pubDate></item>
</channel></rss>''',
          );
        }
        return const ArticleHttpResponse(
          statusCode: 200,
          contentType: 'text/html',
          body: '''<html><head><title>A Useful Article</title></head><body><article>
<h1>A Useful Article</h1>
<p>This is a long English article with enough useful content for the reader. It contains several sentences and ideas that can be imported into the local reading library.</p>
<p>The second paragraph adds more context so the extraction service can confidently identify the main body of the page without navigation noise.</p>
</article></body></html>''',
        );
      },
    );
    final reading = await _createReading(fetchService: service);
    await tester.pumpWidget(_wrap(reading));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('reading-tab-discover')));
    await tester.pumpAndSettle();
    expect(find.text('发现英文阅读材料'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('reading-feed-field')),
      'https://example.com/feed.xml',
    );
    await tester.tap(find.byKey(const ValueKey('reading-feed-submit')));
    await tester.pumpAndSettle();
    expect(find.text('English Reading Feed'), findsOneWidget);
    expect(find.text('A Useful Article'), findsOneWidget);

    await tester.tap(find.text('导入阅读'));
    await _pumpUntilFound(tester, find.text('确认导入文章'));
    await tester.tap(find.text('导入并阅读'));
    await tester.pumpAndSettle();
    expect(find.text('A Useful Article'), findsWidgets);
    expect(
      find.textContaining('This is a long English article'),
      findsOneWidget,
    );
  });

  testWidgets('精选来源支持分类筛选、读取文章并导入阅读', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final guardian = curatedArticleSources.first;
    var feedRequests = 0;
    final service = ArticleFetchService(
      httpGet: (uri) async {
        if (uri.toString() == guardian.feedUrl) {
          feedRequests++;
          return const ArticleHttpResponse(
            statusCode: 200,
            contentType: 'application/rss+xml',
            body: '''<?xml version="1.0"?>
            <rss version="2.0"><channel>
            <title>Guardian Reading Feed</title><link>https://www.theguardian.com</link>
            <item><title>A Guardian Article</title>
            <link>https://www.theguardian.com/world/2026/dec/04/a-useful-article</link>
            <description>A useful international story.</description>
            <pubDate>Fri, 04 Dec 2026</pubDate></item>
            </channel></rss>''',
          );
        }
        return const ArticleHttpResponse(
          statusCode: 200,
          contentType: 'text/html',
          body: '''<html><head><title>A Guardian Article</title></head><body><article>
          <h1>A Guardian Article</h1>
          <p>This Guardian article contains enough English text to be imported into the local reader. It explains an international issue with clear context and useful vocabulary.</p>
          <p>The second paragraph provides additional detail so the extraction service can identify the complete article body without navigation noise.</p>
          </article></body></html>''',
        );
      },
    );
    final reading = await _createReading(fetchService: service);
    await tester.pumpWidget(_wrap(reading));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('reading-tab-discover')));
    await tester.pumpAndSettle();
    expect(find.text('精选外刊与新闻源'), findsOneWidget);
    expect(find.text('《卫报》'), findsOneWidget);
    expect(find.text('《经济学人》'), findsOneWidget);
    expect(find.text('《自然》'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reading-category-science')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('reading-source-the-guardian')),
      findsNothing,
    );
    final nature = find.byKey(const ValueKey('reading-source-nature'));
    await tester.ensureVisible(nature);
    expect(nature, findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reading-category-all')));
    await tester.pumpAndSettle();
    final guardianCard = find.byKey(
      const ValueKey('reading-source-the-guardian'),
    );
    await tester.ensureVisible(guardianCard);
    await tester.tap(guardianCard);
    await tester.pumpAndSettle();
    expect(find.text('A Guardian Article'), findsOneWidget);
    expect(feedRequests, 1);

    await tester.tap(find.text('导入阅读'));
    await _pumpUntilFound(tester, find.text('确认导入文章'));
    await tester.tap(find.text('导入并阅读'));
    await tester.pumpAndSettle();
    expect(find.text('A Guardian Article'), findsWidgets);
    expect(
      find.textContaining('This Guardian article contains enough English text'),
      findsOneWidget,
    );
  });

  testWidgets('点击已收藏词可以取消收藏并重新收藏', (tester) async {
    final reading = await _createReading();
    final article = await reading.importText(
      content: 'A reader opened the window.',
      title: 'Saved word',
    );
    await reading.openArticle(article.id);
    await reading.saveLookupWord(
      result: const WordLookupResult(
        query: 'reader',
        lemma: 'reader',
        definition: 'n. 读者',
        source: WordLookupSource.onlineDictionary,
      ),
      sentence: 'A reader opened the window.',
      paragraphIndex: 0,
    );
    await _pumpReader(
      tester,
      reading,
      article,
      lookupService: _lookupServiceFor('reader'),
    );

    await _tapWord(tester, 'reader');

    expect(find.byType(StudyWordPopover), findsOneWidget);
    await tester.tap(find.text('取消收藏'));
    await tester.pumpAndSettle();
    expect(reading.activeSavedWords, isEmpty);
    await tester.tap(find.text('+ 收藏到积累本'));
    await tester.pumpAndSettle();
    expect(find.text('取消收藏'), findsOneWidget);
    expect(find.text('+ 收藏到积累本'), findsNothing);
    expect(reading.activeSavedWords, hasLength(1));
  });

  testWidgets('Esc 与点击浮层外部都能关闭查词浮层', (tester) async {
    final reading = await _createReading();
    final article = await reading.importText(
      content: 'A reader opened the window.',
      title: 'Close lookup',
    );
    await reading.openArticle(article.id);
    await _pumpReader(
      tester,
      reading,
      article,
      lookupService: _lookupServiceFor('reader'),
    );

    await _tapWord(tester, 'reader');
    expect(find.byType(StudyWordPopover), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(StudyWordPopover), findsNothing);

    await _tapWord(tester, 'reader');
    expect(find.byType(StudyWordPopover), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(find.byType(StudyWordPopover), findsNothing);
  });

  testWidgets('阅读查词浮层可从头部区域直接拖动且无顶部灰色拖动条', (tester) async {
    final reading = await _createReading();
    final article = await reading.importText(
      content: 'A reader opened the window.',
      title: 'Drag lookup',
    );
    await reading.openArticle(article.id);
    await _pumpReader(
      tester,
      reading,
      article,
      lookupService: _lookupServiceFor('reader'),
    );

    await _tapWord(tester, 'reader');
    final popover = find.byType(StudyWordPopover);
    expect(popover, findsOneWidget);
    final beforeRect = tester.getRect(popover);

    await tester.drag(
      find.byKey(const ValueKey('study-word-drag-handle')),
      const Offset(80, 50),
    );
    await tester.pumpAndSettle();

    final afterRect = tester.getRect(popover);
    expect(afterRect.left, greaterThan(beforeRect.left + 40));
    expect(afterRect.top, greaterThan(beforeRect.top + 20));
  });

  testWidgets('深色主题统一应用到阅读背景和查词浮层', (tester) async {
    final reading = await _createReading();
    await reading.updateSettings(
      reading.settings.copyWith(pageTheme: ReadingPageTheme.dark),
    );
    final article = await reading.importText(
      content: 'A reader opened the window.',
      title: 'Dark reader',
    );
    await reading.openArticle(article.id);
    await _pumpReader(
      tester,
      reading,
      article,
      lookupService: _lookupServiceFor('reader'),
    );

    final colors = ReaderColors.fromTheme(ReadingPageTheme.dark);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is ColoredBox && widget.color == colors.background,
      ),
      findsOneWidget,
    );

    await _tapWord(tester, 'reader');
    final popover = find.descendant(
      of: find.byType(StudyWordPopover),
      matching: find.byType(Container),
    );
    final container = tester.widget<Container>(popover.first);
    expect((container.decoration! as BoxDecoration).color, colors.panel);
  });

  testWidgets('深色阅读设置弹窗使用高对比度阅读配色', (tester) async {
    final reading = await _createReading();
    await reading.updateSettings(
      reading.settings.copyWith(pageTheme: ReadingPageTheme.dark),
    );
    final article = await reading.importText(
      content: 'A reader opened the window.',
      title: 'Dark settings',
    );
    await reading.openArticle(article.id);
    await _pumpReader(tester, reading, article);

    await tester.tap(find.byKey(const ValueKey('reading-settings-button')));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    expect(dialog, findsOneWidget);
    expect(find.text('段落双语对照'), findsNothing);
    expect(find.text('跨文章生词标记'), findsOneWidget);
    expect(find.text('专注模式'), findsOneWidget);
    final theme = Theme.of(tester.element(dialog));
    final colors = ReaderColors.fromTheme(ReadingPageTheme.dark);
    expect(theme.colorScheme.surface, colors.panel);
    expect(theme.textTheme.bodyMedium?.color, colors.text);
    final chipLabelColors = tester
        .widgetList<ChoiceChip>(find.byType(ChoiceChip))
        .map((chip) => (chip.label as Text).style?.color)
        .toList();
    expect(chipLabelColors, isNotEmpty);
    expect(
      chipLabelColors.every(
        (color) => color == colors.text || color == colors.accent,
      ),
      isTrue,
    );
  });

  testWidgets('同一文章正文更新后阅读器重新切分段落并刷新', (tester) async {
    final reading = await _createReading();
    final article = await reading.importText(
      content: 'Old first paragraph.\n\nOld second paragraph.',
      title: 'Editable reader',
    );
    await reading.openArticle(article.id);
    await tester.pumpWidget(_wrap(reading));
    await tester.pumpAndSettle();
    expect(find.text('Old first paragraph.'), findsOneWidget);

    await reading.updateArticle(
      id: article.id,
      title: article.title,
      content: 'New first paragraph.\n\nNew second paragraph.',
    );
    await tester.pumpAndSettle();

    expect(find.text('New first paragraph.'), findsOneWidget);
    expect(find.text('New second paragraph.'), findsOneWidget);
    expect(find.text('Old first paragraph.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('重复单词选区按鼠标落点记录第二个匹配偏移', (tester) async {
    final reading = await _createReading();
    const content = 'A reader reads. A reader returns.';
    final article = await reading.importText(
      content: content,
      title: 'Repeated selection',
    );
    await reading.openArticle(article.id);
    await _pumpReader(tester, reading, article);

    final sentence = find.byWidgetPredicate(
      (widget) => widget is InteractiveSentenceText && widget.text == content,
    );
    final textFinder = find.descendant(
      of: sentence,
      matching: find.byType(Text),
    );
    final richTextFinder = find.descendant(
      of: textFinder,
      matching: find.byType(RichText),
    );
    final paragraph = tester.renderObject<RenderParagraph>(richTextFinder);
    final plainText = paragraph.text.toPlainText();
    final first = plainText.indexOf('reader');
    final second = plainText.indexOf('reader', first + 1);
    expect(second, greaterThan(first));
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: second, extentOffset: second + 'reader'.length),
    );
    expect(boxes, isNotEmpty);
    final secondCenter = paragraph.localToGlobal(boxes.first.toRect().center);
    final selectionArea = tester.widget<SelectionArea>(
      find.byType(SelectionArea).first,
    );
    selectionArea.onSelectionChanged!(
      const SelectedContent(plainText: 'reader'),
    );
    await tester.pump();
    final listener = tester.widget<Listener>(
      find
          .descendant(
            of: find.byKey(const ValueKey('reading-paragraph-0')),
            matching: find.byType(Listener),
          )
          .first,
    );
    listener.onPointerUp!(PointerUpEvent(pointer: 1, position: secondCenter));
    await tester.pumpAndSettle();

    expect(find.byType(ReadingSelectionToolbar), findsOneWidget);
    final save = find.byKey(const ValueKey('reading-selection-save'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();

    final annotation = reading.activeAnnotations.single;
    expect(annotation.selectedText, 'reader');
    expect(annotation.startOffset, second);
    expect(annotation.endOffset, second + 'reader'.length);

    tester
        .widget<SelectionArea>(find.byType(SelectionArea).first)
        .onSelectionChanged!(const SelectedContent(plainText: 'reader'));
    await tester.pump();
    listener.onPointerUp!(PointerUpEvent(pointer: 2, position: secondCenter));
    await tester.pumpAndSettle();
    await tester.tap(find.text('取消收藏'));
    await tester.pumpAndSettle();
    expect(reading.activeAnnotations, isEmpty);
  });

  testWidgets('按段落索引精准跳转并保持目标段落在视口内', (tester) async {
    final reading = await _createReading();
    final content = List.generate(
      100,
      (index) =>
          'Paragraph $index contains enough text to create a tall item. '
          'It has another sentence so the list can scroll precisely.',
    ).join('\n\n');
    final article = await reading.importText(
      content: content,
      title: 'Long reader',
    );
    await reading.openArticle(article.id, paragraphIndex: 60);
    await _pumpReader(tester, reading, article);

    final target = find.byKey(const ValueKey('reading-paragraph-60'));
    expect(target, findsOneWidget);
    final targetRect = tester.getRect(target);
    final viewportRect = tester.getRect(find.byKey(const ValueKey('reader-scroll-view')));
    expect(targetRect.top, greaterThanOrEqualTo(viewportRect.top - 1));
    expect(targetRect.top, lessThan(viewportRect.bottom));
  });

  testWidgets('桌面端滚动条可拖动并更新阅读位置', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    final reading = await _createReading();
    final content = List.generate(
      100,
      (index) =>
          'Paragraph $index contains enough text to create a tall item. '
          'It has another sentence so the list can scroll precisely.',
    ).join('\n\n');
    final article = await reading.importText(
      content: content,
      title: 'Interactive scrollbar',
    );
    await reading.openArticle(article.id);
    await _pumpReader(tester, reading, article);

    final locator = find.byKey(const ValueKey('reading-paragraph-locator'));
    expect(locator, findsOneWidget);
    expect(find.byType(Scrollbar), findsNothing);
    expect(find.byKey(const ValueKey('reading-paragraph-0')), findsOneWidget);

    final rect = tester.getRect(locator);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: const Offset(2, 2));
    await mouse.moveTo(rect.topCenter + const Offset(0, 4));
    await tester.pumpAndSettle();
    await mouse.down(rect.topCenter + const Offset(0, 4));
    await mouse.moveTo(rect.center);
    await mouse.up();
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('reading-paragraph-50')), findsOneWidget);
    expect(find.byKey(const ValueKey('reading-paragraph-0')), findsNothing);
  });

  testWidgets('销毁阅读器会保存防抖期内的最新进度', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final reading = await _createReading();
    final content = List.generate(
      100,
      (index) =>
          'Paragraph $index contains enough text to create a tall item. '
          'It has another sentence so the list can scroll precisely.',
    ).join('\n\n');
    final article = await reading.importText(
      content: content,
      title: 'Dispose progress',
    );
    await reading.openArticle(article.id);
    await _pumpReader(tester, reading, article);

    await tester.tap(find.byKey(const ValueKey('reading-paragraph-locator')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();

    expect(reading.activeProgress, isNotNull);
    expect(reading.activeProgress!.paragraphIndex, greaterThan(0));
    expect(reading.activeProgress!.percent, greaterThan(0));
  });

  testWidgets('桌面快捷键支持字号、段落导航与篇内搜索', (tester) async {
    final reading = await _createReading();
    final article = await reading.importText(
      content:
          'First paragraph has readable text.\n\n'
          'Second paragraph has more readable text.\n\n'
          'Third paragraph contains the search target.',
      title: 'Shortcuts',
    );
    await reading.openArticle(article.id);
    await _pumpReader(tester, reading, article);

    await _controlShortcut(tester, LogicalKeyboardKey.equal);
    expect(reading.settings.fontSize, 18);
    await _controlShortcut(tester, LogicalKeyboardKey.minus);
    expect(reading.settings.fontSize, 17);

    await tester.sendKeyEvent(LogicalKeyboardKey.keyJ);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reading-paragraph-1')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reading-paragraph-0')), findsOneWidget);

    await _controlShortcut(tester, LogicalKeyboardKey.keyF);
    final searchField = find.byKey(const ValueKey('reading-search-field'));
    expect(searchField, findsOneWidget);
    await tester.enterText(searchField, 'search target');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reading-paragraph-2')), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(searchField, findsNothing);
  });

  testWidgets('工具栏搜索统计全部命中并支持 Enter 与 Shift+Enter', (tester) async {
    final reading = await _createReading();
    final article = await reading.importText(
      title: 'Precise search',
      content:
          '# Chapter One\n\nreader reader reader.\n\n'
          '## Chapter Two\n\nA reader returns.',
    );
    await reading.openArticle(article.id);
    await _pumpReader(tester, reading, article);

    await tester.tap(find.byKey(const ValueKey('reading-search-button')));
    await tester.pumpAndSettle();
    final searchField = find.byKey(const ValueKey('reading-search-field'));
    await tester.enterText(searchField, 'reader');
    await tester.pumpAndSettle();
    expect(find.text('1 / 4 处'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('2 / 4 处'), findsOneWidget);
    final repeatedParagraph = tester.widget<InteractiveSentenceText>(
      find.byWidgetPredicate(
        (widget) =>
            widget is InteractiveSentenceText &&
            widget.text == 'reader reader reader.',
      ),
    );
    expect(repeatedParagraph.highlightMatchIndex, 1);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(find.text('1 / 4 处'), findsOneWidget);
  });

  testWidgets('文章目录可跳转到对应标题段落', (tester) async {
    final reading = await _createReading();
    final article = await reading.importText(
      title: 'Table of contents',
      content:
          '# Chapter One\n\n${List.filled(20, 'Intro paragraph with enough text.').join('\n\n')}\n\n'
          '## Chapter Two\n\nTarget paragraph after the heading.',
    );
    await reading.openArticle(article.id);
    await _pumpReader(tester, reading, article);

    await tester.tap(find.byKey(const ValueKey('reading-toc-button')));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    expect(dialog, findsOneWidget);
    await tester.tap(
      find.descendant(of: dialog, matching: find.text('Chapter Two')),
    );
    await tester.pumpAndSettle();

    final target = find.byKey(const ValueKey('reading-paragraph-22'));
    expect(target, findsOneWidget);
    final targetRect = tester.getRect(target);
    final viewportRect = tester.getRect(find.byKey(const ValueKey('reader-scroll-view')));
    expect(targetRect.top, greaterThanOrEqualTo(viewportRect.top - 1));
    expect(targetRect.top, lessThan(viewportRect.bottom));
  });

  testWidgets('段落快速定位条可拖动并更新阅读位置', (tester) async {
    final reading = await _createReading();
    final content = List.generate(
      80,
      (index) => 'Paragraph $index has enough text to create a tall item.',
    ).join('\n\n');
    final article = await reading.importText(
      content: content,
      title: 'Paragraph locator',
    );
    await reading.openArticle(article.id);
    await _pumpReader(tester, reading, article);

    final locator = find.byKey(const ValueKey('reading-paragraph-locator'));
    expect(locator, findsOneWidget);
    await tester.drag(locator, const Offset(0, 260));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reading-paragraph-0')), findsNothing);
    final visibleParagraphs = tester
        .widgetList<Widget>(
          find.byWidgetPredicate(
            (widget) =>
                widget.key is ValueKey<String> &&
                RegExp(r'^reading-paragraph-\d+$')
                    .hasMatch((widget.key as ValueKey<String>).value),
          ),
        )
        .map((widget) => (widget.key as ValueKey<String>).value)
        .toList();
    expect(
      visibleParagraphs.any((key) => int.parse(key.split('-').last) > 0),
      isTrue,
    );
  });

  testWidgets('定位条与滚动进度连续对应，拖到底部才显示 100%', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    final reading = await _createReading();
    final content = List.generate(
      100,
      (index) =>
          'Paragraph $index contains enough text to make this article tall.',
    ).join('\n\n');
    final article = await reading.importText(
      content: content,
      title: 'Scroll progress',
    );
    await reading.openArticle(article.id);
    await _pumpReader(tester, reading, article);

    final locator = find.byKey(const ValueKey('reading-paragraph-locator'));
    final rect = tester.getRect(locator);
    expect(_readerPercent(tester), 0);

    await tester.tapAt(rect.center);
    await tester.pumpAndSettle();
    expect(_readerPercent(tester), inInclusiveRange(40, 60));

    final gesture = await tester.startGesture(rect.center);
    await gesture.moveTo(rect.bottomCenter - const Offset(0, 8));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(_readerPercent(tester), 100);

    await tester.drag(
      find.byKey(const ValueKey('reader-scroll-view')),
      const Offset(0, 260),
    );
    await tester.pumpAndSettle();
    expect(_readerPercent(tester), lessThan(100));
  });

  testWidgets('窗口尺寸变化会关闭旧位置浮层', (tester) async {
    final reading = await _createReading();
    final article = await reading.importText(
      content: 'A reader opened the window.',
      title: 'Resize overlays',
    );
    await reading.openArticle(article.id);
    await _pumpReader(
      tester,
      reading,
      article,
      lookupService: _lookupServiceFor('reader'),
    );
    await _tapWord(tester, 'reader');
    expect(find.byType(StudyWordPopover), findsOneWidget);

    await tester.binding.setSurfaceSize(const Size(900, 700));
    await tester.pumpAndSettle();
    expect(find.byType(StudyWordPopover), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('单句段落在精读工作台只显示一次缓存译文', (tester) async {
    final ai = _FakeReadingAiService();
    final reading = await _createReading(readingAiService: ai);
    const sentence = 'A reader opened the window.';
    final article = await reading.importText(title: 'Single', content: sentence);
    await reading.openArticle(article.id);
    await reading.translateParagraph(0, sentence);
    await _pumpReader(tester, reading, article);
    await tester.tap(find.byTooltip('段落翻译与逐句工具').first);
    await tester.pumpAndSettle();

    final translation = find.descendant(
      of: find.byType(ReadingToolsPanel),
      matching: find.text('译文：$sentence'),
    );
    expect(translation, findsOneWidget);
    expect(ai.translateCalls, 1);
    await tester.tap(find.byTooltip('重新生成').first);
    await tester.pumpAndSettle();
    expect(translation, findsOneWidget);
    expect(ai.translateCalls, 2);
  });

  testWidgets('精读分析保留手动添加的多个段落并按段收藏', (tester) async {
    final reading = await _createReading();
    final article = await reading.importText(
      title: 'Multiple paragraphs',
      content: 'The first sentence.\n\nThe second sentence.',
    );
    await reading.openArticle(article.id);
    await _pumpReader(tester, reading, article);
    final tools = find.byTooltip('段落翻译与逐句工具');
    for (final index in [0, 1, 1]) {
      await tester.tap(tools.at(index));
      await tester.pumpAndSettle();
    }
    final first = find.text('第 1 段 · 段落精读');
    final second = find.text('第 2 段 · 段落精读');
    expect(second, findsOneWidget);
    expect(first, findsOneWidget);
    expect(tester.getTopLeft(second).dy, lessThan(tester.getTopLeft(first).dy));
    final listScrollable = find
        .descendant(
          of: find.byKey(const ValueKey('reading-tools-analysis-1')),
          matching: find.byType(Scrollable),
        )
        .first;
    final expandFirst = find.byKey(const ValueKey('paragraph-sentences-toggle-0'));
    await tester.dragUntilVisible(
      expandFirst,
      listScrollable,
      const Offset(0, -250),
    );
    await tester.pumpAndSettle();
    await tester.tap(expandFirst);
    await tester.pumpAndSettle();
    final saveSentence = find.byTooltip('收藏句子').last;
    await tester.dragUntilVisible(
      saveSentence,
      listScrollable,
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    await tester.tap(saveSentence);
    await tester.pumpAndSettle();
    expect(reading.activeAnnotations.single.paragraphIndex, 0);
    final removeFirst = find.byTooltip('移出精读').first;
    await tester.dragUntilVisible(
      removeFirst,
      listScrollable,
      const Offset(0, 250),
    );
    await tester.pumpAndSettle();
    await tester.tap(removeFirst);
    await tester.pumpAndSettle();
    expect(second, findsNothing);
    expect(first, findsOneWidget);
  });

  testWidgets('精读栏取消收藏只移除本段句子', (tester) async {
    final reading = await _createReading();
    const text = 'A reader opened the window.';
    final article = await reading.importText(
      title: 'Sentences',
      content: '$text\n\n$text',
    );
    await reading.openArticle(article.id);
    await reading.savePhrase(
      articleId: article.id,
      paragraphIndex: 1,
      text: text,
    );
    await _pumpReader(tester, reading, article);
    await tester.tap(find.byKey(const ValueKey('reading-toggle-tools')));
    await tester.pumpAndSettle();
    final expandZero = find.byKey(const ValueKey('paragraph-sentences-toggle-0'));
    await tester.ensureVisible(expandZero);
    await tester.tap(expandZero);
    await tester.pumpAndSettle();
    final saveBtn = find.byTooltip('收藏句子');
    await tester.ensureVisible(saveBtn);
    await tester.tap(saveBtn);
    await tester.pumpAndSettle();
    expect(reading.activeAnnotations, hasLength(2));
    await tester.tap(find.byTooltip('取消收藏'));
    await tester.pumpAndSettle();
    expect(reading.activeAnnotations.single.paragraphIndex, 1);
    expect(find.byTooltip('收藏句子'), findsOneWidget);
  });

  testWidgets('右侧精读栏替代底部弹窗并回显缓存分析与导读', (tester) async {
    final ai = _FakeReadingAiService();
    final reading = await _createReading(readingAiService: ai);
    final article = await reading.importText(
      title: 'Docked reader',
      content: 'A reader opened the window.\n\nAnother paragraph follows.',
    );
    await reading.openArticle(article.id);
    await reading.analyzeSentence('A reader opened the window.');
    await reading.translateText('A reader opened the window.');
    await _pumpReader(tester, reading, article);

    await tester.tap(find.byKey(const ValueKey('reading-toggle-tools')));
    await tester.pumpAndSettle();
    expect(find.byType(ReadingToolsPanel), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(tester.getSize(find.byType(ReadingToolsPanel)).width, 380);
    expect(find.text('精读分析'), findsOneWidget);
    expect(find.text('分析：A reader opened the window.'), findsOneWidget);
    expect(find.text('译文：A reader opened the window.'), findsOneWidget);

    await tester.tap(find.text('导读 & 自测'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('reading-generate-guide')));
    await tester.pumpAndSettle();
    expect(find.text('第一段介绍阅读场景。'), findsOneWidget);
    expect(find.text('opened the window'), findsOneWidget);
    expect(ai.guideCalls, 1);

    await tester.tap(find.byKey(const ValueKey('reading-tools-close')));
    await tester.pumpAndSettle();
    expect(find.byType(ReadingToolsPanel), findsNothing);
    await tester.tap(find.byKey(const ValueKey('reading-toggle-tools')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('导读 & 自测'));
    await tester.pumpAndSettle();
    expect(find.text('第一段介绍阅读场景。'), findsOneWidget);
    expect(ai.guideCalls, 1);
    await tester.tap(find.text('精读分析'));
    await tester.pumpAndSettle();
    expect(find.text('译文：A reader opened the window.'), findsOneWidget);
    expect(find.text('分析：A reader opened the window.'), findsOneWidget);
  });

  testWidgets('双语开关按可见段落翻译且关闭后保留缓存', (tester) async {
    final ai = _FakeReadingAiService();
    final reading = await _createReading(readingAiService: ai);
    final article = await reading.importText(
      title: 'Bilingual reader',
      content: 'A reader opened the window.\n\nAnother paragraph follows.',
    );
    await reading.openArticle(article.id);
    await _pumpReader(tester, reading, article);

    await tester.tap(find.byKey(const ValueKey('reading-toggle-bilingual')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 349));
    expect(reading.settings.bilingualMode, isTrue);
    expect(ai.translateCalls, 0);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reading-paragraph-translation-0')),
        matching: find.text('译文：A reader opened the window.'),
      ),
      findsOneWidget,
    );
    final callsAfterFirstVisible = ai.translateCalls;
    expect(callsAfterFirstVisible, greaterThanOrEqualTo(1));

    await tester.tap(find.byKey(const ValueKey('reading-toggle-bilingual')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('reading-paragraph-translation-0')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('reading-toggle-bilingual')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('reading-paragraph-translation-0')),
        matching: find.text('译文：A reader opened the window.'),
      ),
      findsOneWidget,
    );
    expect(ai.translateCalls, callsAfterFirstVisible);
  });

  testWidgets('全文朗读控制条可停止且返回文章库立即中断', (tester) async {
    final reading = await _createReading();
    final tts = _FakeReadingTtsService();
    final article = await reading.importText(
      content: 'First sentence. Second sentence.\n\nAnother paragraph.',
      title: 'Listening reader',
    );
    await reading.openArticle(article.id);
    await _pumpReader(tester, reading, article, ttsService: tts);

    await tester.tap(find.byKey(const ValueKey('reading-read-all')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('reading-tts-play-pause')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('reading-tts-stop')), findsOneWidget);
    expect(tts.calls, ['First sentence.']);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is InteractiveSentenceText &&
            widget.speechHighlightQuery == 'First sentence.',
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('reading-tts-stop')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reading-tts-stop')), findsNothing);
    expect(tts.stopCalls, greaterThanOrEqualTo(1));

    await tester.tap(find.byKey(const ValueKey('reading-read-all')));
    await tester.pumpAndSettle();
    expect(tts.calls, hasLength(2));
    await tester.tap(find.byTooltip('返回文章库'));
    await tester.pumpAndSettle();
    expect(reading.hasActiveArticle, isFalse);
    expect(tts.stopCalls, greaterThanOrEqualTo(2));
  });
}
