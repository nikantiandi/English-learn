import 'dart:io';

import 'package:bilisub_studio/services/app_logger.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('错误日志写入指定目录并包含来源、异常和堆栈', () {
    final directory = Directory.systemTemp.createTempSync('english_learn_log_');
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });

    final logger = AppLogger(baseDir: directory.path);
    logger.log('TestSource', StateError('boom'), StackTrace.current);

    final file = File(logger.logPath);
    expect(file.existsSync(), isTrue);
    final text = file.readAsStringSync();
    expect(text, contains('[TestSource]'));
    expect(text, contains('boom'));
    expect(text, contains('app_logger_test.dart'));
  });
}
