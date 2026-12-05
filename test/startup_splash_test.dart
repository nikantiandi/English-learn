import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/hero_illustration.dart';
import 'package:bilisub_studio/widgets/startup_splash.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('启动页展示品牌、加载提示与书本插画', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: const Scaffold(body: StartupSplash()),
      ),
    );
    await tester.pump();

    expect(find.text('English-learn'), findsOneWidget);
    expect(find.text('正在准备今天的学习空间'), findsOneWidget);
    expect(find.byType(HeroIllustration), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.takeException(), isNull);

    // 启动页的循环动画需要在测试结束前显式卸载。
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
