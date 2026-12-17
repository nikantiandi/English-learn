import 'dart:math' as math;

import 'package:bilisub_studio/practice/application/practice_controller.dart';
import 'package:bilisub_studio/practice/domain/models.dart';
import 'package:bilisub_studio/practice/presentation/widgets/practice_answer_sheet.dart';
import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/presentation/reader_colors.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/hero_banner.dart';
import 'package:bilisub_studio/widgets/study/study_widgets.dart';
import 'package:bilisub_studio/widgets/study_word_popover.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = math.max(la, lb);
  final darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  tearDown(() => AppColors.apply(AppThemeStyle.classic));

  test('四套全局主题的按钮、危险操作、星标与阅读器弹窗均满足 WCAG AA 对比度', () {
    for (final style in AppThemeStyle.values) {
      AppColors.apply(style);

      expect(
        _contrastRatio(AppColors.green, AppColors.onAccent),
        greaterThanOrEqualTo(4.5),
        reason: '$style green/onAccent contrast',
      );
      expect(
        _contrastRatio(AppColors.accent, AppColors.onAccent),
        greaterThanOrEqualTo(4.5),
        reason: '$style accent/onAccent contrast',
      );
      expect(
        _contrastRatio(AppColors.danger, AppColors.onDanger),
        greaterThanOrEqualTo(4.5),
        reason: '$style danger/onDanger contrast',
      );
      expect(
        _contrastRatio(AppColors.starActive, AppColors.onStarActive),
        greaterThanOrEqualTo(4.5),
        reason: '$style starActive/onStarActive contrast',
      );

      final dialogTheme = readingDialogTheme(
        ReaderColors.fromTheme(ReadingPageTheme.paper),
      );
      expect(
        _contrastRatio(
          dialogTheme.colorScheme.primary,
          dialogTheme.colorScheme.onPrimary,
        ),
        greaterThanOrEqualTo(4.5),
        reason: '$style readingDialogTheme primary/onPrimary contrast',
      );
    }
  });

  test('四套全局主题与三套阅读器主题的文字、危险色及焦点环对比度均满足 WCAG AA', () {
    for (final style in AppThemeStyle.values) {
      AppColors.apply(style);

      expect(
        _contrastRatio(AppColors.ink, AppColors.panel),
        greaterThanOrEqualTo(7.0),
        reason: '$style ink/panel contrast',
      );
      expect(
        _contrastRatio(AppColors.inkSoft, AppColors.panel),
        greaterThanOrEqualTo(4.5),
        reason: '$style inkSoft/panel contrast',
      );
      expect(
        _contrastRatio(AppColors.danger, AppColors.panel),
        greaterThanOrEqualTo(4.5),
        reason: '$style danger/panel contrast',
      );
      expect(
        _contrastRatio(AppColors.onDanger, AppColors.danger),
        greaterThanOrEqualTo(4.5),
        reason: '$style onDanger/danger contrast',
      );

      expect(
        _contrastRatio(AppColors.focusRing, AppColors.panel),
        greaterThanOrEqualTo(3.0),
        reason: '$style focusRing/panel contrast',
      );
      expect(
        _contrastRatio(AppColors.focusRing, AppColors.bg),
        greaterThanOrEqualTo(3.0),
        reason: '$style focusRing/bg contrast',
      );
      expect(
        _contrastRatio(AppColors.focusRing, AppColors.panelTint),
        greaterThanOrEqualTo(3.0),
        reason: '$style focusRing/panelTint contrast',
      );

      for (final readingTheme in ReadingPageTheme.values) {
        final readerColors = ReaderColors.fromTheme(readingTheme);
        expect(
          _contrastRatio(readerColors.focusRing, readerColors.panel),
          greaterThanOrEqualTo(3.0),
          reason: '$style + $readingTheme ReaderColors.focusRing/panel',
        );
        expect(
          _contrastRatio(readerColors.focusRing, readerColors.background),
          greaterThanOrEqualTo(3.0),
          reason: '$style + $readingTheme ReaderColors.focusRing/background',
        );
      }
    }
  });

  test('暗色模式下 SkyPalette 具备值相等性，避免静态天空每帧重绘', () {
    AppColors.apply(AppThemeStyle.graphiteDark);
    final a = skyPaletteOf(DayPhase.evening, dark: true);
    final b = skyPaletteOf(DayPhase.evening, dark: true);
    expect(a, equals(b));
    expect(a.hashCode, equals(b.hashCode));
  });

  testWidgets('暗色模式下考研答题卡未作答题号使用深色面板底而非纯白，且文字高对比度', (
    tester,
  ) async {
    for (final style in const [
      AppThemeStyle.graphiteDark,
      AppThemeStyle.warmCharcoal,
    ]) {
      AppColors.apply(style);
      const unit = PracticeUnit(
        unitId: 'reading_1',
        sectionKind: SectionKind.reading,
        title: 'Text 1',
        directions: '',
        paragraphs: ['Sample paragraph'],
        questions: [
          ObjectiveQuestion(
            number: 21,
            stem: 'Question 21',
            options: [
              OptionItem(label: 'A', text: 'Opt A'),
              OptionItem(label: 'B', text: 'Opt B'),
            ],
            correctOption: 'A',
            points: 2.0,
          ),
        ],
      );
      const summary = ExamPaperSummary(
        paperId: 'english1_2025',
        examType: ExamType.english1,
        year: 2025,
        title: '2025 英语一',
        paperAssetPath: 'assets/practice/kaoyan/papers/english1_2025.json',
        sourcePdfRelPath: '2025.pdf',
        hasAnalysisPdf: false,
        sourceQuality: 'digital',
        qualityNote: '',
        objectiveCount: 1,
        objectiveMaxScore: 2.0,
        subjectiveMaxScore: 0.0,
        units: [],
      );
      const paper = ExamPaper(
        schemaVersion: 1,
        paperId: 'english1_2025',
        examType: ExamType.english1,
        year: 2025,
        title: '2025 英语一',
        sourceQuality: 'digital',
        units: [unit],
      );
      final session = ActivePracticeSession(
        attempt: PracticeAttempt(
          id: 1,
          mode: AttemptMode.singleUnit,
          paperId: 'english1_2025',
          unitId: 'reading_1',
          status: AttemptStatus.inProgress,
          timerMode: TimerMode.stopwatch,
          elapsedSeconds: 0,
          objectiveMaxScore: 2.0,
          subjectiveMaxScore: 0.0,
          totalObjectiveCount: 1,
          correctObjectiveCount: 0,
          startedAtUtc: DateTime.utc(2026, 12, 10),
          updatedAtUtc: DateTime.utc(2026, 12, 10),
        ),
        slices: const [
          SessionUnitSlice(summary: summary, paper: paper, unit: unit),
        ],
        answers: const {},
        elapsedSeconds: 0,
        lookupEnabled: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(style),
          theme: buildAppTheme(style),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                key: ValueKey('open-sheet-${style.name}'),
                onPressed: () => showPracticeAnswerSheet(
                  context: context,
                  session: session,
                  onSelectQuestion: (_) {},
                ),
                child: const Text('打开答题卡'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(ValueKey('open-sheet-${style.name}')));
      await tester.pumpAndSettle();

      final cellText = tester.widget<Text>(find.text('21'));
      final cellMaterial = tester.widget<Material>(
        find
            .ancestor(of: find.text('21'), matching: find.byType(Material))
            .first,
      );
      expect(cellMaterial.color, equals(AppColors.panel));
      expect(cellMaterial.color, isNot(equals(Colors.white)));
      expect(
        _contrastRatio(cellMaterial.color!, cellText.style!.color!),
        greaterThanOrEqualTo(4.5),
      );
    }
  });

  testWidgets('暗色模式下精听难句收藏激活按钮图标与底色保持高对比度', (tester) async {
    AppColors.apply(AppThemeStyle.graphiteDark);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(AppThemeStyle.graphiteDark),
        home: Scaffold(
          body: StudyLineAction(
            icon: Icons.star_rounded,
            active: true,
            activeColor: AppColors.starActive,
            activeForeground: AppColors.onStarActive,
            tooltip: '取消难句收藏 (S)',
            onTap: () {},
          ),
        ),
      ),
    );

    final icon = tester.widget<Icon>(find.byIcon(Icons.star_rounded));
    expect(icon.color, equals(AppColors.onStarActive));
    expect(
      _contrastRatio(AppColors.starActive, icon.color!),
      greaterThanOrEqualTo(4.5),
    );
  });

  testWidgets('实时切换全局主题后 InteractiveSentenceText 会立即刷新生词下划线与代码底色', (
    tester,
  ) async {
    final styleNotifier = ValueNotifier<AppThemeStyle>(AppThemeStyle.classic);
    addTearDown(styleNotifier.dispose);

    await tester.pumpWidget(
      ValueListenableBuilder<AppThemeStyle>(
        valueListenable: styleNotifier,
        builder: (context, style, _) {
          return MaterialApp(
            theme: buildAppTheme(style),
            home: Scaffold(
              body: InteractiveSentenceText(
                text: 'Keep `resilient` mindset',
                style: TextStyle(fontSize: 15, color: AppColors.ink),
                enabled: true,
                inlineMarkdown: true,
                savedLemmas: const {'mindset'},
              ),
            ),
          );
        },
      ),
    );

    TextSpan findSpan(String target) {
      final text = tester.widget<Text>(find.byType(Text).first);
      final root = text.textSpan! as TextSpan;
      return root.children!
          .whereType<TextSpan>()
          .firstWhere((span) => span.text == target);
    }

    expect(
      findSpan('mindset').style?.decorationColor,
      equals(AppPalette.classic.green),
    );
    expect(
      findSpan('resilient').style?.backgroundColor,
      equals(AppPalette.classic.panelTint),
    );

    styleNotifier.value = AppThemeStyle.graphiteDark;
    await tester.pumpAndSettle();

    expect(
      findSpan('mindset').style?.decorationColor,
      equals(AppPalette.graphiteDark.greenDeep),
    );
    expect(
      findSpan('resilient').style?.backgroundColor,
      equals(AppPalette.graphiteDark.panelTint),
    );
  });
}
