import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// 单集精听的本地进度与难句收藏。
class EpisodeProgress {
  const EpisodeProgress({
    this.positionMs = 0,
    this.durationMs = 0,
    this.activeSentenceIndex = 0,
    this.totalSentences = 0,
    this.maxReachedIndex = 0,
    this.starredIndices = const <int>{},
    this.listenedSeconds = 0,
    this.completed = false,
    this.lastStudiedAt,
  });

  final int positionMs;
  final int durationMs;
  final int activeSentenceIndex;
  final int totalSentences;
  final int maxReachedIndex;
  final Set<int> starredIndices;
  final int listenedSeconds;
  final bool completed;
  final DateTime? lastStudiedAt;

  /// 是否实际开始听过（仅打开未播不算开始）。
  bool get hasStarted =>
      completed ||
      positionMs > 0 ||
      activeSentenceIndex > 0 ||
      maxReachedIndex > 0 ||
      listenedSeconds > 0;

  /// 是否值得持久化（开始听过或收藏了难句）。
  bool get hasMeaningfulState => hasStarted || starredIndices.isNotEmpty;

  /// 0.0 ~ 1.0 精听进度比例（优先基于已触达句数，回退到音频时长）。
  double get progressRatio {
    if (completed) return 1.0;
    if (totalSentences > 0) {
      if (!hasStarted) return 0.0;
      return ((maxReachedIndex + 1) / totalSentences).clamp(0.0, 1.0);
    }
    if (durationMs > 0 && positionMs > 0) {
      return (positionMs / durationMs).clamp(0.0, 1.0);
    }
    return 0.0;
  }

  int get progressPercent => (progressRatio * 100).round().clamp(0, 100);

  EpisodeProgress copyWith({
    int? positionMs,
    int? durationMs,
    int? activeSentenceIndex,
    int? totalSentences,
    int? maxReachedIndex,
    Set<int>? starredIndices,
    int? listenedSeconds,
    bool? completed,
    DateTime? lastStudiedAt,
    bool clearLastStudiedAt = false,
  }) {
    return EpisodeProgress(
      positionMs: positionMs ?? this.positionMs,
      durationMs: durationMs ?? this.durationMs,
      activeSentenceIndex: activeSentenceIndex ?? this.activeSentenceIndex,
      totalSentences: totalSentences ?? this.totalSentences,
      maxReachedIndex: maxReachedIndex ?? this.maxReachedIndex,
      starredIndices: starredIndices ?? this.starredIndices,
      listenedSeconds: listenedSeconds ?? this.listenedSeconds,
      completed: completed ?? this.completed,
      lastStudiedAt: clearLastStudiedAt
          ? null
          : (lastStudiedAt ?? this.lastStudiedAt),
    );
  }

  Map<String, Object?> toJson() {
    final sortedStars = starredIndices.toList()..sort();
    return {
      'positionMs': positionMs,
      'durationMs': durationMs,
      'activeSentenceIndex': activeSentenceIndex,
      'totalSentences': totalSentences,
      'maxReachedIndex': maxReachedIndex,
      'starredIndices': sortedStars,
      'listenedSeconds': listenedSeconds,
      'completed': completed,
      if (lastStudiedAt != null)
        'lastStudiedAt': lastStudiedAt!.toIso8601String(),
    };
  }

  static EpisodeProgress? fromJson(Object? raw) {
    if (raw is! Map) return null;
    int readNonNegInt(String key) {
      final value = raw[key];
      if (value is num && !value.isNaN && !value.isInfinite) {
        final rounded = value.round();
        return rounded < 0 ? 0 : rounded;
      }
      return 0;
    }

    final stars = <int>{};
    final rawStars = raw['starredIndices'];
    if (rawStars is List) {
      for (final item in rawStars) {
        if (item is num && !item.isNaN && !item.isInfinite) {
          final idx = item.round();
          if (idx >= 0) stars.add(idx);
        }
      }
    }

    final rawTime = raw['lastStudiedAt'];
    final lastStudiedAt = rawTime is String ? DateTime.tryParse(rawTime) : null;

    return EpisodeProgress(
      positionMs: readNonNegInt('positionMs'),
      durationMs: readNonNegInt('durationMs'),
      activeSentenceIndex: readNonNegInt('activeSentenceIndex'),
      totalSentences: readNonNegInt('totalSentences'),
      maxReachedIndex: readNonNegInt('maxReachedIndex'),
      starredIndices: Set<int>.unmodifiable(stars),
      listenedSeconds: readNonNegInt('listenedSeconds'),
      completed: raw['completed'] == true,
      lastStudiedAt: lastStudiedAt,
    );
  }
}

