import 'dart:async';
import 'dart:io';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/podcast/podcast_controller.dart';
import 'package:bilisub_studio/podcast/podcast_models.dart';
import 'package:bilisub_studio/podcast/podcast_service.dart';
import 'package:bilisub_studio/podcast/podcast_subscription_store.dart';
import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/reading/application/reading_ai_coordinator.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/application/reading_tts_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart';
import 'package:bilisub_studio/reading/data/reading_repository.dart';
import 'package:bilisub_studio/reading/domain/article_organization.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/domain/paragraph_study.dart';
import 'package:bilisub_studio/reading/domain/reading_guide.dart';
import 'package:bilisub_studio/reading/presentation/article_discover_view.dart';
import 'package:bilisub_studio/reading/presentation/article_library_view.dart';
import 'package:bilisub_studio/reading/presentation/reader_colors.dart';
import 'package:bilisub_studio/reading/presentation/reading_tools_sheet.dart';
import 'package:bilisub_studio/reading/services/article_fetch_service.dart';
import 'package:bilisub_studio/reading/services/reading_ai_service.dart';
import 'package:bilisub_studio/reading/services/reading_tts_service.dart';
import 'package:bilisub_studio/screens/home_view.dart';
import 'package:bilisub_studio/screens/study_screen.dart';
import 'package:bilisub_studio/services/pipeline_service.dart';
import 'package:bilisub_studio/services/preferences_service.dart';
import 'package:bilisub_studio/services/task_history_service.dart';
import 'package:bilisub_studio/services/word_lookup_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/composer.dart';
import 'package:bilisub_studio/widgets/episode_picker_dialog.dart';
import 'package:bilisub_studio/widgets/task_history_dialog.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _MemPreferencesService extends PreferencesService {
  StudyPreferences stored = const StudyPreferences();

  @override
  Future<StudyPreferences> load() async => stored;

  @override
  Future<void> save(StudyPreferences preferences) async {
    stored = preferences;
  }
}

class _MemSubStore extends PodcastSubscriptionStore {
  @override
  Future<List<PodcastShow>> load() async => const [];

  @override
  Future<void> save(List<PodcastShow> shows) async {}
}

class _SpyAdjustablePreviewPlayer implements AdjustablePreviewAudioPlayer {
  final _playing = StreamController<bool>.broadcast();
  final _pos = StreamController<Duration>.broadcast();
  final _dur = StreamController<Duration>.broadcast();
  final _buf = StreamController<bool>.broadcast();
  final _err = StreamController<String>.broadcast();
  double lastRate = 1.0;
  double lastVolume = 100.0;

  @override
  Stream<bool> get playingStream => _playing.stream;
  @override
  Stream<Duration> get positionStream => _pos.stream;
  @override
  Stream<Duration> get durationStream => _dur.stream;
  @override
  Stream<bool> get bufferingStream => _buf.stream;
  @override
  Stream<String> get errorStream => _err.stream;

  @override
  Future<void> open(String url, {String? httpProxy}) async {
    _playing.add(true);
    _dur.add(const Duration(minutes: 6));
    _pos.add(const Duration(seconds: 75));
  }

  @override
  Future<void> play() async => _playing.add(true);
  @override
  Future<void> pause() async => _playing.add(false);
  @override
  Future<void> seek(Duration position) async => _pos.add(position);
  @override
  Future<void> stop() async => _playing.add(false);
  @override
  Future<void> setRate(double rate) async => lastRate = rate;
  @override
  Future<void> setVolume(double volume) async => lastVolume = volume;

  @override
  Future<void> dispose() async {
    await _playing.close();
    await _pos.close();
    await _dur.close();
    await _buf.close();
    await _err.close();
  }
}

class _StubPodcastService extends PodcastService {
  @override
  Future<List<PodcastShow>> searchPodcasts(String query) async => const [];

  @override
  Future<ProbeEpisodesResult> listEpisodes(String url) async =>
      const ProbeEpisodesResult(
        kind: 'single',
        title: '',
        defaultIndex: 1,
        episodes: [],
      );

