import 'dart:io';

import 'package:bilisub_studio/podcast/podcast_catalog.dart';
import 'package:bilisub_studio/podcast/podcast_models.dart';
import 'package:bilisub_studio/podcast/podcast_subscription_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('内置精选播客清单包含 13 个有效节目并覆盖全部内容分类', () {
    expect(curatedPodcastShows, hasLength(13));
    for (final show in curatedPodcastShows) {
      expect(show.title.trim(), isNotEmpty);
      expect(show.feedUrl.startsWith('https://'), isTrue);
      expect(show.isCurated, isTrue);
    }
    final categories = curatedPodcastShows.map((s) => s.category).toSet();
    expect(
      categories,
      containsAll({
        PodcastCategory.learning,
        PodcastCategory.daily,
        PodcastCategory.news,
        PodcastCategory.techCulture,
      }),
    );
  });

  test('FilePodcastSubscriptionStore 持久化保存并兜底损坏或缺失文件', () async {
    final dir = await Directory.systemTemp.createTemp('podcast_sub_store_');
    addTearDown(() => dir.delete(recursive: true));

    final store = FilePodcastSubscriptionStore(baseDir: dir.path);
    expect(await store.load(), isEmpty);

    const show = PodcastShow(
      id: 'custom-1',
      title: 'My Custom Podcast',
      author: 'Host',
      feedUrl: 'https://example.com/custom.rss',
      artworkUrl: 'https://example.com/cover.jpg',
      category: PodcastCategory.learning,
      levelTag: '中级',
      description: 'Daily English practice',
      isCurated: false,
    );
    await store.save([show]);

    final file = File(p.join(dir.path, 'podcast_subscriptions.json'));
    expect(await file.exists(), isTrue);

    final loaded = await store.load();
    expect(loaded, hasLength(1));
    expect(loaded.first.title, 'My Custom Podcast');
    expect(loaded.first.feedUrl, 'https://example.com/custom.rss');
    expect(loaded.first.category, PodcastCategory.learning);

    await file.writeAsString('{broken json');
    expect(await store.load(), isEmpty);
  });

  test('订阅文件兼容旧列表格式并持久化已见单集', () async {
    final dir = await Directory.systemTemp.createTemp('podcast_sub_legacy_');
    addTearDown(() => dir.delete(recursive: true));
    final store = FilePodcastSubscriptionStore(baseDir: dir.path);
    final file = File(p.join(dir.path, 'podcast_subscriptions.json'));
    await file.parent.create(recursive: true);
    await file.writeAsString(
      '[{"id":"legacy","title":"Legacy","author":"Host",'
      '"feedUrl":"https://example.com/legacy.rss"}]',
    );

    expect((await store.load()).single.title, 'Legacy');
    await store.saveSeenEpisodes({
      'https://example.com/legacy.rss': {'ep-1', 'ep-2'},
    });
    expect((await store.loadSeenEpisodes())['https://example.com/legacy.rss'], {
      'ep-1',
      'ep-2',
    });
    expect((await store.load()).single.title, 'Legacy');
  });
}
