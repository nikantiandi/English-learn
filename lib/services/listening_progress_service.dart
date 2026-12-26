import 'package:path/path.dart' as p;

import 'app_paths.dart';
import 'json_state_file.dart';

/// 单句收藏/取消收藏的 LWW 变更记录，使跨端取消标星不会被并集复活。
class StarredSentenceChange {
  const StarredSentenceChange({
    required this.starred,
    required this.updatedAt,
  });

  final bool starred;
  final String updatedAt;

  Map<String, Object?> toJson() => {
    'starred': starred,
    'updatedAt': updatedAt,
  };

  static StarredSentenceChange? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final starred = raw['starred'];
    final updatedAt = raw['updatedAt'];
    if (starred is! bool || updatedAt is! String || updatedAt.trim().isEmpty) {
      return null;
    }
    return StarredSentenceChange(
      starred: starred,
      updatedAt: updatedAt.trim(),
    );
  }
}

/// 合并两端句子标星集合与按句时间戳变更记录（LWW-Element-Set）。
({Set<int> starredIndices, Map<int, StarredSentenceChange> starredChanges})
mergeStarredSentenceState({
  required Set<int> localStarred,
  required Map<int, StarredSentenceChange> localChanges,
  required Set<int> remoteStarred,
  required Map<int, StarredSentenceChange> remoteChanges,
}) {
  DateTime parseUtc(String raw) =>
      DateTime.tryParse(raw.trim())?.toUtc() ??
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  final mergedChanges = Map<int, StarredSentenceChange>.of(localChanges);
  for (final entry in remoteChanges.entries) {
    final existing = mergedChanges[entry.key];
    if (existing == null ||
        !parseUtc(entry.value.updatedAt).isBefore(parseUtc(existing.updatedAt))) {
      mergedChanges[entry.key] = entry.value;
    }
  }

  final mergedStars = <int>{...localStarred, ...remoteStarred};
  for (final entry in mergedChanges.entries) {
    if (entry.value.starred) {
      mergedStars.add(entry.key);
    } else {
      mergedStars.remove(entry.key);
    }
  }

  return (
    starredIndices: Set<int>.unmodifiable(mergedStars),
    starredChanges: Map<int, StarredSentenceChange>.unmodifiable(mergedChanges),
  );
}

/// 单集精听的本地进度与难句收藏。
class EpisodeProgress {
  const EpisodeProgress({
    this.positionMs = 0,
    this.durationMs = 0,
    this.activeSentenceIndex = 0,
    this.totalSentences = 0,
    this.maxReachedIndex = 0,
    this.starredIndices = const <int>{},
    this.starredChanges = const <int, StarredSentenceChange>{},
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
  final Map<int, StarredSentenceChange> starredChanges;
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

  /// 是否值得持久化（开始听过、收藏了难句，或存在待同步的取消标星记录）。
  bool get hasMeaningfulState =>
      hasStarted || starredIndices.isNotEmpty || starredChanges.isNotEmpty;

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
    Map<int, StarredSentenceChange>? starredChanges,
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
      starredChanges: starredChanges ?? this.starredChanges,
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
      if (starredChanges.isNotEmpty)
        'starredChanges': {
          for (final entry in starredChanges.entries)
            '${entry.key}': entry.value.toJson(),
        },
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

    final changes = <int, StarredSentenceChange>{};
    final rawChanges = raw['starredChanges'];
    if (rawChanges is Map) {
      for (final entry in rawChanges.entries) {
        final idx = int.tryParse('${entry.key}'.trim());
        if (idx == null || idx < 0) continue;
        final parsed = StarredSentenceChange.fromJson(entry.value);
        if (parsed != null) {
          changes[idx] = parsed;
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
      starredChanges: Map<int, StarredSentenceChange>.unmodifiable(changes),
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

  String get _directory => AppPaths.resolveDataDirectory(override: baseDir);

  String get filePath => p.join(_directory, _fileName);

  late final JsonStateFile _state = JsonStateFile(filePath);

  Future<ListeningProgressData> load() async {
    final decoded = await _state.read();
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
  }

  Future<void> save(ListeningProgressData data) async {
    final encodedEpisodes = <String, Object?>{};
    for (final entry in data.episodes.entries) {
      if (entry.value.hasMeaningfulState) {
        encodedEpisodes[p.normalize(entry.key)] = entry.value.toJson();
      }
    }
    await _state.write({
      'version': 1,
      'episodes': encodedEpisodes,
      'dailySeconds': data.dailySeconds,
    });
  }
}
