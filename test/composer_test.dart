import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/podcast/podcast_models.dart';
import 'package:bilisub_studio/podcast/podcast_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:bilisub_studio/theme.dart';
import 'package:bilisub_studio/widgets/composer.dart';
import 'package:bilisub_studio/widgets/task_panel.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

AppState _testState() {
  const config = AppConfig(
    bilisubRoot: r'D:\__nonexistent_bilisub_for_test__',
    outputDir: r'D:\__nonexistent_bilisub_for_test__\output',
    whisperModel: 'large-v3',
    chatModel: 'deepseek-chat',
  );
  final state = AppState(config);
  state.aiModels = const AiModelSettings(
    whisperModel: 'large-v3',
    providers: [
      AiProvider(
        id: 'deepseek',
        name: 'DeepSeek',
        baseUrl: 'https://api.deepseek.com',
        model: 'deepseek-chat',
        hasKey: true,
      ),
    ],
    activeProviderId: 'deepseek',
  );
  state.libraryLoading = false;
  state.checkInsLoading = false;
  return state;
}

Widget _wrap(AppState state, Widget child) {
  return ChangeNotifierProvider<AppState>.value(
    value: state,
    child: MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(body: Center(child: child)),
    ),
  );
}

Future<void> _confirmGeneration(WidgetTester tester) async {
  expect(find.text('生成设置'), findsOneWidget);
  await tester.tap(find.byKey(const ValueKey('generation-options-confirm')));
  await tester.pumpAndSettle();
}

