import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:drift/drift.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

import 'database.dart';

class VocabularyDataService {
  VocabularyDataService(this._db);

  final VocabularyDatabase _db;

  String? get databasePath => _db.filePath;

  Future<void> backupTo(String destinationPath) async {
    final sourcePath = _db.filePath;
    if (sourcePath == null) {
      throw StateError('当前词库不是文件数据库，无法备份。');
    }
    final sourceFile = File(sourcePath);
    if (!await sourceFile.exists()) {
      throw StateError('找不到当前词库文件：$sourcePath');
    }
    final destination = File(destinationPath);
    if (File(sourcePath).absolute.path == destination.absolute.path) {
      throw ArgumentError('备份文件不能覆盖当前词库。');
    }
    await destination.parent.create(recursive: true);

    final source = sqlite.sqlite3.open(
      sourcePath,
      mode: sqlite.OpenMode.readOnly,
    );
    final target = sqlite.sqlite3.open(destinationPath);
    try {
      await source.backup(target, nPage: -1).drain<void>();
    } finally {
      target.close();
      source.close();
    }
  }

  Future<void> validateDatabaseFile(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw ArgumentError('找不到备份文件：$path');
    }
    final db = sqlite.sqlite3.open(path, mode: sqlite.OpenMode.readOnly);
    try {
      final integrity = db.select('PRAGMA integrity_check');
      if (integrity.isEmpty || integrity.single['integrity_check'] != 'ok') {
        throw const FormatException('备份文件完整性检查失败。');
      }
      final version =
          db.select('PRAGMA user_version').single['user_version'] as int;
      if (version > _db.schemaVersion) {
        throw const FormatException('备份文件来自更新版本的软件，暂不能恢复。');
      }
      final tables = db.select(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name IN "
        "('words', 'senses', 'decks', 'deck_words')",
      );
      if (tables.length != 4) {
        throw const FormatException('备份文件不是有效的词库数据库。');
      }
    } finally {
      db.close();
    }
  }

  Future<String> exportDeckCsv(String deckId) async {
    final rows = await _loadExportRows(deckId);
    final values = <List<Object?>>[
      [
        'word',
        'normalized_word',
        'part_of_speech',
        'pronunciation',
        'frequency_rank',
        'sense_rank',
        'sense_part_of_speech',
        'definition',
        'example',
        'example_translation',
      ],
      for (final row in rows)
        [
          row.read<String>('lemma'),
          row.read<String>('normalized_lemma'),
          row.read<String>('part_of_speech'),
          row.readNullable<String>('pronunciation'),
          row.readNullable<int>('frequency_rank'),
          row.read<int>('sense_rank'),
          row.readNullable<String>('sense_part_of_speech'),
          row.read<String>('definition'),
          row.readNullable<String>('example'),
          row.readNullable<String>('example_translation'),
        ],
    ];
    return const CsvEncoder().convert(values);
  }

  Future<String> exportDeckJson(String deckId, String deckName) async {
    final rows = await _loadExportRows(deckId);
    final words = <String, Map<String, Object?>>{};
    for (final row in rows) {
      final wordId = row.read<String>('id');
      final word = words.putIfAbsent(
        wordId,
        () => {
          'lemma': row.read<String>('lemma'),
          'normalized_lemma': row.read<String>('normalized_lemma'),
          'part_of_speech': row.read<String>('part_of_speech'),
          'pronunciation': row.readNullable<String>('pronunciation'),
          'frequency_rank': row.readNullable<int>('frequency_rank'),
          'senses': <Map<String, Object?>>[],
        },
      );
      (word['senses']! as List<Map<String, Object?>>).add({
        'definition': row.read<String>('definition'),
        'part_of_speech': row.readNullable<String>('sense_part_of_speech'),
        'example': row.readNullable<String>('example'),
        'example_translation': row.readNullable<String>('example_translation'),
      });
    }
    return const JsonEncoder.withIndent('  ').convert({
      'name': deckName,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'words': words.values.toList(growable: false),
    });
  }

  Future<List<QueryRow>> _loadExportRows(String deckId) {
    return _db
        .customSelect(
          '''
      SELECT w.id, w.lemma, w.normalized_lemma, w.part_of_speech,
             w.pronunciation, w.frequency_rank,
             s.sense_rank, s.part_of_speech AS sense_part_of_speech,
             s.definition, s.example, s.example_translation
      FROM deck_words dw
      JOIN words w ON w.id = dw.word_id
      JOIN senses s ON s.word_id = w.id
      WHERE dw.deck_id = ?
      ORDER BY dw.position, s.sense_rank
      ''',
          variables: [Variable.withString(deckId)],
          readsFrom: {_db.deckWords, _db.words, _db.senses},
        )
        .get();
  }
}
