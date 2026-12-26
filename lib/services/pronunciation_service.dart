import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 英文发音口音（用于系统 SAPI5 / PowerShell / 朗读条）。
enum PronunciationAccent {
  us('en-US', '美音', 'US'),
  uk('en-GB', '英音', 'UK');

  const PronunciationAccent(this.locale, this.label, this.shortLabel);

  final String locale;
  final String label;
  final String shortLabel;

  static PronunciationAccent parse(Object? raw) {
    if (raw is String) {
      final lower = raw.trim().toLowerCase();
      if (lower == 'uk' || lower == 'en-gb' || lower == 'en_gb') {
        return PronunciationAccent.uk;
      }
    }
    return PronunciationAccent.us;
  }
}

/// 全局共享的当前口音偏好，供各处独立的发音实例即时读取。
class PronunciationAccentPreference {
  PronunciationAccentPreference._();

  static final ValueNotifier<PronunciationAccent> notifier =
      ValueNotifier<PronunciationAccent>(PronunciationAccent.us);

  static PronunciationAccent get current => notifier.value;

  static void set(PronunciationAccent accent) {
    if (notifier.value != accent) {
      notifier.value = accent;
    }
  }
}

/// 单词本地发音接口。
abstract interface class PronunciationService {
  Future<void> speak(String text);
  Future<void> stop();
  void dispose();
}

/// 基于本机系统语音合成（Windows 原生 SAPI5 / PowerShell 兜底 / macOS say / Linux spd-say）
/// 的离线发音实现。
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
function Select-AccentVoice([string]$targetLocale) {
  $en = $voices | Where-Object { $_.VoiceInfo.Culture.Name -ieq $targetLocale } | Select-Object -First 1
  if (-not $en) {
    $en = $voices | Where-Object { $_.VoiceInfo.Culture.Name -like 'en*' } | Select-Object -First 1
  }
  if ($en) { $synth.SelectVoice($en.VoiceInfo.Name) }
}
Select-AccentVoice 'en-US'
$synth.Rate = -1

try {
  while ($true) {
    $line = $sr.ReadLineAsync().GetAwaiter().GetResult()
    if ($null -eq $line) { break }
    if ($line -eq 'STOP') {
      $synth.SpeakAsyncCancelAll()
      continue
    }
    if ($line.StartsWith('LOCALE:')) {
      $locale = $line.Substring(7).Trim()
      if ($locale.Length -gt 0) {
        try { Select-AccentVoice $locale } catch {}
      }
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
  Future<void> speak(String text, {PronunciationAccent? accent}) async {
    final trimmed = text.trim();
    if (_disabled || _disposed || trimmed.isEmpty) return;
    final resolvedAccent = accent ?? PronunciationAccentPreference.current;

    if (Platform.isWindows) {
      if (useNativeChannel && !_nativeChannelUnavailable) {
        try {
          final Object channelArgs =
              accent == null && resolvedAccent == PronunciationAccent.us
              ? trimmed
              : <String, Object>{
                  'text': trimmed,
                  'locale': resolvedAccent.locale,
                };
          final ok = await _channel.invokeMethod<bool>('speak', channelArgs);
          if (ok == true || _disposed) return;
        } on MissingPluginException {
          _nativeChannelUnavailable = true;
        } catch (_) {
          // 原生 SAPI 通道偶发失败时降级到 PowerShell 兜底。
        }
      }
      if (!allowProcessFallback || _disposed) return;
      final payload = base64Encode(utf8.encode(trimmed));
      await _enqueueWindowsWorkerLine(
        'LOCALE:${resolvedAccent.locale}',
        allowRetry: true,
      );
      await _enqueueWindowsWorkerLine(payload, allowRetry: true);
      return;
    }

    await stop();
    if (_disposed) return;
    try {
      if (Platform.isMacOS) {
        _unixProcess = await Process.start('say', [trimmed]);
      } else if (Platform.isLinux) {
        _unixProcess = await Process.start('spd-say', [
          '-l',
          resolvedAccent.locale.toLowerCase(),
          trimmed,
        ]);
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
      final process = await Process.start('powershell', [
        '-NoProfile',
        '-NonInteractive',
        '-NoLogo',
        '-WindowStyle',
        'Hidden',
        '-Command',
        bootstrap,
      ]);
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
