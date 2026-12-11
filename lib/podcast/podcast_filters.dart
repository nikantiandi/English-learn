import 'dart:math' as math;

import 'podcast_models.dart';

enum PodcastDifficulty { all, beginner, intermediate, advanced }

enum PodcastAccent { all, british, american }

enum PodcastDurationFilter { all, short, medium, long }

enum PodcastDateFilter { all, week, month, year }

enum PodcastGenerationFilter { all, generated, ungenerated }

enum PodcastSort {
  recommended,
  newest,
  oldest,
  durationAsc,
  durationDesc,
  title,
}

extension PodcastDifficultyLabel on PodcastDifficulty {
  String get label => switch (this) {
    PodcastDifficulty.all => '全部难度',
    PodcastDifficulty.beginner => '入门',
    PodcastDifficulty.intermediate => '中级',
    PodcastDifficulty.advanced => '高级',
  };
}

extension PodcastAccentLabel on PodcastAccent {
  String get label => switch (this) {
    PodcastAccent.all => '全部口音',
    PodcastAccent.british => '英式',
    PodcastAccent.american => '美式',
  };
}

extension PodcastDurationFilterLabel on PodcastDurationFilter {
  String get label => switch (this) {
    PodcastDurationFilter.all => '全部时长',
    PodcastDurationFilter.short => '10 分钟内',
    PodcastDurationFilter.medium => '10–30 分钟',
    PodcastDurationFilter.long => '30 分钟以上',
  };
}

extension PodcastDateFilterLabel on PodcastDateFilter {
  String get label => switch (this) {
    PodcastDateFilter.all => '全部日期',
    PodcastDateFilter.week => '近 7 天',
    PodcastDateFilter.month => '近 30 天',
    PodcastDateFilter.year => '今年',
  };
}

extension PodcastGenerationFilterLabel on PodcastGenerationFilter {
  String get label => switch (this) {
    PodcastGenerationFilter.all => '全部状态',
    PodcastGenerationFilter.generated => '已生成',
    PodcastGenerationFilter.ungenerated => '未生成',
  };
}

extension PodcastSortLabel on PodcastSort {
  String get label => switch (this) {
    PodcastSort.recommended => '默认排序',
    PodcastSort.newest => '最新优先',
    PodcastSort.oldest => '最早优先',
    PodcastSort.durationAsc => '时长从短到长',
    PodcastSort.durationDesc => '时长从长到短',
    PodcastSort.title => '标题排序',
  };
}

class PodcastFilterState {
  const PodcastFilterState({
    this.difficulty = PodcastDifficulty.all,
    this.accent = PodcastAccent.all,
    this.duration = PodcastDurationFilter.all,
    this.date = PodcastDateFilter.all,
    this.generation = PodcastGenerationFilter.all,
    this.sort = PodcastSort.recommended,
  });

  final PodcastDifficulty difficulty;
  final PodcastAccent accent;
  final PodcastDurationFilter duration;
  final PodcastDateFilter date;
  final PodcastGenerationFilter generation;
  final PodcastSort sort;

  bool get hasActiveFilters =>
      difficulty != PodcastDifficulty.all ||
      accent != PodcastAccent.all ||
      duration != PodcastDurationFilter.all ||
      date != PodcastDateFilter.all ||
      generation != PodcastGenerationFilter.all ||
      sort != PodcastSort.recommended;

  PodcastFilterState copyWith({
    PodcastDifficulty? difficulty,
    PodcastAccent? accent,
    PodcastDurationFilter? duration,
    PodcastDateFilter? date,
    PodcastGenerationFilter? generation,
    PodcastSort? sort,
  }) {
    return PodcastFilterState(
      difficulty: difficulty ?? this.difficulty,
      accent: accent ?? this.accent,
      duration: duration ?? this.duration,
      date: date ?? this.date,
      generation: generation ?? this.generation,
      sort: sort ?? this.sort,
    );
  }
}

String _showText(PodcastShow show) =>
    '${show.title} ${show.titleZh} ${show.author} ${show.levelTag} '
            '${show.description}'
        .toLowerCase();

bool _matchesDifficulty(String text, PodcastDifficulty difficulty) {
  if (difficulty == PodcastDifficulty.all) return true;
  final patterns = switch (difficulty) {
    PodcastDifficulty.all => const <String>[],
    PodcastDifficulty.beginner => const [
      '入门',
      '初级',
      '初中级',
      '基础',
      'beginner',
      'a1',
      'a2',
      'basic',
    ],
    PodcastDifficulty.intermediate => const [
      '中级',
      '初中级',
      '中高级',
      'intermediate',
      'b1',
      'b2',
    ],
    PodcastDifficulty.advanced => const ['高级', '进阶', 'advanced', 'c1', 'c2'],
  };
  return patterns.any(text.contains);
}

