import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../config.dart';
import '../models.dart';
import '../services/python_process_env.dart';
import '../services/windows_job_object.dart';
import '../source_identity.dart';
import 'podcast_feed_cache.dart';
import 'podcast_models.dart';

typedef ProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  Map<String, String>? environment,
  String? stdinText,
});

class PodcastServiceException implements Exception {
  PodcastServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}

abstract class PodcastService {
  Future<List<PodcastShow>> searchPodcasts(String query);

  Future<PodcastSearchResult> searchCatalog(String query) async {
    final shows = await searchPodcasts(query);
    return PodcastSearchResult(shows: shows);
  }

  Future<PodcastSearchResult> enrichCatalog(PodcastSearchResult result) async =>
      result;

  Duration get feedCacheTtl => const Duration(hours: 2);

  Future<PodcastFeedResult> fetchFeed(String url, {bool forceRefresh = false});

  Future<PodcastFeedResult?> fetchCachedFeed(String url) async => null;

  Future<Map<String, PodcastFeedResult>> fetchAllCachedFeeds() async =>
      const <String, PodcastFeedResult>{};

  Future<ProbeEpisodesResult> listEpisodes(String url);

  /// 应用退出时同步终止仍在运行中的播客探测子进程，避免留下孤立进程。
  void cancelActiveRequestsSync() {}
}

class _CachedFeed {
  const _CachedFeed(this.result, this.fetchedAt);

  final PodcastFeedResult result;
  final DateTime fetchedAt;
}

/// 通过调用 `D:\BiliSub\main.py` 只读 JSON 子命令执行播客搜索、RSS 解析与分集探测。
class BiliSubPodcastService implements PodcastService {
  BiliSubPodcastService({
    required this.bilisubRoot,
    this.configPath,
    this.pythonExeOverride,
    this.cacheTtl = const Duration(hours: 2),
    this.timeout = const Duration(seconds: 25),
    ProcessRunner? processRunner,
    PodcastFeedCacheStore? feedCacheStore,
    this.activeApiKeyLoader,
    this.rawProxyUrlLoader,
    this.proxyModeLoader,
  }) : _processRunner = processRunner, // ignore: prefer_initializing_formals
       _feedCacheStore = feedCacheStore ?? PodcastFeedCacheStore();

  final String bilisubRoot;
  final String? configPath;
  final String? pythonExeOverride;
  final Duration cacheTtl;
  final Duration timeout;
  final Future<String?> Function()? activeApiKeyLoader;
  final Future<String> Function()? rawProxyUrlLoader;
  final Future<ProxyMode> Function()? proxyModeLoader;
  final ProcessRunner? _processRunner;
  final PodcastFeedCacheStore _feedCacheStore;

  final Map<String, _CachedFeed> _feedCache = {};
  final Set<Process> _activeProcesses = <Process>{};

  @override
  void cancelActiveRequestsSync() {
    if (_activeProcesses.isEmpty) return;
    final snapshot = List<Process>.of(_activeProcesses);
    _activeProcesses.clear();
    for (final process in snapshot) {
      if (Platform.isWindows) {
        try {
          Process.runSync('taskkill', [
            '/PID',
            '${process.pid}',
            '/T',
            '/F',
          ], runInShell: false);
        } catch (_) {
          // 回退到直接杀主进程。
        }
      }
      try {
        process.kill();
      } catch (_) {
        // 进程可能已退出。
      }
    }
  }

  @override
  Duration get feedCacheTtl => cacheTtl;

  String _cacheKey(String url) {
    final normalized = normalizeSourceUrl(url);
    return normalized.isNotEmpty ? normalized : url.trim();
  }

  String get pythonExe =>
      pythonExeOverride ?? AppConfig.resolvePythonExe(bilisubRoot);
  String get mainPy => p.join(bilisubRoot, 'main.py');

  @override
  Future<List<PodcastShow>> searchPodcasts(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const [];
    final jsonMap = await _runJsonCommand(
      '--podcast-search',
      trimmed,
      includeApiKey: true,
    );
    return _parseSearchResult(jsonMap).shows;
  }

  @override
  Future<PodcastSearchResult> searchCatalog(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return const PodcastSearchResult();
    final jsonMap = await _runJsonCommand(
      '--podcast-search',
      trimmed,
      extraArguments: const ['--podcast-search-fast'],
      includeApiKey: true,
    );
    return _parseSearchResult(jsonMap);
  }

