import 'dart:math' as math;

import 'package:bilisub_studio/config.dart';
import 'package:english_learn_shared/daily_quotes.dart';
import 'package:bilisub_studio/practice/application/practice_controller.dart';
import 'package:bilisub_studio/practice/data/database.dart';
import 'package:bilisub_studio/practice/data/kaoyan_asset_repository.dart';
import 'package:bilisub_studio/practice/domain/clock.dart';
import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:bilisub_studio/practice/services/pdf_launcher_service.dart';
import 'package:bilisub_studio/practice/services/practice_ai_service.dart';
import 'package:bilisub_studio/reading/application/reading_controller.dart';
import 'package:bilisub_studio/reading/data/database.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/presentation/reader_colors.dart';
import 'package:bilisub_studio/screens/shell_screen.dart';
import 'package:bilisub_studio/services/check_in_store.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/hero_banner.dart';
import 'package:bilisub_studio/widgets/settings/settings_common.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

double _contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = math.max(la, lb);
  final darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}

class _MemoryCheckInStore extends CheckInStore {
  @override
  Future<Map<DateTime, Set<CheckInSource>>> loadRecords() async => {};

  @override
  Future<void> saveRecords(Map<DateTime, Set<CheckInSource>> next) async {}
}

class _EmptyAssets implements KaoyanAssetRepository {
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

class _DummyAi implements PracticeAiService {
  @override
  Future<String> activeModelName() async => 'mock';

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

class _DummyPdf implements PdfLauncherService {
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

void main() {
  test('AppColors 文字与核心控件对比度满足 WCAG 2.1 AA (>= 4.5:1)', () {
    expect(_contrastRatio(AppColors.ink, AppColors.panel), greaterThan(10.0));
    expect(
      _contrastRatio(AppColors.inkSoft, AppColors.panel),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(AppColors.muted, AppColors.panel),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(AppColors.muted, AppColors.bg),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(Colors.white, AppColors.green),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(AppColors.greenDeep, AppColors.greenSoft),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(AppColors.danger, AppColors.dangerSoft),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(Colors.white, AppColors.starActive),
      greaterThanOrEqualTo(4.5),
    );
    expect(
      _contrastRatio(AppColors.ink, AppColors.highlight),
      greaterThan(10.0),
    );
  });

  test('ReaderColors 三套主题正文、笔记块与搜索高亮对比度均满足 WCAG AA (>= 4.5:1)', () {
    for (final theme in ReadingPageTheme.values) {
      final colors = ReaderColors.fromTheme(theme);
      expect(
        _contrastRatio(colors.text, colors.background),
        greaterThanOrEqualTo(7.0),
        reason: '$theme text/background',
      );
      expect(
        _contrastRatio(colors.secondary, colors.panelTint),
        greaterThanOrEqualTo(4.5),
        reason: '$theme secondary/panelTint',
      );
      expect(
        _contrastRatio(colors.secondary, colors.noteTint),
        greaterThanOrEqualTo(4.5),
        reason: '$theme secondary/noteTint',
      );
      expect(
        _contrastRatio(colors.onSearchHighlight, colors.searchHighlight),
        greaterThanOrEqualTo(4.5),
        reason: '$theme onSearchHighlight/searchHighlight',
      );
    }
  });

  testWidgets('侧边栏支持收起与展开并在收起态保持导航可用', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const config = AppConfig(
      bilisubRoot: AppConfig.defaultRoot,
      outputDir: r'D:\BiliSub\output',
      whisperModel: 'large-v3',
      chatModel: 'deepseek-chat',
    );
    final appState = AppState(config, checkInStore: _MemoryCheckInStore())
      ..libraryLoading = false
      ..checkInsLoading = false;
    final practice = PracticeController(
      db: PracticeDatabase(NativeDatabase.memory()),
      assets: _EmptyAssets(),
      aiService: _DummyAi(),
      pdfLauncher: _DummyPdf(),
      clock: FixedPracticeClock(DateTime.utc(2026, 12, 1, 9)),
    )..init();
    addTearDown(practice.dispose);
    final readingDb = ReadingDatabase(NativeDatabase.memory());
    addTearDown(readingDb.close);
    final reading = ReadingController(db: readingDb)..init();
    addTearDown(reading.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppState>.value(value: appState),
          ChangeNotifierProvider<PracticeController>.value(value: practice),
          ChangeNotifierProvider<ReadingController>.value(value: reading),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: const ShellScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byTooltip('收起侧栏'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('sidebar-collapse-toggle')));
    await tester.pumpAndSettle();

    expect(find.byTooltip('展开侧栏'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('nav-practice')));
    await tester.pumpAndSettle();
    expect(appState.view, AppView.practice);

    await tester.tap(find.byKey(const ValueKey('sidebar-collapse-toggle')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('收起侧栏'), findsOneWidget);
  });

  testWidgets('SettingsToggleRow 暴露切换语义并响应点击切换', (tester) async {
    final handle = tester.ensureSemantics();
    try {
      var toggled = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) => SettingsToggleRow(
                label: '默认开启逐句停顿',
                hint: '每播完一句自动暂停',
                value: toggled,
                onChanged: (next) => setState(() => toggled = next),
              ),
            ),
          ),
        ),
      );

      expect(
        tester.getSemantics(find.byType(SettingsToggleRow)),
        matchesSemantics(
          hasToggledState: true,
          isToggled: false,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
        ),
      );

      await tester.tap(find.byType(SettingsToggleRow));
      await tester.pumpAndSettle();
      expect(toggled, isTrue);

      expect(
        tester.getSemantics(find.byType(SettingsToggleRow)),
        matchesSemantics(
          hasToggledState: true,
          isToggled: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
        ),
      );
    } finally {
      handle.dispose();
    }
  });

  testWidgets('HeroBanner 问候标题合并为单一标题语义节点', (tester) async {
    final handle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: SizedBox(
              width: 780,
              child: HeroBanner(
                quote: const DailyQuote(
                  english: 'Practice makes progress.',
                  chinese: '练习带来进步。',
                  author: 'Test',
                  source: 'Unit',
                ),
                episodeCount: 2,
                streak: 3,
                checkedToday: false,
                onCheckIn: () {},
                nowOverride: DateTime(2026, 12, 8, 9, 0),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 950));

      expect(find.bySemanticsLabel('早上好'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    } finally {
      handle.dispose();
    }
  });
}
