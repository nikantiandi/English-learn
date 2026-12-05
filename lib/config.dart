import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'utils.dart';

/// 读取 D:\BiliSub\config.json 里的关键信息，供界面展示与管线调用。
class AppConfig {
  const AppConfig({
    required this.bilisubRoot,
    required this.outputDir,
    required this.whisperModel,
    required this.chatModel,
  });

  static const String defaultRoot = r'D:\BiliSub';

  final String bilisubRoot;
  final String outputDir;
  final String whisperModel;
  final String chatModel;

  String get pythonExe => p.join(bilisubRoot, '.venv', 'Scripts', 'python.exe');
  String get mainPy => p.join(bilisubRoot, 'main.py');
  String get configFile => p.join(bilisubRoot, 'config.json');

  bool get hasPython => File(pythonExe).existsSync();
  bool get hasMain => File(mainPy).existsSync();

  static Future<AppConfig> load() async {
    const root = defaultRoot;
    var outputDir = p.join(root, 'output');
    var whisper = 'large-v3';
    var chat = 'deepseek-chat';

    try {
      final file = File(p.join(root, 'config.json'));
      if (await file.exists()) {
        final decoded = jsonDecode(await file.readAsString(encoding: utf8));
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
    );
  }
}
