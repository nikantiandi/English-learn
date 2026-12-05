import 'dart:convert';
import 'dart:io';

import 'package:bilisub_studio/vocabulary/application/vocabulary_controller.dart';
import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:bilisub_studio/vocabulary/data/import/wordbook_draft.dart';
import 'package:bilisub_studio/vocabulary/data/vocabulary_data_service.dart';
import 'package:bilisub_studio/vocabulary/domain/clock.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory dir;
  late VocabularyDatabase db;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('vocabulary-data-');
    db = VocabularyDatabase.open(directory: dir.path);
    await db
        .into(db.decks)
        .insert(
          DecksCompanion.insert(
            id: 'd1',
            name: '测试词书',
            isBuiltin: const Value(false),
            createdAt: '2026-12-03T00:00:00.000Z',
          ),
        );
    await db
        .into(db.words)
        .insert(
          WordsCompanion.insert(
            id: 'w:object',
            lemma: 'object',
            normalizedLemma: 'object',
            partOfSpeech: 'n.',
            pronunciation: const Value('/ˈɒbdʒɪkt/'),
            frequencyRank: const Value(42),
            sourceId: 'test',
            contentLicense: 'original',
            createdAt: '2026-12-03T00:00:00.000Z',
          ),
        );
    await db.batch((batch) {
      batch.insertAll(db.senses, [
        SensesCompanion.insert(
          id: 's:object:1',
          wordId: 'w:object',
          definition: 'n. 目标；对象',
          partOfSpeech: const Value('n.'),
          senseRank: const Value(1),
        ),
        SensesCompanion.insert(
          id: 's:object:2',
          wordId: 'w:object',
          definition: 'vi. 不同意，反对',
          partOfSpeech: const Value('v.'),
          example: const Value('I object to that.'),
          senseRank: const Value(2),
        ),
      ]);
    });
    await db
        .into(db.deckWords)
        .insert(
          DeckWordsCompanion.insert(
            deckId: 'd1',
            wordId: 'w:object',
            position: 0,
          ),
        );
  });

  tearDown(() async {
    await db.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('backs up, validates and exports a deck', () async {
    final service = VocabularyDataService(db);
    final backup = File(p.join(dir.path, 'backup.sqlite'));
    await service.backupTo(backup.path);
    await service.validateDatabaseFile(backup.path);
    expect(await backup.exists(), isTrue);

    final csv = await service.exportDeckCsv('d1');
    expect(csv, contains('frequency_rank'));
    expect(csv, contains('object'));
    expect(csv, contains('目标；对象'));
    expect(csv, contains('不同意，反对'));
    final reimported = parseWordbook(content: csv, fileName: 'export.csv');
    expect(reimported.wordCount, 1);
    expect(reimported.words.single.senses, hasLength(2));

    final json = await service.exportDeckJson('d1', '测试词书');
    final decoded = jsonDecode(json) as Map<String, dynamic>;
    expect(decoded['name'], '测试词书');
    final words = decoded['words'] as List<dynamic>;
    expect(words, hasLength(1));
    expect((words.single as Map<String, dynamic>)['senses'], hasLength(2));
  });

  test('restores a backup through the controller', () async {
    final controller = VocabularyController(db: db, clock: const SystemClock());
    final backup = File(p.join(dir.path, 'restore.sqlite'));
    await controller.backupVocabulary(backup.path);

    await (db.update(db.senses)
          ..where((table) => table.id.equals('s:object:1')))
        .write(const SensesCompanion(definition: Value('已修改')));
    await controller.restoreVocabulary(backup.path);

    final detail = await controller.wordDetail('w:object');
    expect(detail, isNotNull);
    expect(detail!.senses.map((sense) => sense.definition), [
      'n. 目标；对象',
      'vi. 不同意，反对',
    ]);
    controller.dispose();
  });
}
