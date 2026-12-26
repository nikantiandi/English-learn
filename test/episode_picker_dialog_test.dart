import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/podcast/podcast_models.dart';
import 'package:bilisub_studio/services/local_source_history_store.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/episode_picker_dialog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('分集选择弹窗默认高亮目标分集、支持筛选并标记已生成', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const config = AppConfig(
      bilisubRoot: r'D:\__nonexistent__',
      outputDir: r'D:\__nonexistent__\output',
      whisperModel: 'large-v3',
      chatModel: 'deepseek-chat',
    );
    final app = AppState(config)
      ..episodes = [
        Episode(
          dirPath: r'D:\out\S\Ep1',
          series: 'S',
          folder: 'Ep1',
          sentencesPath: '',
          translatedPath: '',
          audioPath: null,
          updatedAt: DateTime(2026, 12, 1),
          sourceUrl: 'https://www.bilibili.com/video/BV1xx411c7mD?p=1',
        ),
      ];

    const probeResult = ProbeEpisodesResult(
      kind: 'bilibili',
      title: 'B站英语精听合集',
      defaultIndex: 2,
      episodes: [
        ProbeEpisodeItem(
          index: 1,
          title: 'Intro Episode',
          durationSeconds: 120,
          url: 'https://www.bilibili.com/video/BV1xx411c7mD?p=1',
          page: 1,
        ),
        ProbeEpisodeItem(
          index: 2,
          title: 'Second Lesson',
          durationSeconds: 240,
          url: 'https://www.bilibili.com/video/BV1xx411c7mD?p=2',
          page: 2,
        ),
        ProbeEpisodeItem(
          index: 3,
          title: 'Advanced Listening',
          durationSeconds: 360,
          url: 'https://www.bilibili.com/video/BV1xx411c7mD?p=3',
          page: 3,
        ),
      ],
    );

    EpisodePickerSelection? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                picked = await showEpisodePickerDialog(
                  context,
                  result: probeResult,
                  app: app,
                );
              },
              child: const Text('打开弹窗'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开弹窗'));
    await tester.pumpAndSettle();

    expect(find.text('选择要生成的分集'), findsOneWidget);
    expect(find.textContaining('共 3 集'), findsOneWidget);
    expect(find.text('已生成'), findsOneWidget);
    expect(find.text('开始生成第 2 集'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('episode-picker-filter')),
      'Advanced',
    );
    await tester.pump();
    expect(find.text('Advanced Listening'), findsOneWidget);
    expect(find.text('Intro Episode'), findsNothing);

    await tester.tap(find.text('Advanced Listening'));
    await tester.pump();
    expect(find.text('开始生成第 3 集'), findsOneWidget);

    await tester.tap(find.text('开始生成第 3 集'));
    await tester.pumpAndSettle();
    expect(picked?.item.index, 3);
    expect(picked?.item.page, 3);
    expect(picked?.regenerate, isFalse);
  });

  testWidgets('已生成分集默认打开精听，重新生成需要确认', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final existing = Episode(
      dirPath: r'D:\out\S\Ep1',
      series: 'S',
      folder: 'Ep1',
      sentencesPath: '',
      translatedPath: '',
      audioPath: null,
      updatedAt: DateTime(2026, 12, 1),
      sourceUrl:
          'https://www.bilibili.com/video/BV1xx411c7mD?p=1&utm_source=share',
    );
    final app = AppState(
      const AppConfig(
        bilisubRoot: r'D:\__nonexistent__',
        outputDir: r'D:\__nonexistent__\output',
        whisperModel: 'large-v3',
        chatModel: 'deepseek-chat',
      ),
    )..episodes = [existing];

    EpisodePickerSelection? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                picked = await showEpisodePickerDialog(
                  context,
                  result: const ProbeEpisodesResult(
                    kind: 'bilibili',
                    title: '合集',
                    defaultIndex: 1,
                    episodes: [
                      ProbeEpisodeItem(
                        index: 1,
                        title: 'Intro',
                        durationSeconds: 120,
                        url: 'https://www.bilibili.com/video/BV1xx411c7mD',
                        page: 1,
                      ),
                      ProbeEpisodeItem(
                        index: 2,
                        title: 'Second',
                        durationSeconds: 120,
                        url: 'https://www.bilibili.com/video/BV1xx411c7mD?p=2',
                        page: 2,
                      ),
                    ],
                  ),
                  app: app,
                );
              },
              child: const Text('打开弹窗'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开弹窗'));
    await tester.pumpAndSettle();
    expect(find.text('打开精听'), findsOneWidget);
    expect(find.text('重新生成'), findsOneWidget);

    await tester.tap(find.text('打开精听'));
    await tester.pumpAndSettle();
    expect(picked?.existingEpisode, same(existing));
    expect(picked?.regenerate, isFalse);

    await tester.tap(find.text('打开弹窗'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('重新生成'));
    await tester.pumpAndSettle();
    expect(find.text('重新生成这一集？'), findsOneWidget);
    await tester.tap(find.text('确认重新生成'));
    await tester.pumpAndSettle();
    expect(picked?.regenerate, isTrue);
  });

  testWidgets('历史转写过的分集在删除后仍显示曾转写标记', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final app = AppState(
      const AppConfig(
        bilisubRoot: r'D:\__nonexistent__',
        outputDir: r'D:\__nonexistent__\output',
        whisperModel: 'large-v3',
        chatModel: 'deepseek-chat',
      ),
    )..localSourceHistory = [
      LocalSourceHistoryEntry(
        url: 'https://www.bilibili.com/video/BV1xx411c7mD?p=2',
        title: 'Second',
        processedAt: DateTime(2026, 12, 20),
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () => showEpisodePickerDialog(
                context,
                result: const ProbeEpisodesResult(
                  kind: 'bilibili',
                  title: '合集',
                  defaultIndex: 1,
                  episodes: [
                    ProbeEpisodeItem(
                      index: 1,
                      title: 'Intro',
                      durationSeconds: 120,
                      url: 'https://www.bilibili.com/video/BV1xx411c7mD',
                      page: 1,
                    ),
                    ProbeEpisodeItem(
                      index: 2,
                      title: 'Second',
                      durationSeconds: 120,
                      url: 'https://www.bilibili.com/video/BV1xx411c7mD?p=2',
                      page: 2,
                    ),
                  ],
                ),
                app: app,
              ),
              child: const Text('打开弹窗'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('打开弹窗'));
    await tester.pumpAndSettle();
    expect(find.text('曾转写'), findsOneWidget);
    expect(find.text('已生成'), findsNothing);
  });
}