  @override
  Future<PodcastSearchResult> enrichCatalog(PodcastSearchResult result) async {
    if (result.isEmpty) return result;
    final jsonMap = await _runJsonCommand(
      '--podcast-enrich',
      '-',
      stdinText: jsonEncode(result.toJson()),
      includeApiKey: true,
    );
    return _parseSearchResult(jsonMap);
  }

  PodcastSearchResult _parseSearchResult(Map<String, dynamic> jsonMap) {
    final translatedTerms = <String>[];
    final rawTerms = jsonMap['translated_terms'] ?? jsonMap['translatedTerms'];
    if (rawTerms is List) {
      for (final t in rawTerms) {
        final s = '$t'.trim();
        if (s.isNotEmpty) translatedTerms.add(s);
      }
    }

    final shows = <PodcastShow>[];
    final rawList = jsonMap['results'];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is! Map) continue;
        final feedUrl = (item['feed_url'] ?? item['feedUrl'] ?? '')
            .toString()
            .trim();
        if (feedUrl.isEmpty) continue;
        final genre = (item['genre'] ?? '').toString().trim();
        final trackCount = (item['track_count'] as num?)?.toInt() ?? 0;
        final levelTag = (item['levelTag'] ?? item['level_tag'] ?? '')
            .toString()
            .trim();
        shows.add(
          PodcastShow(
            id: (item['id'] ?? feedUrl).toString().trim(),
            title: (item['title'] ?? '未命名播客').toString().trim(),
            titleZh: (item['title_zh'] ?? item['titleZh'] ?? '')
                .toString()
                .trim(),
            author: (item['author'] ?? '').toString().trim(),
            feedUrl: feedUrl,
            artworkUrl: (item['artwork_url'] ?? item['artworkUrl'] ?? '')
                .toString()
                .trim(),
            category: PodcastCategoryLabel.fromName(item['category']),
            levelTag: levelTag.isNotEmpty
                ? levelTag
                : [
                    if (genre.isNotEmpty) genre,
                    if (trackCount > 0) '$trackCount 集',
                  ].join(' · '),
            description: (item['description'] ?? '').toString().trim(),
            isCurated: item['isCurated'] == true || item['is_curated'] == true,
          ),
        );
      }
    }

    final episodes = <PodcastEpisode>[];
    final rawEpisodes = jsonMap['episodes'];
    if (rawEpisodes is List) {
      for (var i = 0; i < rawEpisodes.length; i++) {
        final item = rawEpisodes[i];
        if (item is! Map) continue;
        final audioUrl = (item['audio_url'] ?? item['audioUrl'] ?? '')
            .toString()
            .trim();
        if (audioUrl.isEmpty) continue;
        episodes.add(
          PodcastEpisode(
            index: (item['index'] as num?)?.toInt() ?? (i + 1),
            guid: (item['guid'] ?? audioUrl).toString().trim(),
            title: (item['title'] ?? '第 ${i + 1} 集').toString().trim(),
            titleZh: (item['title_zh'] ?? item['titleZh'] ?? '')
                .toString()
                .trim(),
            audioUrl: audioUrl,
            artworkUrl: (item['artwork_url'] ?? item['artworkUrl'] ?? '')
                .toString()
                .trim(),
            publishedAt: (item['published_at'] ?? item['publishedAt'] ?? '')
                .toString()
                .trim(),
            durationSeconds: _parseDurationSeconds(
              item['duration_seconds'] ?? item['durationSeconds'],
            ),
            summary: (item['summary'] ?? '').toString().trim(),
            showTitle: (item['show_title'] ?? item['showTitle'] ?? '英文播客')
                .toString()
                .trim(),
            feedUrl: (item['feed_url'] ?? item['feedUrl'] ?? '')
                .toString()
                .trim(),
          ),
        );
      }
    }

    return PodcastSearchResult(
      query: (jsonMap['query'] ?? '').toString(),
      shows: List<PodcastShow>.unmodifiable(shows),
      episodes: List<PodcastEpisode>.unmodifiable(episodes),
      translatedTerms: List<String>.unmodifiable(translatedTerms),
    );
  }

  @override
  Future<PodcastFeedResult> fetchFeed(
    String url, {
    bool forceRefresh = false,
  }) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      throw PodcastServiceException('订阅链接不能为空。');
    }
    final key = _cacheKey(trimmed);
    final memEntry = _feedCache[key];
    PodcastFeedResult? existingCached;
    if (memEntry != null) {
      existingCached = memEntry.result.copyWith(fetchedAt: memEntry.fetchedAt);
      if (!forceRefresh &&
          DateTime.now().difference(memEntry.fetchedAt) < cacheTtl) {
        return memEntry.result;
      }
    }
    final diskCached = existingCached == null
        ? await _feedCacheStore.read(trimmed)
        : null;
    existingCached ??= diskCached;
    if (!forceRefresh && existingCached != null) {
      final fetchedAt = existingCached.fetchedAt;
      if (fetchedAt != null &&
          DateTime.now().difference(fetchedAt) < cacheTtl) {
        _feedCache[key] = _CachedFeed(existingCached, fetchedAt);
        return existingCached;
      }
    }

    final extraArguments = <String>[
      if (existingCached != null && existingCached.etag.isNotEmpty)
        '--podcast-etag=${existingCached.etag}',
      if (existingCached != null && existingCached.lastModified.isNotEmpty)
        '--podcast-last-modified=${existingCached.lastModified}',
    ];

    final Map<String, dynamic> jsonMap;
    try {
      jsonMap = await _runJsonCommand(
        '--podcast-feed',
        trimmed,
        extraArguments: extraArguments,
        includeApiKey: false,
      );
    } catch (_) {
      final fallback = existingCached ?? await _feedCacheStore.read(trimmed);
      if (fallback != null) return fallback.copyWith(fromCache: true);
      rethrow;
    }
    if (jsonMap['not_modified'] == true) {
      if (existingCached == null) {
        throw PodcastServiceException('播客订阅源返回未修改但本地缺少缓存，请重试。');
      }
      final fetchedAt = DateTime.now();
      final nextEtag = (jsonMap['etag'] ?? '').toString().trim();
      final nextLastModified = (jsonMap['last_modified'] ?? '')
          .toString()
          .trim();
      final refreshed = existingCached.copyWith(
        fromCache: false,
        fetchedAt: fetchedAt,
        etag: nextEtag.isNotEmpty ? nextEtag : existingCached.etag,
        lastModified: nextLastModified.isNotEmpty
            ? nextLastModified
            : existingCached.lastModified,
      );
      _feedCache[key] = _CachedFeed(refreshed, fetchedAt);
      final resolvedKey = _cacheKey(refreshed.show.feedUrl);
      if (resolvedKey.isNotEmpty && resolvedKey != key) {
        _feedCache[resolvedKey] = _CachedFeed(refreshed, fetchedAt);
        unawaited(_feedCacheStore.write(refreshed.show.feedUrl, refreshed));
      }
      unawaited(_feedCacheStore.write(trimmed, refreshed));
      return refreshed;
    }
    final feed = jsonMap['feed'];
    if (feed is! Map) {
      throw PodcastServiceException('播客解析返回格式异常。');
    }

    final kind = (feed['kind'] ?? 'podcast').toString();
    final showTitle = (feed['title'] ?? '未命名播客').toString().trim();
    final feedUrl = (feed['feed_url'] ?? trimmed).toString().trim();
    final etag = (feed['etag'] ?? jsonMap['etag'] ?? '').toString().trim();
    final lastModified = (feed['last_modified'] ??
            jsonMap['last_modified'] ??
            '')
        .toString()
        .trim();
    final show = PodcastShow(
      id: feedUrl.isNotEmpty ? feedUrl : trimmed,
      title: showTitle.isEmpty ? '未命名播客' : showTitle,
      author: (feed['author'] ?? '').toString().trim(),
      feedUrl: feedUrl,
      artworkUrl: (feed['artwork_url'] ?? '').toString().trim(),
      description: (feed['description'] ?? '').toString().trim(),
    );

    final rawEpisodes = feed['episodes'];
    final episodes = <PodcastEpisode>[];
    if (rawEpisodes is List) {
      for (var i = 0; i < rawEpisodes.length; i++) {
        final item = rawEpisodes[i];
        if (item is! Map) continue;
        final audioUrl = (item['audio_url'] ?? '').toString().trim();
        if (audioUrl.isEmpty) continue;
        episodes.add(
          PodcastEpisode(
            index: (item['index'] as num?)?.toInt() ?? (i + 1),
            guid: (item['guid'] ?? audioUrl).toString().trim(),
            title: (item['title'] ?? '第 ${i + 1} 集').toString().trim(),
            audioUrl: audioUrl,
            publishedAt: (item['published_at'] ?? '').toString().trim(),
            durationSeconds: _parseDurationSeconds(item['duration_seconds']),
            summary: (item['summary'] ?? '').toString().trim(),
            showTitle: show.title,
            feedUrl: feedUrl,
          ),
        );
      }
    }

    final fetchedAt = DateTime.now();
    final result = PodcastFeedResult(
      kind: kind,
      show: show,
      episodes: List<PodcastEpisode>.unmodifiable(episodes),
      fetchedAt: fetchedAt,
      etag: etag,
      lastModified: lastModified,
    );
    _feedCache[key] = _CachedFeed(result, fetchedAt);
    final resolvedKey = _cacheKey(feedUrl);
    if (resolvedKey.isNotEmpty && resolvedKey != key) {
      _feedCache[resolvedKey] = _CachedFeed(result, fetchedAt);
      unawaited(_feedCacheStore.write(feedUrl, result));
    }
    unawaited(_feedCacheStore.write(trimmed, result));
    return result;
  }

  @override
  Future<PodcastFeedResult?> fetchCachedFeed(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return Future<PodcastFeedResult?>.value(null);
    final key = _cacheKey(trimmed);
    final memEntry = _feedCache[key];
    if (memEntry != null) {
      return Future<PodcastFeedResult?>.value(
        memEntry.result.copyWith(
          fromCache: true,
          fetchedAt: memEntry.fetchedAt,
        ),
      );
    }
    return _feedCacheStore.read(trimmed);
  }

  @override
  Future<Map<String, PodcastFeedResult>> fetchAllCachedFeeds() {
    return _feedCacheStore.loadAll();
  }

  @override
  Future<ProbeEpisodesResult> listEpisodes(String url) async {
    final trimmed = url.trim();
    if (trimmed.isEmpty) {
      throw PodcastServiceException('请输入有效链接。');
    }
    final jsonMap = await _runJsonCommand(
      '--list-episodes',
      trimmed,
      includeApiKey: false,
    );
    final rawEpisodes = jsonMap['episodes'];
    final episodes = <ProbeEpisodeItem>[];
    if (rawEpisodes is List) {
      for (var i = 0; i < rawEpisodes.length; i++) {
        final item = rawEpisodes[i];
        if (item is! Map) continue;
        episodes.add(
          ProbeEpisodeItem(
            index: (item['index'] as num?)?.toInt() ?? (i + 1),
            title: (item['title'] ?? '第 ${i + 1} 集').toString().trim(),
            durationSeconds: _parseDurationSeconds(item['duration_seconds']),
            url: (item['url'] ?? trimmed).toString().trim(),
            page: (item['page'] as num?)?.toInt(),
            audioUrl: (item['audio_url'] ?? '').toString().trim(),
            series: (item['series'] ?? '').toString().trim(),
            guid: (item['guid'] ?? '').toString().trim(),
            feedUrl: (item['feed_url'] ?? '').toString().trim(),
            isDirectAudio: item['is_direct_audio'] == true,
          ),
        );
      }
    }
    return ProbeEpisodesResult(
      kind: (jsonMap['kind'] ?? 'single').toString(),
      title: (jsonMap['title'] ?? '').toString().trim(),
      defaultIndex: (jsonMap['default_index'] as num?)?.toInt() ?? 1,
      episodes: List<ProbeEpisodeItem>.unmodifiable(episodes),
    );
  }

  Future<ProcessResult> _runProcessWithTimeout(
    List<String> arguments,
    Map<String, String> environment, {
    String? stdinText,
  }) async {
    final process = await Process.start(
      pythonExe,
      arguments,
      workingDirectory: bilisubRoot,
      environment: environment,
    );
    WindowsProcessJobGuard.instance.attachProcess(process.pid);
    _activeProcesses.add(process);
    if (stdinText != null) {
      try {
        process.stdin.add(utf8.encode(stdinText));
        await process.stdin.flush();
      } catch (_) {
        // 子进程可能提前退出，交由后续退出码和 stderr 处理。
      } finally {
        try {
          await process.stdin.close();
        } catch (_) {
          // 忽略已关闭的 stdin。
        }
      }
    }
    final stdout = StringBuffer();
    final stderr = StringBuffer();
    final stdoutDone = Completer<void>();
    final stderrDone = Completer<void>();
    final stdoutSub = process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(
          stdout.write,
          onDone: () {
            if (!stdoutDone.isCompleted) stdoutDone.complete();
          },
          onError: (_) {
            if (!stdoutDone.isCompleted) stdoutDone.complete();
          },
        );
    final stderrSub = process.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(
          stderr.write,
          onDone: () {
            if (!stderrDone.isCompleted) stderrDone.complete();
          },
          onError: (_) {
            if (!stderrDone.isCompleted) stderrDone.complete();
          },
        );

    try {
      final exitCode = await process.exitCode.timeout(timeout);
      await Future.wait([stdoutDone.future, stderrDone.future])
          .timeout(const Duration(seconds: 2), onTimeout: () => const <void>[]);
      return ProcessResult(
        process.pid,
        exitCode,
        stdout.toString(),
        stderr.toString(),
      );
    } on TimeoutException {
      try {
        await Process.run('taskkill', [
          '/PID',
          '${process.pid}',
          '/T',
          '/F',
        ], runInShell: false);
      } catch (_) {
        process.kill();
      }
      try {
        process.kill();
      } catch (_) {
        // 进程可能已经退出。
      }
      throw PodcastServiceException('请求超时，请检查网络连接或在「设置 → 下载与网络」中配置代理。');
    } finally {
      _activeProcesses.remove(process);
      await stdoutSub.cancel();
      await stderrSub.cancel();
    }
  }

  static double _parseDurationSeconds(Object? raw) {
    if (raw is num) return raw.toDouble();
    if (raw is String) return double.tryParse(raw.trim()) ?? 0;
    return 0;
  }

  Future<Map<String, dynamic>> _runJsonCommand(
    String flag,
    String value, {
    List<String> extraArguments = const [],
    String? stdinText,
    bool includeApiKey = false,
  }) async {
    if (!File(pythonExe).existsSync()) {
      throw PodcastServiceException('找不到 Python 运行环境：$pythonExe');
    }
    if (!File(mainPy).existsSync()) {
      throw PodcastServiceException('找不到 BiliSub 入口：$mainPy');
    }

    final apiKey = includeApiKey ? await activeApiKeyLoader?.call() : null;
    final proxyUrl = await rawProxyUrlLoader?.call();
    final proxyMode = await proxyModeLoader?.call();
    final environment = buildPythonProcessEnvironment(
      configPath: configPath,
      apiKey: apiKey,
      includeApiKey: includeApiKey,
      proxyUrl: proxyUrl,
      proxyMode: proxyMode,
    );

    final arguments = ['-u', 'main.py', '$flag=$value', ...extraArguments];
    final ProcessResult result;
    try {
      result = _processRunner != null
          ? await _processRunner(
              pythonExe,
              arguments,
              workingDirectory: bilisubRoot,
              environment: environment,
              stdinText: stdinText,
            ).timeout(timeout)
          : await _runProcessWithTimeout(
              arguments,
              environment,
              stdinText: stdinText,
            );
    } on PodcastServiceException {
      rethrow;
    } on TimeoutException {
      throw PodcastServiceException('请求超时，请检查网络连接或在「设置 → 下载与网络」中配置代理。');
    } catch (error) {
      throw PodcastServiceException('无法启动解析进程：$error');
    }

    final stdoutStr = '${result.stdout}'.trim();
    Map<String, dynamic>? parsed;
    for (final line in stdoutStr.split(RegExp(r'\r?\n')).reversed) {
      final candidate = line.trim();
      if (candidate.startsWith('{') && candidate.endsWith('}')) {
        try {
          final decoded = jsonDecode(candidate);
          if (decoded is Map) {
            parsed = Map<String, dynamic>.from(decoded);
            break;
          }
        } catch (_) {
          // 忽略非 JSON 日志行
        }
      }
    }

    if (parsed != null) {
      if (parsed['ok'] == true && result.exitCode == 0) {
        return parsed;
      }
      final errMsg = (parsed['error'] ?? '').toString().trim();
      if (errMsg.isNotEmpty) {
        throw PodcastServiceException(errMsg);
      }
    }

    final stderrStr = '${result.stderr}'.trim();
    throw PodcastServiceException(
      stderrStr.isNotEmpty ? stderrStr : '解析失败（退出码 ${result.exitCode}）。',
    );
  }
}
