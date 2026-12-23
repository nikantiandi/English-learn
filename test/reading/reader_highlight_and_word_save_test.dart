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
import 'package:bilisub_studio/services/offline_dictionary_service.dart';
import 'package:bilisub_studio/services/word_lookup_service.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/study_word_popover.dart';
import 'package:drift/native.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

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

  testWidgets('阅读页点击已收藏生词仍经 WordLookupService 补全离线词典元数据并保留本文例句上下文', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final dictDb = sqlite.sqlite3.openInMemory();
    dictDb.execute('''
      CREATE TABLE entries (
        key TEXT PRIMARY KEY,
        word TEXT NOT NULL,
        phonetic TEXT,
        phonetic_uk TEXT,
        phonetic_us TEXT,
        translation TEXT NOT NULL,
        en_definition TEXT,
        tags TEXT,
        collins INTEGER NOT NULL DEFAULT 0,
        oxford INTEGER NOT NULL DEFAULT 0,
        exchange TEXT,
        example TEXT,
        example_zh TEXT
      ) WITHOUT ROWID
    ''');
    dictDb.execute('''
      CREATE TABLE lemmas (
        inflected TEXT PRIMARY KEY,
        lemma TEXT NOT NULL
      ) WITHOUT ROWID
    ''');
    dictDb.execute('''
      CREATE TABLE examples (
        id INTEGER PRIMARY KEY,
        entry_key TEXT NOT NULL,
        pos TEXT,
        sense TEXT,
        en TEXT NOT NULL,
        zh TEXT,
        source TEXT NOT NULL DEFAULT 'curated',
        sort_order INTEGER NOT NULL DEFAULT 0
      )
    ''');
    dictDb.execute(
      'INSERT INTO entries '
      '(key, word, phonetic, phonetic_uk, phonetic_us, translation, en_definition, tags, collins, oxford, exchange, example, example_zh) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        'anchor',
        'anchor',
        'ˈæŋkə(r)',
        'ˈæŋkə(r)',
        'ˈæŋkər',
        'n. 锚',
        'n. a mechanical device that prevents a vessel from moving',
        'cet4 ky',
        3,
        1,
        's:anchors/p:anchored/d:anchored/i:anchoring/3:anchors',
        'Drop the anchor.',
        '抛锚。',
      ],
    );
    dictDb.execute(
      'INSERT INTO entries (key, word, translation) VALUES (?, ?, ?)',
      ['offer', 'offer', 'v. 提供；主动提出'],
    );
    dictDb.execute(
      'INSERT INTO examples '
      '(id, entry_key, pos, sense, en, zh, source, sort_order) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?), (?, ?, ?, ?, ?, ?, ?, ?)',
      [
        1,
        'anchor',
        'n.',
        '锚',
        'Drop the anchor.',
        '抛锚。',
        'curated',
        0,
        2,
        'anchor',
        'v.',
        '固定/支撑',
        'She anchored the news broadcast.',
        '她主持了新闻播报。',
        'curated',
        1,
      ],
    );
    final dict = OfflineDictionary.fromDatabase(dictDb);
    addTearDown(() {
      dict.dispose();
      dictDb.close();
    });

    final db = ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(db: db, seedSampleArticles: false);
    addTearDown(db.close);
    addTearDown(reading.dispose);
    await reading.init();

    final article = await reading.importText(
      title: 'Harbor Notes',
      content: 'Anchor kept the vessel steady. Offer arrived before noon.',
    );
    await reading.openArticle(article.id);
    await reading.saveLookupWord(
      result: const WordLookupResult(
        query: 'Anchor',
        lemma: 'anchor',
        definition: 'n. 锚（我的笔记）',
        source: WordLookupSource.localWordbook,
      ),
      sentence: 'Anchor kept the vessel steady.',
      paragraphIndex: 0,
    );
    await reading.saveLookupWord(
      result: const WordLookupResult(
        query: 'off',
        lemma: 'off',
        definition: 'adv. 离开',
        source: WordLookupSource.localWordbook,
      ),
      sentence: 'Turn it off.',
      paragraphIndex: 0,
    );

    final lookupService = WordLookupService(
      localLookup: reading.lookupSavedWordByCandidates,
      localLookupSync: reading.lookupSavedWordByCandidatesSync,
      offlineDictionary: dict,
      disableNetwork: true,
    );
    addTearDown(lookupService.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<ReadingController>.value(
        value: reading,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: ReadingScreen(
              article: article,
              lookupService: lookupService,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> tapWord(String word) async {
      final sentence = find.byWidgetPredicate(
        (widget) =>
            widget is InteractiveSentenceText && widget.text.contains(word),
      );
      expect(sentence, findsOneWidget);
      final textFinder = find.descendant(
        of: sentence,
        matching: find.byType(Text),
      );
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

    // 点击已收藏词 Anchor
    await tapWord('Anchor');

    final popover = find.byType(StudyWordPopover);
    expect(popover, findsOneWidget);
    expect(find.text('锚（我的笔记）'), findsOneWidget);
    // 验证离线词典丰富元数据全部透传
    expect(find.text('英'), findsOneWidget);
    expect(find.text('/ˈæŋkə(r)/'), findsOneWidget);
    expect(find.text('美'), findsOneWidget);
    expect(find.text('/ˈæŋkər/'), findsOneWidget);
    expect(find.text('四级 · 考研'), findsOneWidget);
    expect(find.text('柯林斯 ★3'), findsOneWidget);
    expect(find.text('牛津3000'), findsOneWidget);
    expect(find.textContaining('复数 anchors'), findsOneWidget);
    expect(find.text('取消收藏'), findsOneWidget);
    // 本文收藏句与离线多义项例句同时保留
    expect(
      find.descendant(
        of: popover,
        matching: find.text('Anchor kept the vessel steady.'),
      ),
      findsOneWidget,
    );
    expect(find.text('更多例句 (2) ▾'), findsOneWidget);
    final moreBtn = find.byKey(const ValueKey('study-word-toggle-more-examples'));
    await tester.ensureVisible(moreBtn);
    await tester.tap(moreBtn);
    await tester.pumpAndSettle();
    expect(find.text('Drop the anchor.'), findsOneWidget);
    expect(find.text('She anchored the news broadcast.'), findsOneWidget);

    final enDefToggle = find.byKey(const ValueKey('study-word-toggle-en-def'));
    await tester.ensureVisible(enDefToggle);
    await tester.tap(enDefToggle);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('a mechanical device that prevents a vessel'),
      findsOneWidget,
    );

    // 关闭浮层，再点 Offer：虽已收藏 off，但阅读页不得误中 off 或标记为已收藏
    await tester.tap(find.byKey(const ValueKey('study-word-close')));
    await tester.pumpAndSettle();
    await tapWord('Offer');

    expect(find.byType(StudyWordPopover), findsOneWidget);
    expect(find.text('offer'), findsOneWidget);
    expect(find.text('提供；主动提出'), findsOneWidget);
    expect(find.text('+ 收藏到积累本'), findsOneWidget);
    expect(find.text('取消收藏'), findsNothing);

    // 跨文章点击已在别文收藏的 anchor：仍补全离线词典元数据，且保留本文例句而非他文旧句
    final articleB = await reading.importText(
      title: 'Second Harbor',
      content: 'Anchor held firm against the storm.',
    );
    await reading.openArticle(articleB.id);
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

    await tapWord('Anchor');
    final popoverB = find.byType(StudyWordPopover);
    expect(popoverB, findsOneWidget);
    expect(find.text('/ˈæŋkə(r)/'), findsOneWidget);
    expect(find.text('/ˈæŋkər/'), findsOneWidget);
    expect(find.text('四级 · 考研'), findsOneWidget);
    expect(find.text('柯林斯 ★3'), findsOneWidget);
    expect(find.text('牛津3000'), findsOneWidget);
    expect(find.text('+ 收藏到积累本'), findsOneWidget);
    expect(
      find.descendant(
        of: popoverB,
        matching: find.text('Anchor held firm against the storm.'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: popoverB,
        matching: find.text('Anchor kept the vessel steady.'),
      ),
      findsNothing,
    );
  });
}
