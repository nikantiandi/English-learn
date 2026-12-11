import 'package:bilisub_studio/podcast/podcast_catalog.dart';
import 'package:bilisub_studio/podcast/podcast_filters.dart';
import 'package:bilisub_studio/podcast/podcast_models.dart';
import 'package:flutter_test/flutter_test.dart';

PodcastEpisode _episode({
  required int index,
  required String guid,
  required String title,
  required double duration,
  required DateTime date,
}) {
  return PodcastEpisode(
    index: index,
    guid: guid,
    title: title,
    audioUrl: 'https://cdn.example.com/$guid.mp3',
    publishedAt: date.toIso8601String(),
    durationSeconds: duration,
    summary: '',
    showTitle: 'Show',
    feedUrl: 'https://example.com/feed.rss',
  );
}

void main() {
  test('节目筛选支持难度与口音', () {
    const shows = [
      PodcastShow(
        id: 'bbc',
        title: 'BBC Learning English',
        author: 'BBC',
        feedUrl: 'https://example.com/bbc.rss',
        levelTag: 'Beginner',
      ),
      PodcastShow(
        id: 'cnn',
        title: 'CNN Advanced American English',
        author: 'CNN',
        feedUrl: 'https://example.com/cnn.rss',
        levelTag: 'Advanced',
      ),
    ];

    expect(
      filterAndSortShows(
        shows,
        const PodcastFilterState(
          difficulty: PodcastDifficulty.beginner,
          accent: PodcastAccent.british,
        ),
      ).map((show) => show.id),
      ['bbc'],
    );
    expect(
      filterAndSortShows(
        shows,
        const PodcastFilterState(
          difficulty: PodcastDifficulty.advanced,
          accent: PodcastAccent.american,
        ),
      ).map((show) => show.id),
      ['cnn'],
    );
  });

  test('单集筛选支持时长、日期、生成状态并排序', () {
    final now = DateTime.now();
    final episodes = [
      _episode(
        index: 1,
        guid: 'short-old',
        title: 'Short old',
        duration: 300,
        date: now.subtract(const Duration(days: 40)),
      ),
      _episode(
        index: 2,
        guid: 'medium-new',
        title: 'Medium new',
        duration: 1200,
        date: now.subtract(const Duration(days: 2)),
      ),
      _episode(
        index: 3,
        guid: 'long-new',
        title: 'Long new',
        duration: 2400,
        date: now.subtract(const Duration(days: 1)),
      ),
    ];

    final filtered = filterAndSortEpisodes(
      episodes,
      const PodcastFilterState(
        duration: PodcastDurationFilter.medium,
        date: PodcastDateFilter.week,
        generation: PodcastGenerationFilter.ungenerated,
        sort: PodcastSort.newest,
      ),
      isGenerated: (episode) => episode.guid == 'short-old',
    );
    expect(filtered.map((episode) => episode.guid), ['medium-new']);

    final generated = filterAndSortEpisodes(
      episodes,
      const PodcastFilterState(
        generation: PodcastGenerationFilter.generated,
        sort: PodcastSort.durationAsc,
      ),
      isGenerated: (episode) => episode.guid == 'short-old',
    );
    expect(generated.map((episode) => episode.guid), ['short-old']);
  });

  test('缺少发布日期的单集在最新优先和最早优先排序中均固定沉底', () {
    final episodes = [
      const PodcastEpisode(
        index: 1,
        guid: 'undated',
        title: 'Undated Episode',
        audioUrl: 'https://cdn.example.com/u.mp3',
        publishedAt: '',
        durationSeconds: 300,
        summary: '',
        showTitle: 'Show',
        feedUrl: 'https://example.com/feed.rss',
      ),
      _episode(
        index: 2,
        guid: 'older',
        title: 'Older Episode',
        duration: 300,
        date: DateTime(2026, 10, 1),
      ),
      _episode(
        index: 3,
        guid: 'newer',
        title: 'Newer Episode',
        duration: 300,
        date: DateTime(2026, 11, 1),
      ),
    ];

    final newest = filterAndSortEpisodes(
      episodes,
      const PodcastFilterState(sort: PodcastSort.newest),
      isGenerated: (_) => false,
    );
    expect(newest.map((e) => e.guid), ['newer', 'older', 'undated']);

    final oldest = filterAndSortEpisodes(
      episodes,
      const PodcastFilterState(sort: PodcastSort.oldest),
      isGenerated: (_) => false,
    );
    expect(oldest.map((e) => e.guid), ['older', 'newer', 'undated']);
  });

  test('内置精选播客的初中级/中高级标签与口音能正确命中对应筛选', () {
    final beginnerIds = filterAndSortShows(
      curatedPodcastShows,
      const PodcastFilterState(difficulty: PodcastDifficulty.beginner),
    ).map((s) => s.id).toSet();
    expect(
      beginnerIds,
      containsAll([
        'bbc-6-minute-english',
        'bbc-the-english-we-speak',
        'voa-learning-english',
        'culips-everyday-english',
      ]),
    );

    final intermediateIds = filterAndSortShows(
      curatedPodcastShows,
      const PodcastFilterState(difficulty: PodcastDifficulty.intermediate),
    ).map((s) => s.id).toSet();
    expect(
      intermediateIds,
      containsAll([
        'bbc-6-minute-english',
        'bbc-learning-english-for-work',
        'npr-up-first',
        'ted-talks-daily',
      ]),
    );

    final americanIds = filterAndSortShows(
      curatedPodcastShows,
      const PodcastFilterState(accent: PodcastAccent.american),
    ).map((s) => s.id).toSet();
    expect(americanIds, contains('all-ears-english'));
  });
}
