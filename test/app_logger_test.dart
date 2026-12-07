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

  test('写入日志前脱敏代理凭据、Bearer Token 与 API Key', () {
    final directory = Directory.systemTemp.createTempSync('english_learn_log_');
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });

    final logger = AppLogger(baseDir: directory.path);
    logger.log(
      'Net',
      StateError(
        'Proxy http://alice:superpass@127.0.0.1:7890 failed with '
        'Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.payload and sk-1234567890abcdef',
      ),
    );

    final text = File(logger.logPath).readAsStringSync();
    expect(text, isNot(contains('superpass')));
    expect(text, isNot(contains('alice:')));
    expect(text, isNot(contains('eyJhbGciOiJIUzI1NiJ9')));
    expect(text, isNot(contains('sk-1234567890abcdef')));
    expect(text, contains('http://***@127.0.0.1:7890'));
    expect(text, contains('Bearer ***'));
    expect(text, contains('sk-***'));
  });
}
