import 'package:bilisub_studio/services/offline_dictionary_service.dart';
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
    final saveButton = find.byKey(const ValueKey('study-word-save-context'));
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    expect(saveCalls, 1);
  });

  testWidgets('阅读模式结构化展示 JSON 语境义并支持展开详解与旧文本清理', (tester) async {
    var saveCalls = 0;
    Widget buildPopover({required String contextMeaning}) {
      return MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Center(
            child: StudyWordPopover(
              query: 'dials',
              loading: false,
              result: const WordLookupResult(
                query: 'dials',
                lemma: 'dial',
                definition: 'n. 表盘',
                source: WordLookupSource.localWordbook,
              ),
              error: null,
              saved: false,
              saving: false,
              readingMode: true,
              contextMeaning: contextMeaning,
              onExplainContext: () {},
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

    await tester.pumpWidget(
      buildPopover(
        contextMeaning:
            '{"items":[{"term":"dials","meaning":"拨盘 / 转轮","note":"此处指带 0–6 数字的圆形轮。","detail":"源自拉丁语 dies（日），早年指日晷。"}]}',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('dials'), findsOneWidget);
    expect(find.text('拨盘 / 转轮'), findsOneWidget);
    expect(find.text('此处指带 0–6 数字的圆形轮。'), findsOneWidget);
    expect(find.text('详细解析 ▾'), findsOneWidget);
    expect(find.text('源自拉丁语 dies（日），早年指日晷。'), findsNothing);

    await tester.tap(find.text('详细解析 ▾'));
    await tester.pumpAndSettle();
    expect(find.text('源自拉丁语 dies（日），早年指日晷。'), findsOneWidget);

    final saveButton = find.byKey(const ValueKey('study-word-save-context'));
    await tester.ensureVisible(saveButton);
    await tester.pumpAndSettle();
    await tester.tap(saveButton);
    expect(saveCalls, 1);

    await tester.pumpWidget(buildPopover(contextMeaning: '**dials**：*拨盘*'));
    await tester.pumpAndSettle();
    expect(find.text('dials：拨盘'), findsOneWidget);
    expect(find.textContaining('*'), findsNothing);
  });

  testWidgets('阅读模式查词浮层流式展示语境义且生成完成前不暴露半截 JSON 与保存按钮', (tester) async {
    Widget buildPopover({
      required String? contextMeaning,
      required bool loading,
    }) {
      return MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Center(
            child: StudyWordPopover(
              query: 'dials',
              loading: false,
              result: const WordLookupResult(
                query: 'dials',
                lemma: 'dial',
                definition: 'n. 表盘',
                source: WordLookupSource.localWordbook,
              ),
              error: null,
              saved: false,
              saving: false,
              readingMode: true,
              contextMeaning: contextMeaning,
              contextMeaningLoading: loading,
              onExplainContext: () {},
              onSaveContextMeaning: () {},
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

    // 半截 JSON 尚未吐出有效释义：不显示语境义框
    await tester.pumpWidget(
      buildPopover(contextMeaning: '{"items":[{"term":"di', loading: true),
    );
    await tester.pump();
    expect(find.text('本句语境义'), findsNothing);
    expect(find.textContaining('{"items"'), findsNothing);

    // 吐出有效释义与部分说明：立即结构化展示，同时隐藏保存按钮
    await tester.pumpWidget(
      buildPopover(
        contextMeaning:
            '{"items":[{"term":"dials","meaning":"拨盘","note":"指带数字的转',
        loading: true,
      ),
    );
    await tester.pump();
    expect(find.text('本句语境义'), findsOneWidget);
    expect(find.text('dials'), findsOneWidget);
    expect(find.text('拨盘'), findsOneWidget);
    expect(find.text('指带数字的转'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('study-word-save-context')),
      findsNothing,
    );
  });

  testWidgets('离线内置词典来源在阅读与精听模式下均展示离线词典标签且允许收藏', (tester) async {
    Widget buildPopover({required bool readingMode}) {
      return MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Center(
            child: StudyWordPopover(
              query: 'opens',
              loading: false,
              result: const WordLookupResult(
                query: 'opens',
                lemma: 'open',
                definition: 'v. 打开',
                source: WordLookupSource.offlineDictionary,
              ),
              error: null,
              saved: false,
              saving: false,
              readingMode: readingMode,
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

    await tester.pumpWidget(buildPopover(readingMode: true));
    await tester.pumpAndSettle();
    expect(find.text('离线词典'), findsOneWidget);
    expect(find.text('+ 收藏到积累本'), findsOneWidget);

    await tester.pumpWidget(buildPopover(readingMode: false));
    await tester.pumpAndSettle();
    expect(find.text('离线词典'), findsOneWidget);
    expect(find.text('积累本'), findsNothing);
    expect(find.text('+ 收藏到积累本'), findsOneWidget);
  });

  testWidgets('展示考试标签、柯林斯星级、牛津3000、词形、双语例句及可折叠英英释义', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Center(
            child: StudyWordPopover(
              query: 'guarantee',
              loading: false,
              result: const WordLookupResult(
                query: 'guarantee',
                lemma: 'guarantee',
                definition: 'n. 担保，保证书\nvt. 保证，担保',
                source: WordLookupSource.offlineDictionary,
                pronunciation: '/ˌɡærənˈtiː/',
                examTags: ['高考', '四级', '六级', '考研'],
                collinsStars: 4,
                isOxford3000: true,
                wordForms: ['复数 guarantees', '过去式/分词 guaranteed'],
                example: "I can't guarantee that that's going to happen.",
                exampleTranslation: '我不能确保这一切会发生。',
                englishDefinition:
                    'n. a written assurance that a product will meet specifications',
              ),
              error: null,
              saved: false,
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
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('高考 · 四级 · 六级 · 考研'), findsOneWidget);
    expect(find.text('柯林斯 ★4'), findsOneWidget);
    expect(find.text('牛津3000'), findsOneWidget);
    expect(find.textContaining('词形'), findsOneWidget);
    expect(find.textContaining('复数 guarantees'), findsOneWidget);
    expect(
      find.text("I can't guarantee that that's going to happen."),
      findsOneWidget,
    );
    expect(find.text('我不能确保这一切会发生。'), findsOneWidget);
    expect(find.text('英英释义 ▾'), findsOneWidget);
    expect(
      find.textContaining('a written assurance that a product will meet'),
      findsNothing,
    );

    final toggle = find.byKey(const ValueKey('study-word-toggle-en-def'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(find.text('收起英英释义 ▴'), findsOneWidget);
    expect(
      find.textContaining('a written assurance that a product will meet'),
      findsOneWidget,
    );

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('英英释义 ▾'), findsOneWidget);
  });

  testWidgets('注释上方整个头部区域可拖动，且不影响按钮点击与下方释义区', (tester) async {
    var totalDelta = Offset.zero;
    var speakCalls = 0;
    var closeCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Center(
            child: StudyWordPopover(
              query: 'campaign',
              loading: false,
              result: const WordLookupResult(
                query: 'campaign',
                lemma: 'campaign',
                definition: 'n. 战役，运动，竞选运动',
                pronunciation: "/kæm'pein/",
                source: WordLookupSource.offlineDictionary,
              ),
              error: null,
              saved: false,
              saving: false,
              readingMode: true,
              onDragUpdate: (details) => totalDelta += details.delta,
              onSpeak: () => speakCalls++,
              onSave: () {},
              onClose: () => closeCalls++,
              onPointerEnter: () {},
              onPointerExit: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('study-word-drag-handle')), findsOneWidget);

    await tester.drag(find.text('campaign'), const Offset(30, 15));
    await tester.pump();
    expect(totalDelta.dx, greaterThan(0));
    expect(totalDelta.dy, greaterThan(0));

    totalDelta = Offset.zero;
    await tester.drag(find.text('离线词典'), const Offset(20, 10));
    await tester.pump();
    expect(totalDelta.dx, greaterThan(0));
    expect(totalDelta.dy, greaterThan(0));

    totalDelta = Offset.zero;
    await tester.drag(find.textContaining('战役'), const Offset(25, 20));
    await tester.pump();
    expect(totalDelta, Offset.zero);

    await tester.tap(find.byKey(const ValueKey('study-word-speak')));
    await tester.tap(find.byKey(const ValueKey('study-word-close')));
    expect(speakCalls, 1);
    expect(closeCalls, 1);
  });

  testWidgets('未提供 onDragUpdate 时不挂载拖拽手势区域', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Center(
            child: StudyWordPopover(
              query: 'campaign',
              loading: false,
              result: const WordLookupResult(
                query: 'campaign',
                lemma: 'campaign',
                definition: 'n. 战役',
                source: WordLookupSource.offlineDictionary,
              ),
              error: null,
              saved: false,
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
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('study-word-drag-handle')), findsNothing);
  });

  testWidgets('展示英美双音标与按义项分组的多例句折叠区', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Center(
            child: StudyWordPopover(
              query: 'bank',
              loading: false,
              result: const WordLookupResult(
                query: 'bank',
                lemma: 'bank',
                definition: 'n. 银行；河岸\nv. 依赖',
                pronunciation: '/ˈʃedjuːl/',
                pronunciationUk: '/ˈʃedjuːl/',
                pronunciationUs: '/ˈskedʒuːl/',
                source: WordLookupSource.offlineDictionary,
                examples: [
                  DictionaryExample(
                    pos: 'n.',
                    sense: '银行',
                    en: 'She deposited part of her salary in the bank.',
                    zh: '她把一部分薪水存进了银行。',
                    source: 'curated',
                  ),
                  DictionaryExample(
                    pos: 'n.',
                    sense: '河岸',
                    en: 'We sat on the grassy bank watching the boats go by.',
                    zh: '我们坐在长满草的河岸上看着船只驶过。',
                    source: 'curated',
                  ),
                ],
              ),
              error: null,
              saved: false,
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
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('英'), findsOneWidget);
    expect(find.text('/ˈʃedjuːl/'), findsOneWidget);
    expect(find.text('美'), findsOneWidget);
    expect(find.text('/ˈskedʒuːl/'), findsOneWidget);
    expect(find.text('n. 银行'), findsOneWidget);
    expect(
      find.text('She deposited part of her salary in the bank.'),
      findsOneWidget,
    );
    expect(find.text('更多例句 (1) ▾'), findsOneWidget);
    expect(find.text('n. 河岸'), findsNothing);

    final toggle = find.byKey(const ValueKey('study-word-toggle-more-examples'));
    await tester.ensureVisible(toggle);
    await tester.tap(toggle);
    await tester.pumpAndSettle();

    expect(find.text('收起例句 ▴'), findsOneWidget);
    expect(find.text('n. 河岸'), findsOneWidget);
    expect(
      find.text('We sat on the grassy bank watching the boats go by.'),
      findsOneWidget,
    );

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text('更多例句 (1) ▾'), findsOneWidget);
    expect(find.text('n. 河岸'), findsNothing);
  });
}
