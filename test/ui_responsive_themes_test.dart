import 'dart:async';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/podcast/podcast_controller.dart';
import 'package:bilisub_studio/podcast/podcast_models.dart';
import 'package:bilisub_studio/podcast/podcast_service.dart';
import 'package:bilisub_studio/podcast/podcast_subscription_store.dart';
import 'package:bilisub_studio/practice/application/practice_controller.dart';
import 'package:bilisub_studio/practice/data/database.dart';
import 'package:bilisub_studio/practice/data/kaoyan_asset_repository.dart';
import 'package:bilisub_studio/practice/data/practice_repository.dart';
import 'package:bilisub_studio/practice/domain/clock.dart';
import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:bilisub_studio/practice/presentation/practice_review_view.dart';
import 'package:bilisub_studio/practice/presentation/practice_session_view.dart';
import 'package:bilisub_studio/practice/presentation/practice_view.dart';
import 'package:bilisub_studio/practice/presentation/widgets/practice_ai_card.dart';
import 'package:bilisub_studio/practice/services/pdf_launcher_service.dart';
import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart'
    as reading_db
    hide ReadingArticle;
import 'package:bilisub_studio/reading/domain/article_organization.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/domain/paragraph_study.dart';
import 'package:bilisub_studio/reading/domain/reading_guide.dart';
import 'package:bilisub_studio/reading/presentation/reading_screen.dart';
import 'package:bilisub_studio/reading/presentation/reading_tools_sheet.dart';
import 'package:bilisub_studio/reading/presentation/reading_view.dart';
import 'package:bilisub_studio/reading/services/reading_ai_service.dart';
import 'package:bilisub_studio/reading/services/reading_tts_service.dart';
import 'package:bilisub_studio/screens/home_view.dart';
import 'package:bilisub_studio/screens/settings_view.dart';
import 'package:bilisub_studio/screens/shell_screen.dart';
import 'package:bilisub_studio/services/check_in_store.dart';
import 'package:bilisub_studio/services/download_settings_store.dart';
import 'package:bilisub_studio/services/overlay_guard_service.dart';
import 'package:bilisub_studio/services/preferences_service.dart'
    show StudyPreferences;
import 'package:bilisub_studio/services/word_lookup_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

const _allThemes = AppThemeStyle.values;
const _windowSizes = <Size>[
  Size(960, 680),
  Size(1280, 800),
  Size(1600, 960),
];

const _testConfig = AppConfig(
  bilisubRoot: r'D:\__nonexistent_bilisub_for_test__',
  outputDir: r'D:\__nonexistent_bilisub_for_test__\output',
  whisperModel: 'large-v3',
  chatModel: 'deepseek-chat',
);

class _FakeCheckInStore extends CheckInStore {
  @override
  Future<Map<DateTime, Set<CheckInSource>>> loadRecords() async => {};

  @override
  Future<void> saveRecords(Map<DateTime, Set<CheckInSource>> next) async {}
}

class _FakeDownloadSettingsStore implements DownloadSettingsStore {
  DownloadSettings current = const DownloadSettings();

  @override
  Future<DownloadSettings> load() async => current;

  @override
  Future<DownloadSettings> save(DownloadSettings settings) async {
    current = settings;
    return current;
  }
}

class _MemSubStore extends PodcastSubscriptionStore {
  @override
  Future<List<PodcastShow>> load() async => const [];

  @override
  Future<void> save(List<PodcastShow> shows) async {}
}

class _SpyPreviewPlayer implements PreviewAudioPlayer {
  final _playing = StreamController<bool>.broadcast();
  final _pos = StreamController<Duration>.broadcast();
  final _dur = StreamController<Duration>.broadcast();
  final _buf = StreamController<bool>.broadcast();
  final _err = StreamController<String>.broadcast();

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
  Future<void> open(String url, {String? httpProxy}) async {}
  @override
  Future<void> play() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> stop() async {}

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
  Future<PodcastFeedResult> fetchFeed(
    String url, {
    bool forceRefresh = false,
  }) async {
    return PodcastFeedResult(
      kind: 'podcast',
      show: const PodcastShow(
        id: 'bbc',
        title: '6 Minute English',
        author: 'BBC',
        feedUrl: 'https://podcasts.files.bbci.co.uk/p02pc9tn.rss',
        description: 'Weekly English learning podcast.',
      ),
      episodes: const [],
    );
  }

