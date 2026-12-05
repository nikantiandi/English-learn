import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../source_identity.dart';
import 'podcast_models.dart';

abstract class PodcastSubscriptionStore {
  Future<List<PodcastShow>> load();

  Future<void> save(List<PodcastShow> shows);

  Future<Map<String, Set<String>>> loadSeenEpisodes() async => {};

  Future<void> saveSeenEpisodes(Map<String, Set<String>> seenEpisodes) async {}
}

/// 将用户订阅的播客持久化在 `%APPDATA%\English-learn\podcast_subscriptions.json`。
class FilePodcastSubscriptionStore implements PodcastSubscriptionStore {
  FilePodcastSubscriptionStore({this.baseDir});

  final String? baseDir;

  static const _fileName = 'podcast_subscriptions.json';

  String get _directory {
    return baseDir ??
        p.join(
          Platform.environment['APPDATA'] ?? Directory.current.path,
          'English-learn',
        );
  }

  File get _file => File(p.join(_directory, _fileName));

  String get filePath => _file.path;

  Future<Map<String, dynamic>> _readData() async {
    try {
      if (!await _file.exists()) return <String, dynamic>{};
      final decoded = jsonDecode(await _file.readAsString(encoding: utf8));
      if (decoded is List) return <String, dynamic>{'shows': decoded};
      return decoded is Map
          ? Map<String, dynamic>.from(decoded)
          : <String, dynamic>{};
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  Future<void> _writeData(Map<String, dynamic> data) async {
    await _file.parent.create(recursive: true);
    await _file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(data),
      encoding: utf8,
      flush: true,
    );
  }

  List<PodcastShow> _parseShows(Object? raw) {
    if (raw is! List) return const [];
    final shows = <PodcastShow>[];
    for (final item in raw) {
      if (item is Map) {
        final parsed = PodcastShow.fromJson(item);
        if (parsed != null) shows.add(parsed);
      }
    }
    return shows;
  }

  Map<String, Set<String>> _parseSeen(Object? raw) {
    if (raw is! Map) return const {};
    final seen = <String, Set<String>>{};
    for (final entry in raw.entries) {
      if (entry.key is! String || entry.value is! List) continue;
      final key = normalizeSourceUrl(entry.key as String);
      if (key.isEmpty) continue;
      seen[key] = <String>{
        for (final value in entry.value as List)
          if (value.toString().trim().isNotEmpty) value.toString().trim(),
      };
    }
    return seen;
  }

  @override
  Future<List<PodcastShow>> load() async {
    final data = await _readData();
    if (data.isEmpty) return const [];
    return List<PodcastShow>.unmodifiable(_parseShows(data['shows']));
  }

  @override
  Future<void> save(List<PodcastShow> shows) async {
    final data = await _readData();
    data['version'] = 2;
    data['shows'] = shows.map((show) => show.toJson()).toList(growable: false);
    data['seenEpisodes'] = data['seenEpisodes'] ?? const <String, dynamic>{};
    await _writeData(data);
  }

  @override
  Future<Map<String, Set<String>>> loadSeenEpisodes() async {
    final data = await _readData();
    return _parseSeen(data['seenEpisodes']);
  }

  @override
  Future<void> saveSeenEpisodes(Map<String, Set<String>> seenEpisodes) async {
    final data = await _readData();
    data['version'] = 2;
    data['shows'] = data['shows'] ?? const <dynamic>[];
    data['seenEpisodes'] = <String, dynamic>{
      for (final entry in seenEpisodes.entries)
        normalizeSourceUrl(entry.key): entry.value.toList(growable: false),
    };
    await _writeData(data);
  }
}