void main() {
  test('识别 B 站链接与本地路径', () {
    expect(
      isBilibiliInput('https://www.bilibili.com/video/BV1xx411c7mD'),
      isTrue,
    );
    expect(isBilibiliInput('https://b23.tv/abc123'), isTrue);
    expect(isBilibiliInput('BV1xx411c7mD'), isTrue);
    expect(
      isBilibiliInput('https://www.youtube.com/watch?v=dQw4w9WgXcQ'),
      isFalse,
    );
    expect(
      isBilibiliInput('4.82 复制打开抖音 https://v.douyin.com/iRNBho6u/'),
      isFalse,
    );
    expect(isBilibiliInput(r'D:\英语 材料\clip 01.mp4'), isFalse);

    expect(looksLikeLocalMediaPath(r'"D:\英语 材料\clip 01.mp4"'), isTrue);
    expect(looksLikeLocalMediaPath(r'C:\audio.mp3'), isTrue);
    expect(looksLikeLocalMediaPath(r'\\server\share\news.wav'), isTrue);
    expect(
      looksLikeLocalMediaPath('https://www.youtube.com/watch?v=1'),
      isFalse,
    );
  });

  testWidgets('仅 B 站链接显示分P框，YouTube/抖音链接隐藏分P框', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _testState();
    await tester.pumpWidget(_wrap(state, const ComposerArea()));

    expect(find.byKey(const ValueKey('page-number-field')), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('composer-url-field')),
      'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('page-number-field')), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('composer-url-field')),
      '4.82 复制打开抖音 https://v.douyin.com/iRNBho6u/ 复制此链接',
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('page-number-field')), findsNothing);

    await tester.enterText(
      find.byKey(const ValueKey('composer-url-field')),
      'https://www.bilibili.com/video/BV1xx411c7mD?p=3',
    );
    await tester.pump();
    final pageField = tester.widget<TextField>(
      find.byKey(const ValueKey('page-number-field')),
    );
    expect(pageField.controller?.text, '3');
  });

  testWidgets('选择本地文件后展示文件胶囊并可清除，点击开始生成触发本地任务', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _testState();
    await tester.pumpWidget(
      _wrap(
        state,
        ComposerArea(
          onPickLocalFile: () async => XFile(r'D:\Videos\bbc_clip.mp4'),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('composer-pick-file-button')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('composer-local-file-chip')),
      findsOneWidget,
    );
    expect(find.text('bbc_clip.mp4'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('composer-local-file-clear')));
    await tester.pump();
    expect(
      find.byKey(const ValueKey('composer-local-file-chip')),
      findsNothing,
    );

    await tester.tap(find.byKey(const ValueKey('composer-pick-file-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('开始生成'));
    await tester.pumpAndSettle();
    await _confirmGeneration(tester);

    expect(state.taskUrl, r'D:\Videos\bbc_clip.mp4');
    expect(state.taskIsLocal, isTrue);
    expect(state.taskPage, isNull);
  });

  testWidgets('直接粘贴带双引号的本地文件路径也能触发本地任务', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _testState();
    await tester.pumpWidget(_wrap(state, const ComposerArea()));

    await tester.enterText(
      find.byKey(const ValueKey('composer-url-field')),
      r'"D:\英语 材料\clip 01.mp4"',
    );
    await tester.pump();
    await tester.tap(find.text('开始生成'));
    await tester.pumpAndSettle();
    await _confirmGeneration(tester);

    expect(state.taskUrl, r'D:\英语 材料\clip 01.mp4');
    expect(state.taskIsLocal, isTrue);
    expect(state.taskPage, isNull);
  });

  testWidgets('生成设置支持片段范围并传递给任务', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _testState();
    await tester.pumpWidget(_wrap(state, const ComposerArea()));
    await tester.enterText(
      find.byKey(const ValueKey('composer-url-field')),
      r'D:\Videos\bbc_clip.mp4',
    );
    await tester.pump();
    await tester.tap(find.text('开始生成'));
    await tester.pumpAndSettle();

    expect(find.text('生成设置'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('generation-start-time')),
      '00:10',
    );
    await tester.enterText(
      find.byKey(const ValueKey('generation-end-time')),
      '00:20',
    );
    await tester.tap(find.byKey(const ValueKey('generation-options-confirm')));
    await tester.pumpAndSettle();

    expect(state.taskClipStartSeconds, 10);
    expect(state.taskClipEndSeconds, 20);
    expect(state.taskUrl, r'D:\Videos\bbc_clip.mp4');
  });

  testWidgets('最小窗口下任务面板的片段与日志操作不溢出', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 680));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _testState();
    state.phase = TaskPhase.running;
    state.stepIndex = 2;
    state.taskIsLocal = true;
    state.taskClipStartSeconds = 10;
    state.taskClipEndSeconds = 20;
    state.logs.addAll(const [
      LogEntry('[1/5] 读取本地媒体信息 ...', false),
      LogEntry('[2/5] 提取音频 ...', false),
    ]);
    await tester.pumpWidget(_wrap(state, const TaskPanel()));
    await tester.pump();

    expect(find.text('片段 00:10-00:20'), findsOneWidget);
    expect(find.byTooltip('导出日志'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('TaskPanel 在本地任务显示提取标签，在代理/Cookie失败时显示网络设置按钮', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _testState();
    state.phase = TaskPhase.running;
    state.stepIndex = 1;
    state.taskIsLocal = true;
    state.taskClipStartSeconds = 10;
    state.taskClipEndSeconds = 20;
    state.logs.add(const LogEntry('[1/5] 解析 ...', false));
    await tester.pumpWidget(_wrap(state, const TaskPanel()));

    expect(find.text('提取'), findsOneWidget);
    expect(find.text('本地文件'), findsOneWidget);
    expect(find.text('片段 00:10-00:20'), findsOneWidget);
    expect(find.text('下载'), findsNothing);
    expect(find.byTooltip('导出日志'), findsOneWidget);

    state.phase = TaskPhase.failure;
    state.taskIsLocal = false;
    state.taskUrl = 'https://www.youtube.com/watch?v=1';
    state.taskError = '代理连接失败，请检查设置';
    state.notifyListeners();
    await tester.pump();

    final netBtn = find.byKey(const ValueKey('task-open-network-settings'));
    expect(netBtn, findsOneWidget);
    await tester.tap(netBtn);
    await tester.pump();
    expect(state.settingsOpen, isTrue);
    expect(state.settingsSection, SettingsSection.network);

    // 本地任务失败（即使路径包含 proxy/cookie）不应显示网络设置按钮
    state.taskIsLocal = true;
    state.taskError = r'找不到本地文件：D:\cookie_proxy\clip.mp4';
    state.notifyListeners();
    await tester.pump();
    expect(
      find.byKey(const ValueKey('task-open-network-settings')),
      findsNothing,
    );
  });

  testWidgets('多集链接生成前弹出分集选择，单集或手动分P不弹窗直接生成', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    // 1. 单集链接：不弹窗直接生成
    var probeCalls = 0;
    final state1 = _testState();
    await tester.pumpWidget(
      _wrap(
        state1,
        ComposerArea(
          onListEpisodes: (url) async {
            probeCalls++;
            return ProbeEpisodesResult(
              kind: 'single',
              title: 'Single',
              defaultIndex: 1,
              episodes: [
                ProbeEpisodeItem(
                  index: 1,
                  title: 'Only One',
                  durationSeconds: 100,
                  url: url,
                ),
              ],
            );
          },
        ),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('composer-url-field')),
      'https://www.youtube.com/watch?v=abc',
    );
    await tester.pump();
    await tester.tap(find.text('开始生成'));
    await tester.pumpAndSettle();
    await _confirmGeneration(tester);
    expect(probeCalls, 1);
    expect(find.text('选择要生成的分集'), findsNothing);
    expect(state1.taskUrl, 'https://www.youtube.com/watch?v=abc');

    // 2. B 站带 ?p=3 多集（未手动修改分P框）：回填 3、弹窗默认选中第 3 集，可改选第 2 集
    final state2 = _testState();
    await tester.pumpWidget(
      _wrap(
        state2,
        ComposerArea(
          onListEpisodes: (url) async => const ProbeEpisodesResult(
            kind: 'bilibili',
            title: 'B站英语合集',
            defaultIndex: 3,
            episodes: [
              ProbeEpisodeItem(
                index: 1,
                title: 'P1',
                durationSeconds: 60,
                url: 'https://www.bilibili.com/video/BV1xx411c7mD?p=1',
                page: 1,
              ),
              ProbeEpisodeItem(
                index: 2,
                title: 'P2',
                durationSeconds: 90,
                url: 'https://www.bilibili.com/video/BV1xx411c7mD?p=2',
                page: 2,
              ),
              ProbeEpisodeItem(
                index: 3,
                title: 'P3',
                durationSeconds: 120,
                url: 'https://www.bilibili.com/video/BV1xx411c7mD?p=3',
                page: 3,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('composer-url-field')),
      'https://www.bilibili.com/video/BV1xx411c7mD?p=3',
    );
    await tester.pump();
    await tester.tap(find.text('开始生成'));
    await tester.pumpAndSettle();

    expect(find.text('选择要生成的分集'), findsOneWidget);
    expect(find.text('开始生成第 3 集'), findsOneWidget);

    await tester.tap(find.text('P2'));
    await tester.pump();
    await tester.tap(find.text('开始生成第 2 集'));
    await tester.pumpAndSettle();
    await _confirmGeneration(tester);
    expect(state2.taskPage, 2);

    // 3. 手动修改分P框为 5：跳过探测直接生成
    var skippedProbeCalls = 0;
    final state3 = _testState();
    await tester.pumpWidget(
      _wrap(
        state3,
        ComposerArea(
          onListEpisodes: (url) async {
            skippedProbeCalls++;
            throw AssertionError('should not probe when page manually entered');
          },
        ),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('composer-url-field')),
      'https://www.bilibili.com/video/BV1xx411c7mD',
    );
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('page-number-field')),
      '5',
    );
    await tester.pump();
    await tester.tap(find.text('开始生成'));
    await tester.pumpAndSettle();
    await _confirmGeneration(tester);
    expect(skippedProbeCalls, 0);
    expect(state3.taskPage, 5);

    // 4. 探测遇网络/代理错误时直接提示，不启动任务
    final state4 = _testState();
    await tester.pumpWidget(
      _wrap(
        state4,
        ComposerArea(
          onListEpisodes: (_) async =>
              throw PodcastServiceException('代理连接失败，请检查设置'),
        ),
      ),
    );
    await tester.enterText(
      find.byKey(const ValueKey('composer-url-field')),
      'https://example.com/feed.rss',
    );
    await tester.pump();
    await tester.tap(find.text('开始生成'));
    await tester.pumpAndSettle();
    expect(find.textContaining('代理连接失败'), findsOneWidget);
    expect(state4.phase, TaskPhase.idle);
  });

  testWidgets('多文件拖入在 Composer 中显示批量芯片，并支持在 TaskPanel 查看和操控队列', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final state = _testState();
    await tester.pumpWidget(_wrap(state, const ComposerArea()));

    state.acceptDroppedMediaFiles([
      r'D:\Videos\clip_01.mp4',
      r'D:\Videos\clip_02.mp4',
    ]);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('composer-batch-count-badge')), findsOneWidget);
    expect(find.text('批量 2 个文件'), findsOneWidget);
    expect(find.text('clip_01.mp4'), findsOneWidget);
    expect(find.text('clip_02.mp4'), findsOneWidget);

    // 验证 TaskPanel 展示排队徽章、队列栏、移除单项与停止后的继续队列按钮
    state.phase = TaskPhase.running;
    state.stepIndex = 2;
    state.taskUrl = r'D:\Videos\clip_00.mp4';
    state.taskIsLocal = true;
    await state.startTask(
      url: r'D:\Videos\clip_01.mp4',
      isLocal: true,
      title: 'clip_01.mp4',
    );
    await state.startTask(
      url: r'D:\Videos\clip_02.mp4',
      isLocal: true,
      title: 'clip_02.mp4',
    );
    await tester.pumpWidget(_wrap(state, const TaskPanel()));
    await tester.pump();

    expect(find.byKey(const ValueKey('task-queue-badge')), findsOneWidget);
    expect(find.text('排队 +2'), findsOneWidget);
    expect(find.byKey(const ValueKey('task-queue-bar')), findsOneWidget);
    expect(find.text('clip_01.mp4'), findsOneWidget);
    expect(find.text('clip_02.mp4'), findsOneWidget);

    // 移除队列第一项
    final firstId = state.taskQueue.first.id;
    await tester.tap(find.byKey(ValueKey('task-queue-remove-$firstId')));
    await tester.pump();
    expect(state.taskQueue, hasLength(1));
    expect(find.text('排队 +1'), findsOneWidget);

    // 停止状态下展示“继续队列”按钮
    state.phase = TaskPhase.stopped;
    await tester.pumpWidget(_wrap(state, const TaskPanel()));
    await tester.pump();
    expect(find.byKey(const ValueKey('task-resume-queue')), findsOneWidget);

    // 清空队列
    await tester.tap(find.byKey(const ValueKey('task-queue-clear')));
    await tester.pump();
    expect(state.taskQueue, isEmpty);
    expect(find.byKey(const ValueKey('task-queue-bar')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
