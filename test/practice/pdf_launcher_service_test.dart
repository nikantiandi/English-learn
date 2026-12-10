import 'dart:io';

import 'package:bilisub_studio/practice/services/pdf_launcher_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('支持包含 &、^、% 等特殊字符的目录名并直接调用安全打开器', () async {
    final root = await Directory.systemTemp.createTemp('kaoyan-pdf-&^%-');
    addTearDown(() => root.delete(recursive: true));
    final pdfFile = File(p.join(root.path, '2025 & true^exam%1.pdf'));
    await pdfFile.writeAsBytes(const [0x25, 0x50, 0x44, 0x46]);

    String? launchedPath;
    final service = WindowsPdfLauncherService(
      openFileOverride: (resolved) async {
        launchedPath = resolved;
        return 42;
      },
    );

    expect(
      service.existsPdf(
        sourceRootDir: root.path,
        relativePath: '2025 & true^exam%1.pdf',
      ),
      isTrue,
    );
    final result = await service.openPdf(
      sourceRootDir: root.path,
      relativePath: '2025 & true^exam%1.pdf',
    );
    expect(result.opened, isTrue);
    expect(launchedPath, isNotNull);
    expect(p.canonicalize(launchedPath!), p.canonicalize(pdfFile.path));
  });

  test('拒绝目录穿越路径与非 PDF 文件', () async {
    final root = await Directory.systemTemp.createTemp('kaoyan-pdf-safe-');
    addTearDown(() => root.delete(recursive: true));
    final exeFile = File(p.join(root.path, 'evil.exe'));
    await exeFile.writeAsString('stub');

    var called = false;
    final service = WindowsPdfLauncherService(
      openFileOverride: (_) async {
        called = true;
        return 42;
      },
    );

    final traversal = await service.openPdf(
      sourceRootDir: root.path,
      relativePath: '../escape.pdf',
    );
    expect(traversal.opened, isFalse);

    final nonPdf = await service.openPdf(
      sourceRootDir: root.path,
      relativePath: 'evil.exe',
    );
    expect(nonPdf.opened, isFalse);
    expect(called, isFalse);
  });

  test('底层 ShellExecute 返回 <= 32 时报告打开失败', () async {
    final root = await Directory.systemTemp.createTemp('kaoyan-pdf-fail-');
    addTearDown(() => root.delete(recursive: true));
    final pdfFile = File(p.join(root.path, 'exam.pdf'));
    await pdfFile.writeAsBytes(const [0x25, 0x50, 0x44, 0x46]);

    final service = WindowsPdfLauncherService(
      openFileOverride: (_) async => 31,
    );
    final result = await service.openPdf(
      sourceRootDir: root.path,
      relativePath: 'exam.pdf',
    );
    expect(result.opened, isFalse);
    expect(result.errorMessage, contains('31'));
  });
}
