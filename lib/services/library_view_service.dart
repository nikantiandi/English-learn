import 'package:path/path.dart' as p;

import '../models.dart';
import 'app_paths.dart';
import 'json_state_file.dart';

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

  String get _directory => AppPaths.resolveDataDirectory(override: baseDir);

  String get filePath => p.join(_directory, _fileName);

  late final JsonStateFile _state = JsonStateFile(filePath);

  Future<LibraryViewPreferences> load() async {
    final decoded = await _state.read();
    if (decoded is! Map) return const LibraryViewPreferences();

    final order = <String, List<String>>{};
    final rawOrder = decoded['episodeOrder'];
    if (rawOrder is Map) {
      for (final entry in rawOrder.entries) {
        final series = entry.key;
        final paths = entry.value;
        if (series is! String || paths is! List) continue;
        final decodedPaths = paths.whereType<String>().toList(growable: false);
        if (decodedPaths.isNotEmpty) order[series] = decodedPaths;
      }
    }

    return LibraryViewPreferences(
      sortMode: _decodeMode(decoded['sortMode']),
      episodeOrder: order,
    );
  }

  Future<void> save(LibraryViewPreferences preferences) async {
    await _state.write({
      'sortMode': preferences.sortMode.name,
      'episodeOrder': preferences.episodeOrder,
    });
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
