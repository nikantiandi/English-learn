import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'services/app_paths.dart';
import 'services/atomic_file_writer.dart';
import 'utils.dart';

/// 应用运行时配置：
/// - 主配置文件位于 `%APPDATA%\English-learn\config.json`（可通过
///   `ENGLISH_LEARN_CONFIG_PATH` 覆盖），首次启动会自动从旧的
///   `<bilisubRoot>\config.json` 迁移或初始化默认配置，使阅读 AI / 考研 AI
///   与只读后端目录彻底解耦。
/// - BiliSub 后端目录优先级：`ENGLISH_LEARN_BILISUB_ROOT` > `backend_path.txt` > `D:\BiliSub` > `<exeDir>\backend` > `%LOCALAPPDATA%\BiliSub`。
class AppConfig {
  const AppConfig({
    required this.bilisubRoot,
    required this.outputDir,
    required this.whisperModel,
    required this.chatModel,
    this.configFilePath,
  });

  static const String defaultRoot = r'D:\BiliSub';

  final String bilisubRoot;
  final String outputDir;
  final String whisperModel;
  final String chatModel;
  final String? configFilePath;

  /// 按优先级返回后端目录内可能的 Python 可执行文件路径（虚拟环境优先，嵌入式其次）。
  static List<String> pythonCandidatePaths(String root) => <String>[
    p.join(root, '.venv', 'Scripts', 'python.exe'),
    p.join(root, 'python', 'python.exe'),
  ];

  /// 探测并返回首个存在的 Python 可执行文件；均不存在时返回 `.venv\Scripts\python.exe` 以便诊断提示。
  static String resolvePythonExe(
    String root, {
    bool Function(String path)? fileExists,
  }) {
    final exists = fileExists ?? (String path) => File(path).existsSync();
    final candidates = pythonCandidatePaths(root);
    for (final candidate in candidates) {
      if (exists(candidate)) return candidate;
    }
    return candidates.first;
  }

  /// 按顺序返回默认后端目录候选：`D:\BiliSub`、`<exeDir>\backend`、`%LOCALAPPDATA%\BiliSub`。
  static List<String> backendRootCandidatePaths({
    Map<String, String>? environment,
    String? executablePath,
  }) {
    final env = environment ?? Platform.environment;
    final exe = executablePath?.trim().isNotEmpty == true
        ? executablePath!.trim()
        : Platform.resolvedExecutable;
    final candidates = <String>[defaultRoot];
    if (exe.isNotEmpty) {
      candidates.add(p.normalize(p.join(p.dirname(exe), 'backend')));
    }
    final localAppData = env['LOCALAPPDATA']?.trim() ?? '';
    if (localAppData.isNotEmpty) {
      candidates.add(p.normalize(p.join(localAppData, 'BiliSub')));
    }
    return candidates;
  }

  String get pythonExe => resolvePythonExe(bilisubRoot);
  String get mainPy => p.join(bilisubRoot, 'main.py');
  String get backendConfigFile => p.join(bilisubRoot, 'config.json');
  String get configFile => configFilePath ?? backendConfigFile;

  bool get hasPython => File(pythonExe).existsSync();
  bool get hasMain => File(mainPy).existsSync();