  @override
  Future<ProbeEpisodesResult> listEpisodes(String url) async =>
      const ProbeEpisodesResult(
        kind: 'single',
        title: '',
        defaultIndex: 1,
        episodes: [],
      );
}

class _FakeReadingAiService implements ReadingAiService {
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
    return const ReadingArticleGuide(
      paragraphSummaries: [
        ReadingParagraphSummary(
          paragraphIndex: 0,
          mainIdea: '第一段介绍阅读主题。',
          structureRole: '引入',
        ),
      ],
      collocations: [
        ReadingCollocation(phrase: 'open the window', meaning: '打开窗户'),
      ],
      questions: [
        ReadingComprehensionQuestion(
          question: '文章主要讨论什么？',
          options: ['阅读体验', '体育新闻', '天气变化', '交通规则'],
          correctOptionIndex: 0,
          answer: '阅读体验',
          explanation: '首段直接点题。',
        ),
      ],
    );
  }

  @override
  void dispose() {}
}

class _FakeReadingTtsService implements ReadingTtsService {
  @override
  Future<ReadingTtsPlaybackResult> speak(
    String text, {
    required double rate,
  }) async => ReadingTtsPlaybackResult.completed;

  @override
  Future<void> stop() async {}

  @override
  void dispose() {}
}

class _TestPracticeAssets implements KaoyanAssetRepository {
  final KaoyanManifest manifest = KaoyanManifest(
    schemaVersion: 1,
    generatedAt: DateTime.utc(2026, 12, 1),
    papers: const [
      ExamPaperSummary(
        paperId: 'english1_2026',
        examType: ExamType.english1,
        year: 2026,
        title: '2026 年考研英语一',
        paperAssetPath: 'assets/practice/kaoyan/papers/english1_2026.json',
        sourcePdfRelPath: r'英语一\2026年考研英语一真题.pdf',
        analysisPdfRelPath: r'英语一\2026年考研英语一解析.pdf',
        hasAnalysisPdf: true,
        sourceQuality: 'digital',
        qualityNote: '原生电子排版',
        objectiveCount: 2,
        objectiveMaxScore: 2.5,
        subjectiveMaxScore: 10.0,
        units: [
          UnitSummary(
            unitId: 'cloze',
            sectionKind: SectionKind.cloze,
            title: 'Section I Use of English',
            questionCount: 1,
            maxScore: 0.5,
            isObjective: true,
          ),
          UnitSummary(
            unitId: 'reading_1',
            sectionKind: SectionKind.reading,
            title: 'Text 1',
            questionCount: 1,
            maxScore: 2.0,
            isObjective: true,
          ),
          UnitSummary(
            unitId: 'writing_a',
            sectionKind: SectionKind.writingA,
            title: 'Writing Part A',
            questionCount: 1,
            maxScore: 10.0,
            isObjective: false,
          ),
        ],
      ),
    ],
  );

  final ExamPaper paper = const ExamPaper(
    schemaVersion: 1,
    paperId: 'english1_2026',
    examType: ExamType.english1,
    year: 2026,
    title: '2026 年考研英语一',
    sourceQuality: 'digital',
    units: [
      PracticeUnit(
        unitId: 'cloze',
        sectionKind: SectionKind.cloze,
        title: 'Section I Use of English',
        directions: 'Choose the best word.',
        paragraphs: ['This is a cloze [[1]] test sentence for responsive checks.'],
        questions: [
          ObjectiveQuestion(
            number: 1,
            stem: '',
            options: [
              OptionItem(label: 'A', text: 'simple'),
              OptionItem(label: 'B', text: 'hard'),
            ],
            correctOption: 'A',
            points: 0.5,
          ),
        ],
      ),
      PracticeUnit(
        unitId: 'reading_1',
        sectionKind: SectionKind.reading,
        title: 'Text 1',
        directions: 'Read and answer carefully.',
        paragraphs: [
          'Reading paragraph text for testing layout across themes and widths.',
        ],
        questions: [
          ObjectiveQuestion(
            number: 21,
            stem: 'What is this responsive layout test verifying?',
            options: [
              OptionItem(label: 'A', text: 'Verifying UI'),
              OptionItem(label: 'B', text: 'Nothing'),
            ],
            correctOption: 'A',
            points: 2.0,
          ),
        ],
      ),
      PracticeUnit(
        unitId: 'writing_a',
        sectionKind: SectionKind.writingA,
        title: 'Writing Part A',
        directions: 'Write a concise reply email.',
        paragraphs: ['51. Write a short reply to your friend.'],
        subjectiveItems: [
          SubjectiveItem(
            number: 51,
            promptText: 'Write a short reply to your friend.',
            wordTargetMin: 90,
            wordTargetMax: 120,
            maxScore: 10.0,
          ),
        ],
      ),
    ],
  );

