import 'package:bilisub_studio/services/word_lookup_service.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/study_word_popover.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('阅读模式查词浮层只展示积累本收藏状态', (tester) async {
    Widget buildPopover({required bool saved}) {
      return MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Center(
            child: StudyWordPopover(
              query: 'reader',
              loading: false,
              result: const WordLookupResult(
                query: 'reader',
                lemma: 'reader',
                definition: 'n. 读者',
                source: WordLookupSource.localWordbook,
              ),
              error: null,
              saved: saved,
              saving: false,
              readingMode: true,
              onSpeak: () {},
              onSave: () {},
              onClose: () {},
              onPointerEnter: () {},
              onPointerExit: () {},
            ),
          ),
        ),
      );
    }

    await tester.pumpWidget(buildPopover(saved: false));
    await tester.pumpAndSettle();
    expect(find.text('离线词典'), findsOneWidget);
    expect(find.text('+ 收藏到积累本'), findsOneWidget);
    expect(find.textContaining('本地词库'), findsNothing);
    expect(find.text('✓ 已在词库'), findsNothing);

    await tester.pumpWidget(buildPopover(saved: true));
    await tester.pumpAndSettle();
    expect(find.text('✓ 已收藏'), findsOneWidget);
    expect(find.text('+ 收藏到积累本'), findsNothing);
    expect(find.text('✓ 已在词库'), findsNothing);
  });

  testWidgets('阅读模式可生成并保存本句语境义', (tester) async {
    var explainCalls = 0;
    var saveCalls = 0;
    Widget buildPopover({String? contextMeaning}) {
      return MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Center(
            child: StudyWordPopover(
              query: 'reader',
              loading: false,
              result: const WordLookupResult(
                query: 'reader',
                lemma: 'reader',
                definition: 'n. 读者',
                source: WordLookupSource.localWordbook,
              ),
              error: null,
              saved: false,
              saving: false,
              readingMode: true,
              contextMeaning: contextMeaning,
              onExplainContext: () => explainCalls++,
              onSaveContextMeaning: () => saveCalls++,
              onSpeak: () {},
              onSave: () {},
              onClose: () {},
              onPointerEnter: () {},
              onPointerExit: () {},
            ),
          ),
        ),
      );
    }

    await tester.pumpWidget(buildPopover());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('study-word-explain-context')));
    expect(explainCalls, 1);

    await tester.pumpWidget(buildPopover(contextMeaning: '打开书的人'));
    await tester.pumpAndSettle();
    expect(find.text('打开书的人'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('study-word-save-context')));
    expect(saveCalls, 1);
  });
}
