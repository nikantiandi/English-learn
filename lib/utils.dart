import 'dart:convert';
import 'dart:io';

String formatClock(Duration duration) {
  final total = duration.inSeconds;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  if (hours > 0) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }
  return '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}';
}

String formatDateLabel(DateTime time) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final date = DateTime(time.year, time.month, time.day);
  final diff = today.difference(date).inDays;
  if (diff <= 0) return '今天';
  if (diff == 1) return '昨天';
  if (diff < 7) return '$diff 天前';
  if (time.year == now.year) return '${time.month}月${time.day}日';
  return '${time.year}年${time.month}月${time.day}日';
}

/// 资源管理器不接受混合分隔符（如 D:/foo\bar），统一成反斜杠。
String toWindowsPath(String path) {
  if (!Platform.isWindows) return path;
  return path.replaceAll('/', r'\');
}

Future<void> openInExplorer(String path) async {
  try {
    await Process.start('explorer', [
      toWindowsPath(path),
    ], mode: ProcessStartMode.detached);
  } catch (_) {
    // explorer 打不开时静默失败，用户仍能看到路径。
  }
}

/// 打开所在文件夹并选中指定文件。
Future<void> revealInExplorer(String path) async {
  final target = toWindowsPath(path);
  if (!File(target).existsSync()) {
    await openInExplorer(File(target).parent.path);
    return;
  }

  final encoded = base64Encode(utf8.encode(target));
  final script = [
    r"$ErrorActionPreference = 'Stop'",
    "\$p = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('$encoded'))",
    r'Start-Process -FilePath explorer.exe -ArgumentList ("/select," + [char]34 + $p + [char]34)',
  ].join('; ');

  try {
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
      await openInExplorer(File(target).parent.path);
    }
  } catch (_) {
    await openInExplorer(File(target).parent.path);
  }
}

String ellipsize(String text, int max) {
  if (text.length <= max) return text;
  return '${text.substring(0, max)}…';
}
