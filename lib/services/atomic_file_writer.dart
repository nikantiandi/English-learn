import 'dart:io';

import 'package:ffi/ffi.dart' show using;
import 'package:path/path.dart' as p;
import 'package:win32/win32.dart';

class AtomicFileException implements Exception {
  const AtomicFileException(this.message);

  final String message;

  @override
  String toString() => message;
}

Future<void> atomicReplaceFile(String source, String target) async {
  if (Platform.isWindows) {
    final result = using((arena) {
      return MoveFileEx(
        arena.pcwstr(p.normalize(p.absolute(source))),
        arena.pcwstr(p.normalize(p.absolute(target))),
        MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH,
      );
    });
    if (!result.value) {
      throw AtomicFileException('文件原子替换失败（Windows 错误 ${result.error.code}）。');
    }
    return;
  }
  await File(source).rename(target);
}
