import 'package:bilisub_studio/reading/domain/models.dart';
import 'package:bilisub_studio/reading/presentation/reader_colors.dart';
import 'package:bilisub_studio/reading/presentation/reading_screen.dart';
import 'package:bilisub_studio/reading/presentation/widgets/reader_overlay_coordinator.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('划词工具栏提供翻译与收藏操作', (tester) async {
    var translateCalls = 0;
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
              onSave: () => saveCalls++,
              onClose: () {},
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('reading-selection-translate')));
    expect(translateCalls, 1);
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

  testWidgets('选区结果卡片标题栏支持拖动且不影响关闭按钮', (tester) async {
    var totalDelta = Offset.zero;
    var closed = false;
    final colors = ReaderColors.fromTheme(ReadingPageTheme.paper);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: ReaderSelectionResultCard(
              title: '长难句分析',
              text: '分析内容',
              loading: false,
              colors: colors,
              onDragUpdate: (details) => totalDelta += details.delta,
              onClose: () => closed = true,
            ),
          ),
        ),
      ),
    );

    expect(find.byIcon(Icons.drag_indicator), findsOneWidget);
    final handle = find.byKey(
      const ValueKey('reading-selection-result-drag-handle'),
    );
    await tester.drag(handle, const Offset(80, 50));
    expect(totalDelta.dx, greaterThan(40));
    expect(totalDelta.dy, greaterThan(20));

    await tester.tap(find.byTooltip('关闭'));
    expect(closed, isTrue);
  });

  group('ReaderOverlayCoordinator.positionAvoidingRect', () {
    test('原句位于上半屏且下方空间充足时放在下方且不遮挡', () {
      const viewport = Size(1440, 900);
      const card = Size(360, 300);
      const sentence = Rect.fromLTRB(460, 270, 1240, 400);

      final pos = ReaderOverlayCoordinator.positionAvoidingRect(
        avoidRect: sentence,
        viewportSize: viewport,
        cardSize: card,
      );
      final cardRect = pos & card;

      expect(cardRect.overlaps(sentence), isFalse);
      expect(cardRect.top, closeTo(sentence.bottom + 12, 0.01));
      expect(cardRect.bottom, lessThanOrEqualTo(viewport.height - 8));
    });

    test('原句位于下半屏时自动放到上方且不遮挡', () {
      const viewport = Size(1440, 900);
      const card = Size(360, 300);
      const sentence = Rect.fromLTRB(460, 620, 1240, 760);

      final pos = ReaderOverlayCoordinator.positionAvoidingRect(
        avoidRect: sentence,
        viewportSize: viewport,
        cardSize: card,
      );
      final cardRect = pos & card;

      expect(cardRect.overlaps(sentence), isFalse);
      expect(cardRect.bottom, closeTo(sentence.top - 12, 0.01));
      expect(cardRect.top, greaterThanOrEqualTo(8));
    });

    test('上下均放不下时优先放到右侧', () {
      const viewport = Size(1200, 620);
      const card = Size(360, 300);
      const sentence = Rect.fromLTRB(200, 180, 760, 460);

      final pos = ReaderOverlayCoordinator.positionAvoidingRect(
        avoidRect: sentence,
        viewportSize: viewport,
        cardSize: card,
      );
      final cardRect = pos & card;

      expect(cardRect.overlaps(sentence), isFalse);
      expect(cardRect.left, closeTo(sentence.right + 12, 0.01));
    });

    test('右侧也放不下时放到左侧', () {
      const viewport = Size(1200, 620);
      const card = Size(360, 300);
      const sentence = Rect.fromLTRB(500, 180, 1100, 460);

      final pos = ReaderOverlayCoordinator.positionAvoidingRect(
        avoidRect: sentence,
        viewportSize: viewport,
        cardSize: card,
      );
      final cardRect = pos & card;

      expect(cardRect.overlaps(sentence), isFalse);
      expect(cardRect.right, closeTo(sentence.left - 12, 0.01));
    });

    test('极小视口所有方向都放不下时保持在视口内且重叠最小', () {
      const viewport = Size(400, 500);
      const card = Size(360, 300);
      const sentence = Rect.fromLTRB(20, 120, 380, 320);

      final pos = ReaderOverlayCoordinator.positionAvoidingRect(
        avoidRect: sentence,
        viewportSize: viewport,
        cardSize: card,
      );
      final cardRect = pos & card;

      expect(cardRect.left, greaterThanOrEqualTo(8));
      expect(cardRect.top, greaterThanOrEqualTo(8));
      expect(cardRect.right, lessThanOrEqualTo(viewport.width - 8));
      expect(cardRect.bottom, lessThanOrEqualTo(viewport.height - 8));
      // 放在底部 (top=192) 时重叠面积小于放到顶部 (top=8, 与 120..308 重叠 188px)
      expect(pos.dy, closeTo(viewport.height - 8 - card.height, 0.01));
    });
  });
}
