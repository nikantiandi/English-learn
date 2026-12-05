import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;

import '../domain/definition_lines.dart';
import '../domain/part_of_speech.dart';
import '../domain/text_normalization.dart';
import 'tables.dart';

part 'database.g.dart';

@DriftDatabase(
  tables: [
    Words,
    Senses,
    WordRelations,
    Decks,
    DeckWords,
    WordProgressRows,
    StudyEvents,
    StudySessions,
    Settings,
    Imports,
  ],
)
class VocabularyDatabase extends _$VocabularyDatabase {
  VocabularyDatabase(super.e, {this.filePath});

  final String? filePath;

  @override
  int get schemaVersion => 4;

  /// 词书动辄六千多词，没有这些索引时「按词书取词」会退化成全表扫描
  /// （实测词库搜索 4.3 秒）。索引都带 IF NOT EXISTS，可重复执行。
  static const _indexes = [
    'CREATE INDEX IF NOT EXISTS idx_senses_word '
        'ON senses(word_id, sense_rank)',
    'CREATE INDEX IF NOT EXISTS idx_deck_words_word '
        'ON deck_words(word_id)',
    'CREATE INDEX IF NOT EXISTS idx_word_progress_word '
        'ON word_progress(word_id)',
    'CREATE INDEX IF NOT EXISTS idx_study_events_word '
        'ON study_events(word_id, created_at)',
    'CREATE INDEX IF NOT EXISTS idx_deck_words_deck_position '
        'ON deck_words(deck_id, position)',
    'CREATE INDEX IF NOT EXISTS idx_word_progress_user_due '
        'ON word_progress(user_id, curriculum_state, due_date)',
    'CREATE INDEX IF NOT EXISTS idx_study_events_user_type_created '
        'ON study_events(user_id, event_type, voided_at, created_at)',
    'CREATE INDEX IF NOT EXISTS idx_study_events_user_created '
        'ON study_events(user_id, voided_at, created_at)',
    'CREATE INDEX IF NOT EXISTS idx_word_relations_type_from_to '
        'ON word_relations(relation_type, from_word_id, to_word_id)',
  ];

  Future<void> _ensureIndexes() async {
    for (final statement in _indexes) {
      await customStatement(statement);
    }
  }

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (m) async {
        await m.createAll();
        await _ensureIndexes();
      },
      onUpgrade: (m, from, to) async {
        if (from < 2) {
          // v2：应用不再预置任何单词。旧版本随包分发的「起步词书」及其
          // 学习进度、作答事件、会话一并清空，词书完全交给用户导入。
          // 设置项（背诵节奏等）保留，只删掉不再使用的种子版本号。
          await customStatement('DELETE FROM study_events');
          await customStatement('DELETE FROM study_sessions');
          await customStatement('DELETE FROM word_progress');
          await customStatement('DELETE FROM word_relations');
          await customStatement('DELETE FROM deck_words');
          await customStatement('DELETE FROM senses');
          await customStatement('DELETE FROM words');
          await customStatement('DELETE FROM decks');
          await customStatement('DELETE FROM imports');
          await customStatement(
            "DELETE FROM settings WHERE key = 'builtin_seed_version'",
          );
        }
        if (from < 3) {
          await _ensureIndexes();
        }
        if (from < 4) {
          await m.addColumn(senses, senses.partOfSpeech);
          await _migrateSensesToV4();
        }
      },
      beforeOpen: (details) async {
        await customStatement('PRAGMA foreign_keys = ON');
        await _ensureIndexes();
      },
    );
  }

  Future<void> _migrateSensesToV4() async {
    final rows = await customSelect(
      'SELECT id, word_id, definition, example, example_translation, sense_rank '
      'FROM senses ORDER BY word_id, sense_rank, id',
      readsFrom: {senses},
    ).get();
    final byWord = <String, List<QueryRow>>{};
    for (final row in rows) {
      byWord.putIfAbsent(row.read<String>('word_id'), () => []).add(row);
    }

    final updates = <({String id, String definition, String? partOfSpeech})>[];
    final splits = <({String wordId, List<_MigratedSense> senses})>[];
    for (final entry in byWord.entries) {
      final originals = entry.value;
      final expanded = <_MigratedSense>[];
      var didSplit = false;

      for (final row in originals) {
        final original = row.read<String>('definition');
        final definition = normalizeImportedText(original);
        final lines = splitDefinitionByPartOfSpeech(definition);
        if (lines.length > 1) didSplit = true;
        for (var index = 0; index < lines.length; index++) {
          final line = lines[index];
          expanded.add(
            _MigratedSense(
              definition: normalizeImportedText(line.toString()),
              partOfSpeech: line.hasPartOfSpeech
                  ? canonicalPartOfSpeech(line.partOfSpeech)
                  : null,
              example: index == 0
                  ? _cleanMigrationText(row.readNullable<String>('example'))
                  : null,
              exampleTranslation: index == 0
                  ? _cleanMigrationText(
                      row.readNullable<String>('example_translation'),
                    )
                  : null,
            ),
          );
        }
      }

      if (!didSplit) {
        for (var index = 0; index < originals.length; index++) {
          final original = originals[index];
          final next = expanded[index];
          if (next.definition == original.read<String>('definition') &&
              next.partOfSpeech == null) {
            continue;
          }
          updates.add((
            id: original.read<String>('id'),
            definition: next.definition,
            partOfSpeech: next.partOfSpeech,
          ));
        }
      } else {
        splits.add((wordId: entry.key, senses: expanded));
      }
    }

    await batch((batch) {
      for (final update in updates) {
        batch.update(
          senses,
          SensesCompanion(
            definition: Value(update.definition),
            partOfSpeech: Value(update.partOfSpeech),
          ),
          where: (table) => table.id.equals(update.id),
        );
      }
      for (final split in splits) {
        batch.customStatement('DELETE FROM senses WHERE word_id = ?', [
          split.wordId,
        ]);
        batch.insertAll(senses, [
          for (var index = 0; index < split.senses.length; index++)
            SensesCompanion.insert(
              id: '${split.wordId}:s${index + 1}:v4',
              wordId: split.wordId,
              definition: split.senses[index].definition,
              partOfSpeech: Value(split.senses[index].partOfSpeech),
              example: Value(split.senses[index].example),
              exampleTranslation: Value(split.senses[index].exampleTranslation),
              senseRank: Value(index + 1),
            ),
        ], mode: InsertMode.insertOrIgnore);
      }
    });
  }

  String? _cleanMigrationText(String? value) {
    if (value == null) return null;
    final cleaned = normalizeImportedText(value);
    return cleaned.isEmpty ? null : cleaned;
  }

  static String defaultDirectory({String? directory}) {
    return directory ??
        p.join(
          Platform.environment['APPDATA'] ?? Directory.current.path,
          'English-learn',
        );
  }

  static String defaultFilePath({String? directory}) {
    return p.join(defaultDirectory(directory: directory), 'vocabulary.sqlite');
  }

  static VocabularyDatabase open({String? directory}) {
    final base = defaultDirectory(directory: directory);
    Directory(base).createSync(recursive: true);
    final file = File(defaultFilePath(directory: base));
    return VocabularyDatabase(
      NativeDatabase.createInBackground(file),
      filePath: file.path,
    );
  }
}

class _MigratedSense {
  const _MigratedSense({
    required this.definition,
    required this.partOfSpeech,
    required this.example,
    required this.exampleTranslation,
  });

  final String definition;
  final String? partOfSpeech;
  final String? example;
  final String? exampleTranslation;
}
