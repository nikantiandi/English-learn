import 'dart:io';

import 'package:path/path.dart' as p;

/// 把未处理的界面/异步错误写到用户目录，避免闪退后没有任何线索。
///
/// 只记录异常和堆栈，不记录配置内容，避免把 API Key 等敏感信息写进日志。
class AppLogger {
  AppLogger({this.baseDir});

  static final AppLogger instance = AppLogger();

  static const _maxBytes = 1024 * 1024;
  final String? baseDir;

  String get logPath {
    final base =
        baseDir ??
        p.join(
          Platform.environment['APPDATA'] ?? Directory.current.path,
          'English-learn',
        );
    return p.join(base, 'logs', 'app.log');
  }

  static void write(String source, Object error, [StackTrace? stack]) {
    instance.log(source, error, stack);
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
      final buffer = StringBuffer()..writeln('[$time] [$source] $error');
      if (stack != null) buffer.writeln(stack);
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
