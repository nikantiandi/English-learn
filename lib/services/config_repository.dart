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

  Future<Map<String, dynamic>> _readFile() async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw const ConfigRepositoryException('找不到应用配置文件。');
    }
    try {
      final rawText = (await file.readAsString(
        encoding: utf8,
      )).replaceFirst('\uFEFF', '');
      final decoded = jsonDecode(rawText);
      if (decoded is! Map) throw const FormatException();
      return Map<String, dynamic>.from(decoded);
    } catch (_) {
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
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }
}
