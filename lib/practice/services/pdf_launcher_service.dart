import 'dart:io';

import 'package:path/path.dart' as p;

import '../../utils.dart';

class PdfLaunchResult {
  const PdfLaunchResult({
    required this.opened,
    this.resolvedPath,
    this.errorMessage,
  });

  final bool opened;
  final String? resolvedPath;
  final String? errorMessage;
}

abstract interface class PdfLauncherService {
  bool existsPdf({
    required String sourceRootDir,
    required String relativePath,
  });

  Future<PdfLaunchResult> openPdf({
    required String sourceRootDir,
    required String relativePath,
  });
}

class WindowsPdfLauncherService implements PdfLauncherService {
  String _resolve(String sourceRootDir, String relativePath) {
    final cleanRel = relativePath.replaceAll('/', r'\');
    return toWindowsPath(p.normalize(p.join(sourceRootDir.trim(), cleanRel)));
  }

  @override
  bool existsPdf({
    required String sourceRootDir,
    required String relativePath,
  }) {
    if (sourceRootDir.trim().isEmpty || relativePath.trim().isEmpty) {
      return false;
    }
    return File(_resolve(sourceRootDir, relativePath)).existsSync();
  }

  @override
  Future<PdfLaunchResult> openPdf({
    required String sourceRootDir,
    required String relativePath,
  }) async {
    if (sourceRootDir.trim().isEmpty) {
      return const PdfLaunchResult(
        opened: false,
        errorMessage: '尚未设置考研真题 PDF 目录，请先在「设置 → 题目练习」中选择目录。',
      );
    }
    final resolved = _resolve(sourceRootDir, relativePath);
    if (!File(resolved).existsSync()) {
      return PdfLaunchResult(
        opened: false,
        resolvedPath: resolved,
        errorMessage: '未找到 PDF 文件：$resolved。请在「设置 → 题目练习」确认真题目录。',
      );
    }
    try {
      await Process.start(
        'cmd',
        ['/c', 'start', '', resolved],
        mode: ProcessStartMode.detached,
      );
      return PdfLaunchResult(opened: true, resolvedPath: resolved);
    } catch (e) {
      return PdfLaunchResult(
        opened: false,
        resolvedPath: resolved,
        errorMessage: '打开 PDF 失败：$e',
      );
    }
  }
}
