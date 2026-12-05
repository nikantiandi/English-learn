import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// 听力精听自动打卡的当日累计有效时长阈值（10 分钟）。
const int autoCheckInListeningSeconds = 600;

/// 触发每日打卡的行为来源。
enum CheckInSource {
  listening('listening', '听力精听'),
  reading('reading', '文本阅读'),
  vocabulary('vocabulary', '单词背诵'),
  practice('practice', '题目练习'),
  manual('manual', '手动补打');

  const CheckInSource(this.key, this.label);

  final String key;
  final String label;

  static CheckInSource? tryParse(String raw) {
    for (final value in values) {
      if (value.key == raw) return value;
    }
    return null;
  }
}

/// 标准化本地日期为年月日（零点）。
DateTime normalizeCheckInDate(DateTime date) =>
    DateTime(date.year, date.month, date.day);

/// 将某日的打卡来源按固定顺序格式化为可读文本。
String formatCheckInSources(
  Set<CheckInSource> sources, {
  String separator = '、',
}) {
  final labels = [
    for (final source in CheckInSource.values)
      if (sources.contains(source)) source.label,
  ];
  return labels.join(separator);
}

/// 学习打卡记录，只保存本地日期及当日达标的行为来源，不区分具体时间。
///
/// 磁盘格式向后兼容旧版纯日期数组 `["2026-11-20", ...]`，
/// 写入时使用带来源信息的 v2 结构：
/// `{"version": 2, "days": {"2026-12-01": ["listening", "vocabulary"]}}`。
class CheckInStore {
  CheckInStore({this.baseDir});

  final String? baseDir;

  static const _fileName = 'check_ins.json';
  static const _formatVersion = 2;

  String get _directory {
    return baseDir ??
        p.join(
          Platform.environment['APPDATA'] ?? Directory.current.path,
          'English-learn',
        );
  }

  String get filePath => p.join(_directory, _fileName);

  /// 读取全部打卡日期及对应行为来源。
  ///
  /// 旧版日期数组中的记录对应空来源集合，仍视为已打卡。
  Future<Map<DateTime, Set<CheckInSource>>> loadRecords() async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return <DateTime, Set<CheckInSource>>{};
      final decoded = jsonDecode(await file.readAsString(encoding: utf8));
      return _decodeRecords(decoded);
    } catch (_) {
      return <DateTime, Set<CheckInSource>>{};
    }
  }

  /// 保存全部打卡日期及对应行为来源。
  Future<void> saveRecords(Map<DateTime, Set<CheckInSource>> records) async {
    final normalized = <DateTime, Set<CheckInSource>>{};
    for (final entry in records.entries) {
      final day = normalizeCheckInDate(entry.key);
      normalized.putIfAbsent(day, () => <CheckInSource>{}).addAll(entry.value);
    }

    final sortedDays = normalized.keys.toList()..sort();
    final daysMap = <String, List<String>>{};
    for (final day in sortedDays) {
      final sources = normalized[day]!;
      final ordered = [
        for (final source in CheckInSource.values)
          if (sources.contains(source)) source.key,
      ];
      daysMap[_format(day)] = ordered;
    }

    final payload = <String, Object?>{
      'version': _formatVersion,
      'days': daysMap,
    };
    final file = File(filePath);
    await file.parent.create(recursive: true);
    await file.writeAsString(jsonEncode(payload), encoding: utf8, flush: true);
  }

  Future<Set<DateTime>> load() async {
    final records = await loadRecords();
    return records.keys.toSet();
  }

  Future<void> save(Set<DateTime> dates) async {
    final records = <DateTime, Set<CheckInSource>>{
      for (final date in dates) normalizeCheckInDate(date): <CheckInSource>{},
    };
    await saveRecords(records);
  }

  Map<DateTime, Set<CheckInSource>> _decodeRecords(Object? decoded) {
    final result = <DateTime, Set<CheckInSource>>{};
    if (decoded is List) {
      for (final item in decoded) {
        if (item is! String) continue;
        final parsed = _tryParseDate(item);
        if (parsed == null) continue;
        result.putIfAbsent(parsed, () => <CheckInSource>{});
      }
      return result;
    }

    if (decoded is Map) {
      final days = decoded['days'];
      if (days is! Map) return result;
      for (final entry in days.entries) {
        if (entry.key is! String) continue;
        final parsed = _tryParseDate(entry.key as String);
        if (parsed == null) continue;
        final sources = result.putIfAbsent(parsed, () => <CheckInSource>{});
        final rawSources = entry.value;
        if (rawSources is List) {
          for (final item in rawSources) {
            if (item is! String) continue;
            final source = CheckInSource.tryParse(item);
            if (source != null) {
              sources.add(source);
            }
          }
        }
      }
    }
    return result;
  }

  DateTime? _tryParseDate(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) return null;
    return normalizeCheckInDate(parsed);
  }

  String _format(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '${date.year}-$month-$day';
  }
}