  @override
  Future<KaoyanManifest> loadManifest() async => manifest;

  @override
  Future<ExamPaper> loadPaper(String paperAssetPath) async => paper;
}

class _TestPracticeAi implements PracticeAiService {
  @override
  Future<String> activeModelName() async => 'test-model';

  @override
  Future<PracticeAiResponse> explainObjective(
    ObjectiveExplainRequest request, {
    void Function(String partial)? onPartial,
  }) async {
    onPartial?.call('测试解析：');
    return const PracticeAiResponse(
      modelName: 'test-model',
      contentMarkdown: '测试解析：A 为正确答案。',
    );
  }

  @override
  Future<PracticeAiResponse> gradeSubjective(
    SubjectiveGradeRequest request,
  ) async {
    return const PracticeAiResponse(
      modelName: 'test-model',
      contentMarkdown: '作文结构清晰，语言表达得体。',
      suggestedScore: 8.5,
    );
  }

  @override
  void dispose() {}
}

class _TestPdfLauncher implements PdfLauncherService {
  @override
  bool existsPdf({
    required String sourceRootDir,
    required String relativePath,
  }) => true;

  @override
  Future<PdfLaunchResult> openPdf({
    required String sourceRootDir,
    required String relativePath,
  }) async => const PdfLaunchResult(opened: true);
}

AppState _makeAppState({
  AppView initialView = AppView.home,
  AppThemeStyle themeStyle = AppThemeStyle.classic,
}) {
  final store = _FakeDownloadSettingsStore();
  final app = AppState(
    _testConfig,
    checkInStore: _FakeCheckInStore(),
    downloadSettingsStore: store,
  )
    ..view = initialView
    ..preferences = StudyPreferences(themeStyle: themeStyle)
    ..libraryLoading = false
    ..checkInsLoading = false
    ..downloadSettings = store.current
    ..aiModels = const AiModelSettings(
      whisperModel: 'large-v3',
      providers: [
        AiProvider(
          id: 'deepseek',
          name: 'DeepSeek',
          baseUrl: 'https://api.deepseek.com',
          model: 'deepseek-chat',
          hasKey: true,
        ),
      ],
      activeProviderId: 'deepseek',
    );
  return app;
}

Future<PracticeController> _makePracticeController() async {
  final db = PracticeDatabase(NativeDatabase.memory());
  final controller = PracticeController(
    db: db,
    repository: PracticeRepository(db),
    assets: _TestPracticeAssets(),
    aiService: _TestPracticeAi(),
    pdfLauncher: _TestPdfLauncher(),
    clock: FixedPracticeClock(DateTime.utc(2026, 12, 1, 10, 0)),
  );
  await controller.init();
  return controller;
}

Future<(reading_db.ReadingDatabase, ReadingController)>
_makeReadingController({bool seedContent = false}) async {
  final db = reading_db.ReadingDatabase(NativeDatabase.memory());
  final controller = ReadingController(
    db: db,
    readingAiService: _FakeReadingAiService(),
  );
  await controller.init();
  if (seedContent) {
    final article = await controller.importText(
      title: 'A Long-Form Reading Article About Responsive Typography & Themes',
      content:
          'First paragraph introduces a calm reading workspace designed for long-form focus.\n\n'
          'Second paragraph verifies inline and overlay tool panels across screen sizes.\n\n'
          'Third paragraph checks bilingual translation, annotations, and saved vocabulary items.',
      siteName: 'The Economist',
      author: 'Editorial Desk',
      folder: '精读材料',
      tags: const ['议论文', '排版'],
    );
    await controller.openArticle(article.id);
    await controller.saveLookupWord(
      result: const WordLookupResult(
        query: 'typography',
        lemma: 'typography',
        definition: 'n. 排版；字体排印艺术',
        pronunciation: '/taɪˈpɒɡrəfi/',
        source: WordLookupSource.onlineDictionary,
      ),
      sentence:
          'Responsive typography keeps long-form articles comfortable on every screen.',
      paragraphIndex: 0,
      note: '核心词',
    );
    controller.closeArticle();
  }
  return (db, controller);
}

