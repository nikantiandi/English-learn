import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models.dart';

class LibraryViewPreferences {
  const LibraryViewPreferences({
    this.sortMode = LibrarySortMode.time,
    this.episodeOrder = const {},
  });

  final LibrarySortMode sortMode;

  /// 系列名 -> 自定义的分集路径顺序。
  final Map<String, List<String>> episodeOrder;

  LibraryViewPreferences copyWith({
    LibrarySortMode? sortMode,
    Map<String, List<String>>? episodeOrder,
  }) {
    return LibraryViewPreferences(
      sortMode: sortMode ?? this.sortMode,
      episodeOrder: episodeOrder ?? this.episodeOrder,
    );
  }
}

/// 最近精听的排序方式与自定义顺序，保存在本机用户目录。
class LibraryViewService {
  LibraryViewService({this.baseDir});

  final String? baseDir;

  static const _fileName = 'library_view.json';

  String get _directory {
    return baseDir ??
        p.join(
          Platform.environment['APPDATA'] ?? Directory.current.path,
          'English-learn',
        );
  }

  String get filePath => p.join(_directory, _fileName);

  Future<LibraryViewPreferences> load() async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return const LibraryViewPreferences();
      final decoded = jsonDecode(await file.readAsString(encoding: utf8));
      if (decoded is! Map) return const LibraryViewPreferences();

      final order = <String, List<String>>{};
      final rawOrder = decoded['episodeOrder'];
      if (rawOrder is Map) {
        for (final entry in rawOrder.entries) {
          final series = entry.key;
          final paths = entry.value;
          if (series is! String || paths is! List) continue;
          final decodedPaths = paths.whereType<String>().toList(
            growable: false,
          );
          if (decodedPaths.isNotEmpty) order[series] = decodedPaths;
        }
      }

      return LibraryViewPreferences(
        sortMode: _decodeMode(decoded['sortMode']),
        episodeOrder: order,
      );
    } catch (_) {
      return const LibraryViewPreferences();
    }
  }

  Future<void> save(LibraryViewPreferences preferences) async {
    final file = File(filePath);
    await file.parent.create(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    await file.writeAsString(
      encoder.convert({
        'sortMode': preferences.sortMode.name,
        'episodeOrder': preferences.episodeOrder,
      }),
      encoding: utf8,
      flush: true,
    );
  }

  LibrarySortMode _decodeMode(Object? raw) {
    if (raw is String) {
      for (final mode in LibrarySortMode.values) {
        if (mode.name == raw) return mode;
      }
    }
    return LibrarySortMode.time;
  }
}
