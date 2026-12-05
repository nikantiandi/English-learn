import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/sidebar.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

class _FakeDeleteState extends AppState {
  _FakeDeleteState({this.deleteError})
    : super(
        const AppConfig(
          bilisubRoot: AppConfig.defaultRoot,
          outputDir: r'D:\BiliSub\output',
          whisperModel: 'large-v3',
          chatModel: 'deepseek-chat',
        ),
      );

  final String? deleteError;

  @override
  Future<String?> deleteEpisode(Episode episode) async => deleteError;

  @override
  Future<String?> deleteSeries(List<Episode> group) async => deleteError;
}

_FakeDeleteState _stateWithEpisode({String? deleteError}) {
  final state = _FakeDeleteState(deleteError: deleteError)
    ..libraryLoading = false
    ..view = AppView.home
    ..episodes = [
      Episode(
        dirPath: r'D:\BiliSub\output\Podcast\Episode 1',
        series: 'Podcast',
        folder: 'Episode 1',
        sentencesPath: '',
        translatedPath: '',
        audioPath: null,
        updatedAt: DateTime(2026, 12, 4),
      ),
    ];
  return state;
}

Widget _app(AppState state) {
  return ChangeNotifierProvider<AppState>.value(
    value: state,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      home: const Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Sidebar(),
            Expanded(child: SizedBox()),
          ],
        ),
      ),
    ),
  );
}

Future<void> _confirmEpisodeDelete(
  WidgetTester tester,
  _FakeDeleteState state,
) async {
  await tester.tap(
    find.byKey(ValueKey('episode-row-${state.episodes.single.dirPath}')),
    buttons: kSecondaryMouseButton,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('删除'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('移到回收站'));
  await tester.pumpAndSettle();
}

Future<void> _confirmSeriesDelete(WidgetTester tester) async {
  await tester.tap(
    find.byKey(const ValueKey('series-folder-Podcast')),
    buttons: kSecondaryMouseButton,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('删除整个系列'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('删除整个系列'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('分集删除成功显示浅色浮动反馈', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final state = _stateWithEpisode();

    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();
    await _confirmEpisodeDelete(tester, state);

    final snackFinder = find.byKey(const ValueKey('delete-feedback-snackbar'));
    final snack = tester.widget<SnackBar>(snackFinder);
    expect(snack.backgroundColor, AppColors.panel);
    expect(snack.width, 420);
    expect(snack.margin, isNull);
    expect(find.text('已移到回收站'), findsOneWidget);
    expect(find.text('可从 Windows 回收站恢复'), findsOneWidget);
    expect(find.text('已移到回收站，可从 Windows 回收站恢复。'), findsNothing);
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(
      find.descendant(of: snackFinder, matching: find.byType(IconButton)),
    );
    await tester.pumpAndSettle();
    expect(snackFinder, findsNothing);
  });

  testWidgets('整个系列删除成功显示对应文案', (tester) async {
    final state = _stateWithEpisode();

    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();
    await _confirmSeriesDelete(tester);

    expect(find.text('系列已移到回收站'), findsOneWidget);
    expect(find.text('可从 Windows 回收站恢复'), findsOneWidget);
  });

  testWidgets('删除失败显示错误图标与原因', (tester) async {
    final state = _stateWithEpisode(deleteError: '文件夹被占用，请稍后重试。');

    await tester.pumpWidget(_app(state));
    await tester.pumpAndSettle();
    await _confirmEpisodeDelete(tester, state);

    expect(find.text('删除失败'), findsOneWidget);
    expect(find.text('文件夹被占用，请稍后重试。'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
    expect(find.byKey(const ValueKey('delete-error-icon')), findsOneWidget);
  });
}
