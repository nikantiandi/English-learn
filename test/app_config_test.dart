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
}