  static Map<String, dynamic> defaultConfigData() => <String, dynamic>{
    'deepseek': <String, dynamic>{
      'base_url': 'https://api.deepseek.com',
      'model': 'deepseek-chat',
      'temperature': 0.4,
      'batch_size': 15,
    },
    'whisper': <String, dynamic>{
      'model': 'large-v3',
      'device': 'auto',
      'compute_type': 'auto',
      'download_root': 'models',
      'beam_size': 5,
      'language': 'en',
      'vad_filter': false,
    },
    'segment': <String, dynamic>{
      'max_seconds': 12.0,
      'start_pad': 0.22,
      'end_pad': 0.32,
    },
    'paths': <String, dynamic>{'output_dir': 'output'},
    'ai_models': <String, dynamic>{
      'whisper_model': 'large-v3',
      'active_provider': 'deepseek',
      'providers': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'deepseek',
          'name': 'DeepSeek',
          'base_url': 'https://api.deepseek.com',
          'model': 'deepseek-chat',
          'temperature': 0.4,
          'batch_size': 15,
          'has_key': false,
        },
      ],
    },
    'download': <String, dynamic>{
      'proxy_mode': 'system',
      'proxy_url': '',
      'bypass_cn_direct': true,
      'cookie_mode': 'none',
      'cookie_browser': 'edge',
      'cookie_file': '',
      'cookie_files': <String>[],
    },
  };

  static Future<String> _resolveRoot({
    Map<String, String>? environment,
    String? dataDir,
    String? executablePath,
    bool Function(String path)? dirExists,
  }) async {
    final env = environment ?? Platform.environment;
    final fromEnvironment = env['ENGLISH_LEARN_BILISUB_ROOT'];
    if (fromEnvironment != null && fromEnvironment.trim().isNotEmpty) {
      return p.normalize(fromEnvironment.trim());
    }
    final pathFile = File(
      AppPaths.backendPointerPath(dataDir: dataDir, environment: env),
    );
    if (await pathFile.exists()) {
      try {
        final value = (await pathFile.readAsString(
          encoding: utf8,
        )).replaceFirst('\uFEFF', '').trim();
        if (value.isNotEmpty) return p.normalize(value);
      } catch (_) {
        // Fall back to candidate defaults when the pointer file is unreadable.
      }
    }
    final exists = dirExists ?? (String path) => Directory(path).existsSync();
    for (final candidate in backendRootCandidatePaths(
      environment: env,
      executablePath: executablePath,
    )) {
      if (exists(candidate)) return candidate;
    }
    return defaultRoot;
  }

  static String _resolveConfigPath({
    Map<String, String>? environment,
    String? dataDir,
  }) {
    final env = environment ?? Platform.environment;
    final fromEnvironment = env['ENGLISH_LEARN_CONFIG_PATH'];
    if (fromEnvironment != null && fromEnvironment.trim().isNotEmpty) {
      return p.normalize(fromEnvironment.trim());
    }
    return AppPaths.userConfigPath(dataDir: dataDir, environment: env);
  }

  static Future<void> _ensureUserConfigFile(
    String userConfigPath, {
    required String legacyBackendConfigPath,
  }) async {
    final target = File(userConfigPath);
    if (await target.exists()) return;

    Map<String, dynamic> payload = defaultConfigData();
    final legacy = File(legacyBackendConfigPath);
    if (!p.equals(userConfigPath, legacyBackendConfigPath) &&
        await legacy.exists()) {
      try {
        final rawText = (await legacy.readAsString(
          encoding: utf8,
        )).replaceFirst('\uFEFF', '');
        final decoded = jsonDecode(rawText);
        if (decoded is Map) {
          payload = Map<String, dynamic>.from(decoded);
        }
      } catch (_) {
        // 旧配置损坏时回退到默认配置模板，避免阻塞应用启动。
      }
    }

    try {
      await target.parent.create(recursive: true);
      final text = const JsonEncoder.withIndent('  ').convert(payload);
      final temp = File(
        '${target.path}.tmp-$pid-${DateTime.now().microsecondsSinceEpoch}',
      );
      try {
        await temp.writeAsString(text, encoding: utf8, flush: true);
        await atomicReplaceFile(temp.path, target.path);
      } finally {
        if (await temp.exists()) await temp.delete();
      }
    } catch (_) {
      // 首次初始化写入失败时允许应用继续启动，后续通过设置诊断提示。
    }
  }

  static Future<AppConfig> load({
    Map<String, String>? environment,
    String? dataDir,
    String? executablePath,
    bool Function(String path)? dirExists,
  }) async {
    final root = await _resolveRoot(
      environment: environment,
      dataDir: dataDir,
      executablePath: executablePath,
      dirExists: dirExists,
    );
    final configPath = _resolveConfigPath(
      environment: environment,
      dataDir: dataDir,
    );
    await _ensureUserConfigFile(
      configPath,
      legacyBackendConfigPath: p.join(root, 'config.json'),
    );

    var outputDir = p.join(root, 'output');
    var whisper = 'large-v3';
    var chat = 'deepseek-chat';

    try {
      final file = File(configPath);
      if (await file.exists()) {
        final rawText = (await file.readAsString(
          encoding: utf8,
        )).replaceFirst('\uFEFF', '');
        final decoded = jsonDecode(rawText);
        if (decoded is Map) {
          final paths = decoded['paths'];
          if (paths is Map) {
            final raw = paths['output_dir'];
            if (raw is String && raw.trim().isNotEmpty) {
              outputDir = raw.trim();
              if (!p.isAbsolute(outputDir)) {
                outputDir = p.normalize(p.join(root, outputDir));
              }
            }
          }
          final whisperCfg = decoded['whisper'];
          if (whisperCfg is Map) {
            final raw = whisperCfg['model'];
            if (raw is String && raw.trim().isNotEmpty) whisper = raw.trim();
          }
          final chatCfg = decoded['deepseek'];
          if (chatCfg is Map) {
            final raw = chatCfg['model'];
            if (raw is String && raw.trim().isNotEmpty) chat = raw.trim();
          }
        }
      }
    } catch (_) {
      // 配置读取失败时使用默认值，界面里会显示错误状态。
    }

    return AppConfig(
      bilisubRoot: root,
      outputDir: toWindowsPath(p.normalize(outputDir)),
      whisperModel: whisper,
      chatModel: chat,
      configFilePath: toWindowsPath(p.normalize(configPath)),
    );
  }
}
