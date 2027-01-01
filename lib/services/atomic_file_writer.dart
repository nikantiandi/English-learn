import 'dart:io';

import 'package:ffi/ffi.dart' show using;
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:win32/win32.dart';

class AtomicFileException implements Exception {
  const AtomicFileException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Windows 瞬时文件锁错误码（杀毒扫描、索引服务或短暂共享冲突）。
const Set<int> _retryableWindowsMoveErrors = <int>{
  5, // ERROR_ACCESS_DENIED
  32, // ERROR_SHARING_VIOLATION
  33, // ERROR_LOCK_VIOLATION
};

const List<Duration> _defaultMoveRetryDelays = <Duration>[
  Duration(milliseconds: 25),
  Duration(milliseconds: 60),
  Duration(milliseconds: 120),
];

Future<void> atomicReplaceFile(String source, String target) {
  if (!Platform.isWindows) {
    return File(source).rename(target);
  }
  return atomicReplaceFileWindowsWithRetry(source, target);
}

@visibleForTesting
Future<void> atomicReplaceFileWindowsWithRetry(
  String source,
  String target, {
  int? Function(String normalizedSource, String normalizedTarget)?
      moveErrorCodeOverride,
  List<Duration> retryDelays = _defaultMoveRetryDelays,
}) async {
  final normalizedSource = p.normalize(p.absolute(source));
  final normalizedTarget = p.normalize(p.absolute(target));

  for (var attempt = 0; ; attempt++) {
    final int? errorCode;
    if (moveErrorCodeOverride != null) {
      errorCode = moveErrorCodeOverride(normalizedSource, normalizedTarget);
    } else {
      final result = using((arena) {
        return MoveFileEx(
          arena.pcwstr(normalizedSource),
          arena.pcwstr(normalizedTarget),
          MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH,
        );
      });
      errorCode = result.value ? null : result.error.code;
    }

    if (errorCode == null) return;
    if (!_retryableWindowsMoveErrors.contains(errorCode) ||
        attempt >= retryDelays.length) {
      throw AtomicFileException('文件原子替换失败（Windows 错误 $errorCode）。');
    }
    await Future<void>.delayed(retryDelays[attempt]);
  }
}
