import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/presentation/reader_colors.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/definition_lines_view.dart';
import 'package:bilisub_studio/widgets/hero_illustration.dart';
import 'package:bilisub_studio/widgets/settings/settings_common.dart';
import 'package:bilisub_studio/widgets/study_word_popover.dart';
import 'package:bilisub_studio/widgets/ui_primitives.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  tearDown(() => AppColors.apply(AppThemeStyle.classic));

  testWidgets(
    'AppPalette ThemeExtension propagates across all 4 themes without full-tree repaint host',
    (tester) async {
      final styleNotifier = ValueNotifier<AppThemeStyle>(AppThemeStyle.classic);
      addTearDown(styleNotifier.dispose);

      await tester.pumpWidget(
        ValueListenableBuilder<AppThemeStyle>(
          valueListenable: styleNotifier,
          builder: (context, style, _) {
            return MaterialApp(
              theme: buildAppTheme(style),
              themeAnimationDuration: Duration.zero,
              home: Scaffold(
                body: ListView(
                  children: [
                    const HeroIllustration(),
                    const DefinitionLinesView(definition: 'n. 示例；样板'),
                    const InteractiveSentenceText(
                      text: 'Keep learning every day.',
                      style: TextStyle(fontSize: 15),
                      enabled: true,
                      savedLemmas: {'learning'},
                    ),
                    const AppKeyCap('Ctrl+K'),
                    SettingsToggleRow(
                      label: '示例开关',
                      hint: '副标题提示',
                      value: true,
                      onChanged: (_) {},
                    ),
                    Builder(
                      builder: (ctx) {
                        final reader = ReaderColors.fromTheme(
                          ReadingPageTheme.paper,
                          ctx.palette,
                        );
                        return ColoredBox(
                          key: const ValueKey('reader-paper-swatch'),
                          color: reader.background,
                          child: Text(
                            'reader',
                            style: AppTypography.sectionTitleFor(ctx.palette),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      );

      for (final style in AppThemeStyle.values) {
        styleNotifier.value = style;
        await tester.pump();

        final expected = style.palette;

        final keyCapContainer = tester.widget<Container>(
          find.descendant(
            of: find.byType(AppKeyCap),
            matching: find.byType(Container),
          ).first,
        );
        final keyCapDecoration = keyCapContainer.decoration! as BoxDecoration;
        expect(keyCapDecoration.color, expected.panelTint);

        final hintText = tester.widget<Text>(find.text('副标题提示'));
        expect(hintText.style?.color, expected.muted);

        final defText = tester.widget<Text>(find.text('示例；样板'));
        expect(defText.style?.color, expected.ink);

        final readerSwatch = tester.widget<ColoredBox>(
          find.byKey(const ValueKey('reader-paper-swatch')),
        );
        expect(readerSwatch.color, expected.bg);

        final readerTitle = tester.widget<Text>(find.text('reader'));
        expect(readerTitle.style?.color, expected.ink);
      }
    },
  );
}
