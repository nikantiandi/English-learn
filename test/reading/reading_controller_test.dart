import 'dart:async';
import 'dart:io';

import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart';
import 'package:bilisub_studio/reading/domain/article_organization.dart';
import 'package:bilisub_studio/reading/domain/article_source.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/domain/paragraph_study.dart';
import 'package:bilisub_studio/reading/domain/reading_guide.dart';
import 'package:bilisub_studio/reading/services/article_fetch_service.dart';
import 'package:bilisub_studio/reading/services/reading_ai_service.dart';
import 'package:bilisub_studio/reading/services/reading_sample_service.dart';
import 'package:bilisub_studio/models.dart' show DownloadSettings, ProxyMode;
import 'package:bilisub_studio/services/word_lookup_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeReadingAiService implements ReadingAiService {
  int organizeCalls = 0;
  String? organized;
  ArticleOrganizationMode? lastMode;
  ReadingSourceType? lastSourceType;
  bool? lastManual;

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
    lastMode = mode;
    lastSourceType = sourceType;
    lastManual = manual;
    if (cancelToken?.isCancelled == true) {
      throw const AiCancelledException();
    }
    final result = organized ?? text.replaceAll('\n\n', ' ');
    onPartial?.call(result);
    return result;
  }

  int translateCalls = 0;
  int analyzeCalls = 0;
  int paragraphStudyCalls = 0;
  int askCalls = 0;
  int contextCalls = 0;
  int guideCalls = 0;
  final List<({String text, String? articleTitle, String? previousContext})>
  translateRequests = [];

  @override
  Future<String> translate(
    String text, {
    String? articleTitle,
    String? previousContext,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async {
    translateCalls++;
    translateRequests.add((
      text: text,
      articleTitle: articleTitle,
      previousContext: previousContext,
    ));
    onPartial?.call('译文：');
    return '译文：$text';
  }

  @override
  Future<String> analyzeSentence(
    String text, {
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async {
    analyzeCalls++;
    onPartial?.call('分析：');
    return '分析：$text';
  }

  @override
  Future<ParagraphStudyReport> analyzeParagraph({
    required String paragraph,
    String? articleTitle,
    String? previousContext,
    AiCancelToken? cancelToken,
  }) async {
    paragraphStudyCalls++;
    return ParagraphStudyReport(
      logicSummary: '逻辑：$paragraph',
      discourseRole: '观点提出',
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
    onPartial?.call('解答：');
    return '解答：$question';
  }

  @override
  Future<String> explainWordInContext({
    required String word,
    required String sentence,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async {
    contextCalls++;
    onPartial?.call('$word ');
    return '$word 在句中的语境义';
  }

  @override
  Future<ReadingArticleGuide> generateArticleGuide({
    required String title,
    required List<String> paragraphs,
  }) async {
    guideCalls++;
    return ReadingArticleGuide(
      paragraphSummaries: [
        ReadingParagraphSummary(
          paragraphIndex: 0,
          mainIdea: '文章开篇点题。',
          structureRole: '引入',
        ),
      ],
      collocations: const [
        ReadingCollocation(phrase: 'open new worlds', meaning: '开阔视野'),
      ],
      questions: const [
        ReadingComprehensionQuestion(
          question: '文章主旨是什么？',
          options: ['阅读的意义', '天气变化', '旅行计划', '学习方法'],
          correctOptionIndex: 0,
          answer: '阅读的意义',
          explanation: '文章围绕阅读展开。',
        ),
      ],
    );
  }

  @override
  void dispose() {}
}

class _RecordingArticleFetchService extends ArticleFetchService {
  final List<({String? proxyUrl, bool direct})> proxyCalls = [];
  int feedRequests = 0;

  @override
  Future<FetchedFeed> fetchFeed(String rawUrl) async {
    feedRequests++;
    return FetchedFeed(
      title: 'Timed feed',
      siteUrl: normalizeArticleUrl(rawUrl).toString(),
      items: const [
        FetchedFeedItem(title: 'Timed item', link: 'https://example.com/item'),
      ],
    );
  }

  @override
  void configureProxy({
    String? proxyUrl,
    bool direct = false,
    bool bypassCnDirect = true,
  }) {
    proxyCalls.add((proxyUrl: proxyUrl, direct: direct));
    super.configureProxy(
      proxyUrl: proxyUrl,
      direct: direct,
      bypassCnDirect: bypassCnDirect,
    );
  }

  @override
  Future<FetchedArticle> fetchArticle(String rawUrl) async {
    return FetchedArticle(
      title: 'Feed article',
      content: 'This feed article contains enough readable content for the import preview and proxy configuration test.',
      sourceUrl: normalizeArticleUrl(rawUrl).toString(),
    );
  }
}

class _ControlledReadingAiService implements ReadingAiService {
  @override
  Future<ReadingAiAvailability> checkAvailability() async =>
      const ReadingAiAvailability(available: true, modelName: 'controlled-model');

  @override
  Future<String> organizeArticle(
    String text, {
    ArticleOrganizationMode mode = ArticleOrganizationMode.standard,
    ReadingSourceType sourceType = ReadingSourceType.web,
    bool manual = false,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) => throw UnimplementedError();

  final List<
    ({
      String text,
      Completer<String> completer,
      void Function(String partial)? onPartial,
    })
  >
  _pending = [];
  int active = 0;
  int maxActive = 0;
  int translateCalls = 0;

  bool get hasPending => _pending.isNotEmpty;

  @override
  Future<String> translate(
    String text, {
    String? articleTitle,
    String? previousContext,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async {
    translateCalls++;
    active++;
    if (active > maxActive) maxActive = active;
    final completer = Completer<String>();
    _pending.add((text: text, completer: completer, onPartial: onPartial));
    try {
      return await completer.future;
    } finally {
      active--;
    }
  }

  void emitPartialNext(String partial) {
    _pending.first.onPartial?.call(partial);
  }

  void completeNext() {
    final item = _pending.removeAt(0);
    item.completer.complete('译文：${item.text}');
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
  }) async => ParagraphStudyReport(logicSummary: '逻辑：$paragraph');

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
  }) async => const ReadingArticleGuide(
    paragraphSummaries: [],
    collocations: [],
    questions: [],
  );

  @override
  void dispose() {}
}

void main() {
  group('导入前 AI 整理', () {
    late ReadingController reading;
    late _FakeReadingAiService ai;
    const live =
        '10:32 GMT The town opened a new library.\n\n10:45 GMT The mayor spoke.';
    Future<ArticleImportPreview> preview(
      String text, {
      ReadingSourceType type = ReadingSourceType.web,
      String? url,
    }) => reading.previewContent(
      content: text,
      title: 'Report',
      sourceType: type,
      sourceName: url,
    );

    setUp(() async {
      ai = _FakeReadingAiService();
      reading = ReadingController(
        db: ReadingDatabase(NativeDatabase.memory()),
        readingAiService: ai,
      );
      addTearDown(reading.dispose);
      await reading.init();
    });

    test('完整文章、本地文档、重复文章和长文不会自动调用模型，关闭选项会保存', () async {
      const url = 'https://example.com/live';
      await reading.importText(content: live, sourceName: url);
      for (final item in [
        await preview(
          'The city opened the library today.\n\nIt is open every day.',
        ),
        await preview(live, type: ReadingSourceType.pdf),
        await preview(live, type: ReadingSourceType.paste),
        await preview(live, url: url),
        await preview('$live ${'word ' * 1500}'),
        await preview('$live ${'x' * 10000}'),
      ]) {
        expect(await reading.organizeImport(item), item.content);
      }
      await reading.updateSettings(
        reading.settings.copyWith(autoOrganizeWeb: false),
      );
      await reading.init();
      expect(await reading.organizeImport(await preview(live)), live);
      expect(ai.organizeCalls, 0);
      expect(
        await reading.organizeImport(await preview(live), manual: true),
        contains('. 10:45'),
      );
      expect(ai.organizeCalls, 1);
    });

    test('碎片稿合并并发请求、复用缓存，原稿变化时重新整理', () async {
      final item = await preview(live);
      final drafts = await Future.wait([
        reading.organizeImport(item),
        reading.organizeImport(item),
      ]);
      expect(drafts, everyElement(contains('. 10:45')));
      expect(await reading.organizeImport(item), drafts.first);
      expect(ai.organizeCalls, 1);
      await reading.organizeImport(
        await preview(live.replaceFirst('town', 'city')),
      );
      expect(ai.organizeCalls, 2);
    });

    test('识别采访、无标点转录和快讯列表，模型判定无需整理也缓存', () async {
      ai.organized = 'UNCHANGED';
      for (final text in [
        'Host: Can you tell us what happened?\n\nJane: They built a new park.',
        'The plans for a library\nare now ready for\nreview by the city council',
        '• The park opened today.\n• A new library opened.\n• Schools will close tomorrow.',
      ]) {
        final item = await preview(text);
        expect(await reading.organizeImport(item), text);
        expect(await reading.organizeImport(item), text);
      }
      expect(ai.organizeCalls, 3);
    });

    test('拒绝摘要、数字改写和超预算手动请求，异常结果不缓存', () async {
      final item = await preview(live);
      for (final response in [
        '',
        'The mayor spoke.',
        live.replaceFirst('10:32', '12:12'),
      ]) {
        ai.organized = response;
        await expectLater(reading.organizeImport(item), throwsFormatException);
      }
      final huge = await preview('word ' * 3001);
      expect(await reading.organizeImport(huge, manual: true), huge.content);
      expect(ai.organizeCalls, 3);
    });

    test('详细整理支持清洗代码块、needsReview 不写缓存、按模式隔离缓存、取消透传及无预览保守回退', () async {
      final avail = await reading.checkAiAvailability();
      expect(avail.available, isTrue);
      expect(avail.modelName, 'fake-model');

      final noAiDb = ReadingDatabase(NativeDatabase.memory());
      final noAiReading = ReadingController(db: noAiDb);
      addTearDown(noAiReading.dispose);
      addTearDown(noAiDb.close);
      await noAiReading.init();
      expect((await noAiReading.checkAiAvailability()).available, isFalse);

      // 1. 剥离外层 Markdown 围栏并通过校验
      final item = await preview(live);
      ai.organized = '```text\nAt 10:32 GMT, the town opened a park. At 10:45 GMT, the mayor spoke.\n```';
      final partials = <String>[];
      final cleaned = await reading.organizeImportDetailed(
        item,
        mode: ArticleOrganizationMode.fragmented,
        manual: true,
        onPartial: partials.add,
      );
      expect(cleaned.validation.status, OrganizationValidationStatus.passed);
      expect(cleaned.content, isNot(contains('```')));
      expect(partials, isNotEmpty);
      expect(ai.organizeCalls, 1);

      // 2. 同模式命中缓存；切换模式则重新调用 AI
      final cachedHit = await reading.organizeImportDetailed(
        item,
        mode: ArticleOrganizationMode.fragmented,
        manual: true,
      );
      expect(cachedHit.fromCache, isTrue);
      expect(ai.organizeCalls, 1);

      await reading.organizeImportDetailed(
        item,
        mode: ArticleOrganizationMode.standard,
        manual: true,
      );
      expect(ai.lastMode, ArticleOrganizationMode.standard);
      expect(ai.organizeCalls, 2);

      // 3. 自动 UNCHANGED 缓存不阻断手动整理
      final other = await preview(
        '10:10 GMT Trains resumed.\n\n10:20 GMT Commuters boarded.',
      );
      ai.organized = 'UNCHANGED';
      final autoUnchanged = await reading.organizeImportDetailed(other);
      expect(autoUnchanged.unchanged, isTrue);
      expect(ai.organizeCalls, 3);
      ai.organized = 'At 10:10 GMT, trains resumed. At 10:20 GMT, commuters boarded.';
      final manualAfterAuto = await reading.organizeImportDetailed(
        other,
        mode: ArticleOrganizationMode.fragmented,
        manual: true,
      );
      expect(manualAfterAuto.unchanged, isFalse);
      expect(ai.organizeCalls, 4);

      // 4. 移除含数字噪音返回 needsReview 且不写入缓存；无预览自动导入保守回退原文
      const noisy =
          '10:32 GMT The town opened a park for families.\n\n'
          '10:45 GMT The mayor spoke at the central gate.\n\n'
          '12 comments · Page 3 of 8';
      final noisyPreview = await preview(noisy);
      ai.organized =
          'At 10:32 GMT, the town opened a park for families. '
          'At 10:45 GMT, the mayor spoke at the central gate.';
      final reviewOutcome = await reading.organizeImportDetailed(
        noisyPreview,
        manual: true,
      );
      expect(reviewOutcome.validation.status, OrganizationValidationStatus.needsReview);
      expect(reviewOutcome.validation.removedNumbers, containsAll(['12', '3', '8']));
      expect(ai.organizeCalls, 5);

      // 再次调用应重新请求 AI（needsReview 不缓存）
      await reading.organizeImportDetailed(noisyPreview, manual: true);
      expect(ai.organizeCalls, 6);

      // 无预览自动导入遇到 needsReview 保守回退原文
      final headlessImported = await reading.importPreview(noisyPreview);
      expect(headlessImported.content, noisyPreview.content);

      // 5. 拒绝新增数字时抛出 ArticleOrganizationException（兼容 FormatException）
      ai.organized = live.replaceFirst('10:32', '12:12');
      await expectLater(
        reading.organizeImportDetailed(
          item,
          mode: ArticleOrganizationMode.layoutOnly,
          manual: true,
        ),
        throwsA(
          isA<ArticleOrganizationException>().having(
            (e) => e.validation.addedNumbers,
            'addedNumbers',
            contains('12:12'),
          ),
        ),
      );

      // 6. 取消令牌透传 AiCancelledException
      final token = AiCancelToken()..cancel();
      await expectLater(
        reading.organizeImportDetailed(
          item,
          mode: ArticleOrganizationMode.layoutOnly,
          manual: true,
          cancelToken: token,
        ),
        throwsA(isA<AiCancelledException>()),
      );
    });
  });

  test('阅读控制器支持导入、进度、书签、笔记与语境生词', () async {
    final readingDb = ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(db: readingDb);
    addTearDown(reading.dispose);
    addTearDown(readingDb.close);

    await reading.init();
    final article = await reading.importText(
      title: 'Reading habit',
      content: 'Reading opens new worlds.\n\nA reader returns tomorrow.',
    );
    await reading.openArticle(article.id, paragraphIndex: 1);
    expect(reading.activeArticle?.id, article.id);
    expect(reading.initialParagraphIndex, 1);

    await reading.saveProgress(
      articleId: article.id,
      paragraphIndex: 1,
      percent: 0.6,
    );
    expect(reading.activeProgress?.percent, 0.6);

    await reading.toggleBookmark(
      articleId: article.id,
      paragraphIndex: 1,
      paragraphText: 'A reader returns tomorrow.',
    );
    expect(
      reading.activeAnnotations.single.kind,
      ReadingAnnotationKind.bookmark,
    );

    await reading.saveNote(
      articleId: article.id,
      paragraphIndex: 1,
      paragraphText: 'A reader returns tomorrow.',
      note: '复习这个表达。',
    );
    expect(reading.activeAnnotations, hasLength(2));

    await reading.savePhrase(
      articleId: article.id,
      paragraphIndex: 1,
      text: 'A reader returns tomorrow.',
    );
    expect(
      reading.activeAnnotations.any(
        (item) => item.kind == ReadingAnnotationKind.phrase,
      ),
      isTrue,
    );

    await reading.saveLookupWord(
      result: const WordLookupResult(
        query: 'reader',
        lemma: 'reader',
        definition: 'n. 读者',
        pronunciation: '/ˈriːdər/',
        source: WordLookupSource.onlineYoudao,
        partOfSpeech: 'n.',
      ),
      sentence: 'A reader returns tomorrow.',
      paragraphIndex: 1,
      contextMeaning: '第二天回来的人',
      note: '结合上下文记忆。',
    );
    await reading.saveLookupWord(
      result: const WordLookupResult(
        query: 'READER',
        lemma: 'READER',
        definition: 'n. 阅读者',
        pronunciation: '/ˈriːdər/',
        source: WordLookupSource.onlineYoudao,
        partOfSpeech: 'n.',
      ),
      sentence: 'The reader returns.',
      paragraphIndex: 1,
    );
    expect(reading.activeSavedWords, hasLength(1));
    expect(reading.activeSavedWords.single.lemma, 'reader');
    expect(reading.activeSavedWords.single.definition, 'n. 阅读者');
    expect(reading.activeSavedWords.single.contextMeaning, '第二天回来的人');
    expect(reading.activeSavedWords.single.note, '结合上下文记忆。');
    expect(reading.savedWords, hasLength(1));
    expect(reading.savedWords.single.occurrenceCount, 1);
    expect(reading.savedAnnotations, hasLength(2));

    final secondArticle = await reading.importText(
      title: 'Another reader',
      content: 'The reader reads another chapter.',
    );
    await reading.openArticle(secondArticle.id);
    await reading.saveLookupWord(
      result: const WordLookupResult(
        query: 'reader',
        lemma: 'reader',
        definition: 'n. 读者',
        source: WordLookupSource.onlineYoudao,
      ),
      sentence: 'The reader reads another chapter.',
      paragraphIndex: 0,
    );
    expect(reading.savedWords, hasLength(2));
    expect(
      reading.savedWords.every((entry) => entry.occurrenceCount == 2),
      isTrue,
    );
  });

  test('精选来源支持分类筛选、缓存与强制刷新', () async {
    final readingDb = ReadingDatabase(NativeDatabase.memory());
    var feedRequests = 0;
    final reading = ReadingController(
      db: readingDb,
      articleFetchService: ArticleFetchService(
        httpGet: (uri) async {
          feedRequests++;
          return const ArticleHttpResponse(
            statusCode: 200,
            contentType: 'application/rss+xml',
            body: '''<?xml version="1.0"?>
            <rss version="2.0"><channel>
            <title>Curated Feed</title><link>https://example.com</link>
            <item><title>Curated Article</title><link>https://example.com/article</link>
            <description>Curated summary</description></item>
            </channel></rss>''',
          );
        },
      ),
    );
    addTearDown(reading.dispose);
    addTearDown(readingDb.close);
    await reading.init();

    expect(curatedArticleSources, hasLength(22));
    expect(
      curatedArticleSources.map((source) => source.id).toSet(),
      hasLength(22),
    );
    expect(
      curatedArticleSources.map((source) => source.feedUrl).toSet(),
      hasLength(22),
    );

    reading.setArticleCategory(ArticleCategory.science);
    expect(reading.visibleArticleSources, hasLength(5));
    expect(
      reading.visibleArticleSources.every(
        (source) => source.category == ArticleCategory.science,
      ),
      isTrue,
    );
    reading.setArticleCategory(ArticleCategory.all);

    final source = curatedArticleSources.first;
    await reading.openArticleSource(source);
    expect(reading.activeArticleSource?.id, source.id);
    expect(reading.activeArticleFeed?.items.single.title, 'Curated Article');
    expect(reading.articleFeedLoading, isFalse);
    expect(feedRequests, 1);

    await reading.openArticleSource(source);
    expect(feedRequests, 1);

    await reading.openArticleSource(source, forceRefresh: true);
    expect(feedRequests, 2);

    reading.closeArticleSource();
    expect(reading.activeArticleSource, isNull);
    expect(reading.activeArticleFeed, isNull);
  });

  test('订阅缓存 15 分钟后过期并重新抓取', () async {
    var now = DateTime(2026, 12, 5, 9);
    final readingDb = ReadingDatabase(NativeDatabase.memory());
    final fetchService = _RecordingArticleFetchService();
    final reading = ReadingController(
      db: readingDb,
      articleFetchService: fetchService,
      clock: () => now,
    );
    addTearDown(reading.dispose);
    addTearDown(readingDb.close);
    await reading.init();
    final source = curatedArticleSources.first;

    await reading.openArticleSource(source);
    expect(fetchService.feedRequests, 1);
    now = now.add(const Duration(minutes: 14));
    await reading.openArticleSource(source);
    expect(fetchService.feedRequests, 1);
    now = now.add(const Duration(minutes: 2));
    await reading.openArticleSource(source);
    expect(fetchService.feedRequests, 2);
  });

  test('打开数据目录使用数据库所在目录且可由测试注入', () async {
    final directory = await Directory.systemTemp.createTemp('reading-data-');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/reading.sqlite');
    final readingDb = ReadingDatabase(
      NativeDatabase(file),
      filePath: file.path,
    );
    final opened = <String>[];
    final reading = ReadingController(
      db: readingDb,
      directoryOpener: (path) async => opened.add(path),
    );
    addTearDown(reading.dispose);
    addTearDown(readingDb.close);

    expect(reading.dataDirectory, directory.path);
    await reading.openDataDirectory();
    expect(opened, [directory.path]);
  });

  test('阅读活动累计统计并在满十分钟时触发打卡回调', () async {
    final readingDb = ReadingDatabase(NativeDatabase.memory());
    final checkInSeconds = <int>[];
    final reading = ReadingController(
      db: readingDb,
      onReadingCheckIn: (seconds) async => checkInSeconds.add(seconds),
    );
    addTearDown(reading.dispose);
    addTearDown(readingDb.close);
    await reading.init();

    await reading.recordReadingActivity(
      activeSeconds: 300,
      wordsRead: 120,
      articlesCompleted: 0,
    );
    expect(reading.todayReadingStats.activeSeconds, 300);
    expect(reading.todayReadingStats.wordsRead, 120);
    expect(checkInSeconds, isEmpty);

    await reading.recordReadingActivity(
      activeSeconds: 301,
      wordsRead: 80,
      articlesCompleted: 1,
    );
    expect(reading.todayReadingStats.activeSeconds, 601);
    expect(reading.todayReadingStats.wordsRead, 200);
    expect(reading.todayReadingStats.articlesCompleted, 1);
    expect(checkInSeconds, [601]);

    await reading.recordReadingActivity(
      activeSeconds: 10,
      wordsRead: 5,
      articlesCompleted: 0,
    );
    expect(checkInSeconds, [601]);
  });

  test('订阅条目预览会重新加载内部完整代理配置', () async {
    final readingDb = ReadingDatabase(NativeDatabase.memory());
    final fetchService = _RecordingArticleFetchService();
    final reading = ReadingController(
      db: readingDb,
      articleFetchService: fetchService,
      downloadSettingsLoader: () async => const DownloadSettings(
        proxyMode: ProxyMode.custom,
        proxyUrl: 'http://127.0.0.1:8080',
      ),
      rawProxyUrlLoader: () async => 'http://alice:secret@127.0.0.1:8080',
    );
    addTearDown(reading.dispose);
    addTearDown(readingDb.close);
    await reading.init();
    fetchService.proxyCalls.clear();

    await reading.previewFeedItem(
      const FetchedFeedItem(
        title: 'Feed article',
        link: 'https://example.com/article',
      ),
    );

    expect(
      fetchService.proxyCalls.single.proxyUrl,
      'http://alice:secret@127.0.0.1:8080',
    );
    expect(fetchService.proxyCalls.single.direct, isFalse);
  });

  test('翻译与难句分析结果会写入缓存并避免重复调用', () async {
    final readingDb = ReadingDatabase(NativeDatabase.memory());
    final ai = _FakeReadingAiService();
    final reading = ReadingController(db: readingDb, readingAiService: ai);
    addTearDown(reading.dispose);
    addTearDown(readingDb.close);
    await reading.init();

    expect(await reading.translateText('Hello world.'), '译文：Hello world.');
    expect(await reading.translateText('Hello world.'), '译文：Hello world.');
    expect(ai.translateCalls, 1);

    expect(
      await reading.analyzeSentence('The experiment was significant.'),
      '分析：The experiment was significant.',
    );
    expect(
      await reading.analyzeSentence('The experiment was significant.'),
      '分析：The experiment was significant.',
    );
    expect(ai.analyzeCalls, 1);
  });

  test('段落自动翻译队列并发上限为 2 且按顺序清空', () async {
    final readingDb = ReadingDatabase(NativeDatabase.memory());
    final ai = _ControlledReadingAiService();
    final reading = ReadingController(db: readingDb, readingAiService: ai);
    addTearDown(reading.dispose);
    addTearDown(readingDb.close);
    await reading.init();
    final article = await reading.importText(
      title: 'Concurrent translation',
      content:
          'First paragraph.\n\nSecond paragraph.\n\nThird paragraph.\n\n'
          'Fourth paragraph.\n\nFifth paragraph.',
    );
    await reading.openArticle(article.id);
    final paragraphs = article.content.split('\n\n');

    for (var i = 0; i < paragraphs.length; i++) {
      await reading.translateParagraph(i, paragraphs[i], auto: true);
    }
    await Future<void>.delayed(Duration.zero);
    expect(ai.active, 2);
    expect(ai.translateCalls, 2);

    for (var i = 0; i < paragraphs.length; i++) {
      await Future<void>.delayed(Duration.zero);
      if (ai.hasPending) ai.completeNext();
    }
    await Future<void>.delayed(Duration.zero);
    expect(ai.maxActive, 2);
    expect(ai.translateCalls, paragraphs.length);
    expect(reading.activeTranslations, hasLength(paragraphs.length));
  });

  test('关闭文章会清空自动翻译待执行队列', () async {
    final readingDb = ReadingDatabase(NativeDatabase.memory());
    final ai = _ControlledReadingAiService();
    final reading = ReadingController(db: readingDb, readingAiService: ai);
    addTearDown(reading.dispose);
    addTearDown(readingDb.close);
    await reading.init();
    final article = await reading.importText(
      title: 'Cancelled translation',
      content:
          'First paragraph.\n\nSecond paragraph.\n\nThird paragraph.\n\n'
          'Fourth paragraph.',
    );
    await reading.openArticle(article.id);
    final paragraphs = article.content.split('\n\n');
    for (var i = 0; i < paragraphs.length; i++) {
      await reading.translateParagraph(i, paragraphs[i], auto: true);
    }
    await Future<void>.delayed(Duration.zero);
    expect(ai.active, 2);

    reading.closeArticle();
    for (var i = 0; i < 2; i++) {
      ai.completeNext();
    }
    await Future<void>.delayed(Duration.zero);
    expect(ai.translateCalls, 2);
    expect(reading.activeTranslations, isEmpty);
  });

  test('语境义、段落译文与全文导读均走缓存并可跨文章标记生词', () async {
    final readingDb = ReadingDatabase(NativeDatabase.memory());
    final ai = _FakeReadingAiService();
    final reading = ReadingController(db: readingDb, readingAiService: ai);
    addTearDown(reading.dispose);
    addTearDown(readingDb.close);
    await reading.init();

    final first = await reading.importText(
      title: 'First reader',
      content: 'A reader opens new worlds.',
    );
    await reading.openArticle(first.id);
    await reading.saveLookupWord(
      result: const WordLookupResult(
        query: 'reader',
        lemma: 'reader',
        definition: 'n. 读者',
        source: WordLookupSource.onlineYoudao,
      ),
      sentence: 'A reader opens new worlds.',
      paragraphIndex: 0,
    );
    expect(reading.savedLemmaSet, contains('reader'));
    expect(reading.savedWordFor('readers')?.lemma, 'reader');

    expect(
      await reading.explainWordInContext(
        word: 'reader',
        sentence: 'A reader opens new worlds.',
      ),
      'reader 在句中的语境义',
    );
    expect(
      await reading.explainWordInContext(
        word: 'reader',
        sentence: 'A reader opens new worlds.',
      ),
      'reader 在句中的语境义',
    );
    expect(ai.contextCalls, 1);

    await reading.translateParagraph(0, 'A reader opens new worlds.');
    expect(reading.activeTranslations[0], '译文：A reader opens new worlds.');
    final guide = await reading.generateArticleGuide(first);
    expect(guide.paragraphSummaries.single.mainIdea, '文章开篇点题。');
    await reading.generateArticleGuide(first);
    expect(ai.guideCalls, 1);

    reading.closeArticle();
    final second = await reading.importText(
      title: 'Second reader',
      content: 'The readers return tomorrow.',
    );
    await reading.openArticle(second.id);
    expect(reading.savedLemmaSet, contains('reader'));
    expect(reading.savedWordFor('readers')?.articleId, first.id);
    await reading.translateParagraph(0, 'The readers return tomorrow.');
    expect(ai.translateCalls, 2);

    reading.closeArticle();
    await reading.openArticle(first.id);
    expect(reading.activeTranslations[0], '译文：A reader opens new worlds.');
    expect(reading.activeGuide?.questions.single.answer, '阅读的意义');
    expect(ai.translateCalls, 2);
    expect(ai.guideCalls, 1);
  });

  test('RSS 列表稿即使网页提取后没有项目符号也能整理，重新导入不覆盖用户选择', () async {
    final ai = _FakeReadingAiService();
    final reading = ReadingController(
      db: ReadingDatabase(NativeDatabase.memory()),
      readingAiService: ai,
      articleFetchService: ArticleFetchService(
        httpGet: (_) async => const ArticleHttpResponse(
          statusCode: 200,
          contentType: 'text/html',
          body:
              '<html><body><article><ul>'
              '<li>The city council voted on Monday to expand the public library in the city center.</li>'
              '<li><p>New evening classes will be offered to local students and their families next year.</p></li>'
              '<li>The mayor welcomed the news and promised to publish more information on Friday.</li>'
              '</ul></article></body></html>',
        ),
      ),
    );
    addTearDown(reading.dispose);
    await reading.init();
    const item = FetchedFeedItem(
      title: 'Updates',
      link: 'https://example.com/live',
    );
    final article = await reading.importFeedItem(item);
    expect(ai.organizeCalls, 1);
    expect(article.content, contains('center. New evening'));
    final preview = await reading.previewFeedItem(item);
    final original = await reading.importPreview(
      preview,
      content: preview.content,
    );
    expect(original.content, contains('center.\n\nNew evening'));
    expect(ai.organizeCalls, 1);
  });

  test('网页导入预览保留元数据并按标准化 URL 识别重复', () async {
    final readingDb = ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(
      db: readingDb,
      articleFetchService: ArticleFetchService(
        httpGet: (uri) async => const ArticleHttpResponse(
          statusCode: 200,
          contentType: 'text/html',
          body: '''<html><head><title>A Preview Article</title>
            <meta name="author" content="Jane Doe">
            <meta property="article:published_time" content="2026-12-04T09:00:00Z">
            <meta name="description" content="Preview summary"></head><body><article>
            <h1>A Preview Article</h1>
            <p>This article contains enough English content to test the import preview and duplicate detection workflow. It includes metadata and a stable source URL.</p>
            <p>The second paragraph adds more context so the extraction service can identify the complete body without navigation noise.</p>
            </article></body></html>''',
        ),
      ),
    );
    addTearDown(reading.dispose);
    addTearDown(readingDb.close);
    await reading.init();

    final preview = await reading.previewWebArticle(
      'https://example.com/article?utm_source=test',
    );
    expect(preview.author, 'Jane Doe');
    expect(preview.publishedAt, DateTime.utc(2026, 12, 4, 9));
    expect(preview.summary, 'Preview summary');
    expect(preview.duplicate, isNull);

    final article = await reading.importPreview(preview);
    final duplicate = await reading.previewWebArticle(
      'https://example.com/article?fbclid=123#section',
    );
    expect(duplicate.duplicate?.id, article.id);
  });

  test('文章可重命名、编辑正文并更新文件夹与标签', () async {
    final readingDb = ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(db: readingDb);
    addTearDown(reading.dispose);
    addTearDown(readingDb.close);
    await reading.init();
    final article = await reading.importText(
      title: 'Before edit',
      content: 'A short article before editing.',
    );
    await reading.updateArticle(
      id: article.id,
      title: 'After edit',
      content: 'A longer edited article with enough words to recalculate reading statistics.',
      folder: 'Science',
      tags: const ['space', 'review'],
    );
    final updated = await reading.getArticleForEdit(article.id);
    expect(updated?.title, 'After edit');
    expect(updated?.content, contains('longer edited article'));
    expect(updated?.folder, 'Science');
    expect(updated?.tags, ['space', 'review']);
    expect(updated?.wordCount, greaterThan(article.wordCount));
    expect(reading.articles.single.article.title, 'After edit');
  });

  test('编辑正文会重映射标注、生词与进度并截断越界索引', () async {
    final readingDb = ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(db: readingDb);
    addTearDown(reading.dispose);
    addTearDown(readingDb.close);
    await reading.init();
    final article = await reading.importText(
      title: 'Remap article',
      content: 'Alpha paragraph.\n\nBeta reader.\n\nGamma paragraph.',
    );
    await reading.openArticle(article.id);
    await reading.saveProgress(
      articleId: article.id,
      paragraphIndex: 1,
      percent: 0.5,
    );
    await reading.saveNote(
      articleId: article.id,
      paragraphIndex: 1,
      paragraphText: 'Beta reader.',
      note: 'Keep this note.',
    );
    await reading.savePhrase(
      articleId: article.id,
      paragraphIndex: 1,
      text: 'Beta reader',
      startOffset: 0,
      endOffset: 10,
    );
    await reading.saveLookupWord(
      result: const WordLookupResult(
        query: 'reader',
        lemma: 'reader',
        definition: 'n. 读者',
        source: WordLookupSource.onlineYoudao,
      ),
      sentence: 'Beta reader',
      paragraphIndex: 1,
    );

    await reading.updateArticle(
      id: article.id,
      title: article.title,
      content: 'New introduction.\n\nAlpha paragraph.\n\nBeta reader.\n\nGamma paragraph.',
    );

    expect(reading.activeAnnotations, hasLength(2));
    expect(
      reading.activeAnnotations.every((item) => item.paragraphIndex == 2),
      isTrue,
    );
    expect(reading.activeSavedWords.single.paragraphIndex, 2);
    expect(reading.activeProgress?.paragraphIndex, 2);

    await reading.updateArticle(
      id: article.id,
      title: article.title,
      content: 'Only one paragraph remains.',
    );
    expect(
      reading.activeAnnotations.every((item) => item.paragraphIndex == 0),
      isTrue,
    );
    expect(reading.activeSavedWords.single.paragraphIndex, 0);
    expect(reading.activeProgress?.paragraphIndex, 0);
    final remainingLength = reading.activeArticle!.content.length;
    for (final annotation in reading.activeAnnotations) {
      expect(annotation.startOffset ?? 0, inInclusiveRange(0, remainingLength));
      expect(annotation.endOffset ?? 0, inInclusiveRange(0, remainingLength));
    }
  });

  test('空库可预置示范文章并持久化自定义订阅与代理配置', () async {
    final readingDb = ReadingDatabase(NativeDatabase.memory());
    final fetchService = ArticleFetchService();
    final sampleService = ReadingSampleService(
      loadString: (path) async {
        if (path.endsWith('manifest.json')) {
          return '''[
            {"id":"sample-one","title":"Sample One","file":"one.md","difficulty":"elementary","folder":"示范文章","tags":["四级"]}
          ]''';
        }
        return 'A short sample article with enough words to be imported into the library.';
      },
    );
    final reading = ReadingController(
      db: readingDb,
      articleFetchService: fetchService,
      sampleService: sampleService,
      downloadSettingsLoader: () async => const DownloadSettings(
        proxyMode: ProxyMode.custom,
        proxyUrl: 'http://127.0.0.1:7890',
      ),
      seedSampleArticles: true,
    );
    addTearDown(reading.dispose);
    addTearDown(readingDb.close);
    await reading.init();

    expect(reading.articles, hasLength(1));
    expect(reading.articles.single.article.title, 'Sample One');
    expect(reading.articles.single.article.folder, '示范文章');
    expect(reading.articles.single.article.tags, ['四级']);
    expect(
      fetchService.proxyForUri(Uri.parse('https://example.com')),
      'PROXY 127.0.0.1:7890',
    );

    final feed = await reading.saveCustomFeed(
      title: 'Custom Science',
      feedUrl: 'example.com/feed.xml',
      category: ArticleCategory.science,
    );
    expect(reading.customFeeds.single.id, feed.id);
    expect(reading.customFeeds.single.feedUrl, 'https://example.com/feed.xml');
    await reading.deleteCustomFeed(feed.id);
    expect(reading.customFeeds, isEmpty);
  });

  test('已读完文章向上回翻不清除 completedAt，关闭文章后仍可更新笔记', () async {
    final readingDb = ReadingDatabase(NativeDatabase.memory());
    final reading = ReadingController(db: readingDb);
    addTearDown(reading.dispose);
    addTearDown(readingDb.close);
    await reading.init();

    final article = await reading.importText(
      title: 'Completion persistence',
      content: 'First paragraph.\n\nSecond paragraph.',
    );
    await reading.openArticle(article.id);
    await reading.saveProgress(
      articleId: article.id,
      paragraphIndex: 1,
      percent: 0.98,
    );
    final completedAt = reading.activeProgress?.completedAt;
    expect(completedAt, isNotNull);

    // 向上回翻到 30% 不应抹掉已完成时间
    await reading.saveProgress(
      articleId: article.id,
      paragraphIndex: 0,
      percent: 0.30,
    );
    expect(reading.activeProgress?.completedAt, completedAt);

    await reading.saveNote(
      articleId: article.id,
      paragraphIndex: 0,
      paragraphText: 'First paragraph.',
      note: '原笔记',
    );
    final noteId = reading.activeAnnotations.single.id;
    reading.closeArticle();
    expect(reading.activeArticle, isNull);

    await reading.updateAnnotation(id: noteId, note: '更新后的笔记');
    expect(reading.savedAnnotations.single.annotation.note, '更新后的笔记');
  });

  test('阅读翻译携带标题与上文语境、支持流式预览与 forceRefresh 重生成', () async {
    final readingDb = ReadingDatabase(NativeDatabase.memory());
    final ai = _FakeReadingAiService();
    final reading = ReadingController(db: readingDb, readingAiService: ai);
    addTearDown(reading.dispose);
    addTearDown(readingDb.close);
    await reading.init();

    final article = await reading.importText(
      title: 'Deep Focus',
      content:
          'First sentence sets the stage. Second sentence introduces the concept.\n\n'
          'It transforms how learners retain vocabulary.',
    );
    await reading.openArticle(article.id);

    // 翻译第 2 段应自动附带标题和第 1 段末尾语境
    await reading.translateParagraph(
      1,
      'It transforms how learners retain vocabulary.',
    );
    expect(ai.translateCalls, 1);
    expect(ai.translateRequests.single.articleTitle, 'Deep Focus');
    expect(
      ai.translateRequests.single.previousContext,
      contains('Second sentence introduces the concept.'),
    );

    // 默认再次调用命中缓存；forceRefresh 跳过缓存重算
    await reading.translateParagraph(
      1,
      'It transforms how learners retain vocabulary.',
    );
    expect(ai.translateCalls, 1);
    await reading.translateParagraph(
      1,
      'It transforms how learners retain vocabulary.',
      forceRefresh: true,
    );
    expect(ai.translateCalls, 2);

    // 句子分析、语境释义与全文导读均支持 forceRefresh
    await reading.analyzeSentence('It transforms how learners retain vocabulary.');
    await reading.analyzeSentence('It transforms how learners retain vocabulary.');
    expect(ai.analyzeCalls, 1);
    await reading.analyzeSentence(
      'It transforms how learners retain vocabulary.',
      forceRefresh: true,
    );
    expect(ai.analyzeCalls, 2);

    await reading.explainWordInContext(
      word: 'retain',
      sentence: 'It transforms how learners retain vocabulary.',
    );
    await reading.explainWordInContext(
      word: 'retain',
      sentence: 'It transforms how learners retain vocabulary.',
      forceRefresh: true,
    );
    expect(ai.contextCalls, 2);

    await reading.generateArticleGuide(article);
    await reading.generateArticleGuide(article);
    expect(ai.guideCalls, 1);
    await reading.generateArticleGuide(article, forceRefresh: true);
    expect(ai.guideCalls, 2);
  });

  test('段落翻译进行中可通过 streamingTranslations 实时暴露流式片段', () async {
    final readingDb = ReadingDatabase(NativeDatabase.memory());
    final ai = _ControlledReadingAiService();
    final reading = ReadingController(db: readingDb, readingAiService: ai);
    addTearDown(reading.dispose);
    addTearDown(readingDb.close);
    await reading.init();

    final article = await reading.importText(
      title: 'Streaming test',
      content: 'Paragraph zero for streaming.',
    );
    await reading.openArticle(article.id);

    final pending = reading.translateParagraph(
      0,
      'Paragraph zero for streaming.',
    );
    await Future<void>.delayed(Duration.zero);
    expect(reading.translationLoading, contains(0));

    ai.emitPartialNext('第零段');
    expect(reading.streamingTranslations[0], '第零段');
    ai.emitPartialNext('第零段流式译文');
    expect(reading.streamingTranslations[0], '第零段流式译文');

    ai.completeNext();
    await pending;
    expect(reading.streamingTranslations, isEmpty);
    expect(reading.activeTranslations[0], '译文：Paragraph zero for streaming.');
  });
}
