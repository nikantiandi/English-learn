import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'app_paths.dart';

/// 离线词典或在线词典中的单条双语例句（支持按词性与义项分组）。
class DictionaryExample {
  const DictionaryExample({
    required this.en,
    this.zh,
    this.pos,
    this.sense,
    this.source = 'tatoeba',
  });

  final String en;
  final String? zh;
  final String? pos;
  final String? sense;
  final String source;

  /// 例如 `n. 银行`、`v.` 或 `银行`；都为空时返回空串。
  String get senseLabel {
    final p = pos?.trim() ?? '';
    final s = sense?.trim() ?? '';
    if (p.isNotEmpty && s.isNotEmpty) return '$p $s';
    return p.isNotEmpty ? p : s;
  }
}

/// 离线内置词典查词结果。
class OfflineDictionaryEntry {
  const OfflineDictionaryEntry({
    required this.lemma,
    required this.definition,
    this.pronunciation,
    this.pronunciationUk,
    this.pronunciationUs,
    this.englishDefinition,
    this.example,
    this.exampleTranslation,
    this.examples = const [],
    this.examTags = const [],
    this.collinsStars = 0,
    this.isOxford3000 = false,
    this.wordForms = const [],
  });

  final String lemma;
  final String definition;
  final String? pronunciation;
  final String? pronunciationUk;
  final String? pronunciationUs;
  final String? englishDefinition;
  final String? example;
  final String? exampleTranslation;
  final List<DictionaryExample> examples;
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
  final irregularPlural = byCode['f'];
  if (irregularPlural != null && irregularPlural != byCode['s']) {
    add('复数', irregularPlural);
  }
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

/// 为裸音标补充 `/.../` 定界符；已带 `/.../` 或 `[...]` 时原样返回。
String formatIpa(String raw) {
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

class _FileChunkSink implements Sink<List<int>> {
  _FileChunkSink(this._raf);

  final RandomAccessFile _raf;

  @override
  void add(List<int> data) {
    if (data.isNotEmpty) {
      _raf.writeFromSync(data);
    }
  }

  @override
  void close() {}
}

class _PreparedDbHandle {
  _PreparedDbHandle({
    required this.db,
    required this.entryStmt,
    required this.lemmaStmt,
    required this.examplesStmt,
    required this.hasDualPhonetics,
  });

  final sqlite.Database db;
  final sqlite.PreparedStatement entryStmt;
  final sqlite.PreparedStatement lemmaStmt;
  final sqlite.PreparedStatement? examplesStmt;
  final bool hasDualPhonetics;

  void close({bool closeDb = true, void Function(String message)? log}) {
    try {
      entryStmt.close();
    } catch (error) {
      log?.call('Failed to close entry statement: $error');
    }
    try {
      lemmaStmt.close();
    } catch (error) {
      log?.call('Failed to close lemma statement: $error');
    }
    try {
      examplesStmt?.close();
    } catch (error) {
      log?.call('Failed to close examples statement: $error');
    }
    if (closeDb) {
      try {
        db.close();
      } catch (error) {
        log?.call('Failed to close database handle: $error');
      }
    }
  }
}

/// 以分块流式解压 gzip 数据到临时文件，避免整包解压导致 50-65MB 内存峰值。
@visibleForTesting
void extractGzippedToTempFile(Uint8List bytes, String tempPath) {
  const chunkSize = 64 * 1024;
  final file = File(tempPath);
  file.parent.createSync(recursive: true);
  final raf = file.openSync(mode: FileMode.writeOnly);
  try {
    final fileSink = _FileChunkSink(raf);
    final decodeSink = gzip.decoder.startChunkedConversion(fileSink);
    for (var offset = 0; offset < bytes.length; offset += chunkSize) {
      final end = min(offset + chunkSize, bytes.length);
      decodeSink.add(Uint8List.sublistView(bytes, offset, end));
    }
    decodeSink.close();
    raf.flushSync();
  } finally {
    raf.closeSync();
  }
}

/// 安全替换目标词典文件（兼容 Windows）：先将旧文件移至备份路径再落位新文件，
/// 替换失败时回滚恢复旧文件，避免先删后改导致词库丢失。
@visibleForTesting
void replaceDatabaseFile({
  required File tempFile,
  required File targetFile,
  required String dbPath,
  void Function(String message)? log,
  void Function(File file, String newPath)? renameFile,
}) {
  final doRename = renameFile ?? (File file, String newPath) {
    file.renameSync(newPath);
  };

  if (!targetFile.existsSync()) {
    doRename(tempFile, dbPath);
    return;
  }

  final backupPath =
      '$dbPath.$pid.${OfflineDictionary._tempNameRandom.nextInt(0x7fffffff)}.bak';
  final backupFile = File(backupPath);
  var movedTargetToBackup = false;
  try {
    doRename(targetFile, backupPath);
    movedTargetToBackup = true;
    doRename(tempFile, dbPath);
  } catch (error) {
    log?.call('Failed to replace database file $dbPath: $error');
    if (movedTargetToBackup &&
        !targetFile.existsSync() &&
        backupFile.existsSync()) {
      try {
        doRename(backupFile, dbPath);
      } catch (restoreError) {
        log?.call(
          'Failed to restore backup database $backupPath -> $dbPath: '
          '$restoreError',
        );
      }
    }
    rethrow;
  } finally {
    if (movedTargetToBackup &&
        targetFile.existsSync() &&
        backupFile.existsSync()) {
      _deleteQuietly(backupFile, log: log);
    }
  }
}

/// 清理过期词典文件：
/// - 删除旧版本的 `offline_dict_*.sqlite`；
/// - 仅清理超过过期阈值的残留 `.tmp` / `.bak`（不误删正在解压中的临时文件）；
/// - 仅清理超过过期阈值的旧版本 `.lock`（不触碰当前活跃版本的 `.lock`）。
@visibleForTesting
void cleanupOldDictionaryFiles(
  String directoryPath,
  String activeFileName, {
  DateTime? now,
  Duration staleTempAge = OfflineDictionary.defaultStaleTempAge,
  Duration staleLockAge = OfflineDictionary.defaultStaleLockAge,
  void Function(String message)? log,
}) {
  final dir = Directory(directoryPath);
  if (!dir.existsSync()) return;
  final currentTime = now ?? DateTime.now();
  final activeLockName = '$activeFileName.lock';

  for (final entity in dir.listSync(followLinks: false)) {
    if (entity is! File) continue;
    final name = p.basename(entity.path);
    if (name == activeFileName || name == activeLockName) continue;
    if (!name.startsWith('offline_dict_')) continue;

    if (name.endsWith('.sqlite')) {
      _deleteQuietly(entity, log: log);
      continue;
    }

    final Duration? maxAge;
    if (name.endsWith('.tmp') || name.endsWith('.bak')) {
      maxAge = staleTempAge;
    } else if (name.endsWith('.lock')) {
      maxAge = staleLockAge;
    } else {
      maxAge = null;
    }
    if (maxAge == null) continue;

    try {
      final age = currentTime.difference(entity.statSync().modified);
      if (age > maxAge) {
        _deleteQuietly(entity, log: log);
      }
    } catch (error) {
      log?.call('Failed to inspect stale dictionary file ${entity.path}: $error');
    }
  }
}

void _deleteQuietly(File file, {void Function(String message)? log}) {
  try {
    if (file.existsSync()) file.deleteSync();
  } catch (error) {
    log?.call('Failed to delete file ${file.path}: $error');
  }
}

void _releaseExtractionLock(
  File? lockFile, {
  void Function(String message)? log,
}) {
  if (lockFile == null) return;
  _deleteQuietly(lockFile, log: log);
}

/// 基于本地只读 SQLite 的完整离线英汉词典（ECDICT + Tatoeba 双语例句）。
///
/// 首次查询或调用 [warmUp] 时按单飞异步解压到用户数据目录并打开只读句柄；
/// 查询走 `WITHOUT ROWID` 主键索引，单条查询亚毫秒级完成且几乎零常驻内存。
/// 常规热启动仅校验必需表结构、字段与 `meta.version`（跳过耗时的全库
/// `PRAGMA quick_check`），仅在首次解压或损坏恢复时执行完整性校验；
/// 加载失败时采用指数退避并在冷却后保留重试机会。
class OfflineDictionary {
  OfflineDictionary({
    Future<Uint8List> Function()? assetLoader,
    this.assetPath = defaultAssetPath,
    this.storageDirectory,
    this.databaseFilePath,
    this.versionTag = defaultVersionTag,
    DateTime Function()? clock,
    void Function(String message)? logger,
    this.initialRetryBackoff = defaultInitialRetryBackoff,
    this.maxRetryBackoff = defaultMaxRetryBackoff,
    // ignore: prefer_initializing_formals
  }) : _assetLoader = assetLoader,
       _clock = clock ?? DateTime.now,
       _logger = logger ?? _defaultLogger;

  /// 直接使用已打开的 SQLite 数据库（主要用于单元测试）。
  OfflineDictionary.fromDatabase(
    sqlite.Database database, {
    void Function(String message)? logger,
  }) : _assetLoader = null,
       assetPath = defaultAssetPath,
       storageDirectory = null,
       databaseFilePath = null,
       versionTag = defaultVersionTag,
       _clock = DateTime.now,
       _logger = logger ?? _defaultLogger,
       initialRetryBackoff = defaultInitialRetryBackoff,
       maxRetryBackoff = defaultMaxRetryBackoff,
       _loaded = true {
    _bindHandle(_prepareHandle(database), ownsDb: false);
  }

  static const String defaultAssetPath =
      'assets/dictionary/offline_dict.sqlite.gz';
  static const String defaultVersionTag = 'v7';
  static const int maxLemmaHops = 5;
  static const Duration defaultInitialRetryBackoff = Duration(seconds: 5);
  static const Duration defaultMaxRetryBackoff = Duration(minutes: 5);
  static const Duration defaultStaleLockAge = Duration(seconds: 60);
  static const Duration defaultStaleTempAge = Duration(minutes: 5);
  static const Set<String> _requiredTables = {
    'entries',
    'lemmas',
    'examples',
    'meta',
  };
  static const Duration _lockTimeout = Duration(seconds: 15);
  static const int _sqliteCorruptCode = 11;
  static const int _sqliteNotADbCode = 26;
  static final Random _tempNameRandom = Random();

  static void _defaultLogger(String message) {
    debugPrint('[OfflineDictionary] $message');
  }

  final Future<Uint8List> Function()? _assetLoader;
  final String assetPath;
  final String? storageDirectory;
  final String? databaseFilePath;
  final String versionTag;
  final DateTime Function() _clock;
  final void Function(String message) _logger;
  final Duration initialRetryBackoff;
  final Duration maxRetryBackoff;

  sqlite.Database? _db;
  sqlite.PreparedStatement? _entryStmt;
  sqlite.PreparedStatement? _lemmaStmt;
  sqlite.PreparedStatement? _examplesStmt;
  bool _hasDualPhonetics = false;
  bool _ownsDb = true;
  bool _loaded = false;
  bool _disposed = false;
  bool _needsIntegrityCheck = false;
  int _consecutiveFailures = 0;
  DateTime? _nextRetryAt;
  int _integrityCheckCount = 0;
  Future<void>? _loadFuture;

  bool get isLoaded => _loaded;

  @visibleForTesting
  int get debugIntegrityCheckCount => _integrityCheckCount;

  @visibleForTesting
  int get debugConsecutiveFailures => _consecutiveFailures;

  @visibleForTesting
  DateTime? get debugNextRetryAt => _nextRetryAt;

  void _log(String message) => _logger(message);

  bool _isInBackoff() {
    final nextRetryAt = _nextRetryAt;
    if (nextRetryAt == null) return false;
    return _clock().isBefore(nextRetryAt);
  }

  void _recordLoadFailure() {
    _consecutiveFailures++;
    if (initialRetryBackoff <= Duration.zero ||
        maxRetryBackoff <= Duration.zero) {
      _nextRetryAt = null;
      return;
    }
    var delay = initialRetryBackoff;
    for (var i = 1; i < _consecutiveFailures && delay < maxRetryBackoff; i++) {
      final doubled = delay * 2;
      delay = doubled > maxRetryBackoff ? maxRetryBackoff : doubled;
    }
    if (delay > maxRetryBackoff) {
      delay = maxRetryBackoff;
    }
    _nextRetryAt = _clock().add(delay);
    _log(
      'Dictionary load failed (attempt $_consecutiveFailures); '
      'backing off for ${delay.inMilliseconds}ms',
    );
  }

  void warmUp() {
    if (_loaded || _loadFuture != null || _disposed || _isInBackoff()) return;
    unawaited(_ensureLoaded());
  }

  Future<void> _ensureLoaded() {
    if (_loaded || _disposed) return Future.value();
    final pending = _loadFuture;
    if (pending != null) return pending;
    if (_isInBackoff()) return Future.value();

    final future = _load().whenComplete(() {
      // 仅在未释放且成功打开数据库时标记已加载；失败时进入退避冷却并保留重试机会。
      final succeeded = !_disposed && _db != null;
      _loaded = succeeded;
      if (succeeded) {
        _consecutiveFailures = 0;
        _nextRetryAt = null;
      } else if (!_disposed) {
        _recordLoadFailure();
      }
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

  _PreparedDbHandle _prepareHandle(sqlite.Database db) {
    sqlite.PreparedStatement? entryStmt;
    sqlite.PreparedStatement? lemmaStmt;
    sqlite.PreparedStatement? examplesStmt;
    var hasDualPhonetics = false;
    try {
      final columns = <String>{
        for (final row in db.select('PRAGMA table_info(entries)'))
          if (row['name'] is String) row['name'] as String,
      };
      hasDualPhonetics =
          columns.contains('phonetic_uk') && columns.contains('phonetic_us');

      entryStmt = db.prepare(
        hasDualPhonetics
            ? 'SELECT key, word, phonetic, phonetic_uk, phonetic_us, translation, '
                  'en_definition, tags, collins, oxford, exchange, example, example_zh '
                  'FROM entries WHERE key = ? LIMIT 1'
            : 'SELECT key, word, phonetic, translation, en_definition, tags, '
                  'collins, oxford, exchange, example, example_zh '
                  'FROM entries WHERE key = ? LIMIT 1',
      );
      lemmaStmt = db.prepare(
        'SELECT lemma FROM lemmas WHERE inflected = ? LIMIT 1',
      );
      final hasExamplesTable = db
          .select(
            "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'examples' LIMIT 1",
          )
          .isNotEmpty;
      if (hasExamplesTable) {
        examplesStmt = db.prepare(
          'SELECT pos, sense, en, zh, source FROM examples '
          'WHERE entry_key = ? ORDER BY sort_order ASC, id ASC LIMIT 8',
        );
      }
      return _PreparedDbHandle(
        db: db,
        entryStmt: entryStmt,
        lemmaStmt: lemmaStmt,
        examplesStmt: examplesStmt,
        hasDualPhonetics: hasDualPhonetics,
      );
    } catch (error) {
      _log('Failed to prepare SQLite statements: $error');
      try {
        entryStmt?.close();
      } catch (closeError) {
        _log('Failed to close partial entry statement: $closeError');
      }
      try {
        lemmaStmt?.close();
      } catch (closeError) {
        _log('Failed to close partial lemma statement: $closeError');
      }
      try {
        examplesStmt?.close();
      } catch (closeError) {
        _log('Failed to close partial examples statement: $closeError');
      }
      rethrow;
    }
  }

  void _bindHandle(_PreparedDbHandle handle, {required bool ownsDb}) {
    _closeDbResources();
    _db = handle.db;
    _entryStmt = handle.entryStmt;
    _lemmaStmt = handle.lemmaStmt;
    _examplesStmt = handle.examplesStmt;
    _hasDualPhonetics = handle.hasDualPhonetics;
    _ownsDb = ownsDb;
    _loaded = true;
  }

  /// 打开并校验只读词库：必需表与 `meta.version`，按需执行 `PRAGMA quick_check`。
  sqlite.Database? _tryOpenAndValidate(
    String dbPath, {
    required bool runIntegrityCheck,
  }) {
    sqlite.Database? db;
    try {
      db = sqlite.sqlite3.open(dbPath, mode: sqlite.OpenMode.readOnly);
      final tables = <String>{
        for (final row in db.select(
          "SELECT name FROM sqlite_master WHERE type = 'table'",
        ))
          if (row['name'] is String) row['name'] as String,
      };
      if (!_requiredTables.every(tables.contains)) {
        _log('Dictionary DB $dbPath missing required tables: $tables');
        db.close();
        return null;
      }
      if (runIntegrityCheck) {
        _integrityCheckCount++;
        final quickCheck = db.select('PRAGMA quick_check(1)');
        if (quickCheck.isEmpty ||
            quickCheck.first.values.first.toString() != 'ok') {
          _log('Dictionary DB $dbPath failed PRAGMA quick_check');
          db.close();
          return null;
        }
      }
      final versionRows = db.select(
        "SELECT value FROM meta WHERE key = 'version' LIMIT 1",
      );
      final storedVersion = versionRows.isEmpty
          ? null
          : _nullIfBlank(versionRows.first['value']);
      if (storedVersion != versionTag) {
        _log(
          'Dictionary DB $dbPath version mismatch: '
          'found=$storedVersion, expected=$versionTag',
        );
        db.close();
        return null;
      }
      return db;
    } catch (error) {
      _log('Failed to open/validate dictionary DB $dbPath: $error');
      try {
        db?.close();
      } catch (closeError) {
        _log('Failed to close invalid dictionary DB $dbPath: $closeError');
      }
      return null;
    }
  }

  /// 打开、校验并准备查询语句，返回独立句柄而不修改实例状态；
  /// 任一步失败或已释放时都会先关闭全部预编译语句再关闭数据库句柄。
  _PreparedDbHandle? _openValidated(
    String dbPath, {
    required bool runIntegrityCheck,
  }) {
    if (_disposed) return null;
    final db = _tryOpenAndValidate(
      dbPath,
      runIntegrityCheck: runIntegrityCheck,
    );
    if (db == null) return null;
    if (_disposed) {
      try {
        db.close();
      } catch (error) {
        _log('Failed to close database after dispose: $error');
      }
      return null;
    }
    try {
      final handle = _prepareHandle(db);
      if (_disposed) {
        handle.close(log: _log);
        return null;
      }
      return handle;
    } catch (_) {
      try {
        db.close();
      } catch (closeError) {
        _log('Failed to close database after statement error: $closeError');
      }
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
    if (bytes.isEmpty) {
      _log('Dictionary asset $assetPath is empty');
      return false;
    }
    if (_disposed) return false;

    final targetFile = File(dbPath);
    final dirPath = targetFile.parent.path;
    // 唯一临时文件名（含进程号与随机数），避免多实例或残留文件互相覆盖。
    final tempPath =
        '$dbPath.$pid.${_tempNameRandom.nextInt(0x7fffffff)}.tmp';
    final tempFile = File(tempPath);

    try {
      if (bytes.length >= 64 * 1024) {
        await Isolate.run(() => extractGzippedToTempFile(bytes, tempPath));
      } else {
        extractGzippedToTempFile(bytes, tempPath);
      }

      if (_disposed) {
        _deleteQuietly(tempFile, log: _log);
        return false;
      }

      replaceDatabaseFile(
        tempFile: tempFile,
        targetFile: targetFile,
        dbPath: dbPath,
        log: _log,
      );
      cleanupOldDictionaryFiles(dirPath, p.basename(dbPath), log: _log);
      return true;
    } catch (error) {
      _log('Failed to extract dictionary asset to $dbPath: $error');
      _deleteQuietly(tempFile, log: _log);
      rethrow;
    }
  }

  /// 获取解压单实例锁（`<dbPath>.lock` 独占创建）；超时或不可用时返回 null。
  Future<File?> _acquireExtractionLock(String dbPath) async {
    final lockFile = File('$dbPath.lock');
    try {
      lockFile.parent.createSync(recursive: true);
    } catch (error) {
      _log('Failed to create dictionary directory for lock $dbPath: $error');
      return null;
    }
    final deadline = DateTime.now().add(_lockTimeout);
    while (true) {
      if (_disposed) return null;
      try {
        lockFile.createSync(exclusive: true);
        try {
          lockFile.writeAsStringSync(
            '$pid ${DateTime.now().millisecondsSinceEpoch}',
            flush: true,
          );
        } catch (error) {
          _log('Failed to write lock metadata to ${lockFile.path}: $error');
        }
        return lockFile;
      } on FileSystemException {
        if (!lockFile.existsSync()) return null;
        try {
          final age = DateTime.now().difference(lockFile.statSync().modified);
          if (age > defaultStaleLockAge) {
            _deleteQuietly(lockFile, log: _log);
            if (!lockFile.existsSync()) continue;
          }
        } catch (error) {
          _log('Failed to stat extraction lock ${lockFile.path}: $error');
          continue;
        }
        if (DateTime.now().isAfter(deadline)) {
          _log('Timed out waiting for extraction lock ${lockFile.path}');
          return null;
        }
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
  }

  Future<_PreparedDbHandle?> _extractAndOpen(String dbPath) async {
    if (_disposed) return null;
    final lockFile = await _acquireExtractionLock(dbPath);
    if (_disposed) {
      _releaseExtractionLock(lockFile, log: _log);
      return null;
    }
    if (lockFile == null) {
      // 未拿到锁（另一个实例正在解压或目录不可写）：尝试直接打开已就绪的库。
      return _openValidated(dbPath, runIntegrityCheck: true);
    }
    try {
      // 双重检查：等待锁期间其他实例可能已完成解压。
      final existing = File(dbPath);
      if (existing.existsSync() && existing.lengthSync() > 0) {
        final opened = _openValidated(dbPath, runIntegrityCheck: true);
        if (opened != null) return opened;
        _deleteQuietly(existing, log: _log);
      }
      final extracted = await _extractAssetTo(dbPath);
      if (!extracted || _disposed) return null;
      final opened = _openValidated(dbPath, runIntegrityCheck: true);
      if (opened == null && !_disposed) {
        _deleteQuietly(File(dbPath), log: _log);
      }
      return opened;
    } finally {
      _releaseExtractionLock(lockFile, log: _log);
    }
  }

  Future<void> _load() async {
    _PreparedDbHandle? opened;
    try {
      if (_disposed) return;
      final dbPath = _resolveDbPath();
      final dbFile = File(dbPath);

      if (dbFile.existsSync() && dbFile.lengthSync() > 0) {
        opened = _openValidated(
          dbPath,
          runIntegrityCheck: _needsIntegrityCheck,
        );
      }
      if (opened == null && dbFile.existsSync() && !_disposed) {
        _deleteQuietly(dbFile, log: _log);
      }

      opened ??= await _extractAndOpen(dbPath);
      if (opened == null) return;
      if (_disposed) {
        opened.close(log: _log);
        return;
      }

      _needsIntegrityCheck = false;
      _bindHandle(opened, ownsDb: true);
      opened = null;
    } catch (error, stackTrace) {
      _log('Failed to load offline dictionary: $error\n$stackTrace');
      opened?.close(log: _log);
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

  void _handleQueryError(String context, Object error) {
    _log('$context: $error');
    if (_ownsDb &&
        error is sqlite.SqliteException &&
        (error.resultCode == _sqliteCorruptCode ||
            error.resultCode == _sqliteNotADbCode)) {
      _needsIntegrityCheck = true;
      _closeDbResources();
    }
  }

  OfflineDictionaryEntry? _resolveKey(String key) {
    final lemmaStmt = _lemmaStmt;
    final entryStmt = _entryStmt;
    if (lemmaStmt == null || entryStmt == null) return null;

    final normalized = key.trim().toLowerCase();
    if (normalized.isEmpty) return null;

    try {
      final chain = <String>[normalized];
      final visited = <String>{normalized};
      var current = normalized;
      for (var hop = 0; hop < maxLemmaHops; hop++) {
        final lemmaRows = lemmaStmt.select([current]);
        if (lemmaRows.isEmpty) break;
        final redirected = _nullIfBlank(
          lemmaRows.first['lemma'],
        )?.toLowerCase();
        if (redirected == null || !visited.add(redirected)) {
          break;
        }
        chain.add(redirected);
        current = redirected;
      }

      for (var i = chain.length - 1; i >= 0; i--) {
        final targetRows = entryStmt.select([chain[i]]);
        if (targetRows.isNotEmpty) {
          return _rowToEntry(targetRows.first);
        }
      }
      return null;
    } catch (error) {
      _handleQueryError('Failed to resolve dictionary key "$normalized"', error);
      return null;
    }
  }

  OfflineDictionaryEntry? _rowToEntry(sqlite.Row row) {
    final word = _nullIfBlank(row['word']);
    final rawDef = _nullIfBlank(row['translation'])?.replaceAll(r'\n', '\n');
    if (word == null || rawDef == null) return null;

    final rawPhone = _nullIfBlank(row['phonetic']);
    final rawPhoneUk = _hasDualPhonetics
        ? _nullIfBlank(row['phonetic_uk'])
        : null;
    final rawPhoneUs = _hasDualPhonetics
        ? _nullIfBlank(row['phonetic_us'])
        : null;
    final formattedUk = rawPhoneUk == null ? null : formatIpa(rawPhoneUk);
    final formattedUs = rawPhoneUs == null ? null : formatIpa(rawPhoneUs);
    final formattedPrimary =
        formattedUk ??
        formattedUs ??
        (rawPhone == null ? null : formatIpa(rawPhone));

    final rawEnDef = _nullIfBlank(row['en_definition'])?.replaceAll(
      r'\n',
      '\n',
    );
    final rawExample = _nullIfBlank(row['example']);
    final rawExampleZh = _nullIfBlank(row['example_zh']);
    final entryKey = _nullIfBlank(row['key']) ?? word.toLowerCase();
    final examples = _loadExamples(entryKey, rawExample, rawExampleZh);

    final collinsValue = row['collins'];
    final oxfordValue = row['oxford'];
    final collinsStars = collinsValue is int
        ? collinsValue.clamp(0, 5)
        : 0;
    final isOxford3000 = oxfordValue is int ? oxfordValue == 1 : false;

    return OfflineDictionaryEntry(
      lemma: word,
      definition: rawDef,
      pronunciation: formattedPrimary,
      pronunciationUk: formattedUk,
      pronunciationUs: formattedUs,
      englishDefinition: rawEnDef,
      example: examples.isNotEmpty ? examples.first.en : rawExample,
      exampleTranslation: examples.isNotEmpty
          ? (examples.first.zh ?? rawExampleZh)
          : rawExampleZh,
      examples: examples,
      examTags: parseEcdictTags(_nullIfBlank(row['tags'])),
      collinsStars: collinsStars,
      isOxford3000: isOxford3000,
      wordForms: parseEcdictWordForms(_nullIfBlank(row['exchange'])),
    );
  }

  List<DictionaryExample> _loadExamples(
    String entryKey,
    String? fallbackEn,
    String? fallbackZh,
  ) {
    final stmt = _examplesStmt;
    if (stmt != null) {
      try {
        final rows = stmt.select([entryKey]);
        if (rows.isNotEmpty) {
          final result = <DictionaryExample>[];
          for (final exRow in rows) {
            final en = _nullIfBlank(exRow['en']);
            if (en == null) continue;
            result.add(
              DictionaryExample(
                en: en,
                zh: _nullIfBlank(exRow['zh']),
                pos: _nullIfBlank(exRow['pos']),
                sense: _nullIfBlank(exRow['sense']),
                source: _nullIfBlank(exRow['source']) ?? 'tatoeba',
              ),
            );
          }
          if (result.isNotEmpty) return List<DictionaryExample>.unmodifiable(result);
        }
      } catch (error) {
        _handleQueryError('Failed to load examples for "$entryKey"', error);
      }
    }
    if (fallbackEn != null) {
      return List<DictionaryExample>.unmodifiable([
        DictionaryExample(en: fallbackEn, zh: fallbackZh),
      ]);
    }
    return const [];
  }

  void _closeDbResources() {
    try {
      _entryStmt?.close();
    } catch (error) {
      _log('Failed to close entry statement: $error');
    }
    _entryStmt = null;
    try {
      _lemmaStmt?.close();
    } catch (error) {
      _log('Failed to close lemma statement: $error');
    }
    _lemmaStmt = null;
    try {
      _examplesStmt?.close();
    } catch (error) {
      _log('Failed to close examples statement: $error');
    }
    _examplesStmt = null;
    _hasDualPhonetics = false;
    if (_ownsDb) {
      try {
        _db?.close();
      } catch (error) {
        _log('Failed to close database handle: $error');
      }
    }
    _db = null;
    _loaded = false;
  }

  void dispose() {
    _disposed = true;
    _closeDbResources();
  }
}
