import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 轻量封装 Android 系统 TextToSpeech（完全离线，无需额外依赖）。
class MobileTtsService {
  MobileTtsService() {
    _channel.setMethodCallHandler(_handleCallback);
  }

  static const _channel = MethodChannel('com.englishlearn.mobile/tts');

  void Function(String utteranceId)? onDone;
  void Function(String utteranceId)? onError;
  int _seq = 0;

  Future<void> _handleCallback(MethodCall call) async {
    final id = call.arguments as String? ?? '';
    if (call.method == 'onDone') {
      onDone?.call(id);
    } else if (call.method == 'onError') {
      onError?.call(id);
    }
  }

  Future<String?> speak(
    String text, {
    double rate = 1.0,
    bool uk = false,
  }) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return null;
    final id = 'el_tts_${++_seq}';
    try {
      await _channel.invokeMethod<bool>('speak', {
        'text': cleaned,
        'rate': rate,
        'locale': uk ? 'en-GB' : 'en-US',
        'utteranceId': id,
      });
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
