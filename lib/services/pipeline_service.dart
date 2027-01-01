import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../config.dart';
import '../models.dart';
import 'python_process_env.dart';
import 'windows_job_object.dart';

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
///
/// 当后端 `main.py` 支持 `--worker` 常驻模式且 [usePersistentWorker] 为 true 时，
/// 自动复用同一个 Python 进程与已加载的 Whisper 模型，连续任务跳过 3GB 模型冷启动，
/// 空闲超时后由后端自动卸载模型并退出。
class PipelineService {
  PipelineService({
    required this.bilisubRoot,
    this.configPath,
    this.pythonExeOverride,
    this.activeApiKeyLoader,
    this.rawProxyUrlLoader,
    this.proxyModeLoader,
    this.usePersistentWorker = true,
    this.workerIdleTimeoutSeconds = 300,
  });

  static const String workerEventPrefix = '__BILISUB_WORKER_EVENT__ ';
  static const List<String> _workerControlledEnvKeys = <String>[
    'ENGLISH_LEARN_CONFIG_PATH',
    'DEEPSEEK_API_KEY',
    'ENGLISH_LEARN_PROXY_URL',
    'HTTP_PROXY',
    'HTTPS_PROXY',
    'ALL_PROXY',
    'NO_PROXY',
    'http_proxy',
    'https_proxy',
    'all_proxy',
    'no_proxy',
    'HF_ENDPOINT',
  ];

  final String bilisubRoot;
  final String? configPath;
  final String? pythonExeOverride;
  final Future<String?> Function()? activeApiKeyLoader;
  final Future<String> Function()? rawProxyUrlLoader;
  final Future<ProxyMode> Function()? proxyModeLoader;
  final bool usePersistentWorker;
  final int workerIdleTimeoutSeconds;
  void Function()? onWorkerStateChanged;

  void _notifyWorkerStateChanged() {
    onWorkerStateChanged?.call();
  }

  // 一次性模式子进程引用
  Process? _process;

  // 常驻热启动 Worker 进程状态
  Process? _workerProcess;
  // ignore: cancel_subscriptions
  StreamSubscription<String>? _workerStdoutSub;
  // ignore: cancel_subscriptions
  StreamSubscription<String>? _workerStderrSub;
  Completer<void>? _workerReadyCompleter;
  bool _workerReady = false;
  int _taskSeq = 0;

  // 当前在 Worker 中运行的任务回调与完成器
  String? _activeWorkerTaskId;
  void Function(String line, bool isError)? _activeWorkerOnLog;
  List<String> _activeWorkerStdoutTail = <String>[];
  List<String> _activeWorkerStderrTail = <String>[];
  Completer<PipelineOutcome>? _activeWorkerTaskCompleter;

  // main.py worker 能力探测缓存
  int? _cachedMainPyMtimeMs;
  bool? _cachedSupportsWorker;

  bool _running = false;
  bool _cancelled = false;

  bool get isRunning => _running || _process != null;
  bool get hasWarmWorker => _workerProcess != null && _workerReady;
  int? get activeWorkerPid => _workerProcess?.pid;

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

  bool _supportsPersistentWorker() {
    if (!usePersistentWorker) return false;
    final file = File(mainPy);
    if (!file.existsSync()) return false;
    try {
      final mtime = file.lastModifiedSync().millisecondsSinceEpoch;
      if (_cachedMainPyMtimeMs == mtime && _cachedSupportsWorker != null) {
        return _cachedSupportsWorker!;
      }
      final source = file.readAsStringSync();
      final supported =
          source.contains('--worker') && source.contains(workerEventPrefix.trim());
      _cachedMainPyMtimeMs = mtime;
      _cachedSupportsWorker = supported;
      return supported;
    } catch (_) {
      return false;
    }
  }

  Map<String, String> _buildWorkerEnvPatch(Map<String, String> environment) {
    return <String, String>{
      for (final key in _workerControlledEnvKeys) key: environment[key] ?? '',
    };
  }

