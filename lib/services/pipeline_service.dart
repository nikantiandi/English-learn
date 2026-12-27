import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../config.dart';
import '../models.dart';
import 'python_process_env.dart';

enum PipelineStatus { success, failure, cancelled }

class PipelineOutcome {
  const PipelineOutcome(this.status, [this.message = '']);

  final PipelineStatus status;
  final String message;
}

class PipelineException implements Exception {
  PipelineException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 调用 D:\BiliSub 的 Python 管线，逐行回传 stdout / stderr。
class PipelineService {
  PipelineService({
    required this.bilisubRoot,
    this.configPath,
    this.pythonExeOverride,
    this.activeApiKeyLoader,
    this.rawProxyUrlLoader,
    this.proxyModeLoader,
  });

  final String bilisubRoot;
  final String? configPath;
  final String? pythonExeOverride;
  final Future<String?> Function()? activeApiKeyLoader;
  final Future<String> Function()? rawProxyUrlLoader;
  final Future<ProxyMode> Function()? proxyModeLoader;

  Process? _process;
  bool _running = false;
  bool _cancelled = false;

  bool get isRunning => _running || _process != null;

  String get pythonExe =>
      pythonExeOverride ?? AppConfig.resolvePythonExe(bilisubRoot);
  String get mainPy => p.join(bilisubRoot, 'main.py');

  static List<String> buildArgs({
    required String url,
    required bool skipTranslate,
    required bool phone,
    int? page,
    bool directAudio = false,
    String? title,
    String? series,
    String? feedUrl,
    String? guid,
    double? clipStartSeconds,
    double? clipEndSeconds,
    bool resume = false,
  }) {
    final args = <String>['-u', 'main.py', '--no-open'];
    if (page != null) {
      args.add('--page=$page');
    }
    if (skipTranslate) args.add('--skip-translate');
    if (phone) args.add('--phone');
    if (directAudio) args.add('--direct-audio');
    if (title != null && title.trim().isNotEmpty) {
      args.add('--title=${title.trim()}');
    }
    if (series != null && series.trim().isNotEmpty) {
      args.add('--series=${series.trim()}');
    }
    if (feedUrl != null && feedUrl.trim().isNotEmpty) {
      args.add('--feed-url=${feedUrl.trim()}');
    }
    if (guid != null && guid.trim().isNotEmpty) {
      args.add('--guid=${guid.trim()}');
    }
    if (clipStartSeconds != null) {
      args.add('--start=$clipStartSeconds');
    }
    if (clipEndSeconds != null) {
      args.add('--end=$clipEndSeconds');
    }
    if (resume) args.add('--resume');
    args
      ..add('--')
      ..add(url);
    return args;
  }