Future<void> _expectZeroFlutterErrors(
  WidgetTester tester,
  Future<void> Function() action, {
  required String contextLabel,
}) async {
  final captured = <FlutterErrorDetails>[];
  final originalOnError = FlutterError.onError;
  FlutterError.onError = captured.add;
  try {
    await action();
  } finally {
    FlutterError.onError = originalOnError;
  }
  expect(
    captured.map((details) => details.exceptionAsString()).toList(),
    isEmpty,
    reason: 'FlutterError reported in $contextLabel',
  );
  expect(
    tester.takeException(),
    isNull,
    reason: 'Pending exception in $contextLabel',
  );
}

Widget _themedMaterialApp({
  required AppThemeStyle style,
  required Widget home,
}) {
  return MaterialApp(
    theme: buildAppTheme(style),
    themeAnimationDuration: Duration.zero,
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: home,
      ),
    ),
  );
}

Future<void> _disposeWidgetTree(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  tearDown(() {
    AppColors.apply(AppThemeStyle.classic);
  });

  group('Cross-theme & responsive shell/hub screens', () {
    testWidgets(
      'ShellScreen with HomeView (expanded & collapsed sidebar) renders cleanly across all 4 themes and 3 window sizes',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));

        for (final style in _allThemes) {
          for (final size in _windowSizes) {
            final label = 'ShellScreen/HomeView (${style.name}, ${size.width}x${size.height})';
            AppColors.apply(style);
            await tester.binding.setSurfaceSize(size);

            final app = _makeAppState(
              initialView: AppView.home,
              themeStyle: style,
            );
            final podcast = PodcastController(
              service: _StubPodcastService(),
              subscriptionStore: _MemSubStore(),
              playerFactory: _SpyPreviewPlayer.new,
            );
            await podcast.init();
            final practice = await _makePracticeController();
            final (readingDb, reading) = await _makeReadingController();

            try {
              await _expectZeroFlutterErrors(tester, () async {
                await tester.pumpWidget(
                  MultiProvider(
                    providers: [
                      ChangeNotifierProvider<AppState>.value(value: app),
                      ChangeNotifierProvider<PodcastController>.value(
                        value: podcast,
                      ),
                      ChangeNotifierProvider<PracticeController>.value(
                        value: practice,
                      ),
                      ChangeNotifierProvider<ReadingController>.value(
                        value: reading,
                      ),
                    ],
                    child: _themedMaterialApp(
                      style: style,
                      home: ShellScreen(
                        overlayGuardService: OverlayGuardService(enabled: false),
                      ),
                    ),
                  ),
                );
                await tester.pumpAndSettle();

                expect(find.byType(HomeView), findsOneWidget, reason: label);
                expect(find.byTooltip('收起侧栏'), findsOneWidget, reason: label);

                await tester.tap(
                  find.byKey(const ValueKey('home-tab-discover')),
                );
                await tester.pumpAndSettle();
                await tester.tap(find.byKey(const ValueKey('home-tab-import')));
                await tester.pumpAndSettle();

                await tester.tap(
                  find.byKey(const ValueKey('sidebar-collapse-toggle')),
                );
                await tester.pumpAndSettle();
                expect(find.byTooltip('展开侧栏'), findsOneWidget, reason: label);

                await tester.tap(
                  find.byKey(const ValueKey('sidebar-collapse-toggle')),
                );
                await tester.pumpAndSettle();
                expect(find.byTooltip('收起侧栏'), findsOneWidget, reason: label);
              }, contextLabel: label);
            } finally {
              await _disposeWidgetTree(tester);
              reading.dispose();
              await readingDb.close();
              practice.dispose();
              podcast.dispose();
              app.dispose();
            }
          }
        }
      },
    );

    testWidgets(
      'SettingsView renders cleanly across all 4 themes and 3 window sizes',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));

        for (final style in _allThemes) {
          for (final size in _windowSizes) {
            final label = 'SettingsView (${style.name}, ${size.width}x${size.height})';
            AppColors.apply(style);
            await tester.binding.setSurfaceSize(size);

            final app = _makeAppState(themeStyle: style);
            final practice = await _makePracticeController();

            try {
              await _expectZeroFlutterErrors(tester, () async {
                await tester.pumpWidget(
                  MultiProvider(
                    providers: [
                      ChangeNotifierProvider<AppState>.value(value: app),
                      ChangeNotifierProvider<PracticeController>.value(
                        value: practice,
                      ),
                    ],
                    child: _themedMaterialApp(
                      style: style,
                      home: const Scaffold(
                        body: SettingsView(
                          initialSection: SettingsSection.appearance,
                        ),
                      ),
                    ),
                  ),
                );
                await tester.pumpAndSettle();

                expect(find.byType(SettingsView), findsOneWidget, reason: label);

                await tester.tap(find.text('下载与网络').first);
                await tester.pumpAndSettle();
                expect(
                  find.byKey(const ValueKey('network-bypass-cn-switch')),
                  findsOneWidget,
                  reason: label,
                );

                await tester.tap(find.text('题目练习').first);
                await tester.pumpAndSettle();
              }, contextLabel: label);
            } finally {
              await _disposeWidgetTree(tester);
              practice.dispose();
              app.dispose();
            }
          }
        }
      },
    );

    testWidgets(
      'ReadingView (library, discover, composer, saved words) renders cleanly across all 4 themes and 3 window sizes',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));

        for (final style in _allThemes) {
          for (final size in _windowSizes) {
            final label = 'ReadingView (${style.name}, ${size.width}x${size.height})';
            AppColors.apply(style);
            await tester.binding.setSurfaceSize(size);

            final app = _makeAppState(
              initialView: AppView.reading,
              themeStyle: style,
            );
            final (readingDb, reading) = await _makeReadingController(
              seedContent: true,
            );

            try {
              await _expectZeroFlutterErrors(tester, () async {
                await tester.pumpWidget(
                  MultiProvider(
                    providers: [
                      ChangeNotifierProvider<AppState>.value(value: app),
                      ChangeNotifierProvider<ReadingController>.value(
                        value: reading,
                      ),
                    ],
                    child: _themedMaterialApp(
                      style: style,
                      home: const Scaffold(body: ReadingView()),
                    ),
                  ),
                );
                await tester.pumpAndSettle();

                expect(
                  find.text(
                    'A Long-Form Reading Article About Responsive Typography & Themes',
                  ),
                  findsOneWidget,
                  reason: label,
                );

                await tester.tap(
                  find.byKey(const ValueKey('reading-tab-discover')),
                );
                await tester.pumpAndSettle();

                await tester.tap(
                  find.byKey(const ValueKey('reading-tab-import')),
                );
                await tester.pumpAndSettle();
                expect(
                  find.byKey(const ValueKey('reading-composer-submit')),
                  findsOneWidget,
                  reason: label,
                );

                await tester.tap(
                  find.byKey(const ValueKey('reading-tab-saved-words')),
                );
                await tester.pumpAndSettle();
                expect(find.text('typography'), findsWidgets, reason: label);
              }, contextLabel: label);
            } finally {
              await _disposeWidgetTree(tester);
              reading.dispose();
              await readingDb.close();
              app.dispose();
            }
          }
        }
      },
    );

    testWidgets(
      'PracticeView (paper list, unit picker, wrong book, history) renders cleanly across all 4 themes and 3 window sizes',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));

        for (final style in _allThemes) {
          for (final size in _windowSizes) {
            final label = 'PracticeView (${style.name}, ${size.width}x${size.height})';
            AppColors.apply(style);
            await tester.binding.setSurfaceSize(size);

            final app = _makeAppState(
              initialView: AppView.practice,
              themeStyle: style,
            );
            final practice = await _makePracticeController();

            try {
              await _expectZeroFlutterErrors(tester, () async {
                await tester.pumpWidget(
                  MultiProvider(
                    providers: [
                      ChangeNotifierProvider<AppState>.value(value: app),
                      ChangeNotifierProvider<PracticeController>.value(
                        value: practice,
                      ),
                    ],
                    child: _themedMaterialApp(
                      style: style,
                      home: const Scaffold(body: PracticeView()),
                    ),
                  ),
                );
                await tester.pumpAndSettle();

                expect(find.text('2026 年考研英语一真题'), findsOneWidget, reason: label);

                await tester.tap(find.text('专项'));
                await tester.pumpAndSettle();
                expect(
                  find.text('2026 英语一 · Text 1'),
                  findsOneWidget,
                  reason: label,
                );

                await tester.tap(find.text('错题本'));
                await tester.pumpAndSettle();
                expect(
                  find.text('当前筛选下暂无错题'),
                  findsOneWidget,
                  reason: label,
                );

                await tester.tap(find.text('记录'));
                await tester.pumpAndSettle();
                expect(
                  find.text('各题型历史客观题正确率'),
                  findsOneWidget,
                  reason: label,
                );
              }, contextLabel: label);
            } finally {
              await _disposeWidgetTree(tester);
              practice.dispose();
              app.dispose();
            }
          }
        }
      },
    );
  });

  group('ReaderWorkspace / ReadingScreen cross-theme & width protection', () {
    testWidgets(
      'ReadingScreen renders across all 3 ReadingPageTheme at 960x680 (overlay tools) and 1280x800 (inline tools >= 600px passage)',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));

        for (final pageTheme in ReadingPageTheme.values) {
          for (final size in const [Size(960, 680), Size(1280, 800)]) {
            final label =
                'ReadingScreen (${pageTheme.name}, ${size.width}x${size.height})';
            AppColors.apply(
              pageTheme == ReadingPageTheme.dark
                  ? AppThemeStyle.graphiteDark
                  : AppThemeStyle.classic,
            );
            await tester.binding.setSurfaceSize(size);

            final (readingDb, reading) = await _makeReadingController(
              seedContent: true,
            );
            final article = reading.articles.first.article;
            await reading.openArticle(article.id);
            await reading.updateSettings(
              reading.settings.copyWith(pageTheme: pageTheme),
            );
            final lookupService = WordLookupService(
              localLookup: (_) async => null,
              disableNetwork: true,
            );
            final ttsService = _FakeReadingTtsService();

            try {
              await _expectZeroFlutterErrors(tester, () async {
                await tester.pumpWidget(
                  ChangeNotifierProvider<ReadingController>.value(
                    value: reading,
                    child: _themedMaterialApp(
                      style: pageTheme == ReadingPageTheme.dark
                          ? AppThemeStyle.graphiteDark
                          : AppThemeStyle.classic,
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

                await tester.tap(
                  find.byKey(const ValueKey('reading-toggle-tools')),
                );
                await tester.pumpAndSettle();

                expect(
                  find.byType(ReadingToolsPanel),
                  findsOneWidget,
                  reason: label,
                );

                final scrollWidth = tester
                    .getSize(find.byKey(const ValueKey('reader-scroll-view')))
                    .width;
                expect(
                  scrollWidth,
                  greaterThanOrEqualTo(600.0),
                  reason: '$label passage viewport width >= 600',
                );

                if (size.width >= 1280) {
                  // Default toolsPanelWidth (380) + resizer (8) + padding (56) + actionsTrack (144) = 588;
                  // 1280 - 588 = 692 >= 600 -> docked inline.
                  expect(
                    find.byKey(const ValueKey('reading-tools-resizer')),
                    findsOneWidget,
                    reason: '$label should dock inline',
                  );
                } else {
                  // 960 - 588 = 372 < 600 -> switches to overlay so passage stays >= 600px.
                  expect(
                    find.byKey(const ValueKey('reading-tools-resizer')),
                    findsNothing,
                    reason: '$label should switch tools panel to overlay',
                  );
                }

                await tester.tap(find.text('导读 & 自测'));
                await tester.pumpAndSettle();
                await tester.tap(find.text('本篇积累'));
                await tester.pumpAndSettle();
                await tester.tap(find.text('精读分析'));
                await tester.pumpAndSettle();
              }, contextLabel: label);
            } finally {
              await _disposeWidgetTree(tester);
              lookupService.dispose();
              ttsService.dispose();
              reading.dispose();
              await readingDb.close();
            }
          }
        }
      },
    );
  });

  group('PracticeSessionView & PracticeReviewView responsive & theme checks', () {
    testWidgets(
      'PracticeSessionView and PracticeReviewView render topbars, objective cards, answer sheet, and AI card cleanly at 960x680 and 1280x800 across light and dark themes',
      (tester) async {
        addTearDown(() => tester.binding.setSurfaceSize(null));

        for (final style in const [
          AppThemeStyle.classic,
          AppThemeStyle.graphiteDark,
        ]) {
          for (final size in const [Size(960, 680), Size(1280, 800)]) {
            final label =
                'Practice Session/Review (${style.name}, ${size.width}x${size.height})';
            AppColors.apply(style);
            await tester.binding.setSurfaceSize(size);

            final app = _makeAppState(
              initialView: AppView.practice,
              themeStyle: style,
            );
            final practice = await _makePracticeController();
            final (readingDb, reading) = await _makeReadingController();

            try {
              await _expectZeroFlutterErrors(tester, () async {
                await tester.pumpWidget(
                  MultiProvider(
                    providers: [
                      ChangeNotifierProvider<AppState>.value(value: app),
                      ChangeNotifierProvider<PracticeController>.value(
                        value: practice,
                      ),
                      ChangeNotifierProvider<ReadingController>.value(
                        value: reading,
                      ),
                    ],
                    child: _themedMaterialApp(
                      style: style,
                      home: const Scaffold(body: PracticeView()),
                    ),
                  ),
                );
                await tester.pumpAndSettle();

                // Enter PracticeSessionView
                await tester.tap(find.text('开始模考'));
                await tester.pumpAndSettle();
                expect(
                  find.byType(PracticeSessionView),
                  findsOneWidget,
                  reason: label,
                );

                // Answer sheet during active session
                await tester.tap(find.text('答题卡'));
                await tester.pumpAndSettle();
                expect(find.text('已作答'), findsOneWidget, reason: label);
                await tester.tap(find.byTooltip('关闭'));
                await tester.pumpAndSettle();

                // Cloze objective option (wrong choice B to exercise wrong note in review)
                await tester.tap(find.text('hard'));
                await tester.pumpAndSettle();

                // Reading objective card
                await tester.tap(find.text('R1'));
                await tester.pumpAndSettle();
                await tester.tap(find.text('Verifying UI'));
                await tester.pumpAndSettle();

                // Subjective writing unit
                await tester.tap(find.text('小作文'));
                await tester.pumpAndSettle();
                await tester.enterText(
                  find.byType(TextField),
                  'Dear Paul, thank you for your recent letter.',
                );
                await tester.pumpAndSettle();

                // Submit -> PracticeReviewView
                await tester.tap(find.text('交卷'));
                await tester.pumpAndSettle();
                await tester.tap(find.text('确认交卷'));
                await tester.pumpAndSettle();
                expect(
                  find.byType(PracticeReviewView),
                  findsOneWidget,
                  reason: label,
                );

                if (size.width < 1120) {
                  expect(find.text('PDF'), findsOneWidget, reason: label);
                } else {
                  expect(find.text('原卷 PDF'), findsOneWidget, reason: label);
                  expect(find.text('逐年解析 PDF'), findsOneWidget, reason: label);
                }

                // Submitted answer sheet dialog
                await tester.tap(
                  find.byKey(const ValueKey('practice-review-answer-sheet')),
                );
                await tester.pumpAndSettle();
                expect(find.text('正确'), findsOneWidget, reason: label);
                expect(find.text('错误'), findsOneWidget, reason: label);
                await tester.tap(find.byTooltip('关闭'));
                await tester.pumpAndSettle();

                // Objective review card + wrong note editor + AI card
                await tester.tap(find.text('Section I Use of English'));
                await tester.pumpAndSettle();
                expect(
                  find.byType(PracticeAiCard),
                  findsOneWidget,
                  reason: label,
                );
                await tester.tap(find.text('AI 讲题'));
                await tester.pumpAndSettle();
                expect(
                  find.textContaining('测试解析：A 为正确答案'),
                  findsOneWidget,
                  reason: label,
                );

                // Subjective review card + AI grading card with suggested score
                await tester.tap(find.text('Writing Part A'));
                await tester.pumpAndSettle();
                await tester.tap(find.text('AI 批改'));
                await tester.pumpAndSettle();
                expect(
                  find.textContaining('作文结构清晰'),
                  findsOneWidget,
                  reason: label,
                );
              }, contextLabel: label);
            } finally {
              await _disposeWidgetTree(tester);
              reading.dispose();
              await readingDb.close();
              practice.dispose();
              app.dispose();
            }
          }
        }
      },
    );
  });
}
