import 'dart:io';

import 'package:path/path.dart' as p;

/// 统一解析 English-learn 的用户数据目录与关键配置文件路径。
///
/// 避免各服务散落重复拼接 `%APPDATA%` 或在缺少环境变量时回退到可能只读的当前工作目录。
class AppPaths {
  const AppPaths._();

  static const String appFolderName = 'English-learn';

  static String resolveDataDirectory({
    String? override,
    Map<String, String>? environment,
  }) {
    final trimmedOverride = override?.trim() ?? '';
    if (trimmedOverride.isNotEmpty) {
      return p.normalize(trimmedOverride);
    }

    final env = environment ?? Platform.environment;
    final appData = env['APPDATA']?.trim() ?? '';
    if (appData.isNotEmpty) {
      return p.normalize(p.join(appData, appFolderName));
    }

    final localAppData = env['LOCALAPPDATA']?.trim() ?? '';
    if (localAppData.isNotEmpty) {
      return p.normalize(p.join(localAppData, appFolderName));
    }

    final home = (env['USERPROFILE'] ?? env['HOME'])?.trim() ?? '';
    if (home.isNotEmpty) {
      return p.normalize(p.join(home, '.english-learn'));
    }

    return p.normalize(p.join(Directory.systemTemp.path, appFolderName));
  }

  static String userConfigPath({
    String? dataDir,
    Map<String, String>? environment,
  }) {
    return p.join(
      resolveDataDirectory(override: dataDir, environment: environment),
      'config.json',
    );
  }

  static String backendPointerPath({
    String? dataDir,
    Map<String, String>? environment,
  }) {
    return p.join(
      resolveDataDirectory(override: dataDir, environment: environment),
      'backend_path.txt',
    );
  }
}