  @override
  Future<PodcastFeedResult> fetchFeed(
    String url, {
    bool forceRefresh = false,
  }) async {
    return PodcastFeedResult(
      kind: 'podcast',
      show: PodcastShow(
        id: 'bbc',
        title: '6 Minute English',
        author: 'BBC',
        feedUrl: 'https://podcasts.files.bbci.co.uk/p02pc9tn.rss',
        description: 'Short English podcast episodes.',
      ),
      episodes: const [
        PodcastEpisode(
          index: 1,
          guid: 'ep-1',
          title: 'Episode One',
          audioUrl: 'https://cdn.example.com/1.mp3',
          publishedAt: '2026-11-28',
          durationSeconds: 360,
          summary: 'Summary 1',
          showTitle: '6 Minute English',
          feedUrl: 'https://podcasts.files.bbci.co.uk/p02pc9tn.rss',
        ),
        PodcastEpisode(
          index: 2,
          guid: 'ep-2',
          title: 'Episode Two',
          audioUrl: 'https://cdn.example.com/2.mp3',
          publishedAt: '2026-11-21',
          durationSeconds: 360,
          summary: 'Summary 2',
          showTitle: '6 Minute English',
          feedUrl: 'https://podcasts.files.bbci.co.uk/p02pc9tn.rss',
        ),
      ],
    );
  }
}

class _SpyPipelineService extends PipelineService {
  _SpyPipelineService()
    : super(bilisubRoot: r'D:\__nonexistent__', configPath: r'D:\__none__.json');

  final List<String> startedUrls = [];

  @override
  Future<PipelineOutcome> run({
    required String url,
    int? page,
    bool skipTranslate = false,
    bool phone = true,
    bool directAudio = false,
    String? title,
    String? series,
    String? feedUrl,
    String? guid,
    double? clipStartSeconds,
    double? clipEndSeconds,
    bool resume = false,
    required void Function(String line, bool isError) onLog,
  }) async {
    startedUrls.add(url);
    return const PipelineOutcome(PipelineStatus.success, '');
  }
}

class _CancellableAiService implements ReadingAiService {
  final List<AiCancelToken?> tokens = [];
  final List<Completer<String>> completers = [];

  @override
  Future<ReadingAiAvailability> checkAvailability() async =>
      const ReadingAiAvailability(available: true);

  @override
  Future<String> translate(
    String text, {
    String? articleTitle,
    String? previousContext,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) {
    tokens.add(cancelToken);
    final c = Completer<String>();
    completers.add(c);
    return c.future;
  }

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
  }) async => '语境含义：$word';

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
  Future<String> organizeArticle(
    String text, {
    ArticleOrganizationMode mode = ArticleOrganizationMode.standard,
    ReadingSourceType sourceType = ReadingSourceType.web,
    bool manual = false,
    void Function(String partial)? onPartial,
    AiCancelToken? cancelToken,
  }) async => text;

  @override
  void dispose() {}
}

class _StubFetchService extends ArticleFetchService {
  @override
  Future<FetchedFeed> fetchFeed(String url, {bool forceRefresh = false}) async {
    return FetchedFeed(
      title: 'Test Feed',
      siteUrl: url,
      items: const [
        FetchedFeedItem(
          title: 'Future of Clean Energy',
          link: 'https://example.com/clean-energy',
          summary: 'Clean energy summary.',
          publishedAt: '2026-12-01',
        ),
      ],
    );
  }

  @override
  Future<FetchedArticle> fetchArticle(String url) async {
    return FetchedArticle(
      title: 'Future of Clean Energy',
      content: 'Clean energy transforms global power grids rapidly.',
      sourceUrl: url,
      siteName: 'Example News',
    );
  }
}

class _DummyTtsService implements ReadingTtsService {
  @override
  Future<ReadingTtsPlaybackResult> speak(
    String text, {
    double rate = 1.0,
  }) async => ReadingTtsPlaybackResult.completed;

  @override
  Future<void> stop() async {}

  @override
  void dispose() {}
}

AppState _makeApp({
  PreferencesService? prefs,
  PipelineService? pipeline,
}) {
  return AppState(
    const AppConfig(
      bilisubRoot: r'D:\__nonexistent__',
      outputDir: r'D:\__nonexistent__\output',
      whisperModel: 'large-v3',
      chatModel: 'deepseek-chat',
    ),
    preferencesService: prefs,
    pipelineService: pipeline,
  )
    ..libraryLoading = false
    ..checkInsLoading = false
    ..aiModels = const AiModelSettings(
      whisperModel: 'large-v3',
      providers: [],
      activeProviderId: null,
    );
}

