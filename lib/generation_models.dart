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

/// 精听生成队列中的单条待执行任务。
class QueuedGenerationTask {
  const QueuedGenerationTask({
    required this.id,
    required this.url,
    required this.skipTranslate,
    required this.withPhone,
    required this.enqueuedAt,
    this.page,
    this.isLocal = false,
    this.directAudio = false,
    this.title,
    this.series,
    this.feedUrl,
    this.guid,
    this.clipStartSeconds,
    this.clipEndSeconds,
    this.resume = false,
  });

  final String id;
  final String url;
  final int? page;
  final bool isLocal;
  final bool directAudio;
  final String? title;
  final String? series;
  final String? feedUrl;
  final String? guid;
  final bool skipTranslate;
  final bool withPhone;
  final double? clipStartSeconds;
  final double? clipEndSeconds;
  final bool resume;
  final DateTime enqueuedAt;

  String get displayTitle {
    final cleanTitle = title?.trim() ?? '';
    if (cleanTitle.isNotEmpty) return cleanTitle;
    final cleanSeries = series?.trim() ?? '';
    if (cleanSeries.isNotEmpty) return cleanSeries;
    return url;
  }

  /// 用于队列去重的规范化标识：允许同来源不同片段共存，避免重复点击叠加相同任务。
  String get dedupeKey =>
      '${url.trim()}|${page ?? ''}|$isLocal|$directAudio|${guid?.trim() ?? ''}|'
      '${clipStartSeconds ?? ''}|${clipEndSeconds ?? ''}';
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
