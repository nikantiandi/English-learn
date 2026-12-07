import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../config.dart';
import 'app_paths.dart';
import 'atomic_file_writer.dart';

class BackendIssue {
  const BackendIssue(this.title, this.detail);

  final String title;
  final String detail;
}

class BackendCheckResult {
  const BackendCheckResult({
    required this.root,
    required this.rootExists,
    required this.pythonExists,
    this.pythonHealthy = true,
    required this.mainExists,
    required this.configExists,
    required this.outputExists,
    required this.pythonVersion,
    required this.issues,
  });

  final String root;
  final bool rootExists;
  final bool pythonExists;
  final bool pythonHealthy;
  final bool mainExists;
  final bool configExists;
  final bool outputExists;
  final String? pythonVersion;
  final List<BackendIssue> issues;

  bool get ready =>
      rootExists && pythonExists && pythonHealthy && mainExists && configExists;
}

class BackendService {
  const BackendService({this.processRunner, this.pointerFilePath});

  final Future<ProcessResult> Function(
    String executable,
    List<String> arguments,
  )?
  processRunner;
  final String? pointerFilePath;

  Future<BackendCheckResult> check(AppConfig config) async {
    final rootExists = await Directory(config.bilisubRoot).exists();
    final pythonExists = await File(config.pythonExe).exists();
    final mainExists = await File(config.mainPy).exists();
    final configExists = await File(config.configFile).exists();
    final outputExists = await Directory(config.outputDir).exists();
    final issues = <BackendIssue>[];

    if (!rootExists) {
      issues.add(
        const BackendIssue('后端目录不存在', '请选择已安装的 BiliSub 目录，或重新运行安装器。'),
      );
    }
    if (!pythonExists) {
      issues.add(
        const BackendIssue('Python 环境缺失', '后端目录中未找到 .venv\\Scripts\\python.exe。'),
      );
    }
    if (!mainExists) {
      issues.add(const BackendIssue('入口文件缺失', '后端目录中未找到 main.py。'));
    }
    if (!configExists) {
      issues.add(
        BackendIssue('配置文件缺失', '未找到配置文件：${config.configFile}。'),
      );
    }
    if (!outputExists) {
      issues.add(const BackendIssue('输出目录不存在', '首次生成时会尝试创建，也可手动创建。'));
    }

    String? pythonVersion;
    var pythonHealthy = !pythonExists;
    if (pythonExists) {
      try {
        final result =
            await (processRunner != null
                    ? processRunner!(config.pythonExe, const ['--version'])
                    : Process.run(config.pythonExe, const ['--version']))
                .timeout(const Duration(seconds: 5));
        final text = '${result.stdout}${result.stderr}'.trim();
        if (result.exitCode == 0) {
          pythonHealthy = true;
          if (text.isNotEmpty) pythonVersion = text;
        } else {
          pythonHealthy = false;
          issues.add(
            BackendIssue(
              'Python 无法启动',
              text.isEmpty
                  ? '退出码 ${result.exitCode}，请检查 .venv 是否完整或重新安装后端依赖。'
                  : '退出码 ${result.exitCode}：$text',
            ),
          );
        }
      } catch (_) {
        pythonHealthy = false;
        issues.add(
          const BackendIssue('Python 无法启动', '请检查 .venv 是否完整或重新安装后端依赖。'),
        );
      }
    }

    return BackendCheckResult(
      root: config.bilisubRoot,
      rootExists: rootExists,
      pythonExists: pythonExists,
      pythonHealthy: pythonHealthy,
      mainExists: mainExists,
      configExists: configExists,
      outputExists: outputExists,
      pythonVersion: pythonVersion,
      issues: List<BackendIssue>.unmodifiable(issues),
    );
  }

  Future<void> saveBackendPath(String root) async {
    final normalized = p.normalize(root.trim());
    if (!await Directory(normalized).exists()) {
      throw ArgumentError('请选择一个存在的 BiliSub 后端目录。');
    }
    final file = File(pointerFilePath ?? AppPaths.backendPointerPath());
    await file.parent.create(recursive: true);
    final temp = File(
      '${file.path}.tmp-$pid-${DateTime.now().microsecondsSinceEpoch}',
    );
    try {
      await temp.writeAsString(normalized, encoding: utf8, flush: true);
      await atomicReplaceFile(temp.path, file.path);
    } finally {
      if (await temp.exists()) await temp.delete();
    }
  }
}
