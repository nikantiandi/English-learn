import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/presentation/reader_colors.dart';
import 'package:bilisub_studio/reading/presentation/reading_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('划词工具栏提供翻译、高亮颜色与收藏操作', (tester) async {
    var translateCalls = 0;
    String? highlight;
    var saveCalls = 0;
    final colors = ReaderColors.fromTheme(ReadingPageTheme.paper);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: ReadingSelectionToolbar(
              colors: colors,
              onExplain: () {},
              onTranslate: () => translateCalls++,
              onAnalyze: () {},
              onSpeak: () {},
              onHighlight: (value) => highlight = value,
              onSave: () => saveCalls++,
              onClose: () {},
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('reading-selection-translate')));
    expect(translateCalls, 1);
    await tester.tap(find.byKey(const ValueKey('reading-selection-highlight')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('浅蓝'));
    await tester.pumpAndSettle();
    expect(highlight, '#D6E4F2');
    final save = find.byKey(const ValueKey('reading-selection-save'));
    await tester.ensureVisible(save);
    await tester.tap(save);
    expect(saveCalls, 1);
  });

  testWidgets('选区结果卡片支持流式增量展示与完成后重新生成', (tester) async {
    var refreshCalls = 0;
    final colors = ReaderColors.fromTheme(ReadingPageTheme.paper);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: ReaderSelectionResultCard(
              title: '选区翻译',
              text: '流式译文片段…',
              loading: true,
              colors: colors,
              onRefresh: () => refreshCalls++,
              onClose: () {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('流式译文片段…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      find.byKey(const ValueKey('reading-selection-result-refresh')),
      findsNothing,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: ReaderSelectionResultCard(
              title: '选区翻译',
              text: '完整译文',
              loading: false,
              colors: colors,
              onRefresh: () => refreshCalls++,
              onClose: () {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('完整译文'), findsOneWidget);
    final refreshBtn = find.byKey(
      const ValueKey('reading-selection-result-refresh'),
    );
    expect(refreshBtn, findsOneWidget);
    await tester.tap(refreshBtn);
    expect(refreshCalls, 1);
  });
}
