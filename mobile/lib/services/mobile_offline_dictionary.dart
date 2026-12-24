import 'dart:io';
import 'dart:isolate';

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
  add('三单', byCode['3']);
  add('过去式', byCode['p']);
  add('过去分词', byCode['d']);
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

void _decompressGzipToFile(Uint8List compressed, String tempPath) {
  final file = File(tempPath);
  file.parent.createSync(recursive: true);
  final decoded = gzip.decode(compressed);
  file.writeAsBytesSync(decoded, flush: true);
}

class MobileOfflineDictionary {
  MobileOfflineDictionary({
    this.explicitDbPath,
    this.assetPath = 'assets/dictionary/offline_dict.sqlite.gz',
  });

  final String? explicitDbPath;
  final String assetPath;

  Database? _db;
  bool _hasDualPhonetics = false;
  bool _hasExamplesTable = false;
  Future<void>? _initFuture;

  bool get isReady => _db != null;

  Future<void> ensureReady() {
    if (_db != null) return Future.value();
    return _initFuture ??= _open().whenComplete(() => _initFuture = null);
  }

  Future<void> _open() async {
    final String dbPath;
    if (explicitDbPath != null && explicitDbPath!.trim().isNotEmpty) {
      dbPath = explicitDbPath!.trim();
    } else {
      final supportDir = await getApplicationSupportDirectory();
      dbPath = p.join(supportDir.path, 'dictionary', 'offline_dict.sqlite');
      final target = File(dbPath);
      if (!await target.exists() || await target.length() < 1024 * 1024) {
        final data = await rootBundle.load(assetPath);
        final bytes = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        final tempPath = '$dbPath.tmp';
        await Isolate.run(() => _decompressGzipToFile(bytes, tempPath));
        final tempFile = File(tempPath);
        if (await target.exists()) {
          await target.delete();
        }
        await tempFile.rename(dbPath);
      }
    }

    final db = await openDatabase(dbPath, readOnly: true);
    final cols = await db.rawQuery('PRAGMA table_info(entries)');
    final colNames = {for (final r in cols) r['name'] as String? ?? ''};
    _hasDualPhonetics =
        colNames.contains('phonetic_uk') && colNames.contains('phonetic_us');
    final tables = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'examples'",
    );
    _hasExamplesTable = tables.isNotEmpty;
    _db = db;
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  String _cleanToken(String raw) {
    var token = raw.trim().toLowerCase();
    token = token.replaceAll(RegExp(r"^[^a-z]+|[^a-z'-]+$"), '');
    return token;
  }

  List<String> _heuristicCandidates(String word) {
    final c = <String>[];
    if (word.endsWith('ies') && word.length > 4) {
      c.add('${word.substring(0, word.length - 3)}y');
    }
    if (word.endsWith('es') && word.length > 3) {
      c.add(word.substring(0, word.length - 2));
    }
    if (word.endsWith('s') && word.length > 2) {
      c.add(word.substring(0, word.length - 1));
    }
    if (word.endsWith('ied') && word.length > 4) {
      c.add('${word.substring(0, word.length - 3)}y');
    }
    if (word.endsWith('ed') && word.length > 3) {
      final stem = word.substring(0, word.length - 2);
      c.add(stem);
      c.add('${stem}e');
      if (stem.length >= 2 && stem[stem.length - 1] == stem[stem.length - 2]) {
        c.add(stem.substring(0, stem.length - 1));
      }
    }
    if (word.endsWith('ing') && word.length > 4) {
      final stem = word.substring(0, word.length - 3);
      c.add(stem);
      c.add('${stem}e');
      if (stem.length >= 2 && stem[stem.length - 1] == stem[stem.length - 2]) {
        c.add(stem.substring(0, stem.length - 1));
      }
    }
    return c;
  }

  Future<MobileDictionaryEntry?> lookup(String rawWord) async {
    final cleaned = _cleanToken(rawWord);
    if (cleaned.isEmpty) return null;
    await ensureReady();
    final db = _db;
    if (db == null) return null;

    // 1. Direct exact lookup
    final direct = await _queryEntry(db, cleaned);
    if (direct != null) return direct;

    // 2. Lemma table lookup
    try {
      final lemmaRows = await db.rawQuery(
        'SELECT lemma FROM lemmas WHERE inflected = ? LIMIT 1',
        [cleaned],
      );
      if (lemmaRows.isNotEmpty) {
        final lemma = (lemmaRows.first['lemma'] as String?)?.trim();
        if (lemma != null && lemma.isNotEmpty) {
          final byLemma = await _queryEntry(db, lemma.toLowerCase());
          if (byLemma != null) return byLemma;
        }
      }
    } catch (_) {}

    // 3. Heuristic English inflection fallback
    for (final candidate in _heuristicCandidates(cleaned)) {
      final hit = await _queryEntry(db, candidate);
      if (hit != null) return hit;
    }

    return null;
  }

  Future<MobileDictionaryEntry?> _queryEntry(Database db, String key) async {
    final sql = _hasDualPhonetics
        ? 'SELECT key, word, phonetic, phonetic_uk, phonetic_us, translation, '
            'en_definition, tags, exchange, example, example_zh '
            'FROM entries WHERE key = ? LIMIT 1'
        : 'SELECT key, word, phonetic, translation, en_definition, tags, '
            'exchange, example, example_zh '
            'FROM entries WHERE key = ? LIMIT 1';
    final rows = await db.rawQuery(sql, [key]);
    if (rows.isEmpty) return null;
    final row = rows.first;
    final lemma = ((row['word'] as String?) ?? (row['key'] as String?) ?? key).trim();
    final translation = ((row['translation'] as String?) ?? '').trim();
    final enDef = ((row['en_definition'] as String?) ?? '').trim();
    final definition = translation.isNotEmpty ? translation : enDef;

    final examples = <MobileDictionaryExample>[];
    if (_hasExamplesTable) {
      try {
        final exRows = await db.rawQuery(
          'SELECT pos, sense, en, zh FROM examples '
          'WHERE entry_key = ? ORDER BY sort_order ASC, id ASC LIMIT 5',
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
      wordForms: _parseWordForms(row['exchange'] as String?),
      examples: examples,
    );
  }
}
