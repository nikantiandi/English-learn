import 'dart:io';

import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;

void main() {
  test('v4 migration cleans and splits existing multi-POS senses', () async {
    final dir = await Directory.systemTemp.createTemp('vocabulary-migration-');
    addTearDown(() async {
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    final db = VocabularyDatabase.open(directory: dir.path);
    await db
        .into(db.words)
        .insert(
          WordsCompanion.insert(
            id: 'w:object',
            lemma: 'object',
            normalizedLemma: 'object',
            partOfSpeech: 'n.',
            sourceId: 'test',
            contentLicense: 'original',
            createdAt: '2026-12-03T00:00:00.000Z',
          ),
        );
    await db
        .into(db.senses)
        .insert(
          SensesCompanion.insert(
            id: 's:object:1',
            wordId: 'w:object',
            definition: 'n. ⽬标；对象 vi. 不同意，反对',
            senseRank: const Value(1),
          ),
        );
    await db.close();

    final raw = sqlite.sqlite3.open(p.join(dir.path, 'vocabulary.sqlite'));
    raw.execute('ALTER TABLE senses DROP COLUMN part_of_speech');
    raw.execute('PRAGMA user_version = 3');
    raw.close();

    final migrated = VocabularyDatabase.open(directory: dir.path);
    final senses = await migrated.select(migrated.senses).get();
    expect(senses, hasLength(2));
    expect(senses.map((sense) => sense.definition), ['n. 目标；对象', 'vi. 不同意，反对']);
    expect(senses.map((sense) => sense.partOfSpeech), ['n.', 'v.']);
    expect(senses.map((sense) => sense.senseRank), [1, 2]);
    await migrated.close();
  });
}
