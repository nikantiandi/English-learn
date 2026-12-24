import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 轻量封装 Android 系统 TextToSpeech（完全离线，无需额外依赖）。
class MobileTtsService {
  MobileTtsService() {
    _channel.setMethodCallHandler(_handleCallback);
  }

  static const _channel = MethodChannel('com.englishlearn.mobile/tts');

  void Function(String utteranceId)? onDone;
  void Function(String utteranceId, String? reason)? onError;
  Future<void> Function()? onBeforeSpeak;
  int _seq = 0;

  Future<void> _handleCallback(MethodCall call) async {
    if (call.method == 'onDone') {
      final id = call.arguments as String? ?? '';
      onDone?.call(id);
    } else if (call.method == 'onError') {
      final args = call.arguments;
      if (args is Map) {
        final id = (args['utteranceId'] as String?) ?? '';
        final reason = args['reason'] as String?;
        onError?.call(id, reason);
      } else {
        onError?.call(args as String? ?? '', null);
      }
    }
  }

  Future<String?> speak(
    String text, {
    double rate = 1.0,
    bool uk = false,
  }) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return null;
    try {
      await onBeforeSpeak?.call();
    } catch (_) {}
    final id = 'el_tts_${++_seq}';
    try {
      final ok = await _channel.invokeMethod<bool>('speak', {
        'text': cleaned,
        'rate': rate,
        'locale': uk ? 'en-GB' : 'en-US',
        'utteranceId': id,
      });
      if (ok != true) return null;
      return id;
    } catch (e) {
      debugPrint('[MobileTtsService] speak unavailable: $e');
      return null;
    }
  }

  Future<void> speakWord(String word, {bool uk = false}) async {
    await speak(word, rate: 0.92, uk: uk);
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod<bool>('stop');
    } catch (_) {}
  }
}
