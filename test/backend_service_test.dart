import 'dart:io';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/services/backend_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('backend-service-');
  });

  tearDown(() async {
    await directory.delete(recursive: true);
  });

  test('detects a complete backend and reads Python version', () async {
    final root = p.join(directory.path, 'BiliSub');
    final python = File(p.join(root, '.venv', 'Scripts', 'python.exe'));
    await python.parent.create(recursive: true);
    await python.writeAsString('fake');
    await File(p.join(root, 'main.py')).writeAsString('# fake');
    await File(p.join(root, 'config.json')).writeAsString('{}');
    await Directory(p.join(root, 'output')).create();

    final config = AppConfig(
      bilisubRoot: root,
      outputDir: p.join(root, 'output'),
      whisperModel: 'tiny',
      chatModel: 'test',
    );
    final service = BackendService(
      processRunner: (_, _) async => ProcessResult(1, 0, 'Python 3.12.0', ''),
    );

    final result = await service.check(config);
    expect(result.ready, isTrue);
    expect(result.pythonVersion, 'Python 3.12.0');
    expect(result.issues, isEmpty);
  });

  test('reports missing backend files with actionable issues', () async {
    final root = p.join(directory.path, 'missing');
    final config = AppConfig(
      bilisubRoot: root,
      outputDir: p.join(root, 'output'),
      whisperModel: 'tiny',
      chatModel: 'test',
    );

    final result = await const BackendService().check(config);
    expect(result.ready, isFalse);
    expect(result.issues.map((issue) => issue.title), contains('后端目录不存在'));
  });

  test('marks backend not ready when python exits with non-zero code', () async {
    final root = p.join(directory.path, 'BiliSub');
    final python = File(p.join(root, '.venv', 'Scripts', 'python.exe'));
    await python.parent.create(recursive: true);
    await python.writeAsString('fake');
    await File(p.join(root, 'main.py')).writeAsString('# fake');
    await File(p.join(root, 'config.json')).writeAsString('{}');
    await Directory(p.join(root, 'output')).create();

    final config = AppConfig(
      bilisubRoot: root,
      outputDir: p.join(root, 'output'),
      whisperModel: 'tiny',
      chatModel: 'test',
    );
    final service = BackendService(
      processRunner: (_, _) async => ProcessResult(1, 1, '', 'DLL load failed'),
    );

    final result = await service.check(config);
    expect(result.ready, isFalse);
    expect(result.pythonHealthy, isFalse);
    expect(result.pythonVersion, isNull);
    expect(result.issues.map((issue) => issue.title), contains('Python 无法启动'));
  });

  test('does not report missing outputDir as an error issue on fresh install', () async {
    final root = p.join(directory.path, 'BiliSubFresh');
    final python = File(p.join(root, '.venv', 'Scripts', 'python.exe'));
    await python.parent.create(recursive: true);
    await python.writeAsString('fake');
    await File(p.join(root, 'main.py')).writeAsString('# fake');
    await File(p.join(root, 'config.json')).writeAsString('{}');

    final config = AppConfig(
      bilisubRoot: root,
      outputDir: p.join(root, 'output'),
      whisperModel: 'tiny',
      chatModel: 'test',
    );
    final service = BackendService(
      processRunner: (_, _) async => ProcessResult(1, 0, 'Python 3.12.0', ''),
    );

    final result = await service.check(config);
    expect(result.ready, isTrue);
    expect(result.outputExists, isFalse);
    expect(result.issues, isEmpty);
  });

  test('saves the backend pointer atomically', () async {
    final root = p.join(directory.path, 'BiliSub');
    await Directory(root).create();
    final pointer = File(p.join(directory.path, 'backend_path.txt'));
    final service = BackendService(pointerFilePath: pointer.path);

    await service.saveBackendPath(root);
    expect(await pointer.readAsString(), p.normalize(root));
  });

  test('detects a complete backend using embedded python\\python.exe', () async {
    final root = p.join(directory.path, 'BiliSubEmbedded');
    final python = File(p.join(root, 'python', 'python.exe'));
    await python.parent.create(recursive: true);
    await python.writeAsString('fake');
    await File(p.join(root, 'main.py')).writeAsString('# fake');
    await File(p.join(root, 'config.json')).writeAsString('{}');

    final config = AppConfig(
      bilisubRoot: root,
      outputDir: p.join(root, 'output'),
      whisperModel: 'tiny',
      chatModel: 'test',
    );
    String? invokedExe;
    final service = BackendService(
      processRunner: (exe, _) async {
        invokedExe = exe;
        return ProcessResult(1, 0, 'Python 3.12.7', '');
      },
    );

    final result = await service.check(config);
    expect(result.ready, isTrue);
    expect(invokedExe, python.path);
    expect(result.pythonVersion, 'Python 3.12.7');
    expect(result.issues, isEmpty);
  });
}
