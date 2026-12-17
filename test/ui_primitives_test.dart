import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/ui_primitives.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrapApp(Widget child, {AppThemeStyle style = AppThemeStyle.classic}) {
  return MaterialApp(
    theme: buildAppTheme(style),
    home: Scaffold(body: Center(child: child)),
  );
}

void main() {
  tearDown(() => AppColors.apply(AppThemeStyle.classic));

  group('AppButton', () {
    testWidgets('三种尺寸预设分别满足最小高度要求', (tester) async {
      await tester.pumpWidget(
        _wrapApp(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppButton(
                key: const ValueKey('btn-compact'),
                label: 'Compact',
                size: AppButtonSize.compact,
                onPressed: () {},
              ),
              AppButton(
                key: const ValueKey('btn-regular'),
                label: 'Regular',
                size: AppButtonSize.regular,
                onPressed: () {},
              ),
              AppButton(
                key: const ValueKey('btn-large'),
                label: 'Large',
                size: AppButtonSize.large,
                onPressed: () {},
              ),
            ],
          ),
        ),
      );

      expect(
        tester.getSize(find.byKey(const ValueKey('btn-compact'))).height,
        greaterThanOrEqualTo(34.0),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('btn-regular'))).height,
        greaterThanOrEqualTo(36.0),
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('btn-large'))).height,
        greaterThanOrEqualTo(40.0),
      );
    });

    testWidgets('loading 为 true 时渲染进度指示器并屏蔽点击防重入', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _wrapApp(
          AppButton(
            label: '提交',
            loading: true,
            onPressed: () => taps++,
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(AppButton));
      await tester.pump();
      expect(taps, 0);
    });

    testWidgets('danger 变体在启用与禁用状态下均正常渲染且禁用态不触发回调', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _wrapApp(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppButton(
                key: const ValueKey('danger-enabled'),
                label: '删除',
                variant: AppButtonVariant.danger,
                onPressed: () => taps++,
              ),
              const AppButton(
                key: ValueKey('danger-disabled'),
                label: '不可删除',
                variant: AppButtonVariant.danger,
                onPressed: null,
              ),
            ],
          ),
        ),
      );

      expect(find.text('删除'), findsOneWidget);
      expect(find.text('不可删除'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('danger-enabled')));
      await tester.pump();
      expect(taps, 1);

      await tester.tap(find.byKey(const ValueKey('danger-disabled')));
      await tester.pump();
      expect(taps, 1);

      final disabledText = tester.widget<Text>(find.text('不可删除'));
      expect(
        disabledText.style?.color,
        equals(AppColors.danger.withValues(alpha: 0.48)),
      );
    });

    testWidgets('配置 tooltip 时包裹 Tooltip 并可在悬停/语义中识别', (tester) async {
      await tester.pumpWidget(
        _wrapApp(
          AppButton(
            label: '导出',
            tooltip: '导出当前列表',
            onPressed: () {},
          ),
        ),
      );

      expect(find.byTooltip('导出当前列表'), findsOneWidget);
      final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
      expect(tooltip.message, '导出当前列表');
    });
  });

  group('AppIconButton', () {
    testWidgets('默认尺寸至少为 36x36', (tester) async {
      await tester.pumpWidget(
        _wrapApp(
          AppIconButton(
            icon: Icons.refresh_rounded,
            tooltip: '刷新',
            onPressed: () {},
          ),
        ),
      );

      final size = tester.getSize(find.byType(AppIconButton));
      expect(size.width, greaterThanOrEqualTo(36.0));
      expect(size.height, greaterThanOrEqualTo(36.0));
    });

    testWidgets('loading 为 true 时展示进度指示器并阻止点击', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        _wrapApp(
          AppIconButton(
            icon: Icons.sync_rounded,
            tooltip: '同步',
            loading: true,
            onPressed: () => taps++,
          ),
        ),
      );

      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byIcon(Icons.sync_rounded), findsNothing);

      await tester.tap(find.byType(AppIconButton));
      await tester.pump();
      expect(taps, 0);
    });

    testWidgets('tooltip 自动生成带按钮语义的语义标签', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await tester.pumpWidget(
          _wrapApp(
            AppIconButton(
              icon: Icons.bookmark_border_rounded,
              tooltip: '收藏当前句',
              onPressed: () {},
            ),
          ),
        );

        final finder = find.bySemanticsLabel('收藏当前句');
        expect(finder, findsOneWidget);
        expect(
          tester.getSemantics(finder),
          matchesSemantics(
            label: '收藏当前句',
            isButton: true,
            isEnabled: true,
            hasEnabledState: true,
            hasTapAction: true,
            hasFocusAction: true,
            isFocusable: true,
          ),
        );
      } finally {
        handle.dispose();
      }
    });
  });

  group('SlidingSegmentedControl', () {
    testWidgets('常规高度 >= 36 且紧凑高度 >= 32，并正确暴露选中语义', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        var selected = 'a';
        await tester.pumpWidget(
          _wrapApp(
            StatefulBuilder(
              builder: (context, setState) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SlidingSegmentedControl<String>(
                    key: const ValueKey('seg-regular'),
                    value: selected,
                    options: const [
                      SegmentedOption(
                        key: ValueKey('seg-opt-a'),
                        value: 'a',
                        label: '选项一',
                      ),
                      SegmentedOption(
                        key: ValueKey('seg-opt-b'),
                        value: 'b',
                        label: '选项二',
                      ),
                    ],
                    onChanged: (next) => setState(() => selected = next),
                  ),
                  const SizedBox(height: 12),
                  SlidingSegmentedControl<String>(
                    key: const ValueKey('seg-compact'),
                    value: selected,
                    compact: true,
                    options: const [
                      SegmentedOption(value: 'a', label: 'A'),
                      SegmentedOption(value: 'b', label: 'B'),
                    ],
                    onChanged: (next) => setState(() => selected = next),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          tester.getSize(find.byKey(const ValueKey('seg-regular'))).height,
          greaterThanOrEqualTo(36.0),
        );
        expect(
          tester.getSize(find.byKey(const ValueKey('seg-compact'))).height,
          greaterThanOrEqualTo(32.0),
        );

        expect(
          tester.getSemantics(find.byKey(const ValueKey('seg-opt-a'))),
          matchesSemantics(
            label: '选项一',
            isButton: true,
            isSelected: true,
            hasSelectedState: true,
            isEnabled: true,
            hasEnabledState: true,
            hasTapAction: true,
            hasFocusAction: true,
            isFocusable: true,
          ),
        );
        expect(
          tester.getSemantics(find.byKey(const ValueKey('seg-opt-b'))),
          matchesSemantics(
            label: '选项二',
            isButton: true,
            isSelected: false,
            hasSelectedState: true,
            isEnabled: true,
            hasEnabledState: true,
            hasTapAction: true,
            hasFocusAction: true,
            isFocusable: true,
          ),
        );

        await tester.tap(find.byKey(const ValueKey('seg-opt-b')));
        await tester.pumpAndSettle();
        expect(selected, 'b');
        expect(
          tester.getSemantics(find.byKey(const ValueKey('seg-opt-b'))),
          matchesSemantics(
            label: '选项二',
            isButton: true,
            isSelected: true,
            hasSelectedState: true,
            isEnabled: true,
            hasEnabledState: true,
            hasTapAction: true,
            hasFocusAction: true,
            isFocusable: true,
          ),
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets('支持键盘焦点切换与高亮边框', (tester) async {
      var selected = 'a';
      await tester.pumpWidget(
        _wrapApp(
          StatefulBuilder(
            builder: (context, setState) => SlidingSegmentedControl<String>(
              value: selected,
              options: const [
                SegmentedOption(
                  key: ValueKey('focus-opt-a'),
                  value: 'a',
                  label: '第一项',
                ),
                SegmentedOption(
                  key: ValueKey('focus-opt-b'),
                  value: 'b',
                  label: '第二项',
                ),
              ],
              onChanged: (next) => setState(() => selected = next),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();

      final firstContainer = tester.widget<Container>(
        find.descendant(
          of: find.byKey(const ValueKey('focus-opt-a')),
          matching: find.byType(Container),
        ),
      );
      expect(
        (firstContainer.decoration! as BoxDecoration).border,
        equals(Border.all(color: AppColors.focusRing, width: 2.0)),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final secondContainer = tester.widget<Container>(
        find.descendant(
          of: find.byKey(const ValueKey('focus-opt-b')),
          matching: find.byType(Container),
        ),
      );
      expect(
        (secondContainer.decoration! as BoxDecoration).border,
        equals(Border.all(color: AppColors.focusRing, width: 2.0)),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(selected, 'b');
    });
  });

  group('AppChoiceChip', () {
    testWidgets('禁用态不触发点击且暴露禁用语义，选中态暴露 selected 语义', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        var tapped = false;
        await tester.pumpWidget(
          _wrapApp(
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppChoiceChip(
                  key: const ValueKey('chip-selected'),
                  label: '已选标签',
                  selected: true,
                  onTap: () => tapped = true,
                ),
                const SizedBox(height: 8),
                const AppChoiceChip(
                  key: ValueKey('chip-disabled'),
                  label: '禁用标签',
                  selected: false,
                  onTap: null,
                ),
              ],
            ),
          ),
        );

        expect(
          tester.getSemantics(find.byKey(const ValueKey('chip-selected'))),
          matchesSemantics(
            label: '已选标签',
            isButton: true,
            isSelected: true,
            hasSelectedState: true,
            isEnabled: true,
            hasEnabledState: true,
            hasTapAction: true,
            hasFocusAction: true,
            isFocusable: true,
          ),
        );

        expect(
          tester.getSemantics(find.byKey(const ValueKey('chip-disabled'))),
          matchesSemantics(
            label: '禁用标签',
            isButton: true,
            isSelected: false,
            hasSelectedState: true,
            isEnabled: false,
            hasEnabledState: true,
          ),
        );

        await tester.tap(find.byKey(const ValueKey('chip-disabled')));
        await tester.pump();
        expect(tapped, isFalse);

        await tester.tap(find.byKey(const ValueKey('chip-selected')));
        await tester.pump();
        expect(tapped, isTrue);
      } finally {
        handle.dispose();
      }
    });
  });

  group('AppToggleSwitch', () {
    testWidgets('支持键盘焦点与 Space/Enter 激活，并暴露 toggled 语义', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        var value = false;
        await tester.pumpWidget(
          _wrapApp(
            StatefulBuilder(
              builder: (context, setState) => AppToggleSwitch(
                value: value,
                semanticLabel: '自动播放下一句',
                onChanged: (next) => setState(() => value = next),
              ),
            ),
          ),
        );

        expect(
          tester.getSemantics(find.byType(AppToggleSwitch)),
          matchesSemantics(
            label: '自动播放下一句',
            hasToggledState: true,
            isToggled: false,
            isEnabled: true,
            hasEnabledState: true,
            hasTapAction: true,
            hasFocusAction: true,
            isFocusable: true,
          ),
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();

        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pumpAndSettle();
        expect(value, isTrue);
        expect(
          tester.getSemantics(find.byType(AppToggleSwitch)),
          matchesSemantics(
            label: '自动播放下一句',
            hasToggledState: true,
            isToggled: true,
            isEnabled: true,
            hasEnabledState: true,
            hasTapAction: true,
            hasFocusAction: true,
            isFocusable: true,
            isFocused: true,
          ),
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(value, isFalse);
      } finally {
        handle.dispose();
      }
    });
  });

  group('AppSearchField', () {
    testWidgets('高度 >= 36，输入后显示清除按钮且点击可清空并具备语义标签', (tester) async {
      final handle = tester.ensureSemantics();
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      final changes = <String>[];
      var cleared = false;

      try {
        await tester.pumpWidget(
          _wrapApp(
            SizedBox(
              width: 280,
              child: AppSearchField(
                controller: controller,
                onChanged: changes.add,
                onClear: () => cleared = true,
              ),
            ),
          ),
        );

        expect(
          tester.getSize(find.byType(AppSearchField)).height,
          greaterThanOrEqualTo(36.0),
        );
        expect(find.byTooltip('清除搜索'), findsNothing);

        await tester.enterText(find.byType(TextField), 'resilient');
        await tester.pumpAndSettle();

        expect(find.byTooltip('清除搜索'), findsOneWidget);
        expect(find.bySemanticsLabel('清除搜索'), findsOneWidget);

        await tester.tap(find.bySemanticsLabel('清除搜索'));
        await tester.pumpAndSettle();

        expect(controller.text, isEmpty);
        expect(cleared, isTrue);
        expect(changes.last, '');
        expect(find.byTooltip('清除搜索'), findsNothing);
      } finally {
        handle.dispose();
      }
    });
  });

  group('AppConfirmDialog / showAppConfirmDialog', () {
    testWidgets('渲染 danger 确认按钮并在点击确认/取消时返回 true/false', (tester) async {
      bool? lastResult;

      await tester.pumpWidget(
        _wrapApp(
          Builder(
            builder: (context) => AppButton(
              label: '打开确认框',
              onPressed: () async {
                lastResult = await showAppConfirmDialog(
                  context,
                  title: '确认删除记录？',
                  message: '此操作不可撤销。',
                  confirmLabel: '确认删除',
                  cancelLabel: '保留',
                  danger: true,
                  icon: Icons.delete_outline_rounded,
                );
              },
            ),
          ),
        ),
      );

      // 取消返回 false
      await tester.tap(find.text('打开确认框'));
      await tester.pumpAndSettle();

      expect(find.byType(AppConfirmDialog), findsOneWidget);
      final confirmButton = tester.widget<AppButton>(
        find.widgetWithText(AppButton, '确认删除'),
      );
      expect(confirmButton.variant, AppButtonVariant.danger);

      await tester.tap(find.text('保留'));
      await tester.pumpAndSettle();
      expect(lastResult, isFalse);

      // 确认返回 true
      await tester.tap(find.text('打开确认框'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('确认删除'));
      await tester.pumpAndSettle();
      expect(lastResult, isTrue);
    });
  });

  group('TruncatedTooltipText', () {
    testWidgets('渲染单行省略文本并包裹 Tooltip', (tester) async {
      const longTitle = 'A very long article title that should be ellipsized';
      await tester.pumpWidget(
        _wrapApp(
          const SizedBox(
            width: 120,
            child: TruncatedTooltipText(longTitle),
          ),
        ),
      );

      final text = tester.widget<Text>(find.text(longTitle));
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);
      expect(find.byTooltip(longTitle), findsOneWidget);
    });
  });
}
