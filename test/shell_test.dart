import 'dart:async';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/main.dart' show loadStartupInputs;
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/practice/application/practice_controller.dart';
import 'package:bilisub_studio/practice/data/database.dart';
import 'package:bilisub_studio/practice/data/kaoyan_asset_repository.dart';
import 'package:bilisub_studio/practice/domain/clock.dart';
import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:bilisub_studio/practice/services/pdf_launcher_service.dart';
import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart';
import 'package:bilisub_studio/screens/shell_screen.dart';
import 'package:bilisub_studio/services/ai_model_store.dart';
import 'package:bilisub_studio/services/check_in_store.dart';
import 'package:bilisub_studio/services/daily_quote_service.dart';
import 'package:bilisub_studio/services/file_drop_service.dart';
import 'package:bilisub_studio/services/library_view_service.dart';
import 'package:bilisub_studio/services/listening_progress_service.dart';
import 'package:bilisub_studio/services/preferences_service.dart';
import 'package:bilisub_studio/services/window_bounds_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/composer.dart';
import 'package:bilisub_studio/widgets/ui_primitives.dart';
import 'package:drift/native.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

AppState _stateWithDemoData({
  PreferencesService? preferencesService,
  AiModelStore? aiModelStore,
  AiModelSettings? aiModels,
  LibraryViewService? libraryViewService,
  LibraryViewPreferences? libraryView,
  CheckInStore? checkInStore,
  Set<DateTime> checkedDays = const <DateTime>{},
}) {
  const config = AppConfig(
    bilisubRoot: AppConfig.defaultRoot,
    outputDir: r'D:\BiliSub\output',
    whisperModel: 'large-v3',
    chatModel: 'deepseek-chat',
  );
  final state = AppState(
    config,
    preferencesService: preferencesService,
    aiModelStore: aiModelStore,
    libraryViewService: libraryViewService,
    checkInStore: checkInStore ?? _MemoryCheckInStore(),
  );
  state.aiModels = aiModels ?? _initialAiModels;
  state.libraryView = libraryView ?? const LibraryViewPreferences();
  state.libraryLoading = false;
  state.checkedDays = Set<DateTime>.from(checkedDays);
  state.checkInsLoading = false;
  state.episodes = [
    Episode(
      dirPath: r'D:\BiliSub\output\Podcast\Episode 1',
      series: 'YouTube最好的英语播客初级版',
      folder: 'Episode 1',
      sentencesPath: '',
      translatedPath: '',
      audioPath: null,
      updatedAt: DateTime.now().subtract(const Duration(days: 2)),
    ),
    Episode(
      dirPath: r'D:\BiliSub\output\Podcast\Episode 2',
      series: 'YouTube最好的英语播客初级版',
      folder: 'Episode 2',
      sentencesPath: '',
      translatedPath: '',
      audioPath: null,
      updatedAt: DateTime.now().subtract(const Duration(days: 3)),
    ),
  ];
  return state;
}

class _MemoryPracticeAssets implements KaoyanAssetRepository {
  @override
  Future<KaoyanManifest> loadManifest() async => KaoyanManifest(
    schemaVersion: 1,
    generatedAt: DateTime.utc(2026, 12, 1),
    papers: const [],
  );

  @override
  Future<ExamPaper> loadPaper(String paperAssetPath) =>
      Future.error(UnimplementedError());
}

class _MemoryPracticeAi implements PracticeAiService {
  @override
  Future<String> activeModelName() async => 'mock-model';

  @override
  Future<PracticeAiResponse> explainObjective(
    ObjectiveExplainRequest r, {
    void Function(String partial)? onPartial,
  }) => Future.error(UnimplementedError());

  @override
  Future<PracticeAiResponse> gradeSubjective(SubjectiveGradeRequest r) =>
      Future.error(UnimplementedError());

  @override
  void dispose() {}
}

class _MemoryPdfLauncher implements PdfLauncherService {
  @override
  bool existsPdf({
    required String sourceRootDir,
    required String relativePath,
  }) => false;

  @override
  Future<PdfLaunchResult> openPdf({
    required String sourceRootDir,
    required String relativePath,
  }) async => const PdfLaunchResult(opened: false);
}

Widget _app(
  AppState state, {
  PracticeController? practice,
  ReadingController? reading,
}) {
  final practiceController =
      practice ??
      (PracticeController(
        db: PracticeDatabase(NativeDatabase.memory()),
        assets: _MemoryPracticeAssets(),
        aiService: _MemoryPracticeAi(),
        pdfLauncher: _MemoryPdfLauncher(),
        clock: FixedPracticeClock(DateTime.utc(2026, 12, 1, 9)),
      )..init());
  if (practice == null) addTearDown(practiceController.dispose);
  late final ReadingController readingController;
  if (reading != null) {
    readingController = reading;
  } else {
    final readingDb = ReadingDatabase(NativeDatabase.memory());
    addTearDown(readingDb.close);
    readingController = ReadingController(db: readingDb)..init();
    addTearDown(readingController.dispose);
  }
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AppState>.value(value: state),
      ChangeNotifierProvider<PracticeController>.value(
        value: practiceController,
      ),
      ChangeNotifierProvider<ReadingController>.value(value: readingController),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: Builder(
        builder: (context) => MediaQuery(
          // 总览横幅有常驻的环境动画；测试里关掉，pumpAndSettle 才能收尾。
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: const ShellScreen(),
        ),
      ),
    ),
  );
}

Future<void> _openListening(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('nav-listening')));
  await tester.pumpAndSettle();
}

class _MemoryPreferencesService extends PreferencesService {
  StudyPreferences stored = const StudyPreferences();

  @override
  Future<StudyPreferences> load() async => stored;

  @override
  Future<void> save(StudyPreferences preferences) async {
    stored = preferences;
  }
}

class _MemoryLibraryViewService extends LibraryViewService {
  LibraryViewPreferences stored = const LibraryViewPreferences();

  @override
  Future<LibraryViewPreferences> load() async => stored;

