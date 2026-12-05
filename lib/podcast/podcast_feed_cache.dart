import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../source_identity.dart';
import 'podcast_models.dart';

class PodcastFeedCacheStore {
  PodcastFeedCacheStore({this.baseDir, this.maxEntries = 40});

  final String? baseDir;
  final int maxEntries;

  File get _file => File(
    p.join(
      baseDir ??
          p.join(
            Platform.environment['APPDATA'] ?? Directory.current.path,
            'English-learn',
          ),
      'podcast_feed_cache.json',
    ),
  );

  bool get _isTestDefault =>
      baseDir == null && Platform.environment.containsKey('FLUTTER_TEST');

  Future<Map<String, PodcastFeedResult>> loadAll() async {
    if (_isTestDefault) return <String, PodcastFeedResult>{};
    try {
      if (!await _file.exists()) return <String, PodcastFeedResult>{};
      final decoded = jsonDecode(await _file.readAsString(encoding: utf8));
      if (decoded is! Map || decoded['feeds'] is! Map) return const {};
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
        );
      }
      return result;
    } catch (_) {
      return <String, PodcastFeedResult>{};
    }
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
    final all = await loadAll();
    all[key] = PodcastFeedResult(
      kind: result.kind,
      show: result.show,
      episodes: result.episodes,
      fromCache: false,
      fetchedAt: DateTime.now(),
    );
    final entries = all.entries.toList()
      ..sort((a, b) {
        final ad = a.value.fetchedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        final bd = b.value.fetchedAt ?? DateTime.fromMillisecondsSinceEpoch(0);
        return bd.compareTo(ad);
      });
    final kept = entries.take(maxEntries);
    await _file.parent.create(recursive: true);
    await _file.writeAsString(
      const JsonEncoder.withIndent('  ').convert({
        'version': 1,
        'feeds': {
          for (final entry in kept)
            entry.key: {
              'fetchedAt': entry.value.fetchedAt?.toIso8601String(),
              'result': PodcastFeedResult(
                kind: entry.value.kind,
                show: entry.value.show,
                episodes: entry.value.episodes,
              ).toJson(),
            },
        },
      }),
      encoding: utf8,
      flush: true,
    );
  }
}
