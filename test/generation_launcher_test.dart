import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/generation_launcher.dart';
import 'package:bilisub_studio/generation_models.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

AppState _makeState(List<Episode> episodes) {
  final state = AppState(
    const AppConfig(
      bilisubRoot: r'D:\BiliSub',
      outputDir: r'D:\BiliSub\output',
      whisperModel: 'large-v3',
      chatModel: 'deepseek-chat',
    ),
  );
  state.episodes = episodes;
  state.libraryLoading = false;
  state.checkInsLoading = false;
  state.initialized = true;
  return state;
}

void main() {
  const request = GenerationRequest(
    url: 'https://example.com/audio.mp3',
    title: 'Sample Episode',
    series: 'Podcast',
    directAudio: true,
    guid: 'ep-guid-1',
    durationSeconds: 600,
  );

  testWidgets('命中完整版时直接打开精听页', (tester) async {
    final full = Episode(
      dirPath: r'D:\BiliSub\output\Podcast\Sample Episode',
      series: 'Podcast',
      folder: 'Sample Episode',
      sentencesPath: r'D:\BiliSub\output\Podcast\Sample Episode\sentences.json',
      translatedPath:
          r'D:\BiliSub\output\Podcast\Sample Episode\translated.json',
      audioPath: r'D:\BiliSub\output\Podcast\Sample Episode\audio.m4a',
      updatedAt: DateTime(2026, 12, 6),
      sourceUrl: 'https://example.com/audio.mp3',
      sourceGuid: 'ep-guid-1',
    );
    final state = _makeState([full]);
    addTearDown(state.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => launchGeneration(context, request: request),
                child: const Text('Go'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();

    expect(state.view, AppView.study);
    expect(state.activeEpisode?.dirPath, full.dirPath);
    expect(find.text('已存在该来源的片段'), findsNothing);
  });

  testWidgets('仅命中局部片段时弹出选择框，可继续重新配置生成完整版或新片段', (tester) async {
    final clip = Episode(
      dirPath: r'D:\BiliSub\output\Podcast\Sample Episode（片段 00_00-01_00）',
      series: 'Podcast',
      folder: 'Sample Episode（片段 00_00-01_00）',
      sentencesPath:
          r'D:\BiliSub\output\Podcast\Sample Episode（片段 00_00-01_00）\sentences.json',
      translatedPath:
          r'D:\BiliSub\output\Podcast\Sample Episode（片段 00_00-01_00）\translated.json',
      audioPath:
          r'D:\BiliSub\output\Podcast\Sample Episode（片段 00_00-01_00）\audio.m4a',
      updatedAt: DateTime(2026, 12, 6),
      sourceUrl: 'https://example.com/audio.mp3',
      sourceGuid: 'ep-guid-1',
      clipStartSeconds: 0,
      clipEndSeconds: 60,
    );
    final state = _makeState([clip]);
    addTearDown(state.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => launchGeneration(context, request: request),
                child: const Text('Go'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();

    expect(find.text('已存在该来源的片段'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('clip-reconfigure-generation')));
    await tester.pumpAndSettle();

    // 应进入生成设置对话框，而不是被锁死在片段中。
    expect(find.text('生成设置'), findsOneWidget);
  });

  testWidgets('B 站手动指定第 2 集时不会误命中已生成的第 1 集', (tester) async {
    final p1 = Episode(
      dirPath: r'D:\BiliSub\output\Bili\BV1xx P1',
      series: 'Bili',
      folder: 'BV1xx P1',
      sentencesPath: r'D:\BiliSub\output\Bili\BV1xx P1\sentences.json',
      translatedPath: r'D:\BiliSub\output\Bili\BV1xx P1\translated.json',
      audioPath: r'D:\BiliSub\output\Bili\BV1xx P1\audio.m4a',
      updatedAt: DateTime(2026, 12, 6),
      sourceUrl: 'https://www.bilibili.com/video/BV1xx411c7mD',
    );
    final state = _makeState([p1]);
    addTearDown(state.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () => launchGeneration(
                  context,
                  request: const GenerationRequest(
                    url: 'https://www.bilibili.com/video/BV1xx411c7mD',
                    page: 2,
                  ),
                ),
                child: const Text('GoP2'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('GoP2'));
    await tester.pumpAndSettle();

    expect(state.view, isNot(AppView.study));
    expect(find.text('生成设置'), findsOneWidget);
  });
}
