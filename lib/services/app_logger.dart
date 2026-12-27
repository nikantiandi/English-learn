import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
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
/// 只记录异常和堆栈，不记录配置内容，避免把 API Key 等敏感信息写进日志。
class AppLogger {
  AppLogger({this.baseDir});

  static final AppLogger instance = AppLogger();

  static const _maxBytes = 1024 * 1024;
  final String? baseDir;

  String get logDirectory {
    final base = AppPaths.resolveDataDirectory(override: baseDir);
    return p.join(base, 'logs');
  }

  String get logPath => p.join(logDirectory, 'app.log');

  static void write(String source, Object error, [StackTrace? stack]) {
    instance.log(source, error, stack);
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

  /// 将脱敏后的运行日志、历史日志、原生崩溃日志和基础环境信息打包为 `.zip`。
  Future<File> exportDiagnosticBundle(
    String targetZipPath, {
    Map<String, Object?> extraInfo = const {},
  }) async {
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

  void log(String source, Object error, [StackTrace? stack]) {
    try {
      final file = File(logPath);
      final directory = file.parent;
      if (!directory.existsSync()) {
        directory.createSync(recursive: true);
      }
      _rotateIfNeeded(file);
      final time = DateTime.now().toIso8601String();
      final safeError = redactSensitive('$error');
      final buffer = StringBuffer()..writeln('[$time] [$source] $safeError');
      if (stack != null) buffer.writeln(redactSensitive('$stack'));
      buffer.writeln();
      file.writeAsStringSync(
        buffer.toString(),
        mode: FileMode.append,
        flush: true,
      );
    } catch (_) {
      // 日志写入失败不能反过来影响应用。
    }
  }

  void _rotateIfNeeded(File file) {
    try {
      if (!file.existsSync() || file.lengthSync() <= _maxBytes) return;
      final rotated = File(p.join(file.parent.path, 'app.older.log'));
      if (rotated.existsSync()) rotated.deleteSync();
      file.renameSync(rotated.path);
    } catch (_) {
      // 轮转失败时继续追加，最多让日志变大，不丢当前错误。
    }
  }
}
