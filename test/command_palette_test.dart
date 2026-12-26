import 'package:bilisub_studio/widgets/command_palette_dialog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('CommandPaletteDialog filters items and activates selection', (
    tester,
  ) async {
    String? activated;
    final items = [
      CommandPaletteItem(
        id: 'nav:home',
        group: '导航',
        title: '听力工作台',
        icon: Icons.headphones_outlined,
        keywords: 'listening podcast',
        onSelect: () => activated = 'home',
      ),
      CommandPaletteItem(
        id: 'nav:reading',
        group: '导航',
        title: '深度阅读',
        icon: Icons.menu_book_outlined,
        keywords: 'reading article',
        onSelect: () => activated = 'reading',
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CommandPaletteDialog(items: items),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '阅读');
    await tester.pumpAndSettle();

    expect(find.text('深度阅读'), findsOneWidget);
    expect(find.text('听力工作台'), findsNothing);

    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();

    expect(activated, 'reading');
  });
}
