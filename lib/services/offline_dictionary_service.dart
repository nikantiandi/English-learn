import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'app_paths.dart';

/// 离线内置词典查词结果。
class OfflineDictionaryEntry {
  const OfflineDictionaryEntry({
    required this.lemma,
    required this.definition,
    this.pronunciation,
    this.englishDefinition,
    this.example,
    this.exampleTranslation,
    this.examTags = const [],
    this.collinsStars = 0,
    this.isOxford3000 = false,
    this.wordForms = const [],
  });

  final String lemma;
  final String definition;
  final String? pronunciation;
  final String? englishDefinition;
  final String? example;
  final String? exampleTranslation;
  final List<String> examTags;
  final int collinsStars;
  final bool isOxford3000;
  final List<String> wordForms;
}

const _ecdictTagOrder = <(String, String)>[
  ('zk', '中考'),
  ('gk', '高考'),
  ('cet4', '四级'),
  ('cet6', '六级'),
  ('ky', '考研'),
  ('toefl', '托福'),
  ('ielts', '雅思'),
  ('gre', 'GRE'),
];

/// 将 ECDICT 空格分隔的考试标签转换为去重、固定顺序的中文标签列表。
List<String> parseEcdictTags(String? raw) {
  if (raw == null) return const [];
  final trimmed = raw.trim().toLowerCase();
  if (trimmed.isEmpty) return const [];
  final tokens = trimmed.split(RegExp(r'\s+')).toSet();
  final result = <String>[];
  for (final (code, label) in _ecdictTagOrder) {
    if (tokens.contains(code)) {
      result.add(label);
    }
  }
  return result.isEmpty ? const [] : List<String>.unmodifiable(result);
}

/// 解析 ECDICT 的 `exchange` 词形变化字段，忽略 `0:` / `1:` 词形归并标记。
List<String> parseEcdictWordForms(String? raw) {
  if (raw == null) return const [];
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return const [];

  final byCode = <String, String>{};
  for (final part in trimmed.split('/')) {
    if (part.length < 3 || part[1] != ':') continue;
    final code = part[0];
    if (code == '0' || code == '1') continue;
    final form = part.substring(2).trim();
    if (form.isEmpty) continue;
    byCode.putIfAbsent(code, () => form);
  }
  if (byCode.isEmpty) return const [];

  final result = <String>[];
  void add(String label, String? form) {
    if (form != null && form.isNotEmpty) {
      result.add('$label $form');
    }
  }

  add('复数', byCode['s']);
  add('三单', byCode['3']);
  final past = byCode['p'];
  final pastParticiple = byCode['d'];
  if (past != null && pastParticiple != null && past == pastParticiple) {
    result.add('过去式/分词 $past');
  } else {
    add('过去式', past);
    add('过去分词', pastParticiple);
  }
  add('现在分词', byCode['i']);
  add('比较级', byCode['r']);
  add('最高级', byCode['t']);

  return result.isEmpty ? const [] : List<String>.unmodifiable(result);
}

String _formatIpa(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return trimmed;
  if ((trimmed.startsWith('/') && trimmed.endsWith('/')) ||
      (trimmed.startsWith('[') && trimmed.endsWith(']'))) {
    return trimmed;
  }
  return '/$trimmed/';
}

