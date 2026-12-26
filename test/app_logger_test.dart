import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:bilisub_studio/services/app_logger.dart';
import 'package:bilisub_studio/widgets/task_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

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

  test('任务日志导出脱敏保留参数名并替换敏感值，不残留字面量 \$1', () {
    final sanitized = sanitizeTaskLogLine(
      'GET https://api.example.com/v1?api_key=secret123&token=tok456 '
      'via http://user:pass@127.0.0.1:7890 Authorization: Bearer abcdef123456 '
      'key=sk-abcdefgh123456',
    );
    expect(sanitized, contains('?api_key=***&token=***'));
    expect(sanitized, isNot(contains(r'$1')));
    expect(sanitized, isNot(contains('secret123')));
    expect(sanitized, isNot(contains('tok456')));
    expect(sanitized, isNot(contains('user:pass')));
    expect(sanitized, isNot(contains('abcdef123456')));
    expect(sanitized, isNot(contains('sk-abcdefgh123456')));
    expect(sanitized, contains('Bearer ***'));
    expect(sanitized, contains('sk-***'));
  });

  test('exportDiagnosticBundle 打包脱敏日志和环境信息', () async {
    final directory = Directory.systemTemp.createTempSync('english_learn_diag_');
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });

    final logger = AppLogger(baseDir: directory.path);
    logger.log('DiagTest', StateError('token sk-secret123456789'));
    final zipPath = p.join(directory.path, 'out', 'diag.zip');
    final zipFile = await logger.exportDiagnosticBundle(
      zipPath,
      extraInfo: {'backendReady': true},
    );

    expect(zipFile.existsSync(), isTrue);
    final archive = ZipDecoder().decodeBytes(zipFile.readAsBytesSync());
    final names = archive.files.map((f) => f.name).toSet();
    expect(names, containsAll(['app.log', 'diagnostics.json']));
    final logEntry = archive.files.firstWhere((f) => f.name == 'app.log');
    final logText = utf8.decode(logEntry.content as List<int>);
    expect(logText, contains('sk-***'));
    expect(logText, isNot(contains('sk-secret123456789')));
  });
}
