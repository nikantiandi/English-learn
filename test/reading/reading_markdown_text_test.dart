import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/presentation/reader_colors.dart';
import 'package:bilisub_studio/reading/presentation/reading_markdown_text.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/study_word_popover.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Markdown 块与行内样式保留可点击文本', (tester) async {
    final colors = ReaderColors.fromTheme(ReadingPageTheme.paper);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReadingMarkdownText(
            text:
                '# Heading\n\n> Quoted **bold** text\n\n'
                '- First *italic* item\n'
                '1. Second `code` item',
            style: TextStyle(fontSize: 17, color: AppColors.ink),
            lookupEnabled: true,
            colors: colors,
          ),
        ),
      ),
    );

    expect(find.text('Heading'), findsOneWidget);
    expect(find.text('First italic item'), findsOneWidget);
    expect(find.text('Second code item'), findsOneWidget);
    expect(find.byType(InteractiveSentenceText), findsNWidgets(4));

    final richTexts = tester.widgetList<Text>(
      find.descendant(
        of: find.byType(InteractiveSentenceText),
        matching: find.byType(Text),
      ),
    );
    final plainText = richTexts
        .map((text) => text.textSpan?.toPlainText() ?? '')
        .join();
    expect(plainText, contains('Quoted bold text'));
    expect(plainText, isNot(contains('**')));
    expect(plainText, isNot(contains('`')));
  });

  testWidgets('已收藏词显示虚线', (tester) async {
    final colors = ReaderColors.fromTheme(ReadingPageTheme.paper);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReadingMarkdownText(
            text: 'A reader opened the book.',
            style: TextStyle(fontSize: 17, color: AppColors.ink),
            lookupEnabled: true,
            colors: colors,
            savedLemmas: const {'reader'},
          ),
        ),
      ),
    );

    List<TextSpan> flatten(InlineSpan span) {
      if (span is TextSpan) {
        return [
          span,
          for (final child in span.children ?? const <InlineSpan>[])
            ...flatten(child),
        ];
      }
      return const [];
    }

    final text = tester.widget<Text>(
      find.descendant(
        of: find.byType(InteractiveSentenceText),
        matching: find.byType(Text),
      ),
    );
    final spans = flatten(text.textSpan!);
    final reader = spans.firstWhere((span) => span.text == 'reader');
    expect(reader.style?.decoration, TextDecoration.underline);
    expect(reader.style?.decorationStyle, TextDecorationStyle.dotted);
  });
}
