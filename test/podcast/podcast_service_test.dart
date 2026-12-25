import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/podcast/podcast_feed_cache.dart';
import 'package:bilisub_studio/podcast/podcast_models.dart';
import 'package:bilisub_studio/podcast/podcast_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempRoot;

  setUp(() async {
    tempRoot = await Directory.systemTemp.createTemp('bilisub_podcast_svc_');
    await File(p.join(tempRoot.path, 'main.py')).writeAsString('# fake');
    final py = File(p.join(tempRoot.path, '.venv', 'Scripts', 'python.exe'));
    await py.parent.create(recursive: true);
    await py.writeAsString('fake');
  });

  tearDown(() async {
    if (await tempRoot.exists()) {
      await tempRoot.delete(recursive: true);
    }
  });

  test('searchCatalog 解析翻译关键词、英文播客节目与相关单集', () async {
    final calls = <List<String>>[];
    final service = BiliSubPodcastService(
      bilisubRoot: tempRoot.path,
      processRunner: (
        exe,
        args, {
        workingDirectory,
        environment,
        stdinText,
      }) async {
        calls.add(args);
        return ProcessResult(
          1,
          0,
          jsonEncode({
            'ok': true,
            'translated_terms': ['vascular', 'blood vessel'],
            'results': [
              {
                'title': 'Yale Vascular Review',
                'author': 'Yale Vascular Surgery',
                'feed_url': 'https://example.com/yale.rss',
                'artwork_url': 'https://example.com/yale.jpg',
                'genre': 'Medicine',
                'track_count': 42,
                'description':
                    'Discussions on vascular surgery and blood vessel health.',
              },
            ],
            'episodes': [
              {
                'index': 1,
                'guid': 'ep-115',
                'title': '#115 Blueberries for Vascular Health',
                'audio_url': 'https://cdn.example.com/115.mp3',
                'published_at': '2026-10-01',
                'duration_seconds': 1800.0,
                'summary': 'Blood vessel health',
                'show_title': 'FoundMyFitness',
                'feed_url': 'https://cdn.example.com/fmf.rss',
              },
            ],
          }),
          '',
        );
      },
    );

    final result = await service.searchCatalog('血管');
    expect(calls.single, [
      '-u',
      'main.py',
      '--podcast-search=血管',
      '--podcast-search-fast',
    ]);
    expect(result.translatedTerms, ['vascular', 'blood vessel']);
    expect(result.shows.single.title, 'Yale Vascular Review');
    expect(
      result.shows.single.description,
      'Discussions on vascular surgery and blood vessel health.',
    );
    expect(
      result.episodes.single.title,
      '#115 Blueberries for Vascular Health',
    );
    expect(result.episodes.single.showTitle, 'FoundMyFitness');
  });

  test(
    'passes secure API key and proxy to Python through environment',
    () async {
      Map<String, String>? captured;
      final service = BiliSubPodcastService(
        bilisubRoot: tempRoot.path,
        activeApiKeyLoader: () async => 'secure-token',
        rawProxyUrlLoader: () async => 'http://127.0.0.1:7890',
        processRunner: (
          exe,
          args, {
          workingDirectory,
          environment,
          stdinText,
        }) async {
          captured = environment;
          return ProcessResult(
            1,
            0,
            jsonEncode({'ok': true, 'results': []}),
            '',
          );
        },
      );

      await service.searchPodcasts('BBC');
      expect(captured?['DEEPSEEK_API_KEY'], 'secure-token');
      expect(captured?['ENGLISH_LEARN_PROXY_URL'], 'http://127.0.0.1:7890');
      expect(captured?.containsKey('HTTP_PROXY'), isFalse);
      expect(captured?.containsKey('HTTPS_PROXY'), isFalse);
    },
  );

  test('fetchFeed 与 listEpisodes 不向子进程暴露 DEEPSEEK_API_KEY', () async {
    final envs = <Map<String, String>?>[];
    final service = BiliSubPodcastService(
      bilisubRoot: tempRoot.path,
      activeApiKeyLoader: () async => 'secret-llm-key',
      processRunner: (
        exe,
        args, {
        workingDirectory,
        environment,
        stdinText,
      }) async {
        envs.add(environment);
        if (args.any((a) => a.startsWith('--list-episodes='))) {
          return ProcessResult(
            1,
            0,
            jsonEncode({'ok': true, 'kind': 'single', 'episodes': []}),
            '',
          );
        }
        return ProcessResult(
          1,
          0,
          jsonEncode({
            'ok': true,
            'feed': {
              'kind': 'podcast',
              'title': 'Show',
              'feed_url': 'https://example.com/feed.rss',
              'episodes': [],
            },
          }),
          '',
        );
      },
    );

    await service.fetchFeed('https://example.com/feed.rss');
    await service.listEpisodes('https://example.com/video');
    expect(envs, hasLength(2));
    expect(envs[0]?.containsKey('DEEPSEEK_API_KEY'), isFalse);
    expect(envs[1]?.containsKey('DEEPSEEK_API_KEY'), isFalse);
  });

  test('searchPodcasts 解析 JSON 并返回播客列表', () async {
    final calls = <List<String>>[];
    final service = BiliSubPodcastService(
      bilisubRoot: tempRoot.path,
      processRunner: (
        exe,
        args, {
        workingDirectory,
        environment,
        stdinText,
      }) async {
        calls.add(args);
        return ProcessResult(
          1,
          0,
          jsonEncode({
            'ok': true,
            'results': [
              {
                'title': '6 Minute English',
                'author': 'BBC',
                'feed_url': 'https://podcasts.files.bbci.co.uk/p02pc9tn.rss',
                'artwork_url': 'https://example.com/a.jpg',
                'genre': 'Education',
                'track_count': 200,
              },
            ],
          }),
          '',
        );
      },
    );

    final list = await service.searchPodcasts('BBC 6 minute');
    expect(calls.single, ['-u', 'main.py', '--podcast-search=BBC 6 minute']);
    expect(list, hasLength(1));
    expect(list.first.title, '6 Minute English');
    expect(
      list.first.feedUrl,
      'https://podcasts.files.bbci.co.uk/p02pc9tn.rss',
    );
  });

  test('enrichCatalog 通过 stdin 发送 JSON 载荷并解析简介与中文译名', () async {
    final calls = <List<String>>[];
    String? capturedStdin;
    final service = BiliSubPodcastService(
      bilisubRoot: tempRoot.path,
      processRunner: (
        exe,
        args, {
        workingDirectory,
        environment,
        stdinText,
      }) async {
        calls.add(args);
        capturedStdin = stdinText;
        final payload = jsonDecode(stdinText!) as Map<String, dynamic>;
        expect(payload['query'], 'vascular');
        expect(payload['translatedTerms'], ['vascular']);
        expect(
          payload['results'].single['feedUrl'],
          'https://example.com/yale.rss',
        );
        return ProcessResult(
          1,
          0,
          jsonEncode({
            'ok': true,
            'query': 'vascular',
            'translatedTerms': ['vascular'],
            'results': [
              {
                'id': 'https://example.com/yale.rss',
                'title': 'Yale Vascular Review',
                'titleZh': '耶鲁血管医学评论',
                'feedUrl': 'https://example.com/yale.rss',
                'description': 'Discussions on vascular surgery.',
              },
            ],
            'episodes': [
              {
                'guid': 'ep-115',
                'title': 'Blueberries for Vascular Health',
                'titleZh': '蓝莓与血管健康',
                'audioUrl': 'https://cdn.example.com/115.mp3',
              },
            ],
          }),
          '',
        );
      },
    );

    const base = PodcastSearchResult(
      query: 'vascular',
      translatedTerms: ['vascular'],
      shows: [
        PodcastShow(
          id: 'https://example.com/yale.rss',
          title: 'Yale Vascular Review',
          author: 'Yale',
          feedUrl: 'https://example.com/yale.rss',
        ),
      ],
      episodes: [
        PodcastEpisode(
          index: 1,
          guid: 'ep-115',
          title: 'Blueberries for Vascular Health',
          audioUrl: 'https://cdn.example.com/115.mp3',
          publishedAt: '',
          durationSeconds: 1800,
          summary: '',
          showTitle: 'Yale Vascular Review',
          feedUrl: 'https://example.com/yale.rss',
        ),
      ],
    );

    final result = await service.enrichCatalog(base);
    expect(calls.single, ['-u', 'main.py', '--podcast-enrich=-']);
    expect(capturedStdin, isNotNull);
    expect(result.shows.single.titleZh, '耶鲁血管医学评论');
    expect(result.shows.single.description, 'Discussions on vascular surgery.');
    expect(result.episodes.single.titleZh, '蓝莓与血管健康');
  });

  test('fetchFeed 缓存 10 分钟并支持 forceRefresh 刷新', () async {
    var count = 0;
    final service = BiliSubPodcastService(
      bilisubRoot: tempRoot.path,
      processRunner: (
        exe,
        args, {
        workingDirectory,
        environment,
        stdinText,
      }) async {
        count++;
        return ProcessResult(
          1,
          0,
          jsonEncode({
            'ok': true,
            'feed': {
              'kind': 'podcast',
              'title': '6 Minute English',
              'author': 'BBC',
              'description': 'Short lessons',
              'artwork_url': '',
              'feed_url': 'https://example.com/feed.rss',
              'episodes': [
                {
                  'index': 1,
                  'guid': 'g1',
                  'title': 'Ep $count',
                  'audio_url': 'https://cdn.example.com/ep1.mp3',
                  'published_at': '2026-11-28',
                  'duration_seconds': 360.0,
                  'summary': 'Summary',
                },
              ],
            },
          }),
          '',
        );
      },
    );

    final first = await service.fetchFeed('https://example.com/feed.rss');
    final second = await service.fetchFeed('https://example.com/feed.rss');
    expect(count, 1);
    expect(first.episodes.single.title, 'Ep 1');
    expect(second.episodes.single.title, 'Ep 1');

    final refreshed = await service.fetchFeed(
      'https://example.com/feed.rss',
      forceRefresh: true,
    );
    expect(count, 2);
    expect(refreshed.episodes.single.title, 'Ep 2');
  });

  test('刷新失败时回退到磁盘 Feed 缓存', () async {
    const url = 'https://example.com/offline.rss';
    const show = PodcastShow(
      id: 'offline',
      title: 'Offline Show',
      author: 'Host',
      feedUrl: url,
    );
    const episode = PodcastEpisode(
      index: 1,
      guid: 'offline-ep',
      title: 'Offline Episode',
      audioUrl: 'https://cdn.example.com/offline.mp3',
      publishedAt: '2026-12-01',
      durationSeconds: 600,
      summary: 'Summary',
      showTitle: 'Offline Show',
      feedUrl: url,
    );
    final cache = PodcastFeedCacheStore(baseDir: tempRoot.path);
    await cache.write(
      url,
      const PodcastFeedResult(kind: 'podcast', show: show, episodes: [episode]),
    );
    final service = BiliSubPodcastService(
      bilisubRoot: tempRoot.path,
      feedCacheStore: cache,
      processRunner: (
        _,
        _, {
        workingDirectory,
        environment,
        stdinText,
      }) async {
        throw StateError('offline');
      },
    );

    final result = await service.fetchFeed(url, forceRefresh: true);
    expect(result.fromCache, isTrue);
    expect(result.episodes.single.guid, 'offline-ep');
  });

  test('解析超时会终止子进程且不留下完成标记', () async {
    final python = File(r'D:\BiliSub\.venv\Scripts\python.exe');
    if (!python.existsSync()) return;
    await File(p.join(tempRoot.path, 'main.py')).writeAsString(
      'import time\n'
      'from pathlib import Path\n'
      'time.sleep(2)\n'
      "Path('finished.txt').write_text('done')\n",
    );
    final service = BiliSubPodcastService(
      bilisubRoot: tempRoot.path,
      pythonExeOverride: python.path,
      timeout: const Duration(milliseconds: 200),
    );
    final watch = Stopwatch()..start();

    await expectLater(
      service.fetchFeed('https://example.com/slow'),
      throwsA(
        isA<PodcastServiceException>().having(
          (error) => error.message,
          'message',
          contains('超时'),
        ),
      ),
    );
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    await Future<void>.delayed(const Duration(milliseconds: 2300));
    expect(File(p.join(tempRoot.path, 'finished.txt')).existsSync(), isFalse);
  });

  test('listEpisodes 解析多集并在失败 JSON 时抛出中文异常', () async {
    final service = BiliSubPodcastService(
      bilisubRoot: tempRoot.path,
      processRunner: (
        exe,
        args, {
        workingDirectory,
        environment,
        stdinText,
      }) async {
        if (args.last.contains('fail')) {
          return ProcessResult(
            1,
            1,
            jsonEncode({'ok': false, 'error': '代理连接失败，请检查设置'}),
            '',
          );
        }
        return ProcessResult(
          1,
          0,
          jsonEncode({
            'ok': true,
            'kind': 'bilibili',
            'title': 'B站视频 BV1xx411c7mD',
            'default_index': 2,
            'episodes': [
              {
                'index': 1,
                'title': 'P1',
                'duration_seconds': 120,
                'url': 'https://www.bilibili.com/video/BV1xx411c7mD?p=1',
                'page': 1,
                'audio_url': '',
                'series': '',
                'guid': '',
                'feed_url': '',
                'is_direct_audio': false,
              },
              {
                'index': 2,
                'title': 'P2',
                'duration_seconds': 180,
                'url': 'https://www.bilibili.com/video/BV1xx411c7mD?p=2',
                'page': 2,
                'audio_url': '',
                'series': '',
                'guid': '',
                'feed_url': '',
                'is_direct_audio': false,
              },
            ],
          }),
          '',
        );
      },
    );

    final probe = await service.listEpisodes(
      'https://www.bilibili.com/video/BV1xx411c7mD?p=2',
    );
    expect(probe.kind, 'bilibili');
    expect(probe.defaultIndex, 2);
    expect(probe.episodes, hasLength(2));
    expect(probe.episodes[1].page, 2);

    await expectLater(
      service.listEpisodes('https://example.com/fail'),
      throwsA(
        isA<PodcastServiceException>().having(
          (e) => e.message,
          'message',
          '代理连接失败，请检查设置',
        ),
      ),
    );
  });

  test('fetchFeed 内存缓存按归一化 URL 命中，并支持 ETag/Last-Modified 304 复用', () async {
    final calls = <List<String>>[];
    final cache = PodcastFeedCacheStore(baseDir: tempRoot.path);
    var return304 = false;
    final service = BiliSubPodcastService(
      bilisubRoot: tempRoot.path,
      feedCacheStore: cache,
      cacheTtl: const Duration(hours: 2),
      processRunner: (
        exe,
        args, {
        workingDirectory,
        environment,
        stdinText,
      }) async {
        calls.add(args);
        if (return304) {
          return ProcessResult(
            1,
            0,
            jsonEncode({
              'ok': true,
              'not_modified': true,
              'etag': '"v2"',
              'last_modified': 'Tue, 02 Dec 2026 00:00:00 GMT',
            }),
            '',
          );
        }
        return ProcessResult(
          1,
          0,
          jsonEncode({
            'ok': true,
            'feed': {
              'kind': 'podcast',
              'title': '6 Minute English',
              'author': 'BBC',
              'feed_url': 'https://example.com/feed.rss',
              'etag': '"v1"',
              'last_modified': 'Mon, 01 Dec 2026 00:00:00 GMT',
              'episodes': [
                {
                  'index': 1,
                  'guid': 'ep-1',
                  'title': 'Cached Ep',
                  'audio_url': 'https://cdn.example.com/ep1.mp3',
                  'published_at': '2026-12-01',
                  'duration_seconds': 360.0,
                  'summary': 'Summary',
                },
              ],
            },
          }),
          '',
        );
      },
    );

    final first = await service.fetchFeed('https://example.com/feed.rss');
    expect(first.etag, '"v1"');
    expect(first.lastModified, 'Mon, 01 Dec 2026 00:00:00 GMT');
    expect(calls, hasLength(1));

    // URL 大小写与尾斜杠差异也命中同一份内存缓存
    final hit = await service.fetchFeed('https://EXAMPLE.COM/feed.rss/');
    expect(hit.episodes.single.guid, 'ep-1');
    expect(calls, hasLength(1));

    // 强制刷新时带上 ETag/Last-Modified，304 直接复用本地缓存并更新校验头
    return304 = true;
    final refreshed = await service.fetchFeed(
      'https://example.com/feed.rss',
      forceRefresh: true,
    );
    expect(calls, hasLength(2));
    expect(calls[1], contains('--podcast-etag="v1"'));
    expect(
      calls[1],
      contains('--podcast-last-modified=Mon, 01 Dec 2026 00:00:00 GMT'),
    );
    expect(refreshed.fromCache, isFalse);
    expect(refreshed.episodes.single.title, 'Cached Ep');
    expect(refreshed.etag, '"v2"');
    expect(refreshed.lastModified, 'Tue, 02 Dec 2026 00:00:00 GMT');

    // 等待异步落盘完成，并确认新 ETag / Last-Modified 已写入磁盘缓存
    await Future<void>.delayed(const Duration(milliseconds: 80));
    final persisted = await cache.read('https://example.com/feed.rss');
    expect(persisted?.etag, '"v2"');
    expect(persisted?.lastModified, 'Tue, 02 Dec 2026 00:00:00 GMT');
  });
}
