import 'dart:io';

import 'package:bilisub_studio/podcast/podcast_feed_cache.dart';
import 'package:bilisub_studio/podcast/podcast_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('Feed 缓存写入后可读取并保留单集元数据', () async {
    final dir = await Directory.systemTemp.createTemp('podcast_feed_cache_');
    addTearDown(() => dir.delete(recursive: true));
    final store = PodcastFeedCacheStore(baseDir: dir.path);
    const show = PodcastShow(
      id: 'show',
      title: 'Show',
      author: 'Host',
      feedUrl: 'https://example.com/feed.rss',
    );
    const episode = PodcastEpisode(
      index: 1,
      guid: 'ep-1',
      title: 'Episode',
      audioUrl: 'https://cdn.example.com/ep.mp3',
      publishedAt: '2026-12-01',
      durationSeconds: 600,
      summary: 'Summary',
      showTitle: 'Show',
      feedUrl: 'https://example.com/feed.rss',
    );

    await store.write(
      show.feedUrl,
      const PodcastFeedResult(
        kind: 'podcast',
        show: show,
        episodes: [episode],
        etag: '"v1"',
        lastModified: 'Mon, 01 Dec 2026 00:00:00 GMT',
      ),
    );
    final cached = await store.read(show.feedUrl);

    expect(cached, isNotNull);
    expect(cached!.fromCache, isTrue);
    expect(cached.episodes.single.guid, 'ep-1');
    expect(cached.episodes.single.durationSeconds, 600);
    expect(cached.etag, '"v1"');
    expect(cached.lastModified, 'Mon, 01 Dec 2026 00:00:00 GMT');
    expect(
      File(p.join(dir.path, 'podcast_feed_cache.json')).existsSync(),
      isTrue,
    );
  });
}
