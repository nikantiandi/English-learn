import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../database.dart';
import 'wordbook_draft.dart';

class ImportOutcome {
  const ImportOutcome({
    required this.deckId,
    required this.deckName,
    required this.format,
    required this.wordCount,
    required this.newWords,
    required this.reusedWords,
    required this.mergedDuplicates,
    required this.skipped,
  });

  final String deckId;
  final String deckName;
  final String format;
  final int wordCount;

  /// 本次新建的词条数。
  final int newWords;

  /// 其它词书里已存在、直接复用（连同学习进度）的词条数。
  final int reusedWords;
  final int mergedDuplicates;
  final int skipped;

  String get summary {
    final parts = <String>['$wordCount 词'];
    if (reusedWords > 0) parts.add('复用 $reusedWords');
    if (mergedDuplicates > 0) parts.add('合并重复 $mergedDuplicates');
    if (skipped > 0) parts.add('跳过 $skipped');
    return parts.join(' · ');
  }
}

/// 把解析好的词书写入本地库。
///
/// 词条按词形归一后全局唯一：同一个单词出现在两本词书里时只保留一条词条，
/// 两本词书各自通过 `deck_words` 引用它，因此学习进度天然共享——
/// 换词书不会让已学过的词变回未学。释义以先导入的词书为准。
class WordbookImporter {
  WordbookImporter(this._db);

  final VocabularyDatabase _db;

  Future<ImportOutcome> importDraft(WordbookDraft draft) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final deckId = 'deck:${const Uuid().v4()}';
    final deckName = await _uniqueDeckName(draft.name);
    final familyLemmas = <String>{
      for (final word in draft.words) ...word.family,
    };
    final lookup = <String>{
      ...draft.words.map((word) => word.normalizedLemma),
      ...familyLemmas,
    }.toList(growable: false);
    final existing = await _existingWordIds(lookup);

    final wordRows = <WordsCompanion>[];
    final senseRows = <SensesCompanion>[];
    final deckWordRows = <DeckWordsCompanion>[];
    final idByNormalized = <String, String>{...existing};
    var reused = 0;

    for (var i = 0; i < draft.words.length; i++) {
      final word = draft.words[i];
      final existingId = existing[word.normalizedLemma];
      final wordId = existingId ?? 'w:${word.normalizedLemma}';
      idByNormalized[word.normalizedLemma] = wordId;
      if (existingId == null) {
        wordRows.add(
          WordsCompanion.insert(
            id: wordId,
            lemma: word.lemma,
            normalizedLemma: word.normalizedLemma,
            pronunciation: Value(word.pronunciation),
            partOfSpeech: word.partOfSpeech,
            frequencyRank: Value(word.frequencyRank),
            sourceId: 'import:${draft.format}',
            contentLicense: 'user-imported',
            createdAt: now,
          ),
        );
        for (var rank = 0; rank < word.senses.length; rank++) {
          final sense = word.senses[rank];
          senseRows.add(
            SensesCompanion.insert(
              id: '$wordId:s${rank + 1}',
              wordId: wordId,
              definition: sense.definition,
              partOfSpeech: Value(sense.partOfSpeech),
              example: Value(sense.example),
              exampleTranslation: Value(sense.exampleTranslation),
              senseRank: Value(rank + 1),
            ),
          );
        }
      } else {
        reused++;
      }
      deckWordRows.add(
        DeckWordsCompanion.insert(deckId: deckId, wordId: wordId, position: i),
      );
    }

    final relationRows = <WordRelationsCompanion>[];
    for (final word in draft.words) {
      final fromId = idByNormalized[word.normalizedLemma];
      if (fromId == null) continue;
      for (final familyLemma in word.family) {
        final toId = idByNormalized[familyLemma];
        if (toId == null || toId == fromId) continue;
        relationRows.add(
          WordRelationsCompanion.insert(
            fromWordId: fromId,
            toWordId: toId,
            relationType: 'family',
            confidence: const Value(1.0),
          ),
        );
      }
    }

    await _db.transaction(() async {
      await _db
          .into(_db.decks)
          .insert(
            DecksCompanion.insert(
              id: deckId,
              name: deckName,
              description: Value(
                draft.description ?? _defaultDescription(draft),
              ),
              isBuiltin: const Value(false),
              sourceId: Value('import:${draft.format}'),
              license: const Value('user-imported'),
              createdAt: now,
            ),
          );
      await _db.batch((batch) {
        if (wordRows.isNotEmpty) {
          batch.insertAll(_db.words, wordRows, mode: InsertMode.insertOrIgnore);
        }
        if (senseRows.isNotEmpty) {
          batch.insertAll(
            _db.senses,
            senseRows,
            mode: InsertMode.insertOrIgnore,
          );
        }
        batch.insertAll(
          _db.deckWords,
          deckWordRows,
          mode: InsertMode.insertOrIgnore,
        );
        if (relationRows.isNotEmpty) {
          batch.insertAll(
            _db.wordRelations,
            relationRows,
            mode: InsertMode.insertOrIgnore,
          );
        }
      });
      await _db
          .into(_db.imports)
          .insert(
            ImportsCompanion.insert(
              id: 'import:${const Uuid().v4()}',
              deckId: deckId,
              fileName: draft.sourceFileName.isEmpty
                  ? deckName
                  : draft.sourceFileName,
              format: draft.format,
              importedAt: now,
              wordCount: draft.words.length,
              skippedCount: draft.skipped,
              warningsJson: Value(
                jsonEncode({
                  'reusedWords': reused,
                  'mergedDuplicates': draft.mergedDuplicates,
                }),
              ),
            ),
          );
    });

    return ImportOutcome(
      deckId: deckId,
      deckName: deckName,
      format: draft.format,
      wordCount: draft.words.length,
      newWords: draft.words.length - reused,
      reusedWords: reused,
      mergedDuplicates: draft.mergedDuplicates,
      skipped: draft.skipped,
    );
  }

  String _defaultDescription(WordbookDraft draft) {
    final parts = <String>['导入的${draft.format.toUpperCase()}词书'];
    if (draft.mergedDuplicates > 0) {
      parts.add('合并 ${draft.mergedDuplicates} 组重复词形');
    }
    return parts.join(' · ');
  }

  Future<String> _uniqueDeckName(String name) async {
    final rows = await _db.select(_db.decks).get();
    final names = rows.map((row) => row.name).toSet();
    if (!names.contains(name)) return name;
    var index = 2;
    while (names.contains('$name ($index)')) {
      index++;
    }
    return '$name ($index)';
  }

  /// 分批查询已存在的词条，避免 SQLite 变量个数上限。
  Future<Map<String, String>> _existingWordIds(List<String> normalized) async {
    final result = <String, String>{};
    const chunkSize = 400;
    for (var start = 0; start < normalized.length; start += chunkSize) {
      final end = (start + chunkSize).clamp(0, normalized.length);
      final chunk = normalized.sublist(start, end);
      final rows = await (_db.select(
        _db.words,
      )..where((t) => t.normalizedLemma.isIn(chunk))).get();
      for (final row in rows) {
        result[row.normalizedLemma] = row.id;
      }
    }
    return result;
  }
}
