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
  Future<void> save({
    required List<SavedWordEntry> words,
    required List<SavedAnnotationEntry> annotations,
    String? articleId,
    String? articleTitle,
  }) async {
    calls++;
    this.words = words;
    this.annotations = annotations;
    this.articleId = articleId;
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
}