  Future<void> _ensureWorkerStarted(Map<String, String> environment) async {
    if (_workerProcess != null && _workerReady) return;
    if (_workerProcess != null && _workerReadyCompleter != null) {
      await _workerReadyCompleter!.future.timeout(
        const Duration(seconds: 15),
        onTimeout: () => throw PipelineException('常驻转写服务启动超时'),
      );
      return;
    }

    final readyCompleter = Completer<void>();
    _workerReadyCompleter = readyCompleter;
    _workerReady = false;

    final args = <String>[
      '-u',
      'main.py',
      '--worker',
      '--idle-timeout=$workerIdleTimeoutSeconds',
    ];
    Process process;
    try {
      process = await Process.start(
        pythonExe,
        args,
        workingDirectory: bilisubRoot,
        environment: environment,
      );
    } catch (error) {
      _workerReadyCompleter = null;
      throw PipelineException('无法启动 Python 常驻进程：$error');
    }

    _workerProcess = process;
    WindowsProcessJobGuard.instance.attachProcess(process.pid);
    _workerStdoutSub = _lines(process.stdout).listen(
      (line) => _handleWorkerStdout(process, line),
      onError: (_) {},
    );
    _workerStderrSub = _lines(process.stderr).listen(
      (line) => _handleWorkerStderr(process, line),
      onError: (_) {},
    );

    unawaited(
      process.exitCode.then((exitCode) {
        if (!identical(_workerProcess, process)) return;
        _handleWorkerExited(process, exitCode);
      }),
    );

    try {
      await readyCompleter.future.timeout(
        const Duration(seconds: 15),
        onTimeout: () {
          unawaited(_terminateProcess(process));
          throw PipelineException('常驻转写服务启动超时');
        },
      );
    } catch (error) {
      if (identical(_workerProcess, process)) {
        await _cleanupWorkerHandles(process);
      }
      rethrow;
    }
  }

  void _handleWorkerStdout(Process process, String line) {
    if (!identical(_workerProcess, process)) return;
    if (line.startsWith(workerEventPrefix)) {
      final rawJson = line.substring(workerEventPrefix.length).trim();
      try {
        final decoded = jsonDecode(rawJson);
        if (decoded is Map<String, dynamic>) {
          _handleWorkerEvent(decoded);
          return;
        }
      } catch (_) {
        // 无法解析的帧退化为普通日志。
      }
    }
    _activeWorkerStdoutTail.add(line);
    if (_activeWorkerStdoutTail.length > 40) {
      _activeWorkerStdoutTail.removeAt(0);
    }
    _activeWorkerOnLog?.call(line, false);
  }

  void _handleWorkerStderr(Process process, String line) {
    if (!identical(_workerProcess, process)) return;
    _activeWorkerStderrTail.add(line);
    if (_activeWorkerStderrTail.length > 40) {
      _activeWorkerStderrTail.removeAt(0);
    }
    _activeWorkerOnLog?.call(line, true);
  }

  void _handleWorkerEvent(Map<String, dynamic> event) {
    final kind = event['event']?.toString() ?? '';
    switch (kind) {
      case 'ready':
        _workerReady = true;
        _notifyWorkerStateChanged();
        final ready = _workerReadyCompleter;
        if (ready != null && !ready.isCompleted) {
          ready.complete();
        }
      case 'done':
        final id = event['id']?.toString() ?? '';
        final completer = _activeWorkerTaskCompleter;
        if (completer == null || completer.isCompleted) return;
        if (_activeWorkerTaskId != null &&
            id.isNotEmpty &&
            id != _activeWorkerTaskId) {
          return;
        }
        final ok = event['ok'] == true;
        if (ok) {
          completer.complete(const PipelineOutcome(PipelineStatus.success));
        } else {
          final err = (event['error']?.toString() ?? '').trim();
          final message = err.isNotEmpty
              ? err
              : extractFailureMessage(
                  stdoutTail: _activeWorkerStdoutTail,
                  stderrTail: _activeWorkerStderrTail,
                  exitCode: 1,
                );
          completer.complete(PipelineOutcome(PipelineStatus.failure, message));
        }
      case 'idle_exit':
      case 'shutdown':
        _workerReady = false;
        _notifyWorkerStateChanged();
      default:
        break;
    }
  }

  void _handleWorkerExited(Process process, int exitCode) {
    final ready = _workerReadyCompleter;
    if (ready != null && !ready.isCompleted) {
      ready.completeError(
        PipelineException(
          extractFailureMessage(
            stdoutTail: _activeWorkerStdoutTail,
            stderrTail: _activeWorkerStderrTail,
            exitCode: exitCode,
          ),
        ),
      );
    }
    final taskCompleter = _activeWorkerTaskCompleter;
    if (taskCompleter != null && !taskCompleter.isCompleted) {
      if (_cancelled) {
        taskCompleter.complete(
          const PipelineOutcome(PipelineStatus.cancelled, '已停止'),
        );
      } else {
        final message = extractFailureMessage(
          stdoutTail: _activeWorkerStdoutTail,
          stderrTail: _activeWorkerStderrTail,
          exitCode: exitCode,
        );
        taskCompleter.complete(
          PipelineOutcome(PipelineStatus.failure, message),
        );
      }
    }
    unawaited(_cleanupWorkerHandles(process));
  }

