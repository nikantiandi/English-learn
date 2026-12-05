import 'package:bilisub_studio/library_sorting.dart';
import 'package:bilisub_studio/models.dart';
import 'package:flutter_test/flutter_test.dart';

Episode _episode(String title, DateTime updatedAt, {String series = 'Series'}) {
  final dir = 'D:\\output\\$series\\$title';
  return Episode(
    dirPath: dir,
    series: series,
    folder: title,
    sentencesPath: '$dir\\sentences.json',
    translatedPath: '$dir\\translated.json',
    audioPath: null,
    updatedAt: updatedAt,
  );
}

void main() {
  final now = DateTime(2026, 11, 20, 12);

  test('自然排序会把数字按大小比较', () {
    expect(naturalCompare('Episode 2', 'Episode 10'), lessThan(0));
    expect(naturalCompare('第2集', '第10集'), lessThan(0));
    expect(naturalCompare('episode 09', 'episode 10'), lessThan(0));
    expect(naturalCompare('Alpha', 'Beta'), lessThan(0));

    expect(episodeNumber('Episode 10'), 10);
    expect(episodeNumber('EP.09'), 9);
    expect(episodeNumber('双语字幕版'), isNull);
  });

  test('集数排序把有集号的放前面并按数字升序', () {
    final episodes = [
      _episode('Episode 10', now),
      _episode('双语字幕版', now),
      _episode('Episode 2', now),
    ];

    final sorted = sortEpisodesByMode(episodes, LibrarySortMode.episode);

    expect(sorted.map((episode) => episode.title), [
      'Episode 2',
      'Episode 10',
      '双语字幕版',
    ]);
  });

  test('时间排序和名称排序', () {
    final episodes = [
      _episode('Charlie', now.subtract(const Duration(days: 2))),
      _episode('alpha', now),
      _episode('Beta', now.subtract(const Duration(days: 1))),
    ];

    expect(
      sortEpisodesByMode(
        episodes,
        LibrarySortMode.time,
      ).map((episode) => episode.title),
      ['alpha', 'Beta', 'Charlie'],
    );
    expect(
      sortEpisodesByMode(
        episodes,
        LibrarySortMode.name,
      ).map((episode) => episode.title),
      ['alpha', 'Beta', 'Charlie'],
    );
  });

  test('自定义顺序优先，未收录的分集按时间排后面', () {
    final episodes = [
      _episode('A', now),
      _episode('B', now.subtract(const Duration(days: 1))),
      _episode('C', now.subtract(const Duration(days: 2))),
    ];

    final sorted = sortEpisodesByMode(
      episodes,
      LibrarySortMode.custom,
      customOrder: [episodes[2].dirPath, episodes[0].dirPath],
    );

    expect(sorted.map((episode) => episode.title), ['C', 'A', 'B']);
  });

  test('系列分组按时间和名称排序，组内应用自定义顺序', () {
    final episodes = [
      _episode(
        'Episode 1',
        now.subtract(const Duration(days: 2)),
        series: 'Series B',
      ),
      _episode('Episode 2', now, series: 'Series A'),
      _episode(
        'Episode 3',
        now.subtract(const Duration(days: 1)),
        series: 'Series A',
      ),
    ];

    final byTime = groupAndSortEpisodes(
      episodes,
      LibrarySortMode.time,
      const {},
    );
    expect(byTime.map((group) => group.key), ['Series A', 'Series B']);
    expect(byTime.first.value.map((episode) => episode.title), [
      'Episode 2',
      'Episode 3',
    ]);

    final byName = groupAndSortEpisodes(
      episodes,
      LibrarySortMode.name,
      const {},
    );
    expect(byName.map((group) => group.key), ['Series A', 'Series B']);

    final custom = groupAndSortEpisodes(episodes, LibrarySortMode.custom, {
      'Series A': [episodes[2].dirPath, episodes[1].dirPath],
    });
    expect(custom.first.value.map((episode) => episode.title), [
      'Episode 3',
      'Episode 2',
    ]);
  });
}
