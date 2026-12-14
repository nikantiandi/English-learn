import 'package:bilisub_studio/widgets/ai_provider_key_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('模型选择器支持搜索并返回选中的模型', (tester) async {
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              picked = await showAiModelPicker(
                context,
                models: const ['deepseek-chat', 'glm-5.3', 'glm-5.3-flash'],
                current: 'glm-5.3',
                providerName: 'GLM',
              );
            },
            child: const Text('打开'),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开'));
    await tester.pumpAndSettle();

    expect(find.text('选择模型'), findsOneWidget);
    expect(find.text('GLM · 3 个可用模型'), findsOneWidget);
    expect(find.text('glm-5.3-flash'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('ai-model-picker-search')),
      'deepseek',
    );
    await tester.pumpAndSettle();

    expect(find.text('glm-5.3-flash'), findsNothing);
    expect(find.text('deepseek-chat'), findsOneWidget);

    await tester.tap(find.text('deepseek-chat'));
    await tester.pumpAndSettle();

    expect(picked, 'deepseek-chat');
  });
}