String? _nullIfBlank(Object? value) {
  if (value is! String) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

void _extractGzippedToTempFile(Uint8List bytes, String tempPath) {
  final decompressed = gzip.decode(bytes);
  final file = File(tempPath);
  file.parent.createSync(recursive: true);
  file.writeAsBytesSync(decompressed, flush: true);
}

void _cleanupOldDictionaryFiles(String directoryPath, String activeFileName) {
  final dir = Directory(directoryPath);
  if (!dir.existsSync()) return;
  for (final entity in dir.listSync(followLinks: false)) {
    if (entity is! File) continue;
    final name = p.basename(entity.path);
    if (name == activeFileName) continue;
    final isStaleDb =
        name.startsWith('offline_dict_') &&
        (name.endsWith('.sqlite') || name.endsWith('.tmp'));
    if (isStaleDb) {
      try {
        entity.deleteSync();
      } catch (_) {}
    }
  }
}

/// 基于本地只读 SQLite 的完整离线英汉词典（ECDICT + Tatoeba 双语例句）。
///
/// 首次查询或调用 [warmUp] 时按单飞异步解压到用户数据目录并打开只读句柄；
/// 查询走 `WITHOUT ROWID` 主键索引，单条查询亚毫秒级完成且几乎零常驻内存。
/// 资源缺失、损坏或不可用时静默降级为不可用状态。
class OfflineDictionary {
  OfflineDictionary({
    Future<Uint8List> Function()? assetLoader,
    this.assetPath = defaultAssetPath,
    this.storageDirectory,
    this.databaseFilePath,
    this.versionTag = defaultVersionTag,
    // ignore: prefer_initializing_formals
  }) : _assetLoader = assetLoader;

  /// 直接使用已打开的 SQLite 数据库（主要用于单元测试）。
  OfflineDictionary.fromDatabase(sqlite.Database database)
    : _assetLoader = null,
      assetPath = defaultAssetPath,
      storageDirectory = null,
      databaseFilePath = null,
      versionTag = defaultVersionTag,
      _db = database,
      _ownsDb = false,
      _loaded = true {
    _prepareStatements(database);
  }

  static const String defaultAssetPath =
      'assets/dictionary/offline_dict.sqlite.gz';
  static const String defaultVersionTag = 'v1';

  final Future<Uint8List> Function()? _assetLoader;
  final String assetPath;
  final String? storageDirectory;
  final String? databaseFilePath;
  final String versionTag;

  sqlite.Database? _db;
  sqlite.PreparedStatement? _entryStmt;
  sqlite.PreparedStatement? _lemmaStmt;
  bool _ownsDb = true;
  bool _loaded = false;
  bool _disposed = false;
  Future<void>? _loadFuture;

  bool get isLoaded => _loaded;

  void warmUp() {
    if (_loaded || _loadFuture != null || _disposed) return;
    unawaited(_ensureLoaded());
  }

  Future<void> _ensureLoaded() {
    if (_loaded || _disposed) return Future.value();
    final pending = _loadFuture;
    if (pending != null) return pending;

    final future = _load().whenComplete(() {
      _loaded = true;
      _loadFuture = null;
    });
    _loadFuture = future;
    return future;
  }

  String _resolveDbPath() {
    final explicit = databaseFilePath?.trim();
    if (explicit != null && explicit.isNotEmpty) {
      return p.normalize(explicit);
    }
    final base = AppPaths.resolveDataDirectory(override: storageDirectory);
    return p.normalize(
      p.join(base, 'dictionary', 'offline_dict_$versionTag.sqlite'),
    );
  }

  bool _prepareStatements(sqlite.Database db) {
    _entryStmt = db.prepare(
      'SELECT word, phonetic, translation, en_definition, tags, collins, '
      'oxford, exchange, example, example_zh '
      'FROM entries WHERE key = ? LIMIT 1',
    );
    _lemmaStmt = db.prepare(
      'SELECT lemma FROM lemmas WHERE inflected = ? LIMIT 1',
    );
    return true;
  }

  sqlite.Database? _tryOpenAndValidate(String dbPath) {
    sqlite.Database? db;
    try {
      db = sqlite.sqlite3.open(dbPath, mode: sqlite.OpenMode.readOnly);
      db.select('SELECT 1 FROM entries LIMIT 1');
      return db;
    } catch (_) {
      try {
        db?.close();
      } catch (_) {}
      return null;
    }
  }

  Future<bool> _extractAssetTo(String dbPath) async {
    final Uint8List bytes;
    if (_assetLoader != null) {
      bytes = await _assetLoader();
    } else {
      final data = await rootBundle.load(assetPath);
      bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    }
    if (bytes.isEmpty || _disposed) return false;

    final targetFile = File(dbPath);
    final dirPath = targetFile.parent.path;
    final tempPath = '$dbPath.tmp';
    final tempFile = File(tempPath);

    try {
      if (bytes.length >= 64 * 1024) {
        await Isolate.run(() => _extractGzippedToTempFile(bytes, tempPath));
      } else {
        _extractGzippedToTempFile(bytes, tempPath);
      }

      if (_disposed) {
        try {
          if (tempFile.existsSync()) tempFile.deleteSync();
        } catch (_) {}
        return false;
      }

      if (targetFile.existsSync()) {
        targetFile.deleteSync();
      }
      tempFile.renameSync(dbPath);
      _cleanupOldDictionaryFiles(dirPath, p.basename(dbPath));
      return true;
    } catch (_) {
      try {
        if (tempFile.existsSync()) tempFile.deleteSync();
      } catch (_) {}
      rethrow;
    }
  }

  Future<void> _load() async {
    try {
      final dbPath = _resolveDbPath();
      final dbFile = File(dbPath);
      sqlite.Database? opened;

      if (dbFile.existsSync()) {
        if (dbFile.lengthSync() > 0) {
          opened = _tryOpenAndValidate(dbPath);
        }
        if (opened == null) {
          try {
            dbFile.deleteSync();
          } catch (_) {}
        }
      }

      if (opened == null) {
        final extracted = await _extractAssetTo(dbPath);
        if (!extracted || _disposed) return;
        opened = _tryOpenAndValidate(dbPath);
      }

      if (opened == null) return;
      if (_disposed) {
        try {
          opened.close();
        } catch (_) {}
        return;
      }

      _prepareStatements(opened);
      _db = opened;
      _ownsDb = true;
    } catch (_) {
      _closeDbResources();
    }
  }

  /// 同步查词：仅在索引已打开时返回结果。
  OfflineDictionaryEntry? lookupSync(List<String> normalizedCandidates) {
    if (_disposed || _db == null || normalizedCandidates.isEmpty) return null;
    return _lookupInDb(normalizedCandidates);
  }

  /// 异步查词：确保词典已解压并打开后按候选词优先级查询。
  Future<OfflineDictionaryEntry?> lookup(
    List<String> normalizedCandidates,
  ) async {
    if (_disposed || normalizedCandidates.isEmpty) return null;
    await _ensureLoaded();
    if (_disposed || _db == null) return null;
    return _lookupInDb(normalizedCandidates);
  }

  OfflineDictionaryEntry? _lookupInDb(List<String> normalizedCandidates) {
    final first = normalizedCandidates.first.trim().toLowerCase();
    if (first.isNotEmpty) {
      final exact = _resolveKey(first);
      if (exact != null) return exact;
    }
    for (var i = 1; i < normalizedCandidates.length; i++) {
      final candidate = normalizedCandidates[i].trim().toLowerCase();
      if (candidate.isEmpty) continue;
      final hit = _resolveKey(candidate);
      if (hit != null) return hit;
    }
    return null;
  }

  OfflineDictionaryEntry? _resolveKey(String key) {
    final lemmaStmt = _lemmaStmt;
    final entryStmt = _entryStmt;
    if (lemmaStmt == null || entryStmt == null) return null;

    try {
      final lemmaRows = lemmaStmt.select([key]);
      if (lemmaRows.isNotEmpty) {
        final redirected = _nullIfBlank(lemmaRows.first['lemma']);
        if (redirected != null) {
          final targetRows = entryStmt.select([redirected.toLowerCase()]);
          if (targetRows.isNotEmpty) {
            return _rowToEntry(targetRows.first);
          }
        }
      }

      final directRows = entryStmt.select([key]);
      if (directRows.isNotEmpty) {
        return _rowToEntry(directRows.first);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  OfflineDictionaryEntry? _rowToEntry(sqlite.Row row) {
    final word = _nullIfBlank(row['word']);
    final rawDef = _nullIfBlank(row['translation'])?.replaceAll(r'\n', '\n');
    if (word == null || rawDef == null) return null;

    final rawPhone = _nullIfBlank(row['phonetic']);
    final rawEnDef = _nullIfBlank(row['en_definition'])?.replaceAll(
      r'\n',
      '\n',
    );
    final rawExample = _nullIfBlank(row['example']);
    final rawExampleZh = _nullIfBlank(row['example_zh']);
    final collinsValue = row['collins'];
    final oxfordValue = row['oxford'];
    final collinsStars = collinsValue is int
        ? collinsValue.clamp(0, 5)
        : 0;
    final isOxford3000 = oxfordValue is int ? oxfordValue == 1 : false;

    return OfflineDictionaryEntry(
      lemma: word,
      definition: rawDef,
      pronunciation: rawPhone == null ? null : _formatIpa(rawPhone),
      englishDefinition: rawEnDef,
      example: rawExample,
      exampleTranslation: rawExampleZh,
      examTags: parseEcdictTags(_nullIfBlank(row['tags'])),
      collinsStars: collinsStars,
      isOxford3000: isOxford3000,
      wordForms: parseEcdictWordForms(_nullIfBlank(row['exchange'])),
    );
  }

  void _closeDbResources() {
    try {
      _entryStmt?.close();
    } catch (_) {}
    _entryStmt = null;
    try {
      _lemmaStmt?.close();
    } catch (_) {}
    _lemmaStmt = null;
    if (_ownsDb) {
      try {
        _db?.close();
      } catch (_) {}
    }
    _db = null;
  }

  void dispose() {
    _disposed = true;
    _closeDbResources();
  }
}
