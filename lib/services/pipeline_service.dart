import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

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
  PipelineService({required this.bilisubRoot, this.pythonExeOverride});

  final String bilisubRoot;
  final String? pythonExeOverride;

  Process? _process;
  StreamSubscription<String>? _stdoutSub;
  StreamSubscription<String>? _stderrSub;
  bool _cancelled = false;

  bool get isRunning => _process != null;

  String get pythonExe =>
      pythonExeOverride ??
      p.join(bilisubRoot, '.venv', 'Scripts', 'python.exe');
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
    final args = <String>['-u', 'main.py', url, '--no-open'];
    if (page != null) {
      args
        ..add('-p')
        ..add('$page');
    }
    if (skipTranslate) args.add('--skip-translate');
    if (phone) args.add('--phone');
    if (directAudio) args.add('--direct-audio');
    if (title != null && title.trim().isNotEmpty) {
      args
        ..add('--title')
        ..add(title.trim());
    }
    if (series != null && series.trim().isNotEmpty) {
      args
        ..add('--series')
        ..add(series.trim());
    }
    if (feedUrl != null && feedUrl.trim().isNotEmpty) {
      args
        ..add('--feed-url')
        ..add(feedUrl.trim());
    }
    if (guid != null && guid.trim().isNotEmpty) {
      args
        ..add('--guid')
        ..add(guid.trim());
    }
    if (clipStartSeconds != null) {
      args
        ..add('--start')
        ..add('$clipStartSeconds');
    }
    if (clipEndSeconds != null) {
      args
        ..add('--end')
        ..add('$clipEndSeconds');
    }
    if (resume) args.add('--resume');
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
    if (_process != null) {
      throw PipelineException('已有任务正在运行');
    }
    if (!File(pythonExe).existsSync()) {
      throw PipelineException('找不到 Python 运行环境：$pythonExe');
    }
    if (!File(mainPy).existsSync()) {
      throw PipelineException('找不到 BiliSub 入口：$mainPy');
    }

    _cancelled = false;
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

    final environment = Map<String, String>.from(Platform.environment)
      ..['PYTHONIOENCODING'] = 'utf-8'
      ..['PYTHONUTF8'] = '1'
      ..['HF_ENDPOINT'] = 'https://hf-mirror.com';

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

    final tail = <String>[];
    final stdoutTail = <String>[];
    final stdoutDone = Completer<void>();
    final stderrDone = Completer<void>();

    final stdoutSub = _lines(process.stdout).listen(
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
    final stderrSub = _lines(process.stderr).listen(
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
    _stdoutSub = stdoutSub;
    _stderrSub = stderrSub;

    final exitCode = await process.exitCode;
    await Future.wait([stdoutDone.future, stderrDone.future])
        .timeout(const Duration(seconds: 2), onTimeout: () => const <void>[]);
    await stdoutSub.cancel();
    await stderrSub.cancel();
    _stdoutSub = null;
    _stderrSub = null;
    _process = null;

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
    try {
      await Process.run('taskkill', [
        '/PID',
        '${process.pid}',
        '/T',
        '/F',
      ], runInShell: false);
    } catch (_) {
      process.kill();
    }
    try {
      process.kill();
    } catch (_) {
      // 进程可能已结束。
    }
    await _stdoutSub?.cancel();
    await _stderrSub?.cancel();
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