bool _matchesAccent(String text, PodcastAccent accent) {
  if (accent == PodcastAccent.all) return true;
  final patterns = switch (accent) {
    PodcastAccent.all => const <String>[],
    PodcastAccent.british => const [
      'british',
      'bbc',
      'uk ',
      'u.k.',
      '英式',
      '英音',
      '英国',
      'oxford',
      'cambridge',
    ],
    PodcastAccent.american => const [
      'american',
      'usa',
      'u.s.',
      'cnn',
      'npr',
      'voa',
      '美式',
      '美音',
      '美国',
    ],
  };
  return patterns.any(text.contains);
}

List<PodcastShow> filterAndSortShows(
  List<PodcastShow> shows,
  PodcastFilterState state,
) {
  final filtered = shows
      .where((show) {
        final text = _showText(show);
        return _matchesDifficulty(text, state.difficulty) &&
            _matchesAccent(text, state.accent);
      })
      .toList(growable: false);

  switch (state.sort) {
    case PodcastSort.recommended:
      break;
    case PodcastSort.title:
      filtered.sort(
        (a, b) => a.displayTitle.toLowerCase().compareTo(
          b.displayTitle.toLowerCase(),
        ),
      );
    case PodcastSort.newest:
    case PodcastSort.oldest:
    case PodcastSort.durationAsc:
    case PodcastSort.durationDesc:
      // 节目没有可靠的日期/时长元数据时保持原精选顺序。
      break;
  }
  return filtered;
}

DateTime? _episodeDate(PodcastEpisode episode) =>
    DateTime.tryParse(episode.publishedAt.trim());

bool _matchesDuration(double seconds, PodcastDurationFilter filter) {
  if (seconds <= 0) return filter == PodcastDurationFilter.all;
  return switch (filter) {
    PodcastDurationFilter.all => true,
    PodcastDurationFilter.short => seconds <= 600,
    PodcastDurationFilter.medium => seconds > 600 && seconds <= 1800,
    PodcastDurationFilter.long => seconds > 1800,
  };
}

bool _matchesDate(PodcastEpisode episode, PodcastDateFilter filter) {
  if (filter == PodcastDateFilter.all) return true;
  final date = _episodeDate(episode);
  if (date == null) return false;
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  return switch (filter) {
    PodcastDateFilter.all => true,
    PodcastDateFilter.week => !date.isBefore(
      today.subtract(const Duration(days: 7)),
    ),
    PodcastDateFilter.month => !date.isBefore(
      today.subtract(const Duration(days: 30)),
    ),
    PodcastDateFilter.year => date.year == now.year,
  };
}

List<PodcastEpisode> filterAndSortEpisodes(
  List<PodcastEpisode> episodes,
  PodcastFilterState state, {
  required bool Function(PodcastEpisode episode) isGenerated,
  String Function(PodcastEpisode episode)? showText,
}) {
  final filtered = episodes
      .where((episode) {
        final generated = isGenerated(episode);
        final matchesGeneration = switch (state.generation) {
          PodcastGenerationFilter.all => true,
          PodcastGenerationFilter.generated => generated,
          PodcastGenerationFilter.ungenerated => !generated,
        };
        final text =
            '${episode.title} ${episode.titleZh} ${episode.summary} '
                    '${showText?.call(episode) ?? ''}'
                .toLowerCase();
        return matchesGeneration &&
            _matchesDuration(episode.durationSeconds, state.duration) &&
            _matchesDate(episode, state.date) &&
            _matchesDifficulty(text, state.difficulty) &&
            _matchesAccent(text, state.accent);
      })
      .toList(growable: false);

  int compareDate(
    PodcastEpisode a,
    PodcastEpisode b, {
    required bool newestFirst,
  }) {
    final ad = _episodeDate(a);
    final bd = _episodeDate(b);
    if (ad == null && bd == null) return a.index.compareTo(b.index);
    if (ad == null) return 1;
    if (bd == null) return -1;
    return newestFirst ? bd.compareTo(ad) : ad.compareTo(bd);
  }

  switch (state.sort) {
    case PodcastSort.recommended:
      break;
    case PodcastSort.newest:
      filtered.sort((a, b) => compareDate(a, b, newestFirst: true));
    case PodcastSort.oldest:
      filtered.sort((a, b) => compareDate(a, b, newestFirst: false));
    case PodcastSort.durationAsc:
      filtered.sort((a, b) => a.durationSeconds.compareTo(b.durationSeconds));
    case PodcastSort.durationDesc:
      filtered.sort((a, b) => b.durationSeconds.compareTo(a.durationSeconds));
    case PodcastSort.title:
      filtered.sort(
        (a, b) => a.displayTitle.toLowerCase().compareTo(
          b.displayTitle.toLowerCase(),
        ),
      );
  }
  return filtered;
}

int paginationLength(int total, int visible, {int pageSize = 20}) =>
    math.min(total, math.max(pageSize, visible));
