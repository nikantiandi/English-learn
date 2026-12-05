import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:bilisub_studio/vocabulary/presentation/definition_lines_view.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(width: 420, child: child),
      ),
    ),
  );
}

void main() {
  testWidgets('多词性释义拆成多行，词性各占一列', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const DefinitionLinesView(
          definition: 'adj. 鲜为⼈知的；难以理解的 vt. 掩盖，使模糊，使隐晦',
        ),
      ),
    );

    // 词性标记与释义分成独立的文本节点，而不是一整串。
    expect(find.text('adj.'), findsOneWidget);
    expect(find.text('vt.'), findsOneWidget);
    expect(find.text('鲜为⼈知的；难以理解的'), findsOneWidget);
    expect(find.text('掩盖，使模糊，使隐晦'), findsOneWidget);
    expect(
      find.text('adj. 鲜为⼈知的；难以理解的 vt. 掩盖，使模糊，使隐晦'),
      findsNothing,
    );

    // 两行之间纵向错开。
    final first = tester.getTopLeft(find.text('adj.'));
    final second = tester.getTopLeft(find.text('vt.'));
    expect(second.dy, greaterThan(first.dy));
    // 词性列对齐，释义从同一横向位置开始。
    expect(
      tester.getTopLeft(find.text('掩盖，使模糊，使隐晦')).dx,
      moreOrLessEquals(
        tester.getTopLeft(find.text('鲜为⼈知的；难以理解的')).dx,
        epsilon: 0.5,
      ),
    );
    // 词性与释义要贴紧，不能因为固定列宽留出大片空白。
    final tagRight = tester.getTopRight(find.text('adj.')).dx;
    final bodyLeft = tester.getTopLeft(find.text('鲜为⼈知的；难以理解的')).dx;
    expect(bodyLeft - tagRight, lessThanOrEqualTo(12));
  });

  testWidgets('连写的 vt. vi. 作为同一组词性', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const DefinitionLinesView(
          definition: 'vt. vi. 散发，流露 vi. 呈辐射状发散',
        ),
      ),
    );

    expect(find.text('vt. vi.'), findsOneWidget);
    expect(find.text('vi.'), findsOneWidget);
    expect(find.text('散发，流露'), findsOneWidget);
    expect(find.text('呈辐射状发散'), findsOneWidget);
  });

  testWidgets('单词性释义仍然排成两列', (tester) async {
    await tester.pumpWidget(
      _wrap(const DefinitionLinesView(definition: 'n. 能力')),
    );

    expect(find.text('n.'), findsOneWidget);
    expect(find.text('能力'), findsOneWidget);
  });

  testWidgets('没有词性标记时退化成一段普通文本', (tester) async {
    await tester.pumpWidget(
      _wrap(const DefinitionLinesView(definition: '放弃；抛弃')),
    );

    expect(find.text('放弃；抛弃'), findsOneWidget);
    expect(find.byType(Row), findsNothing);
  });

  testWidgets('inlineTags 模式把词性放进同一段文本', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const DefinitionLinesView(
          definition: 'adj. 客观的 n. ⽬标',
          inlineTags: true,
        ),
      ),
    );

    final texts = tester
        .widgetList<Text>(find.byType(Text))
        .map((widget) => widget.textSpan?.toPlainText() ?? widget.data)
        .toList();
    expect(texts, contains('adj. 客观的'));
    expect(texts, contains('n. ⽬标'));
  });
}
