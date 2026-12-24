import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show ValueListenable, ValueNotifier, debugPrint, visibleForTesting;
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

class MobileDictionaryExample {
  const MobileDictionaryExample({
    required this.en,
    this.zh,
    this.pos,
    this.sense,
  });

  final String en;
  final String? zh;
  final String? pos;
  final String? sense;

  String get senseLabel {
    final pStr = pos?.trim() ?? '';
    final sStr = sense?.trim() ?? '';
    if (pStr.isNotEmpty && sStr.isNotEmpty) return '$pStr $sStr';
    return pStr.isNotEmpty ? pStr : sStr;
  }
}

class MobileDictionarySuggestion {
  const MobileDictionarySuggestion({
    required this.word,
    required this.translation,
  });

  final String word;
  final String translation;
}

class MobileDictionaryEntry {
  const MobileDictionaryEntry({
    required this.lemma,
    required this.definition,
    this.pronunciation,
    this.pronunciationUk,
    this.pronunciationUs,
    this.englishDefinition,
    this.examTags = const [],
    this.collinsStars = 0,
    this.isOxford3000 = false,
    this.wordForms = const [],
    this.examples = const [],
  });

  final String lemma;
  final String definition;
  final String? pronunciation;
  final String? pronunciationUk;
  final String? pronunciationUs;
  final String? englishDefinition;
  final List<String> examTags;
  final int collinsStars;
  final bool isOxford3000;
  final List<String> wordForms;
  final List<MobileDictionaryExample> examples;

