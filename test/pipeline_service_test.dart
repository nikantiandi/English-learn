import 'dart:async';
import 'dart:io';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/models.dart';
import 'package:bilisub_studio/services/pipeline_service.dart';
import 'package:bilisub_studio/services/python_process_env.dart';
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
    final watch = Stopwatch()..start();
    await service.cancel();

    final outcome = await future.timeout(const Duration(seconds: 5));
    watch.stop();
    expect(outcome.status, PipelineStatus.cancelled);
    expect(service.isRunning, isFalse);
    expect(watch.elapsedMilliseconds, lessThan(1500));
  });

  test('在启动前等待配置阶段调用 cancel() 不会泄漏子进程且立即返回 cancelled', () async {
    final pythonSrc = File(r'D:\BiliSub\.venv\Scripts\python.exe');
    if (!pythonSrc.existsSync()) return;

    final dir = await Directory.systemTemp.createTemp('pipeline_early_cancel_');
    addTearDown(() => dir.delete(recursive: true));
    final marker = File(p.join(dir.path, 'started.txt'));
    await File(p.join(dir.path, 'main.py')).writeAsString(
      'from pathlib import Path\n'
      'Path(r"${marker.path}").write_text("ran")\n',
    );

    final gate = Completer<String?>();
    final service = PipelineService(
      bilisubRoot: dir.path,
      pythonExeOverride: pythonSrc.path,
      activeApiKeyLoader: () => gate.future,
    );

    final runFuture = service.run(
      url: 'https://example.com',
      skipTranslate: false,
      phone: false,
      onLog: (_, _) {},
    );
    expect(service.isRunning, isTrue);

    await service.cancel();
    gate.complete(null);

    final outcome = await runFuture.timeout(const Duration(seconds: 3));
    expect(outcome.status, PipelineStatus.cancelled);
    expect(service.isRunning, isFalse);
    expect(await marker.exists(), isFalse);
  });

  test('buildArgs 使用 --flag=value 与 -- 分隔符防止选项注入并保留元数据', () {
    final basic = PipelineService.buildArgs(
      url: 'https://www.bilibili.com/video/BV1xx411c7mD',
      page: 2,
      skipTranslate: true,
      phone: true,
    );
    expect(basic, [
      '-u',
      'main.py',
      '--no-open',
      '--page=2',
      '--skip-translate',
      '--phone',
      '--',
      'https://www.bilibili.com/video/BV1xx411c7mD',
    ]);

    final direct = PipelineService.buildArgs(
      url: '--weird-leading-dash.mp3',
      skipTranslate: false,
      phone: false,
      directAudio: true,
      title: '--gui',
      series: '-p 99',
      feedUrl: 'https://example.com/feed.rss',
      guid: '-guid-1',
    );
    expect(direct, [
      '-u',
      'main.py',
      '--no-open',
      '--direct-audio',
      '--title=--gui',
      '--series=-p 99',
      '--feed-url=https://example.com/feed.rss',
      '--guid=-guid-1',
      '--',
      '--weird-leading-dash.mp3',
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
      containsAllInOrder([
        '--start=12.5',
        '--end=60.0',
        '--resume',
        '--',
        'https://cdn.example.com/ep1.mp3',
      ]),
    );
  });

  test('buildPythonProcessEnvironment 仅通过 ENGLISH_LEARN_PROXY_URL 传代理且直连清理继承代理', () {
    final customEnv = buildPythonProcessEnvironment(
      baseEnvironment: {'HF_ENDPOINT': 'https://custom.hf'},
      apiKey: 'sk-secret',
      includeApiKey: true,
      proxyUrl: 'socks5://u:p@127.0.0.1:7890',
      proxyMode: ProxyMode.custom,
      setDefaultHfEndpoint: true,
    );
    expect(customEnv['DEEPSEEK_API_KEY'], 'sk-secret');
    expect(customEnv['ENGLISH_LEARN_PROXY_URL'], 'socks5://u:p@127.0.0.1:7890');
    expect(customEnv.containsKey('HTTP_PROXY'), isFalse);
    expect(customEnv.containsKey('HTTPS_PROXY'), isFalse);
    expect(customEnv['HF_ENDPOINT'], 'https://custom.hf');

    final directEnv = buildPythonProcessEnvironment(
      baseEnvironment: {
        'HTTP_PROXY': 'http://127.0.0.1:8888',
        'HTTPS_PROXY': 'http://127.0.0.1:8888',
        'http_proxy': 'http://127.0.0.1:8888',
        'DEEPSEEK_API_KEY': 'stale-key',
      },
      apiKey: 'sk-secret',
      includeApiKey: false,
      proxyUrl: 'http://127.0.0.1:7890',
      proxyMode: ProxyMode.none,
    );
    expect(directEnv.containsKey('HTTP_PROXY'), isFalse);
    expect(directEnv.containsKey('HTTPS_PROXY'), isFalse);
    expect(directEnv.containsKey('http_proxy'), isFalse);
    expect(directEnv.containsKey('ENGLISH_LEARN_PROXY_URL'), isFalse);
    expect(directEnv.containsKey('DEEPSEEK_API_KEY'), isFalse);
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
