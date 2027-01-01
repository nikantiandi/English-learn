import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path/path.dart' as p;

import 'app_http_client.dart';
import 'app_paths.dart';
import 'pronunciation_audio_cache.dart';
import 'windows_job_object.dart';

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

/// 全局共享的“优先在线真人单词发音”开关。
class HumanPronunciationPreference {
  HumanPronunciationPreference._();

  static final ValueNotifier<bool> notifier = ValueNotifier<bool>(true);

  static bool get current => notifier.value;

  static void set(bool enabled) {
    if (notifier.value != enabled) {
      notifier.value = enabled;
    }
  }
}

/// 单词本地发音接口。
abstract interface class PronunciationService {
  Future<void> speak(String text);
  Future<void> stop();
  void dispose();
}

/// 真人音频播放抽象（便于单元测试替换 `media_kit` 播放器）。
abstract interface class PronunciationAudioPlayer {
  Future<void> playFile(String path);
  Future<void> stop();
  void dispose();
}

/// 基于 `media_kit` 的懒加载短音频播放器。
class MediaKitPronunciationAudioPlayer implements PronunciationAudioPlayer {
  Player? _player;
  bool _disposed = false;

  Player? _ensurePlayer() {
    if (_disposed) return null;
    if (_player != null) return _player;
    try {
      return _player = Player();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> playFile(String path) async {
    final player = _ensurePlayer();
    if (player == null) {
      throw StateError('MediaKit Player unavailable');
    }
    await player.open(Media(Uri.file(path).toString()), play: true);
  }

  @override
  Future<void> stop() async {
    final player = _player;
    if (player == null) return;
    try {
      await player.stop();
    } catch (_) {
      // 忽略停止时的底层异常。
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    final player = _player;
    _player = null;
    if (player != null) {
      unawaited(player.dispose().catchError((_) {}));
    }
  }
}

/// 优先播放本地缓存的在线真人词典音频，未命中/超时/断网/长句时自动无感回退系统 SAPI5 语音。
class CachedHumanPronunciationService implements PronunciationService {
  CachedHumanPronunciationService({
    PronunciationService? fallback,
    PronunciationAudioCache? cache,
    PronunciationAudioPlayer? audioPlayer,
    AppHttpClientFactory? httpClientFactory,
    bool? forceDisabled,
  }) : _disabled =
           forceDisabled ?? Platform.environment.containsKey('FLUTTER_TEST'),
       _fallback = fallback ?? SystemPronunciationService(forceDisabled: forceDisabled),
       cache =
           cache ??
           PronunciationAudioCache(httpClientFactory: httpClientFactory),
       _audioPlayer = audioPlayer ?? MediaKitPronunciationAudioPlayer();

  final bool _disabled;
  final PronunciationService _fallback;
  final PronunciationAudioCache cache;
  final PronunciationAudioPlayer _audioPlayer;
  int _speakEpoch = 0;
  bool _disposed = false;

  @override
  Future<void> speak(String text, {PronunciationAccent? accent}) async {
    final trimmed = text.trim();
    if (_disabled || _disposed || trimmed.isEmpty) return;

    final epoch = ++_speakEpoch;
    final resolvedAccent = accent ?? PronunciationAccentPreference.current;

    // 切词时先停止上一次播放。
    unawaited(_audioPlayer.stop().catchError((_) {}));
    unawaited(_fallback.stop().catchError((_) {}));

    if (HumanPronunciationPreference.current &&
        PronunciationAudioCache.isEligibleForHumanAudio(trimmed)) {
      final file = await cache.resolveAudioFile(trimmed, resolvedAccent);
      if (_disposed || epoch != _speakEpoch) return;
      if (file != null) {
        try {
          await _audioPlayer.playFile(file.path);
          return;
        } catch (_) {
          // 播放器不可用或音频损坏时无缝回退系统语音。
        }
      }
      if (_disposed || epoch != _speakEpoch) return;
    }

    final fallback = _fallback;
    if (fallback is SystemPronunciationService) {
      await fallback.speak(trimmed, accent: resolvedAccent);
    } else {
      await fallback.speak(trimmed);
    }
  }

  @override
  Future<void> stop() async {
    if (_disabled) return;
    _speakEpoch++;
    await Future.wait<void>([
      _audioPlayer.stop().catchError((_) {}),
      _fallback.stop().catchError((_) {}),
    ]);
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _speakEpoch++;
    _audioPlayer.dispose();
    cache.dispose();
    _fallback.dispose();
  }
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
[Console]::InputEncoding = [System.Text.Encoding]::UTF8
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
    $line = [Console]::In.ReadLine()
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
    if ($line.StartsWith('TEXT:')) {
      try {
        $text = [System.Uri]::UnescapeDataString($line.Substring(5))
        $synth.SpeakAsyncCancelAll()
        [void]$synth.SpeakAsync($text)
      } catch {}
    }
  }
} finally {
  try { $synth.SpeakAsyncCancelAll() } catch {}
  try { $synth.Dispose() } catch {}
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
      final payload = 'TEXT:${Uri.encodeComponent(trimmed)}';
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

  Future<String> _ensureWindowsWorkerScriptFile() async {
    final scriptPath = p.join(
      AppPaths.resolveDataDirectory(),
      'cache',
      'tts_worker.ps1',
    );
    final file = File(scriptPath);
    await file.parent.create(recursive: true);
    if (!await file.exists() ||
        await file.readAsString(encoding: utf8) != _windowsWorkerScript) {
      await file.writeAsString(
        _windowsWorkerScript,
        encoding: utf8,
        flush: true,
      );
    }
    return scriptPath;
  }

  Future<Process?> _startWindowsWorker() async {
    try {
      final scriptPath = await _ensureWindowsWorkerScriptFile();
      if (_disposed) return null;
      final process = await Process.start('powershell', [
        '-NoProfile',
        '-NonInteractive',
        '-NoLogo',
        '-ExecutionPolicy',
        'Bypass',
        '-File',
        scriptPath,
      ]);
      WindowsProcessJobGuard.instance.attachProcess(process.pid);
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
