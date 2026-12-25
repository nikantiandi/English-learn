import 'dart:io';

import 'package:path/path.dart' as p;

import '../services/app_paths.dart';
import '../services/json_state_file.dart';
import '../source_identity.dart';
import 'podcast_models.dart';

class PodcastFeedCacheStore {
  PodcastFeedCacheStore({this.baseDir, this.maxEntries = 40});

  final String? baseDir;
  final int maxEntries;

  File get _file => File(
    p.join(
      AppPaths.resolveDataDirectory(override: baseDir),
      'podcast_feed_cache.json',
    ),
  );

  late final JsonStateFile _state = JsonStateFile(_file.path);

  bool get _isTestDefault =>
      baseDir == null && Platform.environment.containsKey('FLUTTER_TEST');

  Future<Map<String, PodcastFeedResult>> loadAll() async {
    if (_isTestDefault) return <String, PodcastFeedResult>{};
    return _decodeAll(await _state.read());
  }

  Map<String, PodcastFeedResult> _decodeAll(Object? decoded) {
    if (decoded is! Map || decoded['feeds'] is! Map) {
      return <String, PodcastFeedResult>{};
    }
    final result = <String, PodcastFeedResult>{};
    for (final entry in (decoded['feeds'] as Map).entries) {
      if (entry.key is! String || entry.value is! Map) continue;
      final fetchedAt = DateTime.tryParse(
        (entry.value as Map)['fetchedAt']?.toString() ?? '',
      );
      final parsed = PodcastFeedResult.fromJson(
        (entry.value as Map)['result'] is Map
            ? (entry.value as Map)['result'] as Map
            : const {},
      );
      if (parsed == null) continue;
      result[entry.key as String] = PodcastFeedResult(
        kind: parsed.kind,
        show: parsed.show,
        episodes: parsed.episodes,
        fromCache: true,
        fetchedAt: fetchedAt,
        etag: parsed.etag,
        lastModified: parsed.lastModified,
      );
    }
    return result;
  }

  Future<PodcastFeedResult?> read(String url) async {
    final key = normalizeSourceUrl(url);
    if (key.isEmpty) return null;
    final all = await loadAll();
    return all[key];
  }

  Future<void> write(String url, PodcastFeedResult result) async {
    if (_isTestDefault) return;
    final key = normalizeSourceUrl(url);
    if (key.isEmpty) return;
    await _state.update((current) async {
      final all = _decodeAll(current);
      all[key] = PodcastFeedResult(
        kind: result.kind,
        show: result.show,
        episodes: result.episodes,
        fromCache: false,
        fetchedAt: DateTime.now(),
        etag: result.etag,
        lastModified: result.lastModified,
      );
      final entries = all.entries.toList()
        ..sort((a, b) {
          final ad =
              a.value.fetchedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          final bd =
              b.value.fetchedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
          return bd.compareTo(ad);
        });
      final kept = entries.take(maxEntries);
      return <String, dynamic>{
        'version': 1,
        'feeds': {
          for (final entry in kept)
            entry.key: {
              'fetchedAt': entry.value.fetchedAt?.toIso8601String(),
              'result': PodcastFeedResult(
                kind: entry.value.kind,
                show: entry.value.show,
                episodes: entry.value.episodes,
                etag: entry.value.etag,
                lastModified: entry.value.lastModified,
              ).toJson(),
            },
        },
      };
    });
  }
}