  Future<PipelineOutcome> run({
    required String url,
    required bool skipTranslate,
    required bool phone,
    int? page,
    bool directAudio = false,
    String? title,
    String? series,
    String? feedUrl,
    String? guid,
    double? clipStartSeconds,
    double? clipEndSeconds,
    bool resume = false,
    required void Function(String line, bool isError) onLog,
  }) async {
    if (_running || _process != null) {
      throw PipelineException('已有任务正在运行');
    }
    if (!File(pythonExe).existsSync()) {
      throw PipelineException('找不到 Python 运行环境：$pythonExe');
    }
    if (!File(mainPy).existsSync()) {
      throw PipelineException('找不到 BiliSub 入口：$mainPy');
    }

    _running = true;
    _cancelled = false;
    StreamSubscription<String>? stdoutSub;
    StreamSubscription<String>? stderrSub;
    try {
      final args = buildArgs(
        url: url,
        page: page,
        skipTranslate: skipTranslate,
        phone: phone,
        directAudio: directAudio,
        title: title,
        series: series,
        feedUrl: feedUrl,
        guid: guid,
        clipStartSeconds: clipStartSeconds,
        clipEndSeconds: clipEndSeconds,
        resume: resume,
      );

      final apiKey = skipTranslate ? null : await activeApiKeyLoader?.call();
      final proxyUrl = await rawProxyUrlLoader?.call();
      final proxyMode = await proxyModeLoader?.call();
      if (_cancelled) {
        return const PipelineOutcome(PipelineStatus.cancelled, '已停止');
      }

      final environment = buildPythonProcessEnvironment(
        configPath: configPath,
        apiKey: apiKey,
        includeApiKey: !skipTranslate,
        proxyUrl: proxyUrl,
        proxyMode: proxyMode,
        setDefaultHfEndpoint: true,
      );

      Process process;
      try {
        process = await Process.start(
          pythonExe,
          args,
          workingDirectory: bilisubRoot,
          environment: environment,
        );
      } catch (error) {
        throw PipelineException('无法启动 Python 进程：$error');
      }
      _process = process;

      if (_cancelled) {
        await _terminateProcess(process);
        await process.exitCode.timeout(
          const Duration(seconds: 2),
          onTimeout: () => -1,
        );
        return const PipelineOutcome(PipelineStatus.cancelled, '已停止');
      }

      final tail = <String>[];
      final stdoutTail = <String>[];
      final stdoutDone = Completer<void>();
      final stderrDone = Completer<void>();

      stdoutSub = _lines(process.stdout).listen(
        (line) {
          stdoutTail.add(line);
          if (stdoutTail.length > 40) stdoutTail.removeAt(0);
          onLog(line, false);
        },
        onDone: () {
          if (!stdoutDone.isCompleted) stdoutDone.complete();
        },
        onError: (_) {
          if (!stdoutDone.isCompleted) stdoutDone.complete();
        },
      );
      stderrSub = _lines(process.stderr).listen(
        (line) {
          tail.add(line);
          if (tail.length > 40) tail.removeAt(0);
          onLog(line, true);
        },
        onDone: () {
          if (!stderrDone.isCompleted) stderrDone.complete();
        },
        onError: (_) {
          if (!stderrDone.isCompleted) stderrDone.complete();
        },
      );

      final exitCode = await process.exitCode;
      final drainTimeout = _cancelled
          ? const Duration(milliseconds: 100)
          : const Duration(seconds: 2);
      await Future.wait([stdoutDone.future, stderrDone.future])
          .timeout(drainTimeout, onTimeout: () => const <void>[]);

      if (_cancelled) {
        return const PipelineOutcome(PipelineStatus.cancelled, '已停止');
      }
      if (exitCode != 0) {
        final message = extractFailureMessage(
          stdoutTail: stdoutTail,
          stderrTail: tail,
          exitCode: exitCode,
        );
        return PipelineOutcome(PipelineStatus.failure, message);
      }
      return const PipelineOutcome(PipelineStatus.success);
    } finally {
      await stdoutSub?.cancel();
      await stderrSub?.cancel();
      _process = null;
      _running = false;
    }
  }

  /// 优先提取后端翻译好的 `[失败]` 中文摘要，其次回退到 stderr 末尾或退出码。
  static String extractFailureMessage({
    required List<String> stdoutTail,
    required List<String> stderrTail,
    required int exitCode,
  }) {
    for (final line in stdoutTail.reversed) {
      if (line.contains('[失败]')) {
        return line.replaceFirst(RegExp(r'^.*\[失败\]\s*'), '').trim();
      }
    }
    if (stderrTail.isNotEmpty) {
      return stderrTail.last;
    }
    if (stdoutTail.isNotEmpty) {
      return stdoutTail.last;
    }
    return '进程退出码 $exitCode';
  }

  Future<void> cancel() async {
    _cancelled = true;
    final process = _process;
    if (process == null) return;
    await _terminateProcess(process);
  }

  /// 应用退出阶段同步结束仍在运行的子进程树，避免留下孤立 Python / FFmpeg 进程。
  void cancelSync() {
    _cancelled = true;
    final process = _process;
    if (process == null) return;
    if (Platform.isWindows) {
      try {
        Process.runSync('taskkill', [
          '/PID',
          '${process.pid}',
          '/T',
          '/F',
        ], runInShell: false);
      } catch (_) {
        // 回退到直接杀主进程。
      }
    }
    try {
      process.kill();
    } catch (_) {
      // 进程可能已结束。
    }
  }

  Future<void> _terminateProcess(Process process) async {
    if (Platform.isWindows) {
      try {
        await Process.run('taskkill', [
          '/PID',
          '${process.pid}',
          '/T',
          '/F',
        ], runInShell: false);
      } catch (_) {
        // 回退到直接杀主进程。
      }
    }
    try {
      process.kill();
    } catch (_) {
      // 进程可能已结束。
    }
  }

  /// Python 的翻译进度用 \r 刷新，这里同时按 \r 和 \n 切行。
  Stream<String> _lines(Stream<List<int>> bytes) async* {
    final buffer = StringBuffer();
    await for (final chunk in bytes.transform(
      const Utf8Decoder(allowMalformed: true),
    )) {
      for (var i = 0; i < chunk.length; i++) {
        final char = chunk[i];
        if (char == '\n' || char == '\r') {
          final line = buffer.toString().trimRight();
          buffer.clear();
          if (line.trim().isNotEmpty) yield line;
        } else {
          buffer.write(char);
        }
      }
    }
    final rest = buffer.toString().trimRight();
    if (rest.trim().isNotEmpty) yield rest;
  }
}
