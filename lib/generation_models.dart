import 'dart:math' as math;

class GenerationRequest {
  const GenerationRequest({
    required this.url,
    this.page,
    this.isLocal = false,
    this.directAudio = false,
    this.title,
    this.series,
    this.feedUrl,
    this.guid,
    this.durationSeconds,
  });

  final String url;
  final int? page;
  final bool isLocal;
  final bool directAudio;
  final String? title;
  final String? series;
  final String? feedUrl;
  final String? guid;
  final double? durationSeconds;
}

class GenerationOptions {
  const GenerationOptions({
    required this.skipTranslate,
    required this.withPhone,
    this.startSeconds,
    this.endSeconds,
  });

  final bool skipTranslate;
  final bool withPhone;
  final double? startSeconds;
  final double? endSeconds;

  bool get hasClip => startSeconds != null || endSeconds != null;
}

String formatGenerationClock(double seconds) {
  final total = seconds.isFinite ? math.max(0, seconds.round()) : 0;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final secs = total % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = secs.toString().padLeft(2, '0');
  return hours > 0 ? '$hours:$mm:$ss' : '$mm:$ss';
}

double? parseGenerationTime(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return null;
  final parts = value.split(':');
  if (parts.length > 3) return null;
  double total = 0;
  for (var i = 0; i < parts.length; i++) {
    final part = parts[i].trim();
    final number = double.tryParse(part);
    if (number == null || !number.isFinite || number < 0) return null;
    if (i < parts.length - 1 && number != number.roundToDouble()) return null;
    total = total * 60 + number;
  }
  return total;
}
