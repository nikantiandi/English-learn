import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:bilisub_studio/services/app_logger.dart';
import 'package:bilisub_studio/widgets/task_panel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('错误日志异步写入指定目录并包含来源、异常和堆栈', () async {
    final directory = Directory.systemTemp.createTempSync('english_learn_log_');
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });

    final logger = AppLogger(baseDir: directory.path);
    logger.log('TestSource', StateError('boom'), StackTrace.current);
    await logger.flush();

    final file = File(logger.logPath);
    expect(file.existsSync(), isTrue);
    final text = file.readAsStringSync();
    expect(text, contains('[TestSource]'));
    expect(text, contains('boom'));
    expect(text, contains('app_logger_test.dart'));
  });

  test('连续高频日志在微批异步落盘后保持顺序且支持同步直写', () async {
    final directory = Directory.systemTemp.createTempSync('english_learn_log_');
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });

    final logger = AppLogger(baseDir: directory.path);
    logger.log('Burst', 'entry-1');
    logger.log('Burst', 'entry-2');
    logger.log('Burst', 'entry-3');
    await logger.flush();

    logger.logSync('Fatal', StateError('crash-now'));

    final text = File(logger.logPath).readAsStringSync();
    final idx1 = text.indexOf('entry-1');
    final idx2 = text.indexOf('entry-2');
    final idx3 = text.indexOf('entry-3');
    final idxFatal = text.indexOf('crash-now');
    expect(idx1, greaterThanOrEqualTo(0));
    expect(idx2, greaterThan(idx1));
    expect(idx3, greaterThan(idx2));
    expect(idxFatal, greaterThan(idx3));
  });

  test('异步日志超过上限时自动轮转至 app.older.log', () async {
    final directory = Directory.systemTemp.createTempSync('english_learn_rot_');
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });

    final logger = AppLogger(baseDir: directory.path, maxBytes: 120);
    logger.log('Rotate', 'A' * 150);
    await logger.flush();
    logger.log('Rotate', 'second-batch');
    await logger.flush();

    final older = File(p.join(logger.logDirectory, 'app.older.log'));
    final current = File(logger.logPath);
    expect(older.existsSync(), isTrue);
    expect(older.readAsStringSync(), contains('A' * 150));
    expect(current.readAsStringSync(), contains('second-batch'));
  });

  test('写入日志前脱敏代理凭据、Bearer Token 与 API Key', () async {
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
    await logger.flush();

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

  test('exportDiagnosticBundle 自动刷盘并打包脱敏日志和环境信息', () async {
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

  test('FLUTTER_TEST 环境下启用 suppressInTests 时不写入磁盘日志', () async {
    final directory = Directory.systemTemp.createTempSync('english_learn_sup_');
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });

    final logger = AppLogger(baseDir: directory.path, suppressInTests: true);
    logger.log('TestOnly', StateError('should not persist'));
    logger.logSync('TestOnly', StateError('should not persist sync'));
    await logger.flush();

    expect(File(logger.logPath).existsSync(), isFalse);
  });
}