  @override
  Future<void> save(LibraryViewPreferences preferences) async {
    stored = preferences;
  }
}

class _MemoryCheckInStore extends CheckInStore {
  _MemoryCheckInStore([Set<DateTime>? initial])
    : records = {
        for (final day in initial ?? const <DateTime>{})
          normalizeCheckInDate(day): <CheckInSource>{},
      };

  Map<DateTime, Set<CheckInSource>> records;

  Set<DateTime> get stored => records.keys.toSet();

  @override
  Future<Map<DateTime, Set<CheckInSource>>> loadRecords() async => {
    for (final entry in records.entries)
      entry.key: Set<CheckInSource>.from(entry.value),
  };

  @override
  Future<void> saveRecords(Map<DateTime, Set<CheckInSource>> next) async {
    records = {
      for (final entry in next.entries)
        normalizeCheckInDate(entry.key): Set<CheckInSource>.from(entry.value),
    };
  }
}

const _initialAiModels = AiModelSettings(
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

class _MemoryAiModelStore implements AiModelStore {
  _MemoryAiModelStore(this.settings);

  AiModelSettings settings;
  final Map<String, String> keys = {};
  var _sequence = 0;

  @override
  Future<AiModelSettings> load() async => settings;

  @override
  Future<AiModelSettings> setWhisperModel(String model) async {
    settings = AiModelSettings(
      whisperModel: model,
      providers: settings.providers,
      activeProviderId: settings.activeProviderId,
    );
    return settings;
  }

  @override
  Future<AiModelSettings> setActiveProvider(String id) async {
    settings = AiModelSettings(
      whisperModel: settings.whisperModel,
      providers: settings.providers,
      activeProviderId: id,
    );
    return settings;
  }

  @override
  Future<AiModelSettings> saveProvider(AiProviderDraft draft) async {
    final providers = List<AiProvider>.from(settings.providers);
    final existing = draft.id == null
        ? -1
        : providers.indexWhere((provider) => provider.id == draft.id);
    if (existing >= 0) {
      final old = providers[existing];
      if (draft.apiKey?.isNotEmpty ?? false) {
        keys[old.id] = draft.apiKey!;
      }
      providers[existing] = AiProvider(
        id: old.id,
        name: draft.name,
        baseUrl: draft.baseUrl,
        model: draft.model,
        hasKey: (draft.apiKey?.isNotEmpty ?? false) || old.hasKey,
      );
    } else {
      final id = 'provider-${++_sequence}';
      if (draft.apiKey?.isNotEmpty ?? false) {
        keys[id] = draft.apiKey!;
      }
      providers.add(
        AiProvider(
          id: id,
          name: draft.name,
          baseUrl: draft.baseUrl,
          model: draft.model,
          hasKey: draft.apiKey?.isNotEmpty ?? false,
        ),
      );
      if (settings.activeProviderId == null) {
        settings = AiModelSettings(
          whisperModel: settings.whisperModel,
          providers: providers,
          activeProviderId: id,
        );
        return settings;
      }
    }
    settings = AiModelSettings(
      whisperModel: settings.whisperModel,
      providers: providers,
      activeProviderId: settings.activeProviderId,
    );
    return settings;
  }

  @override
  Future<AiModelSettings> deleteProvider(String id) async {
    final providers = settings.providers
        .where((provider) => provider.id != id)
        .toList();
    settings = AiModelSettings(
      whisperModel: settings.whisperModel,
      providers: providers,
      activeProviderId: settings.activeProviderId,
    );
    return settings;
  }

  @override
  Future<AiModelSettings> saveProviderApiKey(String id, String apiKey) async {
    keys[id] = apiKey;
    settings = _withKeyState(settings, id, true);
    return settings;
  }

  @override
  Future<AiModelSettings> clearProviderApiKey(String id) async {
    keys.remove(id);
    settings = _withKeyState(settings, id, false);
    return settings;
  }

  @override
  Future<String?> loadProviderApiKey(String id) async => keys[id];

  AiModelSettings _withKeyState(
    AiModelSettings source,
    String id,
    bool hasKey,
  ) {
    return AiModelSettings(
      whisperModel: source.whisperModel,
      providers: [
        for (final provider in source.providers)
          provider.id == id
              ? AiProvider(
                  id: provider.id,
                  name: provider.name,
                  baseUrl: provider.baseUrl,
                  model: provider.model,
                  hasKey: hasKey,
                )
              : provider,
      ],
      activeProviderId: source.activeProviderId,
    );
  }
}

void main() {
  testWidgets('总览首页展示每日金句与学习记录，并可进入听力页', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _stateWithDemoData();
    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();

    final quote = DailyQuoteService.forDate(DateTime.now());
    expect(state.view, AppView.overview);
    expect(find.byKey(const ValueKey('daily-quote-card')), findsOneWidget);
    expect(find.text('“${quote.english}”'), findsOneWidget);
    expect(find.text(quote.chinese), findsOneWidget);
    expect(find.text('— ${quote.author} · ${quote.source}'), findsOneWidget);
    expect(find.text('最近精听'), findsNothing);
    expect(find.byKey(const ValueKey('library-search-field')), findsNothing);
    expect(find.text('不止于学英语'), findsNothing);
    expect(find.text('本地学习台'), findsNothing);
    expect(
      find.byKey(const ValueKey('overview-start-listening')),
      findsNothing,
    );
    expect(find.text('学习记录'), findsOneWidget);
    expect(find.text('输出目录'), findsNothing);
    expect(find.byKey(const ValueKey('learning-record-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('daily-check-in-button')), findsOneWidget);
    expect(find.text('学习分区'), findsNothing);
    expect(find.byKey(const ValueKey('overview-listening')), findsNothing);
    expect(find.byKey(const ValueKey('overview-vocabulary')), findsNothing);
    expect(find.byKey(const ValueKey('overview-practice')), findsNothing);
    expect(find.text('Episode 1'), findsNothing);
    expect(find.byKey(const ValueKey('composer-url-field')), findsNothing);

    await _openListening(tester);

    expect(state.view, AppView.home);
    expect(find.text('最近精听'), findsOneWidget);
    expect(find.byKey(const ValueKey('library-search-field')), findsOneWidget);
    expect(find.text('生成新的精听材料'), findsOneWidget);
    expect(find.byKey(const ValueKey('composer-url-field')), findsOneWidget);
    expect(find.byTooltip('导入本地音视频'), findsOneWidget);
    expect(find.byTooltip('更多'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('nav-overview')));
    await tester.pumpAndSettle();
    expect(state.view, AppView.overview);
    expect(find.text('学习记录'), findsOneWidget);
  });

  testWidgets('学习记录月历支持切换月份和今日打卡', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final checkInStore = _MemoryCheckInStore();
    final state = _stateWithDemoData(checkInStore: checkInStore);
    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();

    final currentMonthLabel = '${today.year} 年 ${today.month} 月';
    final monthLabel = find.byKey(const ValueKey('calendar-month-label'));
    final initialMonthRect = tester.getRect(monthLabel);

    expect(find.text('学习记录'), findsOneWidget);
    expect(find.text(currentMonthLabel), findsOneWidget);
    expect(find.text('还没有打卡记录'), findsOneWidget);
    expect(find.text('输出目录'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('calendar-prev-month')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('calendar-back-today')), findsOneWidget);
    expect(find.text(currentMonthLabel), findsNothing);
    final previousMonthRect = tester.getRect(monthLabel);
    expect(previousMonthRect.left, closeTo(initialMonthRect.left, 0.1));
    expect(
      tester.getRect(find.byKey(const ValueKey('calendar-back-today'))).right,
      lessThanOrEqualTo(previousMonthRect.left),
    );

    await tester.tap(find.byKey(const ValueKey('calendar-back-today')));
    await tester.pumpAndSettle();
    expect(find.text(currentMonthLabel), findsOneWidget);
    expect(
      tester.getRect(monthLabel).left,
      closeTo(initialMonthRect.left, 0.1),
    );

    expect(find.text('今日打卡'), findsOneWidget);
    final monthRectBeforeCheckIn = tester.getRect(monthLabel);
    await tester.tap(find.byKey(const ValueKey('daily-check-in-button')));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(monthLabel).left,
      closeTo(monthRectBeforeCheckIn.left, 0.1),
    );

    expect(find.text('今日已打卡'), findsOneWidget);
    expect(state.checkedDays.contains(today), isTrue);
    expect(checkInStore.stored.contains(today), isTrue);
    expect(find.text('本月打卡 1 天 · 连续 1 天'), findsOneWidget);

    final month = today.month.toString().padLeft(2, '0');
    final day = today.day.toString().padLeft(2, '0');
    final cell = tester.widget<Container>(
      find.byKey(ValueKey('calendar-day-${today.year}-$month-$day')),
    );
    final decoration = cell.decoration! as BoxDecoration;
    expect(decoration.color, AppColors.green);
  });

  testWidgets('生成选项浮层在按钮上方且不遮挡按钮', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _stateWithDemoData();
    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();
    await _openListening(tester);

    final chip = find.byKey(const ValueKey('composer-options-chip'));
    final menu = find.byKey(const ValueKey('composer-options-menu'));
    expect(chip, findsOneWidget);
    expect(menu, findsNothing);

    await tester.tap(chip);
    await tester.pumpAndSettle();

    expect(menu, findsOneWidget);
    expect(find.text('跳过翻译（只出英文）'), findsOneWidget);
    expect(find.text('同时生成手机版单页'), findsOneWidget);

    final chipRect = tester.getRect(chip);
    final menuRect = tester.getRect(menu);
    expect(menuRect.bottom, lessThanOrEqualTo(chipRect.top - 6));

    await tester.tap(find.text('跳过翻译（只出英文）'));
    await tester.pumpAndSettle();
    expect(state.skipTranslate, isTrue);
    expect(menu, findsNothing);

    await tester.tap(chip);
    await tester.pumpAndSettle();
    await tester.tap(find.text('同时生成手机版单页'));
    await tester.pumpAndSettle();
    expect(state.withPhone, isFalse);
  });

  testWidgets('模型胶囊可以切换已添加模型并跳转添加', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const settings = AiModelSettings(
      whisperModel: 'large-v3',
      providers: [
        AiProvider(
          id: 'deepseek',
          name: 'DeepSeek',
          baseUrl: 'https://api.deepseek.com',
          model: 'deepseek-chat',
          hasKey: true,
        ),
        AiProvider(
          id: 'openai',
          name: 'OpenAI',
          baseUrl: 'https://api.openai.com/v1',
          model: 'gpt-4o-mini',
          hasKey: true,
        ),
      ],
      activeProviderId: 'deepseek',
    );
    final store = _MemoryAiModelStore(settings);
    final state = _stateWithDemoData(aiModelStore: store, aiModels: settings);

    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();
    await _openListening(tester);

    final chip = find.byKey(const ValueKey('composer-model-chip'));
    final menu = find.byKey(const ValueKey('composer-model-menu'));
    expect(chip, findsOneWidget);
    expect(menu, findsNothing);

    await tester.tap(chip);
    await tester.pumpAndSettle();

    expect(menu, findsOneWidget);
    expect(find.text('OpenAI'), findsOneWidget);
    expect(find.text('添加模型'), findsOneWidget);
    final chipRect = tester.getRect(chip);
    final menuRect = tester.getRect(menu);
    expect(menuRect.bottom, lessThanOrEqualTo(chipRect.top - 6));
    expect((menuRect.right - chipRect.right).abs(), lessThan(1));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(find.text('medium')));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('更准确，约 1.5 GB'), findsOneWidget);
    await mouse.moveTo(const Offset(5, 5));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('更准确，约 1.5 GB'), findsNothing);

    await tester.tap(find.text('OpenAI'));
    await tester.pumpAndSettle();
    expect(state.aiModels?.activeProviderId, 'openai');
    expect(menu, findsNothing);

    await tester.tap(chip);
    await tester.pumpAndSettle();
    await tester.tap(find.text('medium'));
    await tester.pumpAndSettle();
    expect(state.aiModels?.whisperModel, 'medium');
    expect(menu, findsNothing);

    await tester.tap(chip);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('composer-add-model')));
    await tester.pumpAndSettle();

    expect(state.view, AppView.home);
    expect(state.settingsOpen, isTrue);
    expect(state.settingsSection, SettingsSection.models);
    expect(find.byKey(const ValueKey('settings-modal-window')), findsOneWidget);
    expect(find.text('添加翻译服务'), findsOneWidget);
  });

  testWidgets('最小窗口 1024×680 下没有布局溢出', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_app(_stateWithDemoData()));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('daily-quote-card')), findsOneWidget);

    await _openListening(tester);
    await tester.tap(find.byKey(const ValueKey('composer-model-chip')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('composer-model-menu')), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('composer-model-menu')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('nav-reading')));
    await tester.pumpAndSettle();
    expect(find.text('文本阅读 · 文章库'), findsOneWidget);
    expect(find.text('今日阅读'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('reading-tab-import')));
    await tester.pumpAndSettle();
    expect(find.text('导入新的阅读材料'), findsOneWidget);
    expect(find.text('最近阅读'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('sidebar-settings-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-modal-window')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-nav-general')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('settings-nav-environment')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('settings-close-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-modal-window')), findsNothing);

    await tester.tap(find.byTooltip('学习档案'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('profile-account-hero')), findsOneWidget);
    expect(find.text('多端云同步'), findsOneWidget);
  });

  testWidgets('最近精听下方可以搜索已生成的材料', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1400, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_app(_stateWithDemoData()));
    await tester.pumpAndSettle();
    await _openListening(tester);

    expect(find.text('通用'), findsNothing);
    expect(find.text('需要我'), findsNothing);

    final field = find.byKey(const ValueKey('library-search-field'));
    expect(field, findsOneWidget);

    await tester.enterText(field, 'Episode 2');
    await tester.pumpAndSettle();

    expect(find.text('Episode 1'), findsNothing);
    expect(find.text('Episode 2'), findsWidgets);
    expect(find.text('1/2'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('library-search-clear')));
    await tester.pumpAndSettle();
    expect(find.text('Episode 1'), findsOneWidget);
    expect(find.text('Episode 2'), findsOneWidget);
  });

  testWidgets('最近精听按系列分组并可以收起', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_app(_stateWithDemoData()));
    await tester.pumpAndSettle();
    await _openListening(tester);

    final folder = find.byKey(
      const ValueKey('series-folder-YouTube最好的英语播客初级版'),
    );
    expect(folder, findsOneWidget);
    expect(find.text('Episode 1'), findsOneWidget);
    expect(find.text('Episode 2'), findsOneWidget);

    await tester.tap(folder);
    await tester.pumpAndSettle();
    expect(find.text('Episode 1'), findsNothing);
    expect(find.text('Episode 2'), findsNothing);

    await tester.tap(folder);
    await tester.pumpAndSettle();
    expect(find.text('Episode 1'), findsOneWidget);
    expect(find.text('Episode 2'), findsOneWidget);
  });

  testWidgets('系列文件夹支持右键重命名和删除提示', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(_app(_stateWithDemoData()));
    await tester.pumpAndSettle();
    await _openListening(tester);

    final folder = find.byKey(
      const ValueKey('series-folder-YouTube最好的英语播客初级版'),
    );
    await tester.tap(folder, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();

    expect(find.text('打开文件夹所在位置'), findsOneWidget);
    expect(find.text('重命名'), findsOneWidget);
    expect(find.text('删除整个系列'), findsOneWidget);

    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rename-folder-dialog')), findsOneWidget);
    final renameField = tester.widget<TextField>(
      find.byKey(const ValueKey('rename-folder-field')),
    );
    expect(renameField.controller?.text, 'YouTube最好的英语播客初级版');
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();

    await tester.tap(folder, buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除整个系列'));
    await tester.pumpAndSettle();

    expect(find.text('删除整个系列？'), findsOneWidget);
    expect(find.textContaining('所有分集、音频和字幕都会一起删除'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('删除整个系列？'), findsNothing);
  });

  testWidgets('排序菜单可以切换集数排序', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final fake = _MemoryLibraryViewService();
    final state = _stateWithDemoData(libraryViewService: fake);
    state.episodes = [
      ...state.episodes,
      Episode(
        dirPath: r'D:\BiliSub\output\Podcast\Episode 10',
        series: 'YouTube最好的英语播客初级版',
        folder: 'Episode 10',
        sentencesPath: '',
        translatedPath: '',
        audioPath: null,
        updatedAt: DateTime.now(),
      ),
    ];

    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();
    await _openListening(tester);

    expect(
      tester.getTopLeft(find.text('Episode 10')).dy,
      lessThan(tester.getTopLeft(find.text('Episode 1')).dy),
    );

    await tester.tap(find.byKey(const ValueKey('library-sort-button')));
    await tester.pumpAndSettle();

    expect(find.text('时间排序'), findsOneWidget);
    expect(find.text('集数排序'), findsOneWidget);
    expect(find.text('名称排序'), findsOneWidget);
    expect(find.text('自定义排序'), findsOneWidget);

    await tester.tap(find.text('集数排序'));
    await tester.pumpAndSettle();

    expect(fake.stored.sortMode, LibrarySortMode.episode);
    final y1 = tester.getTopLeft(find.text('Episode 1')).dy;
    final y2 = tester.getTopLeft(find.text('Episode 2')).dy;
    final y10 = tester.getTopLeft(find.text('Episode 10')).dy;
    expect(y1, lessThan(y2));
    expect(y2, lessThan(y10));
  });

  testWidgets('自定义排序下可以拖动分集调整顺序', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final fake = _MemoryLibraryViewService();
    final state = _stateWithDemoData(libraryViewService: fake);
    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();
    await _openListening(tester);

    await tester.tap(find.byKey(const ValueKey('library-sort-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('自定义排序'));
    await tester.pumpAndSettle();

    expect(fake.stored.sortMode, LibrarySortMode.custom);
    final first = state.episodes[0];
    final second = state.episodes[1];
    final handle = find.byKey(ValueKey('episode-drag-${first.dirPath}'));
    expect(handle, findsOneWidget);
    expect(
      tester.getTopLeft(find.text(first.title)).dy,
      lessThan(tester.getTopLeft(find.text(second.title)).dy),
    );

    await tester.drag(handle, const Offset(0, 100));
    await tester.pumpAndSettle();

    expect(state.libraryView.episodeOrder[first.series], [
      second.dirPath,
      first.dirPath,
    ]);
    expect(
      tester.getTopLeft(find.text(second.title)).dy,
      lessThan(tester.getTopLeft(find.text(first.title)).dy),
    );
  });

  testWidgets('快速切换精听和阅读时按需加载并保留标签与草稿', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final state = _stateWithDemoData();
    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();
    const url = ValueKey('composer-url-field');
    const article = ValueKey('reading-composer-field');
    expect(find.byKey(url, skipOffstage: false), findsNothing);
    await _openListening(tester);
    await tester.enterText(find.byKey(url), 'listening draft');
    final input = tester.element(find.byKey(url));
    state.openReading();
    await tester.pump();
    expect(find.byKey(article, skipOffstage: false), findsNothing);
    await tester.tap(find.byKey(const ValueKey('reading-tab-import')));
    await tester.pump();
    await tester.enterText(find.byKey(article), 'reading draft');
    for (var i = 0; i < 3; i++) {
      state.openHome();
      await tester.pump();
      expect(tester.element(find.byKey(url)), same(input));
      expect(find.text('listening draft'), findsOneWidget);
      expect(find.byKey(article), findsNothing);
      state.openReading();
      await tester.pump();
      expect(find.text('reading draft'), findsOneWidget);
      expect(find.byKey(url), findsNothing);
    }
    await tester.pumpAndSettle();
  });

  testWidgets('侧边栏包含首页与三个学习分区', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _stateWithDemoData();
    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();

    expect(state.view, AppView.overview);
    expect(find.byKey(const ValueKey('nav-overview')), findsOneWidget);
    expect(find.text('听力精听'), findsWidgets);
    expect(find.text('文本阅读'), findsWidgets);
    expect(find.text('题目练习'), findsWidgets);
    expect(find.text('单词背诵'), findsNothing);
    expect(find.text('通用'), findsNothing);
    expect(find.text('需要我'), findsNothing);
    expect(find.text('搜索'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('nav-reading')),
        matching: find.text('即将上线'),
      ),
      findsNothing,
    );

    await tester.tap(find.byKey(const ValueKey('nav-reading')));
    await tester.pumpAndSettle();
    expect(state.view, AppView.reading);
    expect(find.text('文本阅读 · 文章库'), findsOneWidget);
    expect(find.text('今日阅读'), findsOneWidget);
    expect(find.text('最近阅读'), findsOneWidget);
    expect(find.text('还没有阅读文章'), findsOneWidget);
    expect(find.text('最近精听'), findsNothing);
    expect(find.text('Episode 1'), findsNothing);
    expect(find.byKey(const ValueKey('library-search-field')), findsNothing);

    expect(
      find.descendant(
        of: find.byKey(const ValueKey('nav-practice')),
        matching: find.text('即将上线'),
      ),
      findsNothing,
    );

    await tester.tap(find.byKey(const ValueKey('nav-practice')));
    await tester.pumpAndSettle();
    expect(state.view, AppView.practice);
    expect(find.text('题目练习 · 考研真题'), findsOneWidget);
    expect(find.text('最近精听'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('nav-listening')));
    await tester.pumpAndSettle();
    expect(state.view, AppView.home);
    expect(find.text('最近精听'), findsOneWidget);
    expect(find.text('Episode 1'), findsWidgets);
    expect(find.byKey(const ValueKey('library-search-field')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('nav-overview')));
    await tester.pumpAndSettle();
    expect(state.view, AppView.overview);
    expect(find.text('学习记录'), findsOneWidget);
  });

  testWidgets('个人账号页展示账号信息、云同步、学习统计与数据备份分区', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _stateWithDemoData();
    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('学习档案'));
    await tester.pumpAndSettle();

    expect(state.view, AppView.profile);
    expect(find.byKey(const ValueKey('profile-account-hero')), findsOneWidget);
    expect(find.text('多端云同步'), findsOneWidget);
    expect(find.text('本地账号'), findsAtLeastNWidgets(1));
    expect(find.text('最近精听'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('profile-tab-data')));
    await tester.pumpAndSettle();
    expect(find.text('数据与存储'), findsOneWidget);
    expect(find.text('本地全量备份'), findsOneWidget);
  });

  testWidgets('设置中心修改并持久化默认学习偏好', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final preferencesService = _MemoryPreferencesService();
    final state = _stateWithDemoData(preferencesService: preferencesService);

    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('sidebar-settings-button')));
    await tester.pumpAndSettle();

    // 独立设置窗口浮层打开，不改变底层当前页面
    expect(state.view, AppView.overview);
    expect(state.settingsOpen, isTrue);
    expect(find.byKey(const ValueKey('settings-modal-window')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-nav-general')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-nav-appearance')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-nav-models')), findsOneWidget);
    expect(find.byKey(const ValueKey('settings-nav-network')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('settings-nav-listening')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('settings-nav-vocabulary')), findsNothing);
    expect(find.byKey(const ValueKey('settings-nav-practice')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('settings-nav-listening')));
    await tester.pumpAndSettle();
    expect(find.text('学习偏好'), findsOneWidget);

    await tester.tap(find.text('中英'));
    await tester.pumpAndSettle();
    expect(state.preferences.mode, StudyMode.bilingual);
    expect(preferencesService.stored.mode, StudyMode.bilingual);

    await tester.tap(find.text('0.9×'));
    await tester.pumpAndSettle();
    expect(state.preferences.speed, 0.9);
    expect(preferencesService.stored.speed, 0.9);

    await tester.tap(find.text('默认开启逐句停顿'));
    await tester.pumpAndSettle();
    expect(state.preferences.sentenceBySentence, isTrue);
    expect(preferencesService.stored.sentenceBySentence, isTrue);

    await tester.tap(find.text('默认开启自动跟随'));
    await tester.pumpAndSettle();
    expect(state.preferences.autoFollow, isFalse);
    expect(preferencesService.stored.autoFollow, isFalse);

    await tester.ensureVisible(find.text('恢复默认偏好'));
    await tester.tap(find.text('恢复默认偏好'));
    await tester.pumpAndSettle();
    expect(state.preferences.mode, StudyMode.en);
    expect(state.preferences.speed, 1.0);
    expect(state.preferences.sentenceBySentence, isFalse);
    expect(state.preferences.autoFollow, isTrue);
    expect(preferencesService.stored.mode, StudyMode.en);
    expect(preferencesService.stored.speed, 1.0);
    expect(preferencesService.stored.sentenceBySentence, isFalse);
    expect(preferencesService.stored.autoFollow, isTrue);

    expect(find.byKey(const ValueKey('settings-nav-vocabulary')), findsNothing);
    expect(find.text('背诵节奏'), findsNothing);

    final resetSnack = find.text('已恢复默认听力精听偏好。');
    if (resetSnack.evaluate().isNotEmpty) {
      ScaffoldMessenger.of(
        tester.element(resetSnack.first),
      ).removeCurrentSnackBar();
      await tester.pumpAndSettle();
    }

    await tester.ensureVisible(
      find.byKey(const ValueKey('settings-nav-practice')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-nav-practice')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('settings-nav-practice')),
        matching: find.text('即将上线'),
      ),
      findsNothing,
    );
    expect(find.text('真题原件目录'), findsOneWidget);
    expect(find.text('刷题默认偏好'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('settings-nav-environment')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('BiliSub 目录'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('settings-close-button')));
    await tester.pumpAndSettle();
    expect(state.settingsOpen, isFalse);
    expect(find.byKey(const ValueKey('settings-modal-window')), findsNothing);
    expect(state.view, AppView.overview);
  });

  testWidgets('支持通过 Ctrl+, 打开和关闭独立设置窗口，并支持点击空白遮罩关闭', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _stateWithDemoData();
    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();

    expect(state.settingsOpen, isFalse);
    expect(find.byKey(const ValueKey('settings-modal-window')), findsNothing);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.comma);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.comma);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(state.settingsOpen, isTrue);
    expect(find.byKey(const ValueKey('settings-modal-window')), findsOneWidget);

    // 再次按下 Ctrl+, 关闭独立设置窗口
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.comma);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.comma);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    expect(state.settingsOpen, isFalse);
    expect(find.byKey(const ValueKey('settings-modal-window')), findsNothing);

    // 再次打开后点击遮罩外侧关闭
    await tester.tap(find.byKey(const ValueKey('sidebar-settings-button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('settings-modal-window')), findsOneWidget);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(state.settingsOpen, isFalse);
    expect(find.byKey(const ValueKey('settings-modal-window')), findsNothing);
  });

  testWidgets('设置里可以切换转写模型并添加翻译服务', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final fake = _MemoryAiModelStore(_initialAiModels);
    final state = _stateWithDemoData(aiModelStore: fake);
    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('sidebar-settings-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-nav-models')));
    await tester.pumpAndSettle();

    expect(find.text('AI 模型'), findsWidgets);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('whisper-model-select')),
        matching: find.text('large-v3'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('whisper-model-select')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('medium'));
    await tester.pumpAndSettle();

    expect(fake.settings.whisperModel, 'medium');
    expect(state.aiModels?.whisperModel, 'medium');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('whisper-model-select')),
        matching: find.text('medium'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('管理服务'));
    await tester.pumpAndSettle();
    final addServiceInDialog = find.descendant(
      of: find.byType(Dialog),
      matching: find.text('添加服务'),
    );
    expect(addServiceInDialog, findsOneWidget);
    expect(
      find.descendant(of: find.byType(Dialog), matching: find.text('DeepSeek')),
      findsOneWidget,
    );

    await tester.tap(addServiceInDialog);
    await tester.pumpAndSettle();
    expect(find.text('添加翻译服务'), findsOneWidget);

    final keyField = find.byKey(const ValueKey('provider-key-field'));
    expect(tester.widget<TextField>(keyField).obscureText, isTrue);

    await tester.tap(find.text('智谱 GLM'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('provider-base-field')))
          .controller
          ?.text,
      'https://open.bigmodel.cn/api/paas/v4',
    );

    await tester.ensureVisible(
      find.byKey(const ValueKey('provider-key-visibility')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('provider-key-visibility')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(keyField).obscureText, isFalse);

    await tester.enterText(
      find.byKey(const ValueKey('provider-name-field')),
      'OpenAI',
    );
    await tester.enterText(
      find.byKey(const ValueKey('provider-base-field')),
      'https://api.openai.com/v1',
    );
    await tester.enterText(
      find.byKey(const ValueKey('provider-model-field')),
      'gpt-4o-mini',
    );
    await tester.enterText(
      find.byKey(const ValueKey('provider-key-field')),
      'sk-test-ui',
    );
    await tester.tap(find.text('保存'));
    await tester.pumpAndSettle();

    expect(fake.settings.providers, hasLength(2));
    expect(find.text('OpenAI'), findsOneWidget);
    expect(find.text('sk-test-ui'), findsNothing);

    await tester.tap(find.text('设为当前'));
    await tester.pumpAndSettle();
    expect(fake.settings.activeProvider?.name, 'OpenAI');
    expect(find.text('当前'), findsWidgets);
  });

  testWidgets('AI 模型设置里可以直接保存和清除 API Key', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final fake = _MemoryAiModelStore(_initialAiModels);
    final state = _stateWithDemoData(aiModelStore: fake);
    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('sidebar-settings-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('settings-nav-models')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('ai-key-panel')), findsOneWidget);
    expect(find.text('已配置'), findsOneWidget);
    expect(find.text('测试连接'), findsOneWidget);
    expect(find.text('获取模型'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ai-key-replace')));
    await tester.pumpAndSettle();
    final input = find.byKey(const ValueKey('ai-key-input'));
    expect(input, findsOneWidget);

    await tester.enterText(input, 'sk-test-inline');
    await tester.ensureVisible(find.byKey(const ValueKey('ai-key-save')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('ai-key-save')));
    await tester.pumpAndSettle();

    expect(fake.keys['deepseek'], 'sk-test-inline');
    expect(find.text('sk-test-inline'), findsNothing);
    expect(input, findsNothing);
    expect(find.textContaining('密钥已保存'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('ai-key-clear')));
    await tester.pumpAndSettle();
    expect(find.text('清除 API Key？'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AppConfirmDialog),
        matching: find.widgetWithText(AppButton, '清除'),
      ),
    );
    await tester.pumpAndSettle();

    expect(fake.keys.containsKey('deepseek'), isFalse);
    expect(state.aiModels?.activeProvider?.hasKey, isFalse);
    expect(find.text('未配置'), findsOneWidget);
  });

  testWidgets('最近精听支持右键菜单并能取消删除', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _stateWithDemoData();
    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();
    await _openListening(tester);

    await tester.tap(
      find.text('Episode 1').first,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();

    expect(find.text('打开文件夹所在位置'), findsOneWidget);
    expect(find.text('重命名'), findsOneWidget);
    expect(find.text('删除'), findsOneWidget);

    await tester.tap(find.text('重命名'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rename-folder-dialog')), findsOneWidget);
    final renameField = tester.widget<TextField>(
      find.byKey(const ValueKey('rename-folder-field')),
    );
    expect(renameField.controller?.text, 'Episode 1');
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('rename-folder-dialog')), findsNothing);

    await tester.tap(
      find.text('Episode 1').first,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('移到回收站？'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(state.episodes, hasLength(2));
  });

  testWidgets('输入链接不会自动开始生成，分P 从链接自动填入', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _stateWithDemoData();
    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();
    await _openListening(tester);

    await tester.enterText(
      find.byKey(const ValueKey('composer-url-field')),
      'https://www.bilibili.com/video/BV1xx411c7mD?p=3',
    );
    await tester.pump();

    final pageField = tester.widget<TextField>(
      find.byKey(const ValueKey('page-number-field')),
    );
    expect(pageField.controller?.text, '3');

    await tester.enterText(
      find.byKey(const ValueKey('composer-url-field')),
      'https://www.bilibili.com/video/BV1xx411c7mD?p=7',
    );
    await tester.pump();
    expect(pageField.controller?.text, '7');

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();

    expect(state.view, AppView.home);
    expect(state.phase, TaskPhase.idle);
    expect(state.taskUrl, isNull);
    expect(find.text('开始生成'), findsOneWidget);
  });

  test('从总览打开分集后返回总览，从听力页打开返回听力页', () {
    final state = _stateWithDemoData();
    final episode = state.episodes.first;

    state.openEpisode(episode);
    expect(state.view, AppView.study);
    state.leaveStudy();
    expect(state.view, AppView.overview);

    state.openHome();
    state.openEpisode(episode);
    state.leaveStudy();
    expect(state.view, AppView.home);
  });

  testWidgets('最小窗口 1024×680 下总览吉祥物、听力生成区对齐及档案大数值均无溢出', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _stateWithDemoData();
    state.listeningProgress = ListeningProgressData(
      dailySeconds: {
        listeningDayKey(DateTime.now()): 2700,
        '2026-01-01': 72300,
      },
    );
    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            const {
              'assets/brand/study_mascot.png',
              'assets/brand/study_mascot_night.png',
              'assets/brand/study_mascot_cheer.png',
            }.contains((widget.image as AssetImage).assetName),
      ),
      findsOneWidget,
    );

    await _openListening(tester);
    final guideRect = tester.getRect(
      find
          .ancestor(
            of: find.text('生成后自动加入最近精听'),
            matching: find.byType(Container),
          )
          .first,
    );
    final composerRect = tester.getRect(find.byType(ComposerArea));
    expect(guideRect.left, closeTo(composerRect.left, 0.5));
    expect(guideRect.right, closeTo(composerRect.right, 0.5));

    await tester.tap(find.byTooltip('学习档案'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('profile-tab-stats')));
    await tester.pumpAndSettle();
    expect(find.text('1250'), findsAtLeastNWidgets(1));
    expect(find.text('今日 45 分钟'), findsAtLeastNWidgets(1));
  });

  group('Shell shortcut guards & dynamic title', () {
    test('shouldHandleShellShortcut ignores shortcuts while IME is composing', () {
      expect(
        shouldHandleShellShortcut(
          LogicalKeyboardKey.keyK,
          isEditingText: true,
          isComposing: true,
        ),
        isFalse,
      );
      expect(
        shouldHandleShellShortcut(
          LogicalKeyboardKey.digit1,
          isEditingText: false,
          isComposing: true,
        ),
        isFalse,
      );
    });

    test('shouldHandleShellShortcut skips navigation/sidebar keys while editing text', () {
      expect(
        shouldHandleShellShortcut(
          LogicalKeyboardKey.keyB,
          isEditingText: true,
          isComposing: false,
        ),
        isFalse,
      );
      expect(
        shouldHandleShellShortcut(
          LogicalKeyboardKey.digit1,
          isEditingText: true,
          isComposing: false,
        ),
        isFalse,
      );
      expect(
        shouldHandleShellShortcut(
          LogicalKeyboardKey.keyK,
          isEditingText: true,
          isComposing: false,
        ),
        isTrue,
      );
      expect(
        shouldHandleShellShortcut(
          LogicalKeyboardKey.comma,
          isEditingText: true,
          isComposing: false,
        ),
        isTrue,
      );
      expect(
        shouldHandleShellShortcut(
          LogicalKeyboardKey.digit1,
          isEditingText: false,
          isComposing: false,
        ),
        isTrue,
      );
    });

    test('formatShellWindowTitle reflects current view and episode', () {
      final state = _stateWithDemoData();
      expect(
        formatShellWindowTitle(view: AppView.overview),
        'English-learn · 总览',
      );
      expect(
        formatShellWindowTitle(view: AppView.reading),
        'English-learn · 深度阅读',
      );
      expect(
        formatShellWindowTitle(view: AppView.practice),
        'English-learn · 考研真题',
      );
      expect(
        formatShellWindowTitle(
          view: AppView.study,
          activeEpisode: state.episodes.first,
        ),
        'English-learn · ${state.episodes.first.title}',
      );
    });

    testWidgets('输入框聚焦时按 Ctrl+1 或 Ctrl+B 不会误切换页面或折叠侧栏', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final state = _stateWithDemoData();
      state.openHome();
      await tester.pumpWidget(_app(state));
      await tester.pumpAndSettle();

      final urlField = find.byKey(const ValueKey('composer-url-field'));
      await tester.tap(urlField);
      await tester.pump();

      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(state.view, AppView.home);

      final initialCollapsed = state.preferences.sidebarCollapsed;
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
      expect(state.preferences.sidebarCollapsed, initialCollapsed);
    });

    testWidgets('拖拽受支持文件悬停时展示引导遮罩并在离开时隐藏', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(FileDropService.instance.injectDragLeave);

      final state = _stateWithDemoData();
      state.openHome();
      await tester.pumpWidget(_app(state));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('file-drop-overlay')), findsNothing);

      FileDropService.instance.injectDragEnter([r'C:\ignore\archive.zip']);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('file-drop-overlay')), findsNothing);

      FileDropService.instance.injectDragEnter([r'C:\media\ep1.mp3']);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('file-drop-overlay')), findsOneWidget);
      expect(find.text('松开导入音视频'), findsOneWidget);

      FileDropService.instance.injectDragEnter([
        r'C:\media\ep1.mp3',
        r'C:\docs\paper.pdf',
      ]);
      await tester.pumpAndSettle();
      expect(find.text('松开导入音视频与阅读文档'), findsOneWidget);

      FileDropService.instance.injectDragLeave();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('file-drop-overlay')), findsNothing);
    });
  });

  group('Shell close guard reason', () {
    test('returns null when idle', () {
      expect(
        resolveShellCloseGuardReason(
          hasRunningPipelineTask: false,
          isCloudSyncBusy: false,
        ),
        isNull,
      );
    });

    test('explains running pipeline task', () {
      final reason = resolveShellCloseGuardReason(
        hasRunningPipelineTask: true,
        isCloudSyncBusy: false,
      );
      expect(reason, contains('音视频下载、转写或翻译任务'));
    });

    test('explains cloud sync, backup upload, and backup restore', () {
      expect(
        resolveShellCloseGuardReason(
          hasRunningPipelineTask: false,
          isCloudSyncBusy: true,
        ),
        contains('云端同步'),
      );
      expect(
        resolveShellCloseGuardReason(
          hasRunningPipelineTask: false,
          isCloudSyncBusy: true,
          isUploadingBackup: true,
        ),
        contains('上传全量备份'),
      );
      expect(
        resolveShellCloseGuardReason(
          hasRunningPipelineTask: false,
          isCloudSyncBusy: true,
          isRestoringBackup: true,
        ),
        contains('恢复备份'),
      );
    });
  });

  group('Startup inputs', () {
    test('loadStartupInputs runs config, preferences, and bounds concurrently', () async {
      final started = <String>[];
      final configCompleter = Completer<AppConfig>();
      final prefsCompleter = Completer<StudyPreferences>();
      final boundsCompleter = Completer<WindowBounds?>();

      final future = loadStartupInputs(
        loadConfig: () {
          started.add('config');
          return configCompleter.future;
        },
        loadPreferences: () {
          started.add('prefs');
          return prefsCompleter.future;
        },
        loadBounds: () {
          started.add('bounds');
          return boundsCompleter.future;
        },
      );

      // All three loaders must start before any of them completes.
      expect(started, containsAll(['config', 'prefs', 'bounds']));

      const config = AppConfig(
        bilisubRoot: AppConfig.defaultRoot,
        outputDir: r'D:\BiliSub\output',
        whisperModel: 'large-v3',
        chatModel: 'deepseek-chat',
      );
      const bounds = WindowBounds(
        x: 100,
        y: 80,
        width: 1280,
        height: 760,
        maximized: true,
      );
      prefsCompleter.complete(const StudyPreferences());
      boundsCompleter.complete(bounds);
      configCompleter.complete(config);

      final inputs = await future;
      expect(inputs.config.outputDir, config.outputDir);
      expect(inputs.bounds, bounds);
      expect(inputs.preferences.themeStyle, AppThemeStyle.classic);
    });

    test('loadStartupInputs falls back when preferences or bounds fail', () async {
      const config = AppConfig(
        bilisubRoot: AppConfig.defaultRoot,
        outputDir: r'D:\BiliSub\output',
        whisperModel: 'large-v3',
        chatModel: 'deepseek-chat',
      );

      final inputs = await loadStartupInputs(
        loadConfig: () async => config,
        loadPreferences: () async => throw StateError('corrupt prefs'),
        loadBounds: () async => throw StateError('corrupt bounds'),
      );

      expect(inputs.config.outputDir, config.outputDir);
      expect(inputs.preferences, const StudyPreferences());
      expect(inputs.bounds, isNull);
    });
  });
}
