import 'dart:io';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/services/pipeline_service.dart';
import 'package:bilisub_studio/state/app_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('优先提取 stdout 中的 [失败] 中文提示而非原始 stderr', () {
    final message = PipelineService.extractFailureMessage(
      stdoutTail: const ['[1/5] 解析视频信息 ...', '[失败] 代理连接失败，请检查「设置 → 下载与网络」'],
      stderrTail: const ['ERROR: Unable to download webpage'],
      exitCode: 1,
    );
    expect(message, '代理连接失败，请检查「设置 → 下载与网络」');
  });

  test('无 [失败] 行时回退 stderr 末尾', () {
    final message = PipelineService.extractFailureMessage(
      stdoutTail: const ['[1/5] 解析视频信息 ...'],
      stderrTail: const ['Traceback...', 'RuntimeError: boom'],
      exitCode: 1,
    );
    expect(message, 'RuntimeError: boom');
  });

  test('stdout 和 stderr 都无详情时回退退出码', () {
    final message = PipelineService.extractFailureMessage(
      stdoutTail: const [],
      stderrTail: const [],
      exitCode: 2,
    );
    expect(message, '进程退出码 2');
  });

  test('子进程快速退出时正常结束不卡死并提取中文 [失败] 摘要', () async {
    final pythonSrc = File(r'D:\BiliSub\.venv\Scripts\python.exe');
    if (!pythonSrc.existsSync()) return;

    final dir = await Directory.systemTemp.createTemp('pipeline_fast_exit_');
    addTearDown(() => dir.delete(recursive: true));

    // Create a fake bilisubRoot using real python via cmd shim or junction?
    // Even simpler: use a real temp root pointing to real python.exe via Directory junction is not needed
    // if PipelineService accepts optional pythonExeOverride, or copy small script into temp with main.py
    final scriptsDir = Directory(p.join(dir.path, '.venv', 'Scripts'));
    await scriptsDir.create(recursive: true);
    await File(p.join(dir.path, 'main.py')).writeAsString(
      'import sys\n'
      'print("[1/5] 解析视频信息 ...", flush=True)\n'
      'print("ERROR: raw stderr", file=sys.stderr, flush=True)\n'
      'print("[失败] 测试中文失败提示", flush=True)\n'
      'sys.exit(1)\n',
    );

    final service = PipelineService(
      bilisubRoot: dir.path,
      pythonExeOverride: pythonSrc.path,
    );
    final logs = <String>[];
    final outcome = await service
        .run(
          url: 'https://example.com',
          skipTranslate: true,
          phone: false,
          onLog: (line, _) => logs.add(line),
        )
        .timeout(const Duration(seconds: 5));

    expect(outcome.status, PipelineStatus.failure);
    expect(outcome.message, '测试中文失败提示');
    expect(service.isRunning, isFalse);
  });

  test('调用 cancel() 能及时中止运行中的子进程并返回 cancelled', () async {
    final pythonSrc = File(r'D:\BiliSub\.venv\Scripts\python.exe');
    if (!pythonSrc.existsSync()) return;

    final dir = await Directory.systemTemp.createTemp('pipeline_cancel_');
    addTearDown(() => dir.delete(recursive: true));
    await File(p.join(dir.path, 'main.py')).writeAsString(
      'import time\n'
      'print("[1/5] 开始等待 ...", flush=True)\n'
      'time.sleep(30)\n',
    );

    final service = PipelineService(
      bilisubRoot: dir.path,
      pythonExeOverride: pythonSrc.path,
    );
    final future = service.run(
      url: 'https://example.com',
      skipTranslate: true,
      phone: false,
      onLog: (_, _) {},
    );

    await Future<void>.delayed(const Duration(milliseconds: 400));
    await service.cancel();

    final outcome = await future.timeout(const Duration(seconds: 5));
    expect(outcome.status, PipelineStatus.cancelled);
    expect(service.isRunning, isFalse);
  });

  test('buildArgs 支持直链播客元数据参数并保持旧参数不变', () {
    final basic = PipelineService.buildArgs(
      url: 'https://www.bilibili.com/video/BV1xx411c7mD',
      page: 2,
      skipTranslate: true,
      phone: true,
    );
    expect(basic, [
      '-u',
      'main.py',
      'https://www.bilibili.com/video/BV1xx411c7mD',
      '--no-open',
      '-p',
      '2',
      '--skip-translate',
      '--phone',
    ]);

    final direct = PipelineService.buildArgs(
      url: 'https://cdn.example.com/ep1.mp3',
      skipTranslate: false,
      phone: false,
      directAudio: true,
      title: 'Why do we procrastinate?',
      series: '6 Minute English',
      feedUrl: 'https://example.com/feed.rss',
      guid: 'ep-guid-1',
    );
    expect(direct, [
      '-u',
      'main.py',
      'https://cdn.example.com/ep1.mp3',
      '--no-open',
      '--direct-audio',
      '--title',
      'Why do we procrastinate?',
      '--series',
      '6 Minute English',
      '--feed-url',
      'https://example.com/feed.rss',
      '--guid',
      'ep-guid-1',
    ]);

    final clipped = PipelineService.buildArgs(
      url: 'https://cdn.example.com/ep1.mp3',
      skipTranslate: false,
      phone: true,
      directAudio: true,
      clipStartSeconds: 12.5,
      clipEndSeconds: 60,
      resume: true,
    );
    expect(
      clipped,
      containsAllInOrder(['--start', '12.5', '--end', '60.0', '--resume']),
    );
  });

  test('AppState.findGeneratedEpisode 按 guid 或 url 匹配已生成剧集', () {
    const config = AppConfig(
      bilisubRoot: r'D:\__nonexistent__',
      outputDir: r'D:\__nonexistent__\output',
      whisperModel: 'large-v3',
      chatModel: 'deepseek-chat',
    );
    final app = AppState(config);
    final ep = Episode(
      dirPath: r'D:\out\6Min\Ep1',
      series: '6Min',
      folder: 'Ep1',
      sentencesPath: r'D:\out\6Min\Ep1\sentences.json',
      translatedPath: r'D:\out\6Min\Ep1\translated.json',
      audioPath: r'D:\out\6Min\Ep1\audio.mp3',
      updatedAt: DateTime(2026, 12, 1),
      sourceUrl: 'https://cdn.example.com/ep1.mp3',
      sourceGuid: 'guid-1',
    );
    app.episodes = [ep];

    expect(app.findGeneratedEpisode(sourceGuid: 'guid-1'), same(ep));
    expect(
      app.findGeneratedEpisode(sourceUrl: 'https://cdn.example.com/ep1.mp3'),
      same(ep),
    );
    expect(app.findGeneratedEpisode(sourceGuid: 'missing'), isNull);
  });
}
