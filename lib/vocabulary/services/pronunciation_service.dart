import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

/// 单词本地发音接口。
abstract interface class PronunciationService {
  Future<void> speak(String text);
  Future<void> stop();
  void dispose();
}

/// 基于本机系统语音合成（Windows 原生 SAPI5 / PowerShell 兜底 / macOS say / Linux spd-say）
/// 的离线发音实现。
///
/// * 完全离线，不需要额外第三方插件或在线接口；
/// * 在 Windows 桌面端优先走原生 `ISpVoice` MethodChannel：零子进程、零冷启动、
///   切换词卡随时 `SPF_PURGEBEFORESPEAK` 打断重读，自动优先选择英语语音包；
/// * 若原生通道不可用（如独立 Dart 环境），自动降级到常驻隐藏 PowerShell 合成器，
///   并以异步 `FileStream(..., isAsync: true)` 读取 Dart 创建的 `FILE_FLAG_OVERLAPPED`
///   stdin 管道，避免 `.NET` 同步 `Console.In.ReadLine()` 在第二句卡死；
/// * 在 `flutter test` 环境下默认静默空转，避免测试拉起系统语音或外部进程。
class SystemPronunciationService implements PronunciationService {
  SystemPronunciationService({
    bool? forceDisabled,
    MethodChannel? channel,
    this.useNativeChannel = true,
    this.allowProcessFallback = true,
  }) : _disabled =
           forceDisabled ?? Platform.environment.containsKey('FLUTTER_TEST'),
       _channel = channel ?? defaultChannel;

  static const MethodChannel defaultChannel = MethodChannel(
    'bilisub_studio/pronunciation',
  );

  final bool _disabled;
  final MethodChannel _channel;
  final bool useNativeChannel;
  final bool allowProcessFallback;

  bool _nativeChannelUnavailable = false;
  Process? _windowsWorker;
  Future<Process?>? _startingWorker;
  Future<void> _windowsWriteChain = Future<void>.value();
  Process? _unixProcess;
  bool _disposed = false;

  /// Windows PowerShell 兜底合成器脚本。
  ///
  /// 注意：Dart `Process.start` 在 Windows 上以 `FILE_FLAG_OVERLAPPED` 创建子进程
  /// stdin 管道；不能直接调用 `[Console]::In.ReadLine()`（会以同步 `ReadFile` 读重叠
  /// 句柄，首句读完后在空管道上永久死锁）。必须显式用 `isAsync: $true` 的
  /// `FileStream` 配合 `ReadLineAsync()` 逐行读取。
  static const _windowsWorkerScript = r'''
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class BiliSubNativeStdin {
  [DllImport("kernel32.dll", SetLastError = true)]
  public static extern IntPtr GetStdHandle(int nStdHandle);
}
"@
$hIn = [BiliSubNativeStdin]::GetStdHandle(-10)
$sfh = New-Object Microsoft.Win32.SafeHandles.SafeFileHandle($hIn, $false)
$fs = New-Object System.IO.FileStream($sfh, [System.IO.FileAccess]::Read, 4096, $true)
$sr = New-Object System.IO.StreamReader($fs, [System.Text.Encoding]::UTF8)

Add-Type -AssemblyName System.Speech
$synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
$voices = $synth.GetInstalledVoices()
$en = $voices | Where-Object { $_.VoiceInfo.Culture.Name -eq 'en-US' } | Select-Object -First 1
if (-not $en) {
  $en = $voices | Where-Object { $_.VoiceInfo.Culture.Name -like 'en*' } | Select-Object -First 1
}
if ($en) { $synth.SelectVoice($en.VoiceInfo.Name) }
$synth.Rate = -1

try {
  while ($true) {
    $line = $sr.ReadLineAsync().GetAwaiter().GetResult()
    if ($null -eq $line) { break }
    if ($line -eq 'STOP') {
      $synth.SpeakAsyncCancelAll()
      continue
    }
    try {
      $text = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($line))
      $synth.SpeakAsyncCancelAll()
      [void]$synth.SpeakAsync($text)
    } catch {}
  }
} finally {
  try { $synth.SpeakAsyncCancelAll() } catch {}
  try { $synth.Dispose() } catch {}
  try { $sr.Dispose() } catch {}
}
''';

