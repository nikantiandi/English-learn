import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart'
    hide ReadingAnnotation, ReadingArticle;
import 'package:bilisub_studio/reading/domain/article_organization.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/domain/paragraph_study.dart';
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
  }) => throw UnimplementedError();

  int explainCount = 0;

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
  }) async => const ParagraphStudyReport(logicSummary: '段落逻辑');

  @override
  Future<String> askAboutParagraph({
    required String paragraph,
    required String question,
    String? articleTitle,
    String? previousContext,
    List<({String question, String answer})> history = const [],
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async => '追问解答：$question';

  @override
  Future<String> explainWordInContext({
    required String word,
    required String sentence,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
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