/// 全部精听分集的断点进度与按日累计精听时长。
class ListeningProgressData {
  const ListeningProgressData({
    this.episodes = const <String, EpisodeProgress>{},
    this.dailySeconds = const <String, int>{},
  });

  final Map<String, EpisodeProgress> episodes;
  final Map<String, int> dailySeconds;

  EpisodeProgress? forEpisode(String dirPath) {
    final normalized = p.normalize(dirPath);
    final direct = episodes[normalized];
    if (direct != null) return direct;
    for (final entry in episodes.entries) {
      if (p.equals(entry.key, normalized)) return entry.value;
    }
    return null;
  }

  int get totalListenedSeconds {
    if (dailySeconds.isNotEmpty) {
      var sum = 0;
      for (final value in dailySeconds.values) {
        sum += value;
      }
      return sum;
    }
    var fallback = 0;
    for (final progress in episodes.values) {
      fallback += progress.listenedSeconds;
    }
    return fallback;
  }

  int todayListenedSeconds([DateTime? now]) {
    final key = listeningDayKey(now ?? DateTime.now());
    return dailySeconds[key] ?? 0;
  }

  int get completedEpisodeCount =>
      episodes.values.where((item) => item.completed).length;

  int get totalStarredCount {
    var total = 0;
    for (final item in episodes.values) {
      total += item.starredIndices.length;
    }
    return total;
  }

  ListeningProgressData copyWith({
    Map<String, EpisodeProgress>? episodes,
    Map<String, int>? dailySeconds,
  }) {
    return ListeningProgressData(
      episodes: episodes ?? this.episodes,
      dailySeconds: dailySeconds ?? this.dailySeconds,
    );
  }
}

String listeningDayKey(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '$year-$month-$day';
}

/// 精听断点、难句收藏与每日精听时长持久化在本机用户目录。
class ListeningProgressService {
  ListeningProgressService({this.baseDir});

  final String? baseDir;

  static const _fileName = 'listening_progress.json';

  String get _directory {
    return baseDir ??
        p.join(
          Platform.environment['APPDATA'] ?? Directory.current.path,
          'English-learn',
        );
  }

  String get filePath => p.join(_directory, _fileName);

  Future<ListeningProgressData> load() async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return const ListeningProgressData();
      final decoded = jsonDecode(await file.readAsString(encoding: utf8));
      if (decoded is! Map) return const ListeningProgressData();

      final episodes = <String, EpisodeProgress>{};
      final rawEpisodes = decoded['episodes'];
      if (rawEpisodes is Map) {
        for (final entry in rawEpisodes.entries) {
          final key = entry.key;
          if (key is! String || key.trim().isEmpty) continue;
          final parsed = EpisodeProgress.fromJson(entry.value);
          if (parsed != null && parsed.hasMeaningfulState) {
            episodes[p.normalize(key)] = parsed;
          }
        }
      }

      final dailySeconds = <String, int>{};
      final rawDaily = decoded['dailySeconds'];
      if (rawDaily is Map) {
        for (final entry in rawDaily.entries) {
          final key = entry.key;
          final value = entry.value;
          if (key is! String || key.trim().isEmpty) continue;
          if (value is num && !value.isNaN && !value.isInfinite) {
            final seconds = value.round();
            if (seconds > 0) dailySeconds[key] = seconds;
          }
        }
      }

      return ListeningProgressData(
        episodes: Map<String, EpisodeProgress>.unmodifiable(episodes),
        dailySeconds: Map<String, int>.unmodifiable(dailySeconds),
      );
    } catch (_) {
      return const ListeningProgressData();
    }
  }

  Future<void> save(ListeningProgressData data) async {
    final file = File(filePath);
    await file.parent.create(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    final encodedEpisodes = <String, Object?>{};
    for (final entry in data.episodes.entries) {
      if (entry.value.hasMeaningfulState) {
        encodedEpisodes[p.normalize(entry.key)] = entry.value.toJson();
      }
    }
    await file.writeAsString(
      encoder.convert({
        'version': 1,
        'episodes': encodedEpisodes,
        'dailySeconds': data.dailySeconds,
      }),
      encoding: utf8,
      flush: true,
    );
  }
}
