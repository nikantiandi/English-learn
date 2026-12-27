import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/config.dart';
import 'package:bilisub_studio/services/app_paths.dart';
import 'package:bilisub_studio/services/python_process_env.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('app-config-test-');
  });

  tearDown(() async {
    await tempDir.delete(recursive: true);
  });

  test('AppPaths resolves APPDATA -> LOCALAPPDATA -> HOME fallback chain', () {
    expect(
      AppPaths.resolveDataDirectory(environment: {'APPDATA': r'C:\Users\A\AppData\Roaming'}),
      p.normalize(r'C:\Users\A\AppData\Roaming\English-learn'),
    );
    expect(
      AppPaths.resolveDataDirectory(environment: {'LOCALAPPDATA': r'C:\Users\A\AppData\Local'}),
      p.normalize(r'C:\Users\A\AppData\Local\English-learn'),
    );
    expect(
      AppPaths.resolveDataDirectory(environment: {'USERPROFILE': r'C:\Users\A'}),
      p.normalize(r'C:\Users\A\.english-learn'),
    );
  });

  test('AppConfig.load strips UTF-8 BOM in backend_path.txt and migrates legacy config', () async {
    final dataDir = p.join(tempDir.path, 'appdata');
    final backendDir = p.join(tempDir.path, '中文后端');
    await Directory(dataDir).create(recursive: true);
    await Directory(backendDir).create(recursive: true);

    // 模拟 Inno Setup SaveStringToUTF8File 写入带 BOM 的 UTF-8 路径
    await File(p.join(dataDir, 'backend_path.txt')).writeAsString(
      '\uFEFF$backendDir\r\n',
      encoding: utf8,
    );
    await File(p.join(backendDir, 'config.json')).writeAsString(
      jsonEncode({
        'paths': {'output_dir': 'custom_out'},
        'whisper': {'model': 'medium'},
        'deepseek': {'model': 'gpt-4o-mini'},
      }),
      encoding: utf8,
    );

    final config = await AppConfig.load(environment: const {}, dataDir: dataDir);

    expect(p.normalize(config.bilisubRoot), p.normalize(backendDir));
    expect(
      p.normalize(config.configFile),
      p.normalize(p.join(dataDir, 'config.json')),
    );
    expect(await File(config.configFile).exists(), isTrue);
    expect(
      p.normalize(config.outputDir),
      p.normalize(p.join(backendDir, 'custom_out')),
    );
    expect(config.whisperModel, 'medium');
    expect(config.chatModel, 'gpt-4o-mini');
  });

  test('AppConfig.load bootstraps default user config even without BiliSub backend', () async {
    final dataDir = p.join(tempDir.path, 'appdata');
    final missingBackend = p.join(tempDir.path, 'no-backend');

    final config = await AppConfig.load(
      environment: {'ENGLISH_LEARN_BILISUB_ROOT': missingBackend},
      dataDir: dataDir,
    );

    final userConfigFile = File(config.configFile);
    expect(await userConfigFile.exists(), isTrue);
    final decoded =
        jsonDecode(await userConfigFile.readAsString(encoding: utf8)) as Map;
    expect((decoded['whisper'] as Map)['device'], 'auto');
    expect((decoded['ai_models'] as Map)['active_provider'], 'deepseek');
  });

  test('buildPythonProcessEnvironment forwards ENGLISH_LEARN_CONFIG_PATH', () {
    final env = buildPythonProcessEnvironment(
      baseEnvironment: const {},
      configPath: r'C:\Users\demo\AppData\Roaming\English-learn\config.json',
    );
    expect(
      env['ENGLISH_LEARN_CONFIG_PATH'],
      r'C:\Users\demo\AppData\Roaming\English-learn\config.json',
    );
  });

  test('AppConfig.resolvePythonExe prefers .venv over embedded python\\python.exe', () async {
    final root = p.join(tempDir.path, 'backend');
    final venvPy = File(p.join(root, '.venv', 'Scripts', 'python.exe'));
    final embeddedPy = File(p.join(root, 'python', 'python.exe'));

    await embeddedPy.parent.create(recursive: true);
    await embeddedPy.writeAsString('embedded');
    expect(p.normalize(AppConfig.resolvePythonExe(root)), p.normalize(embeddedPy.path));

    await venvPy.parent.create(recursive: true);
    await venvPy.writeAsString('venv');
    expect(p.normalize(AppConfig.resolvePythonExe(root)), p.normalize(venvPy.path));
  });

  test('AppConfig.load falls back to exeDir\\backend then LOCALAPPDATA\\BiliSub when defaultRoot missing', () async {
    final dataDir = p.join(tempDir.path, 'appdata');
    final exeDir = p.join(tempDir.path, 'app_bin');
    final exePath = p.join(exeDir, 'bilisub_studio.exe');
    final bundledBackend = p.join(exeDir, 'backend');
    final localAppData = p.join(tempDir.path, 'localappdata');
    final localBackend = p.join(localAppData, 'BiliSub');
    await Directory(localBackend).create(recursive: true);

    // When defaultRoot and exeDir\backend are absent, pick LOCALAPPDATA\BiliSub.
    final fromLocal = await AppConfig.load(
      environment: {'LOCALAPPDATA': localAppData},
      dataDir: dataDir,
      executablePath: exePath,
      dirExists: (path) => p.equals(path, localBackend),
    );
    expect(p.normalize(fromLocal.bilisubRoot), p.normalize(localBackend));

    // When exeDir\backend exists and defaultRoot is absent, prefer exeDir\backend.
    await Directory(bundledBackend).create(recursive: true);
    final fromBundled = await AppConfig.load(
      environment: {'LOCALAPPDATA': localAppData},
      dataDir: dataDir,
      executablePath: exePath,
      dirExists: (path) =>
          p.equals(path, bundledBackend) || p.equals(path, localBackend),
    );
    expect(p.normalize(fromBundled.bilisubRoot), p.normalize(bundledBackend));

    // When defaultRoot exists, keep existing defaultRoot precedence.
    final fromDefault = await AppConfig.load(
      environment: {'LOCALAPPDATA': localAppData},
      dataDir: dataDir,
      executablePath: exePath,
      dirExists: (path) =>
          p.equals(path, AppConfig.defaultRoot) ||
          p.equals(path, bundledBackend) ||
          p.equals(path, localBackend),
    );
    expect(p.normalize(fromDefault.bilisubRoot), p.normalize(AppConfig.defaultRoot));
  });
}
