import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'atomic_file_writer.dart';

class ConfigRepositoryException implements Exception {
  const ConfigRepositoryException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Single-writer JSON configuration storage shared by all settings domains.
class ConfigRepository {
  ConfigRepository(this.filePath);

  final String filePath;
  Future<void> _queue = Future<void>.value();
  Map<String, dynamic>? _cachedRaw;
  int? _cachedMtimeMicros;
  int? _cachedFileSize;

  Future<Map<String, dynamic>> read() {
    return _enqueue(_readFile);
  }

  Future<T> update<T>(Future<T> Function(Map<String, dynamic> raw) action) {
    return _enqueue(() async {
      final raw = await _readFile();
      final result = await action(raw);
      await _writeFile(raw);
      return result;
    });
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _queue = _queue.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  static Object? _cloneValue(Object? value) {
    if (value is Map) {
      return <String, dynamic>{
        for (final entry in value.entries)
          entry.key.toString(): _cloneValue(entry.value),
      };
    }
    if (value is List) {
      return [for (final item in value) _cloneValue(item)];
    }
    return value;
  }

  static Map<String, dynamic> _cloneMap(Map<String, dynamic> source) {
    return _cloneValue(source)! as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> _readFile() async {
    final file = File(filePath);
    if (!await file.exists()) {
      _cachedRaw = null;
      _cachedMtimeMicros = null;
      _cachedFileSize = null;
      throw const ConfigRepositoryException('找不到应用配置文件。');
    }
    final stat = await file.stat();
    final mtimeMicros = stat.modified.microsecondsSinceEpoch;
    final fileSize = stat.size;
    if (_cachedRaw != null &&
        _cachedMtimeMicros == mtimeMicros &&
        _cachedFileSize == fileSize) {
      return _cloneMap(_cachedRaw!);
    }
    try {
      final rawText = (await file.readAsString(
        encoding: utf8,
      )).replaceFirst('\uFEFF', '');
      final decoded = jsonDecode(rawText);
      if (decoded is! Map) throw const FormatException();
      final parsed = Map<String, dynamic>.from(decoded);
      _cachedRaw = _cloneMap(parsed);
      _cachedMtimeMicros = mtimeMicros;
      _cachedFileSize = fileSize;
      return parsed;
    } catch (_) {
      _cachedRaw = null;
      _cachedMtimeMicros = null;
      _cachedFileSize = null;
      throw const ConfigRepositoryException('应用配置文件不是有效的 JSON。');
    }
  }

  Future<void> _writeFile(Map<String, dynamic> raw) async {
    final file = File(filePath);
    await file.parent.create(recursive: true);
    final text = const JsonEncoder.withIndent('  ').convert(raw);
    final temp = File(
      '$filePath.tmp-$pid-${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      await temp.writeAsString(text, encoding: utf8, flush: true);
      await atomicReplaceFile(temp.path, file.path);
      final stat = await file.stat();
      _cachedRaw = _cloneMap(raw);
      _cachedMtimeMicros = stat.modified.microsecondsSinceEpoch;
      _cachedFileSize = stat.size;
    } catch (_) {
      _cachedRaw = null;
      _cachedMtimeMicros = null;
      _cachedFileSize = null;
      rethrow;
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }
}
