import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;

import 'app_paths.dart';
import 'atomic_file_writer.dart';

Uint8List _buildDiagnosticZipBytes({
  required String logDirPath,
  required Map<String, Object?> metadata,
}) {
  final archive = Archive();
  final dir = Directory(logDirPath);
  if (dir.existsSync()) {
    for (final fileName in const [
      'app.log',
      'app.older.log',
      'native-crash.log',
    ]) {
      final file = File(p.join(dir.path, fileName));
      if (!file.existsSync()) continue;
      final text = file.readAsStringSync();
      final safeBytes = utf8.encode(AppLogger.redactSensitive(text));
      archive.addFile(ArchiveFile(fileName, safeBytes.length, safeBytes));
    }
  }

  final metaBytes = utf8.encode(
    const JsonEncoder.withIndent('  ').convert(metadata),
  );
  archive.addFile(ArchiveFile('diagnostics.json', metaBytes.length, metaBytes));
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

/// 把未处理的界面/异步错误写到用户目录，避免闪退后没有任何线索。
///
/// 普通日志通过微任务微批异步串行落盘，避免异常风暴阻塞 UI 线程；
/// 致命错误或诊断导出前可同步落盘或调用 [flush]。
/// 只记录异常和堆栈，不记录配置内容，避免把 API Key 等敏感信息写进日志。
class AppLogger {
  AppLogger({
    this.baseDir,
    @visibleForTesting this.maxBytes = _defaultMaxBytes,
    @visibleForTesting bool? suppressInTests,
  }) : _suppressInTests = suppressInTests ?? (baseDir == null);

  static final AppLogger instance = AppLogger();

  static const _defaultMaxBytes = 1024 * 1024;
  final String? baseDir;
  @visibleForTesting
  final int maxBytes;
  final bool _suppressInTests;

  bool get _isSuppressed =>
      _suppressInTests && Platform.environment.containsKey('FLUTTER_TEST');

  final List<String> _pendingEntries = <String>[];
  Future<void> _writeChain = Future<void>.value();
  bool _drainScheduled = false;

  String get logDirectory {
    final base = AppPaths.resolveDataDirectory(override: baseDir);
    return p.join(base, 'logs');
  }

  String get logPath => p.join(logDirectory, 'app.log');

  static void write(String source, Object error, [StackTrace? stack]) {
    instance.log(source, error, stack);
  }

  static void writeSync(String source, Object error, [StackTrace? stack]) {
    instance.logSync(source, error, stack);
  }

  static final RegExp _proxyCredentialPattern = RegExp(
    r'((?:https?|socks4a?|socks5h?)://)([^@\s/]+@)',
    caseSensitive: false,
  );
  static final RegExp _bearerTokenPattern = RegExp(
    r'(Bearer\s+)[A-Za-z0-9._~+/=-]{6,}',
    caseSensitive: false,
  );
  static final RegExp _apiKeyPattern = RegExp(r'\bsk-[A-Za-z0-9_-]{8,}');

  /// 清理日志文本中的代理凭据、Bearer Token 与常见 API Key。
  static String redactSensitive(String input) {
    return input
        .replaceAllMapped(_proxyCredentialPattern, (m) => '${m[1]}***@')
        .replaceAllMapped(_bearerTokenPattern, (m) => '${m[1]}***')
        .replaceAll(_apiKeyPattern, 'sk-***');
  }

  /// 确保日志目录存在并返回其路径。
  Future<Directory> ensureLogDirectory() async {
    final directory = Directory(logDirectory);
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  /// 等待所有已排队的异步日志写入完成。
  Future<void> flush() async {
    while (_pendingEntries.isNotEmpty) {
      await _enqueueDrain();
    }
    await _writeChain;
  }

  /// 将脱敏后的运行日志、历史日志、原生崩溃日志和基础环境信息打包为 `.zip`。
  Future<File> exportDiagnosticBundle(
    String targetZipPath, {
    Map<String, Object?> extraInfo = const {},
  }) async {
    await flush();
    final dirPath = logDirectory;
    final metadata = <String, Object?>{
      'exportedAt': DateTime.now().toIso8601String(),
      'os': Platform.operatingSystem,
      'osVersion': Platform.operatingSystemVersion,
      'dartVersion': Platform.version,
      'numberOfProcessors': Platform.numberOfProcessors,
      ...extraInfo,
    };
    final encoded = await Isolate.run(
      () => _buildDiagnosticZipBytes(logDirPath: dirPath, metadata: metadata),
    );
    final output = File(targetZipPath);
    await output.parent.create(recursive: true);
    final tempFile = File('$targetZipPath.tmp');
    try {
      await tempFile.writeAsBytes(encoded, flush: true);
      await atomicReplaceFile(tempFile.path, output.path);
    } catch (_) {
      try {
        if (await tempFile.exists()) await tempFile.delete();
      } catch (_) {}
      rethrow;
    }
    return output;
  }

  /// 非阻塞记录日志：同一同步周期内的多条日志会合并为一次异步追加写盘。
  void log(String source, Object error, [StackTrace? stack]) {
    if (_isSuppressed) return;
    try {
      _pendingEntries.add(_formatEntry(source, error, stack));
      _scheduleDrain();
    } catch (_) {
      // 日志写入失败不能反过来影响应用。
    }
  }

  /// 同步刷盘记录日志（用于致命异常或测试立即断言场景），同时把待写队列一并落盘。
  void logSync(String source, Object error, [StackTrace? stack]) {
    if (_isSuppressed) return;
    try {
      _pendingEntries.add(_formatEntry(source, error, stack));
      final batch = _pendingEntries.join();
      _pendingEntries.clear();
      _writeBatchSync(batch);
    } catch (_) {
      // 日志写入失败不能反过来影响应用。
    }
  }

  String _formatEntry(String source, Object error, [StackTrace? stack]) {
    final time = DateTime.now().toIso8601String();
    final safeError = redactSensitive('$error');
    final buffer = StringBuffer()..writeln('[$time] [$source] $safeError');
    if (stack != null) buffer.writeln(redactSensitive('$stack'));
    buffer.writeln();
    return buffer.toString();
  }

  void _scheduleDrain() {
    if (_drainScheduled) return;
    _drainScheduled = true;
    unawaited(
      Future<void>.microtask(() {
        _drainScheduled = false;
        return _enqueueDrain();
      }),
    );
  }

  Future<void> _enqueueDrain() {
    if (_pendingEntries.isEmpty) return _writeChain;
    final batch = _pendingEntries.join();
    _pendingEntries.clear();
    _writeChain = _writeChain.then((_) => _writeBatchAsync(batch));
    return _writeChain;
  }

  Future<void> _writeBatchAsync(String batch) async {
    if (batch.isEmpty) return;
    try {
      final file = File(logPath);
      final directory = file.parent;
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }
      await _rotateIfNeededAsync(file);
      await file.writeAsString(batch, mode: FileMode.append, flush: false);
    } catch (_) {
      // 日志写入失败不能反过来影响应用。
    }
  }

  void _writeBatchSync(String batch) {
    if (batch.isEmpty) return;
    final file = File(logPath);
    final directory = file.parent;
    if (!directory.existsSync()) {
      directory.createSync(recursive: true);
    }
    _rotateIfNeededSync(file);
    file.writeAsStringSync(batch, mode: FileMode.append, flush: true);
  }

  Future<void> _rotateIfNeededAsync(File file) async {
    try {
      if (!await file.exists() || await file.length() <= maxBytes) return;
      final rotated = File(p.join(file.parent.path, 'app.older.log'));
      if (await rotated.exists()) await rotated.delete();
      await file.rename(rotated.path);
    } catch (_) {
      // 轮转失败时继续追加，最多让日志变大，不丢当前错误。
    }
  }

  void _rotateIfNeededSync(File file) {
    try {
      if (!file.existsSync() || file.lengthSync() <= maxBytes) return;
      final rotated = File(p.join(file.parent.path, 'app.older.log'));
      if (rotated.existsSync()) rotated.deleteSync();
      file.renameSync(rotated.path);
    } catch (_) {
      // 轮转失败时继续追加，最多让日志变大，不丢当前错误。
    }
  }
}