void main() {
  testWidgets('HomeView 运行任务时顶置非阻塞任务条，不遮挡 Composer 输入与日志展开', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final app = _makeApp();
    addTearDown(app.dispose);
    app.phase = TaskPhase.running;
    app.stepIndex = 1;
    app.taskTitle = 'BBC News Clip';
    app.logs.add(const LogEntry('[2/5] Downloading audio...', false));

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(body: HomeView()),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('home-task-strip')), findsOneWidget);
    expect(find.byKey(const ValueKey('composer-url-field')), findsOneWidget);
    // 任务进行中仍可直接输入新链接
    await tester.enterText(
      find.byKey(const ValueKey('composer-url-field')),
      'https://example.com/next',
    );
    await tester.pump();
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('composer-url-field')),
    );
    expect(field.controller?.text, 'https://example.com/next');

    // 点击展开日志后显示完整 TaskPanel 并可折叠回状态条
    await tester.tap(find.byKey(const ValueKey('home-task-strip-expand')));
    await tester.pump();
    expect(find.byKey(const ValueKey('task-copy-logs')), findsOneWidget);
    expect(find.text('[2/5] Downloading audio...'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('task-collapse-panel')));
    await tester.pump();
    expect(find.byKey(const ValueKey('home-task-strip-expand')), findsOneWidget);
  });

  testWidgets('Composer 持久化生成选项并在提交后自动清空链接输入框', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final prefs = _MemPreferencesService();
    final pipeline = _SpyPipelineService();
    final app = _makeApp(prefs: prefs, pipeline: pipeline);
    addTearDown(app.dispose);

    app.setSkipTranslate(true);
    app.setWithPhone(false);
    expect(prefs.stored.skipTranslate, isTrue);
    expect(prefs.stored.withPhone, isFalse);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(body: Center(child: ComposerArea())),
        ),
      ),
    );
    await tester.pump();

    await tester.enterText(
      find.byKey(const ValueKey('composer-url-field')),
      'https://example.com/video-1',
    );
    await tester.pump();
    await tester.tap(find.text('开始生成'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('generation-options-confirm')));
    await tester.pumpAndSettle();

    expect(pipeline.startedUrls, ['https://example.com/video-1']);
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('composer-url-field')),
    );
    expect(field.controller?.text, isEmpty);
  });

  testWidgets('EpisodePickerDialog 支持多选分集并返回批量选择结果', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final app = _makeApp();
    addTearDown(app.dispose);

    const probeResult = ProbeEpisodesResult(
      kind: 'bilibili',
      title: '多P合集',
      defaultIndex: 1,
      episodes: [
        ProbeEpisodeItem(
          index: 1,
          title: 'Part 1',
          durationSeconds: 120,
          url: 'https://www.bilibili.com/video/BV1xx411c7mD?p=1',
          page: 1,
        ),
        ProbeEpisodeItem(
          index: 2,
          title: 'Part 2',
          durationSeconds: 180,
          url: 'https://www.bilibili.com/video/BV1xx411c7mD?p=2',
          page: 2,
        ),
        ProbeEpisodeItem(
          index: 3,
          title: 'Part 3',
          durationSeconds: 200,
          url: 'https://www.bilibili.com/video/BV1xx411c7mD?p=3',
          page: 3,
        ),
      ],
    );

    EpisodePickerSelection? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                picked = await showEpisodePickerDialog(
                  context,
                  result: probeResult,
                  app: app,
                );
              },
              child: const Text('打开'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('episode-picker-check-1')));
    await tester.tap(find.byKey(const ValueKey('episode-picker-check-3')));
    await tester.pump();

    expect(find.text('批量生成已选 2 集'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('episode-picker-confirm')));
    await tester.pumpAndSettle();

    expect(picked?.isBatch, isTrue);
    expect(picked?.items.map((e) => e.index).toList(), [1, 3]);
  });

  testWidgets('TaskHistoryDialog 支持打开已生成精听集、重试与删除单条记录', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final pipeline = _SpyPipelineService();
    final app = _makeApp(pipeline: pipeline);
    addTearDown(app.dispose);

    final ep = Episode(
      dirPath: r'D:\out\S\Ep1',
      series: 'S',
      folder: 'Ep1',
      sentencesPath: '',
      translatedPath: '',
      audioPath: null,
      updatedAt: DateTime(2026, 12, 1),
      sourceUrl: 'https://example.com/ep1',
    );
    app.episodes = [ep];
    app.taskHistory = [
      TaskHistoryEntry(
        id: 'h-1',
        title: 'Ep1',
        source: 'https://example.com/ep1',
        status: 'success',
        startedAt: DateTime(2026, 12, 1, 9, 30),
      ),
      TaskHistoryEntry(
        id: 'h-2',
        title: 'Failed Clip',
        source: 'https://example.com/ep2',
        status: 'failure',
        startedAt: DateTime(2026, 12, 1, 10, 0),
        error: 'network error',
      ),
    ];

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showTaskHistoryDialog(context),
                child: const Text('历史'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('历史'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('task-history-open-h-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('task-history-retry-h-2')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('task-history-delete-h-1')));
    await tester.pumpAndSettle();
    expect(app.taskHistory.length, 1);

    await tester.tap(find.byKey(const ValueKey('task-history-retry-h-2')));
    await tester.pumpAndSettle();
    expect(pipeline.startedUrls, ['https://example.com/ep2']);
  });

  testWidgets('StudyScreen 支持页内搜索、隐藏未登录云推送、上下集切换及字号/停顿持久化', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final tempDir = await tester.runAsync(
      () => Directory.systemTemp.createTemp('study_batch2_'),
    );
    addTearDown(() => tempDir!.delete(recursive: true));
    final sentencesFile = File('${tempDir!.path}/sentences.json');
    await tester.runAsync(
      () => sentencesFile.writeAsString('''
[
  {"index": 1, "start": 0.0, "end": 3.0, "text": "Climate change reshapes modern agriculture.", "zh": "气候变化重塑现代农业。"},
  {"index": 2, "start": 3.0, "end": 6.0, "text": "Resilient grids require storage investment.", "zh": "有韧性的电网需要储能投资。"}
]
'''),
    );
    final ep1 = Episode(
      dirPath: '${tempDir.path}/ep1',
      series: 'BBC',
      folder: 'Episode 1',
      sentencesPath: sentencesFile.path,
      translatedPath: '',
      audioPath: null,
      updatedAt: DateTime(2026, 12, 1),
    );
    final ep2 = Episode(
      dirPath: '${tempDir.path}/ep2',
      series: 'BBC',
      folder: 'Episode 2',
      sentencesPath: sentencesFile.path,
      translatedPath: '',
      audioPath: null,
      updatedAt: DateTime(2026, 12, 2),
    );
    await tester.runAsync(() async {
      await ep1.loadSentences();
      await ep2.loadSentences();
    });

    final prefs = _MemPreferencesService();
    final app = _makeApp(prefs: prefs)
      ..episodes = [ep1, ep2]
      ..openEpisode(ep1);
    addTearDown(app.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: app,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(body: StudyScreen(episode: ep1)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 未登录云同步时不显示推送手机按钮
    expect(find.byKey(const ValueKey('study-push-cloud')), findsNothing);
    // 支持上下集按钮，点击下一集切到 ep2
    expect(find.byKey(const ValueKey('study-next-episode')), findsOneWidget);

    // 打开页内搜索并匹配关键词
    await tester.tap(find.byKey(const ValueKey('study-search-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('study-search-bar')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('study-search-field')),
      'Resilient',
    );
    await tester.pump();
    expect(find.text('1 / 1'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('study-search-close')));
    await tester.pump();
    expect(find.byKey(const ValueKey('study-search-bar')), findsNothing);

    // 调节字幕字号与跟读停顿并验证持久化
    await tester.tap(find.byKey(const ValueKey('study-font-scale-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('大字号'));
    await tester.pumpAndSettle();
    expect(prefs.stored.subtitleFontScale, closeTo(1.15, 0.01));

    await tester.tap(find.byKey(const ValueKey('study-loop-pause-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('停顿 1.5s'));
    await tester.pumpAndSettle();
    expect(prefs.stored.loopPauseMs, 1500);

    await tester.tap(find.byKey(const ValueKey('study-next-episode')));
    await tester.pump();
    expect(app.activeEpisode?.dirPath, ep2.dirPath);
  });

  testWidgets('ReadingToolsPanel 支持导读表达收藏、自测题正误判分与本篇闪卡按钮及撤销删除', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = ReadingDatabase(NativeDatabase.memory());
    final controller = ReadingController(db: db, seedSampleArticles: false);
    addTearDown(() {
      controller.dispose();
      db.close();
    });
    await controller.init();
    final article = await controller.importText(
      title: 'Test Passage',
      content: 'Clean energy will pave the way for resilient grids.',
    );
    await controller.openArticle(article.id);
    await controller.saveLookupWord(
      result: const WordLookupResult(
        query: 'resilient',
        lemma: 'resilient',
        definition: 'adj. 有韧性的',
        source: WordLookupSource.offlineDictionary,
      ),
      sentence: 'Clean energy will pave the way for resilient grids.',
      paragraphIndex: 0,
    );

    // 预写入导读缓存
    await ReadingRepository(db).cacheAi(
      'guide',
      '${article.id}|${article.updatedAt.toUtc().toIso8601String()}',
      '''
{
  "paragraph_summaries": [{"paragraph_index": 0, "main_idea": "Clean energy helps grids."}],
  "collocations": [{"phrase": "pave the way for", "meaning": "为……铺平道路", "example": "It will pave the way for change."}],
  "questions": [{
    "question": "What does clean energy support?",
    "options": ["Resilient grids", "Fossil fuels"],
    "correct_option_index": 0,
    "answer": "Resilient grids",
    "explanation": "The passage mentions resilient grids."
  }]
}
''',
    );
    await controller.generateArticleGuide(article);

    final spoken = <String>[];
    var flashcardsOpened = false;
    final colors = ReaderColors.fromTheme(
      ReadingPageTheme.paper,
      AppColors.current,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<ReadingController>.value(
        value: controller,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: SizedBox(
              width: 420,
              child: ReadingToolsPanel(
                article: article,
                paragraphs: const [
                  'Clean energy will pave the way for resilient grids.',
                ],
                focusedParagraphIndex: 0,
                selectedParagraphs: const [],
                onRemoveParagraph: (_) {},
                tabIndex: 1,
                colors: colors,
                onTabChanged: (_) {},
                onClose: () {},
                onJump: (_) {},
                onWordTap: (_, _, _, _, {sentence}) {},
                onEditAnnotation: (_) {},
                onEditWord: (_) {},
                onSpeak: spoken.add,
                onStartFlashcards: () => flashcardsOpened = true,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 导读表达朗读与收藏
    await tester.tap(
      find.byKey(const ValueKey('reading-guide-collocation-speak-0')),
    );
    expect(spoken, ['pave the way for']);
    await tester.tap(
      find.byKey(const ValueKey('reading-guide-collocation-save-0')),
    );
    await tester.pumpAndSettle();
    expect(
      controller.savedPhraseFor(article.id, 0, 'pave the way for'),
      isNotNull,
    );

    // 理解自测题判分
    await tester.ensureVisible(find.text('Resilient grids'));
    await tester.tap(find.text('Resilient grids'));
    await tester.pump();
    await tester.ensureVisible(find.text('提交并查看解析'));
    await tester.tap(find.text('提交并查看解析'));
    await tester.pumpAndSettle();
    expect(find.text('回答正确'), findsOneWidget);

    // 切到本篇积累 Tab，检验本篇闪卡按钮
    await tester.tap(find.text('本篇积累'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('reading-tools-article-flashcards')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('reading-tools-article-flashcards')),
    );
    expect(flashcardsOpened, isTrue);
  });

  testWidgets('ArticleDiscoverView 稍后阅读仅加入文章库，ArticleLibraryView 继续阅读遵循筛选', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final db = ReadingDatabase(NativeDatabase.memory());
    final controller = ReadingController(
      db: db,
      articleFetchService: _StubFetchService(),
      seedSampleArticles: false,
    );
    addTearDown(() {
      controller.dispose();
      db.close();
    });
    await controller.init();

    await tester.pumpWidget(
      ChangeNotifierProvider<ReadingController>.value(
        value: controller,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(body: ArticleDiscoverView()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('reading-feed-field')),
      'https://example.com/feed.xml',
    );
    await tester.tap(find.byKey(const ValueKey('reading-feed-submit')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('稍后阅读'));
    await tester.pumpAndSettle();

    // 已入库但不自动跳入阅读页
    expect(controller.activeArticle, isNull);
    expect(controller.articles.length, 1);

    // 验证 ArticleLibraryView 继续阅读卡片遵循文件夹筛选
    final a1 = controller.articles.first.article;
    await controller.organizeArticles(
      [a1.id],
      folder: '科技',
      tags: const ['能源'],
    );
    await controller.saveProgress(
      articleId: a1.id,
      paragraphIndex: 0,
      percent: 0.4,
    );
    final a2 = await controller.importText(
      title: 'Economic Outlook',
      content: 'Global markets respond to interest rate policies.',
      folder: '经济',
    );
    expect(a2.folder, '经济');

    await tester.pumpWidget(
      ChangeNotifierProvider<ReadingController>.value(
        value: controller,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: ArticleLibraryView(
              onImport: () {},
              onDiscover: () {},
              onOpen: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('继续阅读'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('reading-filter-folder')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('经济').last);
    await tester.pumpAndSettle();
    // 经济文件夹下没有在读文章，不应展示科技文件夹下的继续阅读卡片
    expect(find.text('继续阅读'), findsNothing);
  });

  test('ReadingAiCoordinator.clearQueue 取消在途翻译 token，ReadingSettings 持久化 ttsRate', () async {
    final db = ReadingDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final repo = ReadingRepository(db);
    final ai = _CancellableAiService();
    final coordinator = ReadingAiCoordinator(
      repository: repo,
      service: ai,
      activeArticleId: () => 'a1',
      notifyListeners: () {},
    );

    unawaited(coordinator.translateParagraph(0, 'First paragraph.', auto: true));
    unawaited(coordinator.translateParagraph(1, 'Second paragraph.', auto: true));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(ai.tokens.length, 2);
    expect(ai.tokens.every((t) => t != null && !t.isCancelled), isTrue);

    coordinator.clearQueue();
    expect(ai.tokens.every((t) => t!.isCancelled), isTrue);

    final settings = ReadingSettings.fromValues(
      const ReadingSettings(ttsRate: 1.25).toValues(),
    );
    expect(settings.ttsRate, 1.25);

    final tts = ReadingTtsController(
      paragraphs: const ['Hello world.'],
      service: _DummyTtsService(),
      initialRate: settings.ttsRate,
    );
    addTearDown(tts.dispose);
    expect(tts.rate, 1.25);
  });

  testWidgets('PodcastEpisodesView 支持多选批量入队且 PodcastPreviewBar 支持倍速/静音/剪辑', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final player = _SpyAdjustablePreviewPlayer();
    final podcast = PodcastController(
      service: _StubPodcastService(),
      subscriptionStore: _MemSubStore(),
      playerFactory: () => player,
    );
    addTearDown(podcast.dispose);
    await podcast.init();

    final app = _makeApp();
    addTearDown(app.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: app),
          ChangeNotifierProvider<PodcastController>.value(value: podcast),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const Scaffold(body: HomeView()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('home-tab-discover')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('6 Minute English'));
    await tester.pumpAndSettle();

    // CustomScrollView 渲染单集列表
    expect(find.byKey(const ValueKey('podcast-episodes-scroll')), findsOneWidget);

    // 试听单集并操作倍速、静音与从此处剪辑
    await tester.tap(find.byKey(const ValueKey('podcast-preview-ep-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('podcast-preview-bar')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('podcast-preview-speed')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.25×'));
    await tester.pumpAndSettle();
    expect(podcast.previewRate, 1.25);
    expect(player.lastRate, 1.25);

    await tester.tap(find.byKey(const ValueKey('podcast-preview-mute')));
    await tester.pump();
    expect(podcast.previewMuted, isTrue);
    expect(player.lastVolume, 0.0);

    await tester.tap(find.byKey(const ValueKey('podcast-preview-clip')));
    await tester.pumpAndSettle();
    // 打开生成设置弹窗且已预填 01:15（75s）
    expect(find.text('生成设置'), findsOneWidget);
    expect(find.text('01:15'), findsOneWidget);
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    // 批量多选模式
    await tester.tap(find.byKey(const ValueKey('podcast-episodes-batch-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('podcast-episode-check-ep-1')));
    await tester.tap(find.byKey(const ValueKey('podcast-episode-check-ep-2')));
    await tester.pump();
    expect(find.text('加入队列 (2)'), findsOneWidget);
  });
}
