import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'atomic_file_writer.dart';

class JsonStateFileException implements Exception {
  const JsonStateFileException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Atomic JSON state storage with one backup and corrupt-file quarantine.
class JsonStateFile {
  JsonStateFile(
    this.path, {
    this.maxCorruptFiles = 3,
    this.readBytesOverride,
  });

  final String path;
  final int maxCorruptFiles;
  final Future<List<int>> Function(File file)? readBytesOverride;

  static final Map<String, Future<void>> _queuesByPath =
      <String, Future<void>>{};

  String get _queueKey => p.canonicalize(path);

  File get _file => File(path);
  File get _backup => File('$path.bak');

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final key = _queueKey;
    final previous = _queuesByPath[key] ?? Future<void>.value();
    final completer = Completer<T>();
    late final Future<void> next;
    next = previous.then((_) async {
      try {
        completer.complete(await action());
      } catch (error, stack) {
        completer.completeError(error, stack);
      } finally {
        if (identical(_queuesByPath[key], next)) {
          _queuesByPath.remove(key);
        }
      }
    });
    _queuesByPath[key] = next;
    return completer.future;
  }

  Future<Object?> read() => _enqueue(_readUnlocked);

  Future<void> write(Object value) => _enqueue(() => _writeUnlocked(value));

  Future<void> delete() => _enqueue(_deleteUnlocked);

  Future<void> _deleteUnlocked() async {
    if (await _file.exists()) {
      await _file.delete();
    }
    if (await _backup.exists()) {
      await _backup.delete();
    }
  }

  Future<T> update<T>(Future<T> Function(Object? current) action) {
    return _enqueue(() async {
      final current = await _readUnlocked();
      final result = await action(current);
      if (result != null) await _writeUnlocked(result);
      return result;
    });
  }

  Future<Object?> _readUnlocked() async {
    if (!await _file.exists()) return null;
    final List<int> bytes;
    try {
      bytes = await _readBytesWithRetry(_file);
    } on FileSystemException {
      // Windows 瞬时文件锁或权限错误不是内容损坏，不能误将有效主文件隔离。
      rethrow;
    }
    try {
      return _decode(utf8.decode(bytes));
    } on FormatException {
      return _recover();
    }
  }

  Future<List<int>> _readBytesWithRetry(File file) async {
    const delays = <Duration>[
      Duration(milliseconds: 20),
      Duration(milliseconds: 50),
    ];
    for (var attempt = 0; ; attempt++) {
      try {
        final override = readBytesOverride;
        return override != null ? await override(file) : await file.readAsBytes();
      } on FileSystemException {
        if (attempt >= delays.length) rethrow;
        await Future<void>.delayed(delays[attempt]);
      }
    }
  }

  Future<void> _writeUnlocked(Object value) async {
    final file = _file;
    await file.parent.create(recursive: true);
    if (await file.exists() && await _isValid(file)) {
      final backupTemp = File(
        '$path.bak.tmp-$pid-${DateTime.now().microsecondsSinceEpoch}',
      );
      try {
        await file.copy(backupTemp.path);
        await atomicReplaceFile(backupTemp.path, _backup.path);
      } finally {
        if (await backupTemp.exists()) await backupTemp.delete();
      }
    }

    final temp = File(
      '$path.tmp-$pid-${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      await temp.writeAsString(
        const JsonEncoder.withIndent('  ').convert(value),
        encoding: utf8,
        flush: true,
      );
      await atomicReplaceFile(temp.path, file.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }

  Future<Object?> _recover() async {
    final corrupt = _file;
    if (await _backup.exists()) {
      try {
        final backupBytes = await _readBytesWithRetry(_backup);
        final restored = _decode(utf8.decode(backupBytes));
        await _quarantine(corrupt);
        final temp = File(
          '$path.restore-$pid-${DateTime.now().microsecondsSinceEpoch}',
        );
        try {
          await _backup.copy(temp.path);
          await atomicReplaceFile(temp.path, corrupt.path);
        } finally {
          if (await temp.exists()) await temp.delete();
        }
        return restored;
      } on FormatException {
        await _quarantine(_backup);
      }
    }
    await _quarantine(corrupt);
    return null;
  }

  Object? _decode(String raw) => jsonDecode(raw);

  Future<bool> _isValid(File file) async {
    try {
      final bytes = await _readBytesWithRetry(file);
      _decode(utf8.decode(bytes));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _quarantine(File file) async {
    if (!await file.exists()) return;
    final timestamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .replaceAll('.', '-');
    var quarantined = File('${file.path}.corrupt-$timestamp');
    var suffix = 1;
    while (await quarantined.exists()) {
      quarantined = File('${file.path}.corrupt-$timestamp-$suffix');
      suffix += 1;
    }
    await file.rename(quarantined.path);

    final prefix = '${p.basename(file.path)}.corrupt-';
    final corruptEntries = <(File, DateTime)>[];
    await for (final entity in file.parent.list()) {
      if (entity is! File) continue;
      if (!p.basename(entity.path).startsWith(prefix)) continue;
      final stat = await entity.stat();
      corruptEntries.add((entity, stat.modified));
    }
    corruptEntries.sort((a, b) => b.$2.compareTo(a.$2));
    for (final entry in corruptEntries.skip(maxCorruptFiles)) {
      await entry.$1.delete();
    }
  }
}