  @override
  Future<void> speak(String text) async {
    final trimmed = text.trim();
    if (_disabled || _disposed || trimmed.isEmpty) return;

    if (Platform.isWindows) {
      if (useNativeChannel && !_nativeChannelUnavailable) {
        try {
          final ok = await _channel.invokeMethod<bool>('speak', trimmed);
          if (ok == true || _disposed) return;
        } on MissingPluginException {
          _nativeChannelUnavailable = true;
        } catch (_) {
          // 原生 SAPI 通道偶发失败时降级到 PowerShell 兜底。
        }
      }
      if (!allowProcessFallback || _disposed) return;
      final payload = base64Encode(utf8.encode(trimmed));
      await _enqueueWindowsWorkerLine(payload, allowRetry: true);
      return;
    }

    await stop();
    if (_disposed) return;
    try {
      if (Platform.isMacOS) {
        _unixProcess = await Process.start('say', [trimmed]);
      } else if (Platform.isLinux) {
        _unixProcess = await Process.start('spd-say', [trimmed]);
      }
    } catch (_) {
      _unixProcess = null;
    }
  }

  @override
  Future<void> stop() async {
    if (_disabled) return;
    if (Platform.isWindows) {
      if (useNativeChannel && !_nativeChannelUnavailable) {
        try {
          await _channel.invokeMethod<bool>('stop');
        } on MissingPluginException {
          _nativeChannelUnavailable = true;
        } catch (_) {
          // 忽略停止时的通道异常。
        }
      }
      if (_windowsWorker != null) {
        await _enqueueWindowsWorkerLine('STOP', allowRetry: false);
      }
      return;
    }
    _unixProcess?.kill();
    _unixProcess = null;
  }

  /// 串行化写入 `worker.stdin`，防止连续快速点击导致并发 `flush()` 抛出
  /// `StateError: StreamSink is bound to a stream`。
  Future<void> _enqueueWindowsWorkerLine(
    String line, {
    required bool allowRetry,
  }) {
    final next = _windowsWriteChain
        .catchError((_) {})
        .then((_) => _writeLineToWindowsWorker(line, allowRetry: allowRetry));
    _windowsWriteChain = next;
    return next;
  }

  Future<void> _writeLineToWindowsWorker(
    String line, {
    required bool allowRetry,
  }) async {
    if (_disposed) return;
    final maxAttempts = allowRetry ? 2 : 1;
    for (var attempt = 0; attempt < maxAttempts; attempt++) {
      if (_disposed) return;
      final worker = attempt == 0 && !allowRetry
          ? _windowsWorker
          : await _ensureWindowsWorker();
      if (worker == null || _disposed) return;
      try {
        worker.stdin.writeln(line);
        await worker.stdin.flush();
        return;
      } catch (_) {
        _resetWindowsWorker();
      }
    }
  }

  Future<Process?> _ensureWindowsWorker() {
    final existing = _windowsWorker;
    if (existing != null) return Future.value(existing);
    final pending = _startingWorker;
    if (pending != null) return pending;

    final future = _startWindowsWorker();
    _startingWorker = future;
    return future.whenComplete(() {
      if (identical(_startingWorker, future)) {
        _startingWorker = null;
      }
    });
  }

  Future<Process?> _startWindowsWorker() async {
    try {
      final encoded = base64Encode(utf8.encode(_windowsWorkerScript));
      final bootstrap =
          "\$s = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('$encoded')); Invoke-Expression \$s";
      final process = await Process.start(
        'powershell',
        [
          '-NoProfile',
          '-NonInteractive',
          '-NoLogo',
          '-WindowStyle',
          'Hidden',
          '-Command',
          bootstrap,
        ],
      );
      // 丢弃 stdout/stderr，防止管道写满阻塞后台进程。
      process.stdout.drain<void>().ignore();
      process.stderr.drain<void>().ignore();
      unawaited(
        process.exitCode.then((_) {
          if (identical(_windowsWorker, process)) {
            _windowsWorker = null;
          }
        }),
      );
      if (_disposed) {
        process.kill();
        return null;
      }
      _windowsWorker = process;
      return process;
    } catch (_) {
      return null;
    }
  }

  void _resetWindowsWorker() {
    final worker = _windowsWorker;
    _windowsWorker = null;
    worker?.kill();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (!_disabled &&
        Platform.isWindows &&
        useNativeChannel &&
        !_nativeChannelUnavailable) {
      try {
        _channel.invokeMethod<bool>('stop').ignore();
      } catch (_) {
        // 引擎已释放时忽略。
      }
    }
    _resetWindowsWorker();
    _unixProcess?.kill();
    _unixProcess = null;
  }
}