  Future<void> _cleanupWorkerHandles(Process process) async {
    if (!identical(_workerProcess, process)) return;
    _workerProcess = null;
    _workerReady = false;
    _workerReadyCompleter = null;
    _notifyWorkerStateChanged();
    final stdoutSub = _workerStdoutSub;
    final stderrSub = _workerStderrSub;
    _workerStdoutSub = null;
    _workerStderrSub = null;
    await stdoutSub?.cancel();
    await stderrSub?.cancel();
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
    try {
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

      if (_supportsPersistentWorker()) {
        return await _runViaPersistentWorker(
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
          environment: environment,
          onLog: onLog,
        );
      }

      return await _runOneShotProcess(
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
        environment: environment,
        onLog: onLog,
      );
    } finally {
      _running = false;
    }
  }

  Future<PipelineOutcome> _runViaPersistentWorker({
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
    required Map<String, String> environment,
    required void Function(String line, bool isError) onLog,
  }) async {
    _activeWorkerOnLog = onLog;
    _activeWorkerStdoutTail = <String>[];
    _activeWorkerStderrTail = <String>[];
    final taskId = 'task-${++_taskSeq}';
    _activeWorkerTaskId = taskId;
    final completer = Completer<PipelineOutcome>();
    _activeWorkerTaskCompleter = completer;

    try {
      await _ensureWorkerStarted(environment);
      if (_cancelled) {
        return const PipelineOutcome(PipelineStatus.cancelled, '已停止');
      }
      final worker = _workerProcess;
      if (worker == null) {
        throw PipelineException('常驻转写服务未就绪');
      }

      final payload = <String, Object?>{
        'cmd': 'run',
        'id': taskId,
        'url': url,
        'page': page,
        'skip_translate': skipTranslate,
        'phone': phone,
        'direct_audio': directAudio,
        'title': title?.trim(),
        'series': series?.trim(),
        'feed_url': feedUrl?.trim(),
        'guid': guid?.trim(),
        'start': clipStartSeconds,
        'end': clipEndSeconds,
        'resume': resume,
        'env': _buildWorkerEnvPatch(environment),
      };

      try {
        worker.stdin.writeln(jsonEncode(payload));
        await worker.stdin.flush();
      } catch (error) {
        await _terminateProcess(worker);
        await _cleanupWorkerHandles(worker);
        throw PipelineException('向常驻转写服务发送任务失败：$error');
      }

      return await completer.future;
    } finally {
      _activeWorkerTaskId = null;
      _activeWorkerOnLog = null;
      _activeWorkerTaskCompleter = null;
    }
  }

  Future<PipelineOutcome> _runOneShotProcess({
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
    required Map<String, String> environment,
    required void Function(String line, bool isError) onLog,
  }) async {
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
      WindowsProcessJobGuard.instance.attachProcess(process.pid);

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
      await Future.wait([
        stdoutDone.future,
        stderrDone.future,
      ]).timeout(drainTimeout, onTimeout: () => const <void>[]);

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
    if (process != null) {
      await _terminateProcess(process);
    }
    final worker = _workerProcess;
    if (worker != null && _running) {
      await _terminateProcess(worker);
      await worker.exitCode.timeout(
        const Duration(seconds: 2),
        onTimeout: () => -1,
      );
      await _cleanupWorkerHandles(worker);
    }
  }

  /// 优雅关闭空闲中的常驻 Worker 进程，释放 Whisper 模型占用。
  Future<void> shutdownWorker() async {
    final worker = _workerProcess;
    if (worker == null) return;
    try {
      worker.stdin.writeln(jsonEncode({'cmd': 'shutdown'}));
      await worker.stdin.flush();
      await worker.exitCode.timeout(const Duration(seconds: 3));
    } catch (_) {
      await _terminateProcess(worker);
    } finally {
      await _cleanupWorkerHandles(worker);
    }
  }

  /// 应用退出阶段同步结束仍在运行的子进程树（含常驻 Worker），避免留下孤立 Python / FFmpeg 进程。
  void cancelSync() {
    _cancelled = true;
    final process = _process;
    final worker = _workerProcess;
    _process = null;
    _workerProcess = null;
    _workerReady = false;
    final targets = <Process>[?process, ?worker];
    for (final target in targets) {
      if (Platform.isWindows) {
        try {
          Process.runSync('taskkill', [
            '/PID',
            '${target.pid}',
            '/T',
            '/F',
          ], runInShell: false);
        } catch (_) {
          // 回退到直接杀主进程。
        }
      }
      try {
        target.kill();
      } catch (_) {
        // 进程可能已结束。
      }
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
