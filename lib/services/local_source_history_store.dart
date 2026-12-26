import 'dart:io';

import 'package:path/path.dart' as p;

import '../source_identity.dart';
import 'app_paths.dart';
import 'json_state_file.dart';

/// 归一化本地导入/转写记录的短日期文案（与侧栏日期风格一致）。
String formatSourceHistoryDate(DateTime date, {DateTime? now}) {
  final local = date.toLocal();
  final ref = (now ?? DateTime.now()).toLocal();
  if (local.year == ref.year) {
    return '${local.month}月${local.day}日';
  }
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')}';
}

/// 一条已本地转写（听力精听）或已本地导入（文本阅读）的来源记录。
///
/// 即便用户后续从本地库删除了对应素材或文章，仍可通过此记录在发现页/选集页看到历史标记。
class LocalSourceHistoryEntry {
  const LocalSourceHistoryEntry({
    this.url = '',
    this.guid = '',
    this.title = '',
    required this.processedAt,
    this.isClip = false,
  });

  final String url;
  final String guid;
  final String title;
  final DateTime processedAt;
  final bool isClip;

  bool matches({String? sourceUrl, String? sourceGuid, int? page}) {
    final normalizedGuid = normalizeSourceGuid(sourceGuid ?? '');
    final normalizedUrl = normalizeSourceUrl(sourceUrl ?? '', page: page);
    if (normalizedGuid.isNotEmpty &&
        guid.isNotEmpty &&
        normalizeSourceGuid(guid) == normalizedGuid) {
      return true;
    }
    if (normalizedUrl.isNotEmpty &&
        url.isNotEmpty &&
        normalizeSourceUrl(url) == normalizedUrl) {
      return true;
    }
    return false;
  }

  bool isSameIdentity(LocalSourceHistoryEntry other) {
    if (isClip != other.isClip) return false;
    final thisGuid = normalizeSourceGuid(guid);
    final otherGuid = normalizeSourceGuid(other.guid);
    if (thisGuid.isNotEmpty && otherGuid.isNotEmpty && thisGuid == otherGuid) {
      return true;
    }
    final thisUrl = normalizeSourceUrl(url);
    final otherUrl = normalizeSourceUrl(other.url);
    if (thisUrl.isNotEmpty && otherUrl.isNotEmpty && thisUrl == otherUrl) {
      return true;
    }
    return false;
  }

  Map<String, Object?> toJson() => {
    if (url.isNotEmpty) 'url': url,
    if (guid.isNotEmpty) 'guid': guid,
    if (title.isNotEmpty) 'title': title,
    'processedAt': processedAt.toUtc().toIso8601String(),
    if (isClip) 'isClip': true,
  };

  static LocalSourceHistoryEntry? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final url = normalizeSourceUrl(raw['url']?.toString() ?? '');
    final guid = normalizeSourceGuid(raw['guid']?.toString() ?? '');
    if (url.isEmpty && guid.isEmpty) return null;
    final processedAt = DateTime.tryParse(raw['processedAt']?.toString() ?? '');
    if (processedAt == null) return null;
    return LocalSourceHistoryEntry(
      url: url,
      guid: guid,
      title: raw['title']?.toString().trim() ?? '',
      processedAt: processedAt,
      isClip: raw['isClip'] == true,
    );
  }
}

/// 在列表 [entries] 中插入或更新一条记录，按时间倒序保留最多 [maxEntries] 条。
List<LocalSourceHistoryEntry> upsertLocalSourceHistory(
  List<LocalSourceHistoryEntry> entries,
  LocalSourceHistoryEntry next, {
  int maxEntries = 1000,
}) {
  final normalized = LocalSourceHistoryEntry(
    url: normalizeSourceUrl(next.url),
    guid: normalizeSourceGuid(next.guid),
    title: next.title.trim(),
    processedAt: next.processedAt,
    isClip: next.isClip,
  );
  if (normalized.url.isEmpty && normalized.guid.isEmpty) {
    return List<LocalSourceHistoryEntry>.unmodifiable(entries);
  }
  final merged = <LocalSourceHistoryEntry>[
    normalized,
    for (final entry in entries)
      if (!entry.isSameIdentity(normalized)) entry,
  ];
  merged.sort((a, b) => b.processedAt.compareTo(a.processedAt));
  return List<LocalSourceHistoryEntry>.unmodifiable(merged.take(maxEntries));
}

/// 在列表 [entries] 中按 GUID / 归一化 URL 查找记录，默认优先完整版而非片段。
LocalSourceHistoryEntry? findLocalSourceHistoryEntry(
  List<LocalSourceHistoryEntry> entries, {
  String? sourceUrl,
  String? sourceGuid,
  int? page,
  bool preferClip = false,
}) {
  final normalizedGuid = normalizeSourceGuid(sourceGuid ?? '');
  final normalizedUrl = normalizeSourceUrl(sourceUrl ?? '', page: page);
  if (normalizedGuid.isEmpty && normalizedUrl.isEmpty) return null;
  LocalSourceHistoryEntry? fallback;
  for (final entry in entries) {
    if (!entry.matches(
      sourceUrl: normalizedUrl,
      sourceGuid: normalizedGuid,
    )) {
      continue;
    }
    if (preferClip ? entry.isClip : !entry.isClip) return entry;
    fallback ??= entry;
  }
  return fallback;
}

class LocalSourceHistoryStore {
  LocalSourceHistoryStore({this.baseDir});

  static const int maxEntries = 1000;

  final String? baseDir;

  String get _directory => AppPaths.resolveDataDirectory(override: baseDir);

  File get _file => File(p.join(_directory, 'local_source_history.json'));

  late final JsonStateFile _state = JsonStateFile(_file.path);

  bool get _isTestDefault =>
      baseDir == null && Platform.environment.containsKey('FLUTTER_TEST');

  Future<List<LocalSourceHistoryEntry>> load() async {
    if (_isTestDefault) return const [];
    final decoded = await _state.read();
    if (decoded is! List) return const [];
    final entries = <LocalSourceHistoryEntry>[];
    for (final item in decoded) {
      final entry = LocalSourceHistoryEntry.fromJson(item);
      if (entry != null) entries.add(entry);
    }
    entries.sort((a, b) => b.processedAt.compareTo(a.processedAt));
    return List<LocalSourceHistoryEntry>.unmodifiable(
      entries.take(maxEntries),
    );
  }

  Future<void> save(List<LocalSourceHistoryEntry> entries) async {
    if (_isTestDefault) return;
    await _state.write(
      entries
          .take(maxEntries)
          .map((entry) => entry.toJson())
          .toList(growable: false),
    );
  }
}
