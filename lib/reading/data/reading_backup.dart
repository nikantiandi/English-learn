import 'dart:convert';

class ReadingBackupException implements Exception {
  const ReadingBackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ReadingBackupDocument {
  const ReadingBackupDocument._(this._data);

  static const format = 'english-learn-reading';
  static const version = 1;
  static const maxBytes = 100 * 1024 * 1024;

  final Map<String, dynamic> _data;

  factory ReadingBackupDocument.fromRows({
    required List<Map<String, dynamic>> articles,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> annotations,
    required List<Map<String, dynamic>> savedWords,
    required List<Map<String, dynamic>> dailyStats,
    required List<Map<String, dynamic>> aiCache,
    required List<Map<String, dynamic>> settings,
    required List<Map<String, dynamic>> customFeeds,
    required DateTime exportedAt,
  }) {
    return ReadingBackupDocument._({
      'format': format,
      'version': version,
      'exportedAt': exportedAt.toUtc().toIso8601String(),
      'articles': articles,
      'progress': progress,
      'annotations': annotations,
      'savedWords': savedWords,
      'dailyStats': dailyStats,
      'aiCache': aiCache,
      'settings': settings,
      'customFeeds': customFeeds,
    });
  }

  factory ReadingBackupDocument.fromRaw(String raw) {
    if (raw.length > maxBytes) {
      throw const ReadingBackupException('备份文件超过 100MB，无法导入。');
    }
    final dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw const ReadingBackupException('备份文件不是有效的 JSON。');
    }
    if (decoded is! Map || decoded['format'] != format) {
      throw const ReadingBackupException('不是受支持的阅读数据备份文件。');
    }
    if (decoded['version'] != version) {
      throw const ReadingBackupException('备份版本不受支持。');
    }
    for (final key in const [
      'articles',
      'progress',
      'annotations',
      'savedWords',
      'dailyStats',
      'aiCache',
      'settings',
      'customFeeds',
    ]) {
      final rows = decoded[key];
      if (rows is! List || rows.any((row) => row is! Map)) {
        throw ReadingBackupException('备份文件缺少有效的 $key 数据。');
      }
    }
    return ReadingBackupDocument._(Map<String, dynamic>.from(decoded));
  }

  List<Map<String, dynamic>> rows(String key) => (_data[key] as List)
      .map((row) => Map<String, dynamic>.from(row as Map))
      .toList();

  String encode() => const JsonEncoder.withIndent('  ').convert(_data);
}

String backupString(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value is! String || value.isEmpty) {
    throw ReadingBackupException('备份字段 $key 无效。');
  }
  return value;
}

String backupText(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value is! String) {
    throw ReadingBackupException('备份字段 $key 无效。');
  }
  return value;
}

String? backupNullableString(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value == null) return null;
  if (value is! String) {
    throw ReadingBackupException('备份字段 $key 无效。');
  }
  return value;
}

String backupIsoDate(Map<String, dynamic> row, String key) {
  final value = backupString(row, key);
  if (DateTime.tryParse(value) == null) {
    throw ReadingBackupException('备份时间字段 $key 格式无效。');
  }
  return value;
}

String? backupNullableIsoDate(Map<String, dynamic> row, String key) {
  final value = backupNullableString(row, key);
  if (value == null) return null;
  if (value.isEmpty || DateTime.tryParse(value) == null) {
    throw ReadingBackupException('备份时间字段 $key 格式无效。');
  }
  return value;
}

int backupInt(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value is! int) {
    throw ReadingBackupException('备份字段 $key 无效。');
  }
  return value;
}

int? backupNullableInt(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value == null) return null;
  if (value is! int) {
    throw ReadingBackupException('备份字段 $key 无效。');
  }
  return value;
}

double backupDouble(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value is! num) {
    throw ReadingBackupException('备份字段 $key 无效。');
  }
  return value.toDouble();
}
