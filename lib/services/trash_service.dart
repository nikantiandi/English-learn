import 'dart:convert';
import 'dart:io';

/// 用 Windows 回收站 API 移动文件夹，失败时抛出异常。
class TrashService {
  Future<void> moveDirectoryToRecycleBin(String path) async {
    if (!Platform.isWindows) {
      throw UnsupportedError('回收站仅支持 Windows');
    }

    final directory = Directory(path);
    if (!await directory.exists()) {
      throw FileSystemException('文件夹不存在', path);
    }

    final encoded = base64Encode(utf8.encode(path));
    final script = [
      r"$ErrorActionPreference = 'Stop'",
      'Add-Type -AssemblyName Microsoft.VisualBasic',
      "\$target = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('$encoded'))",
      r'[Microsoft.VisualBasic.FileIO.FileSystem]::DeleteDirectory($target, [Microsoft.VisualBasic.FileIO.UIOption]::OnlyErrorDialogs, [Microsoft.VisualBasic.FileIO.RecycleOption]::SendToRecycleBin)',
    ].join('; ');

    final result = await Process.run(
      'powershell',
      [
        '-NoProfile',
        '-NonInteractive',
        '-WindowStyle',
        'Hidden',
        '-Command',
        script,
      ],
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );

    if (result.exitCode != 0) {
      final message = result.stderr.toString().trim();
      throw Exception(
        message.isEmpty ? '移动到回收站失败（退出码 ${result.exitCode}）' : message,
      );
    }

    if (await directory.exists()) {
      throw Exception('文件夹仍在原位置，移动到回收站未生效');
    }
  }
}
