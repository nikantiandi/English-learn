import 'dart:io';

import 'package:ffi/ffi.dart' show using;
import 'package:path/path.dart' as p;
import 'package:win32/win32.dart';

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
  const WindowsPdfLauncherService({this.openFileOverride});

  final Future<int> Function(String resolvedPath)? openFileOverride;

  String? _resolveSafe(String sourceRootDir, String relativePath) {
    final trimmedRoot = sourceRootDir.trim();
    final trimmedRel = relativePath.trim();
    if (trimmedRoot.isEmpty || trimmedRel.isEmpty) return null;
    final cleanRel = trimmedRel.replaceAll('/', r'\');
    final normalizedRoot = p.normalize(p.absolute(trimmedRoot));
    final resolved = p.normalize(p.join(normalizedRoot, cleanRel));
    if (!p.isWithin(p.canonicalize(normalizedRoot), p.canonicalize(resolved))) {
      return null;
    }
    if (p.extension(resolved).toLowerCase() != '.pdf') {
      return null;
    }
    return toWindowsPath(resolved);
  }

  @override
  bool existsPdf({
    required String sourceRootDir,
    required String relativePath,
  }) {
    final resolved = _resolveSafe(sourceRootDir, relativePath);
    if (resolved == null) return false;
    return File(resolved).existsSync();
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
    final resolved = _resolveSafe(sourceRootDir, relativePath);
    if (resolved == null) {
      return const PdfLaunchResult(
        opened: false,
        errorMessage: '无效的 PDF 文件路径，已拒绝打开。',
      );
    }
    if (!await File(resolved).exists()) {
      return PdfLaunchResult(
        opened: false,
        resolvedPath: resolved,
        errorMessage: '未找到 PDF 文件：$resolved。请在「设置 → 题目练习」确认真题目录。',
      );
    }
    try {
      final code = openFileOverride != null
          ? await openFileOverride!(resolved)
          : _shellOpenFile(resolved);
      if (code <= 32) {
        return PdfLaunchResult(
          opened: false,
          resolvedPath: resolved,
          errorMessage: '无法调用默认 PDF 阅读器打开文件（系统错误码 $code）。',
        );
      }
      return PdfLaunchResult(opened: true, resolvedPath: resolved);
    } catch (e) {
      return PdfLaunchResult(
        opened: false,
        resolvedPath: resolved,
        errorMessage: '打开 PDF 失败：$e',
      );
    }
  }

  static int _shellOpenFile(String resolvedPath) {
    return using((arena) {
      final result = ShellExecute(
        null,
        arena.pcwstr('open'),
        arena.pcwstr(resolvedPath),
        null,
        null,
        SW_SHOWNORMAL,
      );
      return result.address;
    });
  }
}
