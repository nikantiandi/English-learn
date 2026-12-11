import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart'
    hide ReadingAnnotation, ReadingArticle;
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/domain/reading_guide.dart';
import 'package:bilisub_studio/reading/presentation/reading_screen.dart';
import 'package:bilisub_studio/reading/services/reading_ai_service.dart';
import 'package:bilisub_studio/services/word_lookup_service.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/study_word_popover.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _SequentialContextAiService implements ReadingAiService {
  int explainCount = 0;

  @override
  Future<String> translate(
    String text, {
    String? articleTitle,
    String? previousContext,
    void Function(String partial)? onPartial,
  }) async => '译文：$text';

  @override
  Future<String> analyzeSentence(
    String text, {
    void Function(String partial)? onPartial,
  }) async => '分析：$text';

  @override
  Future<String> explainWordInContext({
    required String word,
    required String sentence,
    void Function(String partial)? onPartial,
  }) async {
    explainCount++;
    return '语境义第$explainCount版';
  }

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

void main() {
  testWidgets('书签和段落笔记不会高亮整段或拦截段内点击查词', (tester) async {
    const paragraph = 'Signal travels rapidly across networks.';
    final now = DateTime(2026, 4, 1);
    final tappedWords = <String>[];
    final tappedAnnotations = <ReadingAnnotation>[];

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: InteractiveSentenceText(
            text: paragraph,
            style: const TextStyle(fontSize: 16, color: Colors.black),
            enabled: true,
            annotations: [
              ReadingAnnotation(
                id: 'bm-1',
                articleId: 'a1',
                paragraphIndex: 0,
                kind: ReadingAnnotationKind.bookmark,
                selectedText: paragraph,
                createdAt: now,
                updatedAt: now,
              ),
              ReadingAnnotation(
                id: 'note-1',
                articleId: 'a1',
                paragraphIndex: 0,
                kind: ReadingAnnotationKind.note,
                selectedText: paragraph,
                note: '段落笔记',
                createdAt: now,
                updatedAt: now,
              ),
            ],
            onWordTap: (_, word, _) => tappedWords.add(word),
            onAnnotationTap: tappedAnnotations.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final richText = tester.widget<RichText>(find.byType(RichText));
    final rootSpan = richText.text as TextSpan;
    for (final child in rootSpan.children ?? const <InlineSpan>[]) {
      if (child is TextSpan) {
        expect(child.style?.backgroundColor, isNull);
      }
    }

    final box = tester.getRect(find.byType(InteractiveSentenceText));
    await tester.tapAt(Offset(box.left + 12, box.top + 8));
    await tester.pumpAndSettle();

    expect(tappedAnnotations, isEmpty);
    expect(tappedWords, ['Signal']);
  });

  testWidgets('跨文章同名生词可独立收藏且不串用他文语境义，重新生成语境义后可再次保存', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final db = ReadingDatabase(NativeDatabase.memory());
    final ai = _SequentialContextAiService();
    final reading = ReadingController(
      db: db,
      readingAiService: ai,
      seedSampleArticles: false,
    );
    addTearDown(db.close);
    addTearDown(reading.dispose);
    await reading.init();

    final articleA = await reading.importText(
      title: 'Article A',
      content: 'Signal appears in article A.',
    );
    final articleB = await reading.importText(
      title: 'Article B',
      content: 'Signal carries a new meaning in article B.',
    );

    await reading.openArticle(articleA.id);
    await reading.saveLookupWord(
      result: const WordLookupResult(
        query: 'Signal',
        lemma: 'signal',
        definition: 'n. 信号',
        source: WordLookupSource.localWordbook,
      ),
      sentence: 'Signal appears in article A.',
      paragraphIndex: 0,
      contextMeaning: '文章A的语境义',
    );

    // 切换到文章 B
    await reading.openArticle(articleB.id);
    final lookupService = WordLookupService(
      localLookup: (candidates) async => const LocalWordEntry(
        id: 'w-signal',
        lemma: 'signal',
        definition: 'n. 信号',
        partOfSpeech: 'n.',
      ),
      disableNetwork: true,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<ReadingController>.value(
        value: reading,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: ReadingScreen(
              article: articleB,
              lookupService: lookupService,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final sentenceFinder = find.byType(InteractiveSentenceText).first;
    final rect = tester.getRect(sentenceFinder);
    await tester.tapAt(Offset(rect.left + 14, rect.top + 10));
    await tester.pumpAndSettle();

    // 文章 B 尚未收藏该词，且不应显示文章 A 的语境义
    expect(find.text('+ 收藏到积累本'), findsOneWidget);
    expect(find.text('文章A的语境义'), findsNothing);

    // 生成第一版语境义并保存
    await tester.tap(find.byKey(const ValueKey('study-word-explain-context')));
    await tester.pumpAndSettle();
    expect(find.text('语境义第1版'), findsOneWidget);

    final saveContextFinder = find.byKey(
      const ValueKey('study-word-save-context'),
    );
    await tester.ensureVisible(saveContextFinder);
    await tester.pumpAndSettle();
    await tester.tap(saveContextFinder);
    await tester.pumpAndSettle();
    expect(
      reading.activeSavedWordFor('signal')?.contextMeaning,
      '语境义第1版',
    );

    // 重新生成第二版语境义后，应可再次保存并覆盖更新
    final explainContextFinder = find.byKey(
      const ValueKey('study-word-explain-context'),
    );
    await tester.ensureVisible(explainContextFinder);
    await tester.pumpAndSettle();
    await tester.tap(explainContextFinder);
    await tester.pumpAndSettle();
    expect(find.text('语境义第2版'), findsOneWidget);

    await tester.ensureVisible(saveContextFinder);
    await tester.pumpAndSettle();
    await tester.tap(saveContextFinder);
    await tester.pumpAndSettle();
    expect(
      reading.activeSavedWordFor('signal')?.contextMeaning,
      '语境义第2版',
    );
  });
}
