import 'package:bilisub_studio/widgets/lazy_page_stack.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('隐藏页保留状态但暂停动画并失去焦点，临时页离开即释放', (tester) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    const cached = ValueKey('cached');
    const transient = ValueKey('transient');
    Future<void> show(int index) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: LazyPageStack(
          index: index,
          transientIndex: 1,
          children: [
            Focus(
              focusNode: focus,
              child: const SizedBox(key: cached),
            ),
            const SizedBox(key: transient),
          ],
        ),
      ),
    );

    await show(0);
    final element = tester.element(find.byKey(cached));
    focus.requestFocus();
    await tester.pump();
    expect(focus.hasFocus, isTrue);
    await show(1);
    await tester.pump();
    expect(element.mounted, isTrue);
    expect(TickerMode.valuesOf(element).enabled, isFalse);
    expect(focus.hasFocus, isFalse);
    expect(focus.canRequestFocus, isFalse);
    final detail = tester.element(find.byKey(transient));
    await show(0);
    expect(detail.mounted, isFalse);
    expect(tester.element(find.byKey(cached)), same(element));
    expect(TickerMode.valuesOf(element).enabled, isTrue);
  });
}