  String get displayPhonetic {
    final uk = pronunciationUk?.trim() ?? '';
    final us = pronunciationUs?.trim() ?? '';
    if (uk.isNotEmpty && us.isNotEmpty && uk != us) {
      return '英 $uk  美 $us';
    }
    if (us.isNotEmpty) return us;
    if (uk.isNotEmpty) return uk;
    return pronunciation?.trim() ?? '';
  }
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

List<String> _parseTags(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  final tokens = raw.trim().toLowerCase().split(RegExp(r'\s+')).toSet();
  return [
    for (final (code, label) in _ecdictTagOrder)
      if (tokens.contains(code)) label,
  ];
}

List<String> _parseWordForms(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  final byCode = <String, String>{};
  for (final part in raw.trim().split('/')) {
    if (part.length < 3 || part[1] != ':') continue;
    final code = part[0];
    if (code == '0' || code == '1') continue;
    final val = part.substring(2).trim();
    if (val.isNotEmpty) byCode.putIfAbsent(code, () => val);
  }
  final out = <String>[];
  void add(String label, String? form) {
    if (form != null && form.isNotEmpty) out.add('$label $form');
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
    out.add('过去式/分词 $past');
  } else {
    add('过去式', past);
    add('过去分词', pastParticiple);
  }
  add('现在分词', byCode['i']);
  add('比较级', byCode['r']);
  add('最高级', byCode['t']);
  return out;
}

String? _formatIpa(Object? raw) {
  if (raw is! String) return null;
  final s = raw.trim();
  if (s.isEmpty) return null;
  if ((s.startsWith('/') && s.endsWith('/')) ||
      (s.startsWith('[') && s.endsWith(']'))) {
    return s;
  }
  return '/$s/';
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

bool _isGzipBytes(Uint8List bytes) {
  return bytes.length >= 2 && bytes[0] == 0x1F && bytes[1] == 0x8B;
}

/// 将压缩或原始 SQLite 词典字节流式落盘到临时文件，避免 20MB+ 整包解压内存峰值。
@visibleForTesting
void writeDictionaryPayloadToTempFile(Uint8List payload, String tempPath) {
  const chunkSize = 64 * 1024;
  final file = File(tempPath);
  file.parent.createSync(recursive: true);
  final raf = file.openSync(mode: FileMode.writeOnly);
  try {
    if (_isGzipBytes(payload)) {
      final fileSink = _FileChunkSink(raf);
      final decodeSink = gzip.decoder.startChunkedConversion(fileSink);
      for (var offset = 0; offset < payload.length; offset += chunkSize) {
        final end = math.min(offset + chunkSize, payload.length);
        decodeSink.add(Uint8List.sublistView(payload, offset, end));
      }
      decodeSink.close();
    } else {
      for (var offset = 0; offset < payload.length; offset += chunkSize) {
        final end = math.min(offset + chunkSize, payload.length);
        raf.writeFromSync(Uint8List.sublistView(payload, offset, end));
      }
    }
    raf.flushSync();
  } finally {
    raf.closeSync();
  }
}

/// 生成英文词形还原候选（与电脑端保持一致的查词容错能力）。
List<String> buildMobileWordCandidates(String raw) {
  var token = raw
      .trim()
      .replaceAll('’', "'")
      .replaceAll('‘', "'")
      .toLowerCase();
  token = token.replaceAll(RegExp(r"^[^a-z]+|[^a-z'-]+$"), '');
  if (token.isEmpty) return const [];

  final seen = <String>{};
  final candidates = <String>[];
  void add(String value) {
    final cleaned = value.trim().toLowerCase();
    if (cleaned.isNotEmpty && seen.add(cleaned)) {
      candidates.add(cleaned);
    }
  }

  add(token);

  if (token.endsWith("'s") && token.length > 2) {
    add(token.substring(0, token.length - 2));
  } else if (token.endsWith("s'") && token.length > 2) {
    add(token.substring(0, token.length - 1));
  }

  final base = candidates.last;
  if (base.endsWith('ies') && base.length > 4) {
    add('${base.substring(0, base.length - 3)}y');
  }
  if (base.endsWith('ves') && base.length > 4) {
    add('${base.substring(0, base.length - 3)}f');
    add('${base.substring(0, base.length - 3)}fe');
  }
  if (base.endsWith('es') && base.length > 3) {
    add(base.substring(0, base.length - 2));
  }
  if (base.endsWith('s') && base.length > 2 && !base.endsWith('ss')) {
    add(base.substring(0, base.length - 1));
  }
  if (base.endsWith('ied') && base.length > 4) {
    add('${base.substring(0, base.length - 3)}y');
  }
  if (base.endsWith('ed') && base.length > 3) {
    final stem = base.substring(0, base.length - 2);
    add(stem);
    add('${stem}e');
    if (stem.length >= 2 && stem[stem.length - 1] == stem[stem.length - 2]) {
      add(stem.substring(0, stem.length - 1));
    }
  }
  if (base.endsWith('ing') && base.length > 4) {
    final stem = base.substring(0, base.length - 3);
    add(stem);
    add('${stem}e');
    if (stem.length >= 2 && stem[stem.length - 1] == stem[stem.length - 2]) {
      add(stem.substring(0, stem.length - 1));
    }
  }
  if (base.endsWith('ier') && base.length > 4) {
    add('${base.substring(0, base.length - 3)}y');
  }
  if (base.endsWith('er') && base.length > 4) {
    final stem = base.substring(0, base.length - 2);
    add(stem);
    add('${stem}e');
  }
  if (base.endsWith('iest') && base.length > 5) {
    add('${base.substring(0, base.length - 4)}y');
  }
  if (base.endsWith('est') && base.length > 5) {
    final stem = base.substring(0, base.length - 3);
    add(stem);
    add('${stem}e');
  }
  if (base.endsWith('ly') && base.length > 4) {
    add(base.substring(0, base.length - 2));
    if (base.endsWith('ily') && base.length > 5) {
      add('${base.substring(0, base.length - 3)}y');
    }
  }
  return candidates;
}

enum DictionaryInitState {
  idle,
  extracting,
  ready,
  failed,
}

class MobileOfflineDictionary {
  MobileOfflineDictionary({
    this.explicitDbPath,
    this.assetPath = defaultAssetPath,
    this.versionTag = defaultVersionTag,
    Future<Uint8List> Function()? assetLoader,
    this.storageDirOverride,
  }) : _assetLoader = assetLoader;

  /// 使用非 `.gz` 扩展名避免 Android AAPT2 在打包 APK 时自动解压并剥离 `.gz` 后缀。
  static const String defaultAssetPath =
      'assets/dictionary/offline_dict.sqlite.bin';
  static const String defaultVersionTag = 'v7';
  static const int _maxLemmaHops = 5;

  final String? explicitDbPath;
  final String assetPath;
  final String versionTag;
  final Future<Uint8List> Function()? _assetLoader;
  final String? storageDirOverride;

  Database? _db;
  bool _hasDualPhonetics = false;
  bool _hasExamplesTable = false;
  bool _hasLemmasTable = false;
  bool _hasCollinsOxford = false;
  final ValueNotifier<DictionaryInitState> _status =
      ValueNotifier<DictionaryInitState>(DictionaryInitState.idle);
  String? _lastError;
  Future<void>? _initFuture;

  bool get isReady => _db != null;
  String? get lastError => _lastError;
  DictionaryInitState get status => _status.value;
  ValueListenable<DictionaryInitState> get statusListenable => _status;

  Future<void> ensureReady() {
    if (_db != null) return Future.value();
    return _initFuture ??= _open().whenComplete(() => _initFuture = null);
  }

  Future<Uint8List> _loadAssetBytes() async {
    final custom = _assetLoader;
    if (custom != null) {
      return custom();
    }
    final candidates = <String>[
      assetPath,
      if (assetPath != defaultAssetPath) defaultAssetPath,
      'assets/dictionary/offline_dict.sqlite',
      'assets/dictionary/offline_dict.sqlite.gz',
    ];
    Object? lastErr;
    for (final path in candidates) {
      try {
        final data = await rootBundle.load(path);
        final bytes = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        if (bytes.isNotEmpty) return bytes;
      } catch (e) {
        lastErr = e;
      }
    }
    throw StateError('无法加载内置离线词典资源 ($assetPath): $lastErr');
  }

  Future<void> _extractTo(String dbPath) async {
    final bytes = await _loadAssetBytes();
    final target = File(dbPath);
    final tempPath =
        '$dbPath.${DateTime.now().microsecondsSinceEpoch}.tmp';
    final tempFile = File(tempPath);
    try {
      if (bytes.length >= 64 * 1024) {
        await Isolate.run(
          () => writeDictionaryPayloadToTempFile(bytes, tempPath),
        );
      } else {
        writeDictionaryPayloadToTempFile(bytes, tempPath);
      }
      if (await target.exists()) {
        await target.delete();
      }
      await tempFile.rename(dbPath);
    } catch (_) {
      try {
        if (await tempFile.exists()) await tempFile.delete();
      } catch (_) {}
      rethrow;
    }
    _cleanupStaleFiles(target.parent, p.basename(dbPath));
  }

  void _cleanupStaleFiles(Directory dir, String activeName) {
    try {
      if (!dir.existsSync()) return;
      for (final entity in dir.listSync(followLinks: false)) {
        if (entity is! File) continue;
        final name = p.basename(entity.path);
        if (name == activeName) continue;
        if (name.startsWith('offline_dict') &&
            (name.endsWith('.sqlite') || name.endsWith('.tmp'))) {
          try {
            entity.deleteSync();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  Future<Database> _openAndInspect(String dbPath) async {
    final db = await openDatabase(dbPath, readOnly: true);
    try {
      final cols = await db.rawQuery('PRAGMA table_info(entries)');
      final colNames = {for (final r in cols) r['name'] as String? ?? ''};
      if (!colNames.contains('key') || !colNames.contains('translation')) {
        throw StateError('词典表结构不完整: $colNames');
      }
      final probe = await db.rawQuery('SELECT 1 FROM entries LIMIT 1');
      if (probe.isEmpty) {
        throw StateError('词典数据为空');
      }
      final tableRows = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table'",
      );
      final tableNames = {
        for (final r in tableRows) r['name'] as String? ?? '',
      };
      _hasDualPhonetics =
          colNames.contains('phonetic_uk') && colNames.contains('phonetic_us');
      _hasCollinsOxford =
          colNames.contains('collins') && colNames.contains('oxford');
      _hasExamplesTable = tableNames.contains('examples');
      _hasLemmasTable = tableNames.contains('lemmas');
      return db;
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  Future<void> _open() async {
    _lastError = null;
    try {
      if (explicitDbPath != null && explicitDbPath!.trim().isNotEmpty) {
        _db = await _openAndInspect(explicitDbPath!.trim());
        _status.value = DictionaryInitState.ready;
        return;
      }

      final baseDir = storageDirOverride ??
          (await getApplicationSupportDirectory()).path;
      final dbPath = p.join(
        baseDir,
        'dictionary',
        'offline_dict_$versionTag.sqlite',
      );
      final target = File(dbPath);
      var needsExtract =
          !await target.exists() || await target.length() < 1024 * 1024;
      if (!needsExtract) {
        try {
          _db = await _openAndInspect(dbPath);
          _status.value = DictionaryInitState.ready;
          return;
        } catch (e) {
          debugPrint('[MobileOfflineDictionary] Existing DB invalid, re-extracting: $e');
          needsExtract = true;
        }
      }

      if (needsExtract) {
        _status.value = DictionaryInitState.extracting;
        await _extractTo(dbPath);
      }
      _db = await _openAndInspect(dbPath);
      _status.value = DictionaryInitState.ready;
    } catch (e) {
      _lastError = '$e';
      _status.value = DictionaryInitState.failed;
      debugPrint('[MobileOfflineDictionary] Failed to open dictionary: $e');
      rethrow;
    }
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
    _status.value = DictionaryInitState.idle;
  }

  Future<List<MobileDictionarySuggestion>> suggestPrefix(
    String prefix, {
    int limit = 12,
  }) async {
    final cleaned = prefix
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r"^[^a-z]+|[^a-z'-]+$"), '');
    if (cleaned.isEmpty) return const [];
    await ensureReady();
    final db = _db;
    if (db == null) return const [];

    final upperBound = cleaned.substring(0, cleaned.length - 1) +
        String.fromCharCode(cleaned.codeUnitAt(cleaned.length - 1) + 1);
    final rows = await db.rawQuery(
      'SELECT word, key, translation, en_definition FROM entries '
      'WHERE key >= ? AND key < ? ORDER BY key ASC LIMIT ?',
      [cleaned, upperBound, limit.clamp(1, 30)],
    );
    return [
      for (final r in rows)
        MobileDictionarySuggestion(
          word: ((r['word'] as String?) ?? (r['key'] as String?) ?? '').trim(),
          translation: (((r['translation'] as String?) ?? '').trim().isNotEmpty
                  ? (r['translation'] as String)
                  : ((r['en_definition'] as String?) ?? ''))
              .replaceAll(r'\n', ' ')
              .replaceAll('\n', ' ')
              .trim(),
        ),
    ];
  }

  Future<MobileDictionaryEntry?> lookup(String rawWord) async {
    final candidates = buildMobileWordCandidates(rawWord);
    if (candidates.isEmpty) return null;
    await ensureReady();
    final db = _db;
    if (db == null) return null;

    final primary = candidates.first;

    // 1. Direct exact lookup
    final direct = await _queryEntry(db, primary);
    if (direct != null) return direct;

    // 2. Multi-hop lemma table lookup
    if (_hasLemmasTable) {
      final lemma = await _resolveLemmaChain(db, primary);
      if (lemma != null && lemma != primary) {
        final byLemma = await _queryEntry(db, lemma);
        if (byLemma != null) return byLemma;
      }
    }

    // 3. Heuristic English inflection fallback (skip primary already checked)
    for (final candidate in candidates.skip(1)) {
      final hit = await _queryEntry(db, candidate);
      if (hit != null) return hit;
      if (_hasLemmasTable) {
        final lemma = await _resolveLemmaChain(db, candidate);
        if (lemma != null && lemma != candidate) {
          final byLemma = await _queryEntry(db, lemma);
          if (byLemma != null) return byLemma;
        }
      }
    }

    return null;
  }

  Future<String?> _resolveLemmaChain(Database db, String inflected) async {
    var current = inflected;
    final visited = <String>{current};
    for (var hop = 0; hop < _maxLemmaHops; hop++) {
      try {
        final rows = await db.rawQuery(
          'SELECT lemma FROM lemmas WHERE inflected = ? LIMIT 1',
          [current],
        );
        if (rows.isEmpty) break;
        final next = (rows.first['lemma'] as String?)?.trim().toLowerCase();
        if (next == null || next.isEmpty || !visited.add(next)) break;
        current = next;
      } catch (_) {
        break;
      }
    }
    return current == inflected ? null : current;
  }

  Future<MobileDictionaryEntry?> _queryEntry(Database db, String key) async {
    final cols = <String>[
      'key',
      'word',
      'phonetic',
      if (_hasDualPhonetics) ...['phonetic_uk', 'phonetic_us'],
      'translation',
      'en_definition',
      'tags',
      if (_hasCollinsOxford) ...['collins', 'oxford'],
      'exchange',
      'example',
      'example_zh',
    ].join(', ');
    final rows = await db.rawQuery(
      'SELECT $cols FROM entries WHERE key = ? LIMIT 1',
      [key],
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    final lemma =
        ((row['word'] as String?) ?? (row['key'] as String?) ?? key).trim();
    final translation = ((row['translation'] as String?) ?? '').trim();
    final enDef = ((row['en_definition'] as String?) ?? '').trim();
    final definition = translation.isNotEmpty ? translation : enDef;

    final examples = <MobileDictionaryExample>[];
    if (_hasExamplesTable) {
      try {
        final exRows = await db.rawQuery(
          'SELECT pos, sense, en, zh FROM examples '
          'WHERE entry_key = ? ORDER BY sort_order ASC, id ASC LIMIT 6',
          [key],
        );
        for (final ex in exRows) {
          final en = ((ex['en'] as String?) ?? '').trim();
          if (en.isEmpty) continue;
          examples.add(
            MobileDictionaryExample(
              en: en,
              zh: (ex['zh'] as String?)?.trim(),
              pos: (ex['pos'] as String?)?.trim(),
              sense: (ex['sense'] as String?)?.trim(),
            ),
          );
        }
      } catch (_) {}
    }
    if (examples.isEmpty) {
      final exEn = ((row['example'] as String?) ?? '').trim();
      if (exEn.isNotEmpty) {
        examples.add(
          MobileDictionaryExample(
            en: exEn,
            zh: (row['example_zh'] as String?)?.trim(),
          ),
        );
      }
    }

    return MobileDictionaryEntry(
      lemma: lemma,
      definition: definition,
      pronunciation: _formatIpa(row['phonetic']),
      pronunciationUk: _hasDualPhonetics ? _formatIpa(row['phonetic_uk']) : null,
      pronunciationUs: _hasDualPhonetics ? _formatIpa(row['phonetic_us']) : null,
      englishDefinition: enDef.isEmpty ? null : enDef,
      examTags: _parseTags(row['tags'] as String?),
      collinsStars: _hasCollinsOxford
          ? ((row['collins'] as num?)?.toInt() ?? 0)
          : 0,
      isOxford3000: _hasCollinsOxford
          ? ((row['oxford'] as num?)?.toInt() ?? 0) == 1
          : false,
      wordForms: _parseWordForms(row['exchange'] as String?),
      examples: examples,
    );
  }
}
