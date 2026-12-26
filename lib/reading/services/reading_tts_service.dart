import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import '../../services/pronunciation_service.dart';

const readingTtsRates = <double>[0.75, 0.9, 1.0, 1.15, 1.25, 1.5];

enum ReadingTtsPlaybackResult { completed, stopped }

/// 阅读朗读服务：每次调用代表一句，返回时表示该句已播完或被停止。
abstract interface class ReadingTtsService {
  Future<ReadingTtsPlaybackResult> speak(String text, {required double rate});

  Future<void> stop();

  void dispose();
}

/// 基于 Windows SAPI5 / PowerShell、macOS say、Linux spd-say 的离线朗读实现。
class SystemReadingTtsService implements ReadingTtsService {
  SystemReadingTtsService({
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
  bool _disposed = false;
  bool _polling = false;
  int _generation = 0;
  Timer? _pollTimer;
  Process? _process;
  Completer<ReadingTtsPlaybackResult>? _pending;

  @override
  Future<ReadingTtsPlaybackResult> speak(
    String text, {
    required double rate,
    PronunciationAccent? accent,
  }) async {
    final trimmed = text.trim();
    if (_disposed) return ReadingTtsPlaybackResult.stopped;
    if (_disabled || trimmed.isEmpty) {
      return ReadingTtsPlaybackResult.completed;
    }
    final resolvedAccent = accent ?? PronunciationAccentPreference.current;

    await stop();
    if (_disposed) return ReadingTtsPlaybackResult.stopped;
    final generation = _generation;
    final completer = Completer<ReadingTtsPlaybackResult>();
    _pending = completer;

    if (Platform.isWindows && useNativeChannel && !_nativeChannelUnavailable) {
      try {
        final started = await _channel.invokeMethod<bool>('speak', {
          'text': trimmed,
          'rate': rate,
          'locale': resolvedAccent.locale,
        });
        if (started == true) {
          _startNativePolling(generation);
          return await completer.future;
        }
      } on MissingPluginException {
        _nativeChannelUnavailable = true;
      } catch (_) {
        _nativeChannelUnavailable = true;
      }
    }

    if (!allowProcessFallback || _disposed) {
      _complete(generation, ReadingTtsPlaybackResult.stopped);
      return completer.future;
    }
    unawaited(_speakWithProcess(trimmed, rate, resolvedAccent, generation));
    return completer.future;
  }

  void _startNativePolling(int generation) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(milliseconds: 100), (_) async {
      if (_polling || generation != _generation) return;
      _polling = true;
      try {
        final speaking =
            await _channel.invokeMethod<bool>('isSpeaking') ?? false;
        if (generation == _generation && !speaking) {
          _complete(generation, ReadingTtsPlaybackResult.completed);
        }
      } catch (_) {
        if (generation == _generation) {
          _complete(generation, ReadingTtsPlaybackResult.completed);
        }
      } finally {
        _polling = false;
      }
    });
  }

  Future<void> _speakWithProcess(
    String text,
    double rate,
    PronunciationAccent accent,
    int generation,
  ) async {
    try {
      final process = await _startProcess(text, rate, accent);
      if (process == null || generation != _generation || _disposed) {
        process?.kill();
        _complete(generation, ReadingTtsPlaybackResult.stopped);
        return;
      }
      _process = process;
      process.stdout.drain<void>().ignore();
      process.stderr.drain<void>().ignore();
      final exitCode = await process.exitCode;
      if (identical(_process, process)) _process = null;
      _complete(
        generation,
        generation == _generation && exitCode == 0
            ? ReadingTtsPlaybackResult.completed
            : ReadingTtsPlaybackResult.stopped,
      );
    } catch (_) {
      _complete(generation, ReadingTtsPlaybackResult.stopped);
    }
  }

  Future<Process?> _startProcess(
    String text,
    double rate,
    PronunciationAccent accent,
  ) async {
    if (Platform.isWindows) {
      final payload = base64Encode(utf8.encode(text));
      final sapiRate = ((rate - 1) * 20).round().clamp(-10, 10);
      final targetLocale = accent.locale;
      final script =
          '''
Add-Type -AssemblyName System.Speech
\$synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
\$voices = \$synth.GetInstalledVoices()
\$en = \$voices | Where-Object { \$_.VoiceInfo.Culture.Name -ieq '$targetLocale' } | Select-Object -First 1
if (-not \$en) { \$en = \$voices | Where-Object { \$_.VoiceInfo.Culture.Name -like 'en*' } | Select-Object -First 1 }
if (\$en) { \$synth.SelectVoice(\$en.VoiceInfo.Name) }
\$synth.Rate = $sapiRate
\$text = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('$payload'))
\$synth.Speak(\$text)
''';
      return Process.start('powershell', [
        '-NoProfile',
        '-NonInteractive',
        '-NoLogo',
        '-WindowStyle',
        'Hidden',
        '-Command',
        script,
      ]);
    }
    if (Platform.isMacOS) {
      return Process.start('say', [
        '-r',
        (175 * rate).round().toString(),
        text,
      ]);
    }
    if (Platform.isLinux) {
      return Process.start('spd-say', [
        '-l',
        accent.locale.toLowerCase(),
        '-r',
        ((rate - 1) * 100).round().toString(),
        text,
      ]);
    }
    return null;
  }

  void _complete(int generation, ReadingTtsPlaybackResult result) {
    if (generation != _generation) return;
    _pollTimer?.cancel();
    _pollTimer = null;
    final completer = _pending;
    _pending = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete(result);
    }
  }

  @override
  Future<void> stop() => _stopInternal(allowWhenDisposed: false);

  Future<void> _stopInternal({required bool allowWhenDisposed}) async {
    final completer = _pending;
    _generation++;
    _pollTimer?.cancel();
    _pollTimer = null;
    _process?.kill();
    _process = null;
    _pending = null;
    if (completer != null && !completer.isCompleted) {
      completer.complete(ReadingTtsPlaybackResult.stopped);
    }
    if (_disabled || (_disposed && !allowWhenDisposed)) return;
    if (Platform.isWindows && useNativeChannel && !_nativeChannelUnavailable) {
      try {
        await _channel.invokeMethod<bool>('stop');
      } catch (_) {
        // 停止失败时仍以 Dart 侧状态为准，确保调用方立即恢复。
      }
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    unawaited(_stopInternal(allowWhenDisposed: true));
  }
}
