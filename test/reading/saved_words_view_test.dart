import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/presentation/saved_words_view.dart';
import 'package:bilisub_studio/reading/services/reading_markdown_exporter.dart';
import 'package:bilisub_studio/services/word_lookup_service.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _FakeMarkdownExporter extends ReadingMarkdownExporter {
  int calls = 0;
  List<SavedWordEntry>? words;
  List<SavedAnnotationEntry>? annotations;
  String? articleId;

  @override
  Future<bool> save({
    required List<SavedWordEntry> words,
    required List<SavedAnnotationEntry> annotations,
    String? articleId,
    String? articleTitle,
    SavedWordSourceType? sourceFilter,
  }) async {
    calls++;
    this.words = words;
    this.annotations = annotations;
    this.articleId = articleId;
    return true;
  }
}

void main() {
  late ReadingDatabase db;
  late ReadingController controller;
  late _FakeMarkdownExporter exporter;

  setUp(() async {
    db = ReadingDatabase(NativeDatabase.memory());
    controller = ReadingController(db: db);
    exporter = _FakeMarkdownExporter();
    await controller.init();
  });

  tearDown(() async {
    controller.dispose();
    await db.close();
  });

  Future<void> seedNotebook() async {
    final first = await controller.importText(
      title: 'First article',
      content: 'The reader opened the book.\n\nA reader returns tomorrow.',
    );
    await controller.openArticle(first.id);
    await controller.saveLookupWord(
      result: const WordLookupResult(
        query: 'reader',
        lemma: 'reader',
        definition: 'n. 读者',
        source: WordLookupSource.onlineYoudao,
      ),
      sentence: 'The reader opened the book.',
      paragraphIndex: 0,
    );
    await controller.savePhrase(
      articleId: first.id,
      paragraphIndex: 0,
      text: 'opened the book',
      meaning: '打开书',
    );
    await controller.saveNote(
      articleId: first.id,
      paragraphIndex: 0,
      paragraphText: 'The reader opened the book.',
      note: '注意一般过去时。',
    );

    final second = await controller.importText(
      title: 'Second article',
      content: 'Another reader arrived.',
    );
    await controller.openArticle(second.id);
    await controller.saveLookupWord(
      result: const WordLookupResult(
        query: 'reader',
        lemma: 'reader',
        definition: 'n. 读者',
        source: WordLookupSource.onlineYoudao,
      ),
      sentence: 'Another reader arrived.',
      paragraphIndex: 0,
    );
    await controller.refresh();
  }

  testWidgets('积累本提供三栏、搜索、跳转与 Markdown 导出', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await seedNotebook();
    String? openedArticleId;
    int? openedParagraph;
    await tester.pumpWidget(
      ChangeNotifierProvider<ReadingController>.value(
        value: controller,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: SavedWordsView(
              markdownExporter: exporter,
              onOpenContext: (article, paragraphIndex) {
                openedArticleId = article.article.id;
                openedParagraph = paragraphIndex;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(Tab, '生词'), findsOneWidget);
    expect(find.widgetWithText(Tab, '短语与好句'), findsOneWidget);
    expect(find.widgetWithText(Tab, '段落笔记'), findsOneWidget);
    expect(find.text('待复习'), findsNothing);
    expect(find.text('reader'), findsNWidgets(2));

    await tester.tap(find.widgetWithText(Tab, '短语与好句'));
    await tester.pumpAndSettle();
    expect(find.text('opened the book'), findsOneWidget);
    expect(find.text('释义：打开书'), findsOneWidget);

    await tester.tap(find.widgetWithText(Tab, '段落笔记'));
    await tester.pumpAndSettle();
    expect(find.text('注意一般过去时。'), findsOneWidget);

    await tester.tap(find.widgetWithText(Tab, '生词'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'missing');
    await tester.pump();
    expect(find.text('没有匹配的生词'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'reader');
    await tester.pumpAndSettle();
    await tester.tap(find.text('reader').last);
    await tester.pumpAndSettle();
    expect(openedArticleId, isNotNull);
    expect(openedParagraph, 0);

    await tester.tap(find.byKey(const ValueKey('reading-export-markdown')));
    await tester.pumpAndSettle();
    expect(exporter.calls, 1);
    expect(exporter.words, hasLength(2));
    expect(exporter.annotations, hasLength(2));
    expect(exporter.articleId, isNull);
  });

  testWidgets('积累本展示精听与考研来源生词，且无打开文章时删除立即刷新界面', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await controller.saveExternalWord(
      sourceType: SavedWordSourceType.listening,
      sourceId: r'D:\BiliSub\output\BBC\Ep1',
      sourceTitle: 'BBC · Ep1',
      lemma: 'resilient',
      definition: 'adj. 有韧性的',
      sentence: 'People are resilient.',
      sentenceTranslation: '人们很有韧性。',
      paragraphIndex: 4,
    );
    await controller.saveExternalWord(
      sourceType: SavedWordSourceType.practice,
      sourceId: 'english1_2025:reading_1',
      sourceTitle: '2025 英语（一） · Text 1',
      lemma: 'mitigate',
      definition: 'v. 缓解；减轻',
      sentence: 'Policies aim to mitigate risks.',
    );
    controller.closeArticle();

    SavedWordEntry? openedExternal;
    await tester.pumpWidget(
      ChangeNotifierProvider<ReadingController>.value(
        value: controller,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: SavedWordsView(
              markdownExporter: exporter,
              onOpenContext: (_, _) {},
              onOpenExternalContext: (entry) => openedExternal = entry,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('resilient'), findsOneWidget);
    expect(find.text('mitigate'), findsOneWidget);
    expect(find.text('人们很有韧性。'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('saved-words-source-listening')));
    await tester.pumpAndSettle();
    expect(find.text('resilient'), findsOneWidget);
    expect(find.text('mitigate'), findsNothing);

    await tester.tap(find.text('resilient'));
    await tester.pumpAndSettle();
    expect(openedExternal?.word.lemma, 'resilient');

    await tester.tap(find.byIcon(Icons.delete_outline).first);
    await tester.pumpAndSettle();
    expect(find.text('resilient'), findsNothing);
    expect(controller.savedWords.any((e) => e.word.lemma == 'resilient'), isFalse);
  });

  testWidgets('积累本短语与好句卡片展示划线高亮附带的批注笔记', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final article = await controller.importText(
      title: 'Highlight Note Article',
      content: 'A calm English reader enjoys daily study.',
    );
    await controller.openArticle(article.id);
    await controller.savePhrase(
      articleId: article.id,
      paragraphIndex: 0,
      text: 'calm English reader',
      color: '#F5E5B8',
    );
    final phraseAnn = controller.activeAnnotations.firstWhere(
      (a) => a.selectedText == 'calm English reader',
    );
    await controller.updateAnnotation(
      id: phraseAnn.id,
      note: '高频搭配：从容的英语阅读者',
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<ReadingController>.value(
        value: controller,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: SavedWordsView(
              markdownExporter: exporter,
              onOpenContext: (_, _) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('短语与好句').last);
    await tester.pumpAndSettle();

    expect(find.text('calm English reader'), findsOneWidget);
    expect(find.text('批注：高频搭配：从容的英语阅读者'), findsOneWidget);
  });
}
