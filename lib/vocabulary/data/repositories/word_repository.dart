import 'package:drift/drift.dart';

import '../../domain/local_date.dart';
import '../../domain/models.dart';
import '../../domain/read_models.dart';
import '../database.dart';
import '../import/wordbook_draft.dart';
import '../mappers/progress_mapper.dart';

class WordRepository {
  WordRepository(this._db);

  static const listeningDeckId = 'deck:listening-vocab';
  static const listeningDeckName = '精听生词本';
  static const readingDeckId = 'deck:reading-vocab';
  static const readingDeckName = '阅读生词本';

  final VocabularyDatabase _db;

  Future<List<Deck>> listDecks() async {
    final rows = await (_db.select(
      _db.decks,
    )..orderBy([(t) => OrderingTerm.asc(t.createdAt)])).get();
    return rows
        .map(
          (row) => Deck(
            id: row.id,
            name: row.name,
            description: row.description,
            isBuiltin: row.isBuiltin,
            sourceId: row.sourceId,
            license: row.license,
          ),
        )
        .toList(growable: false);
  }

  /// 词书列表 + 每本书的词数 / 已学（含标熟、已掌握）/ 已掌握 / 今日到期。
  Future<List<DeckSummary>> listDeckSummaries(LocalDate today) async {
    final rows = await _db
        .customSelect(
          '''
      SELECT d.id, d.name, d.description, d.is_builtin, d.source_id, d.license,
             COUNT(dw.word_id) AS total,
             COALESCE(SUM(CASE WHEN p.curriculum_state IN
               ('learned', 'relearning', 'mastered', 'known') THEN 1 ELSE 0 END), 0)
               AS learned,
             COALESCE(SUM(CASE WHEN p.curriculum_state = 'mastered'
               THEN 1 ELSE 0 END), 0) AS mastered,
             COALESCE(SUM(CASE WHEN p.curriculum_state IN
               ('learned', 'relearning')
               AND p.due_date IS NOT NULL AND p.due_date <= ?
               THEN 1 ELSE 0 END), 0) AS due
      FROM decks d
      LEFT JOIN deck_words dw ON dw.deck_id = d.id
      LEFT JOIN word_progress p
        ON p.word_id = dw.word_id AND p.user_id = 'local'
      GROUP BY d.id
      ORDER BY d.created_at ASC, d.name ASC
      ''',
          variables: [Variable.withString(today.toString())],
          readsFrom: {_db.decks, _db.deckWords, _db.wordProgressRows},
        )
        .get();

    return rows
        .map(
          (row) => DeckSummary(
            deck: Deck(
              id: row.read<String>('id'),
              name: row.read<String>('name'),
              description: row.readNullable<String>('description'),
              isBuiltin: row.read<bool>('is_builtin'),
              sourceId: row.readNullable<String>('source_id'),
              license: row.readNullable<String>('license'),
            ),
            total: row.read<int>('total'),
            learned: row.read<int>('learned'),
            mastered: row.read<int>('mastered'),
            due: row.read<int>('due'),
          ),
        )
        .toList(growable: false);
  }

  /// 删除一本词书，并清掉不再被任何词书引用的词条。
  Future<void> deleteDeck(String deckId) async {
    await _db.transaction(() async {
      await (_db.delete(
        _db.studySessions,
      )..where((t) => t.deckId.equals(deckId))).go();
      await (_db.delete(
        _db.imports,
      )..where((t) => t.deckId.equals(deckId))).go();
      await (_db.delete(_db.decks)..where((t) => t.id.equals(deckId))).go();
      await _db.customStatement(
        'DELETE FROM words WHERE id NOT IN (SELECT word_id FROM deck_words)',
      );
      await _db.customStatement(
        "DELETE FROM study_events WHERE word_id <> '' "
        'AND word_id NOT IN (SELECT id FROM words)',
      );
    });
  }

  Future<DeckCounts> deckCounts(String deckId) async {
    final rows = await _db
        .customSelect(
          '''
      SELECT COALESCE(p.curriculum_state, 'unseen') AS state, COUNT(*) AS n
      FROM deck_words dw
      LEFT JOIN word_progress p
        ON p.word_id = dw.word_id AND p.user_id = 'local'
      WHERE dw.deck_id = ?
      GROUP BY COALESCE(p.curriculum_state, 'unseen')
      ''',
          variables: [Variable.withString(deckId)],
          readsFrom: {_db.deckWords, _db.wordProgressRows},
        )
        .get();

    var total = 0;
    final counts = <String, int>{};
    for (final row in rows) {
      final state = row.read<String>('state');
      final count = row.read<int>('n');
      counts[state] = count;
      total += count;
    }
    int read(CurriculumState state) => counts[state.name] ?? 0;
    return DeckCounts(
      total: total,
      unseen: read(CurriculumState.unseen),
      learning: read(CurriculumState.learning),
      learned: read(CurriculumState.learned),
      relearning: read(CurriculumState.relearning),
      suspended: read(CurriculumState.suspended),
      known: read(CurriculumState.known),
      mastered: read(CurriculumState.mastered),
    );
  }

  Future<List<WordListItem>> listWords(
    String deckId, {
    String query = '',
    CurriculumState? stateFilter,
    String? partOfSpeech,
    int limit = 200,
    int offset = 0,
  }) async {
    final normalized = query.trim();
    final like = '%$normalized%';
    final state = stateFilter?.name ?? '';
    final pos = partOfSpeech ?? '';
    final rows = await _db
        .customSelect(
          '''
      SELECT w.id, w.lemma, w.pronunciation, w.part_of_speech,
             s.definition AS primary_definition,
             COALESCE(p.curriculum_state, 'unseen') AS curriculum_state,
             p.due_date
      FROM deck_words dw
      JOIN words w ON w.id = dw.word_id
      LEFT JOIN senses s ON s.word_id = w.id AND s.sense_rank = 1
      LEFT JOIN word_progress p
        ON p.word_id = w.id AND p.user_id = 'local'
      WHERE dw.deck_id = ?
        AND (? = '' OR w.lemma LIKE ? OR s.definition LIKE ?)
        AND (? = '' OR COALESCE(p.curriculum_state, 'unseen') = ?)
        AND (? = '' OR w.part_of_speech = ? OR EXISTS (
          SELECT 1 FROM senses sf
          WHERE sf.word_id = w.id AND sf.part_of_speech = ?
        ))
      ORDER BY dw.position
      LIMIT ? OFFSET ?
      ''',
          variables: [
            Variable.withString(deckId),
            Variable.withString(normalized),
            Variable.withString(like),
            Variable.withString(like),
            Variable.withString(state),
            Variable.withString(state),
            Variable.withString(pos),
            Variable.withString(pos),
            Variable.withString(pos),
            Variable.withInt(limit),
            Variable.withInt(offset),
          ],
          readsFrom: {
            _db.deckWords,
            _db.words,
            _db.senses,
            _db.wordProgressRows,
          },
        )
        .get();

    return rows
        .map((row) {
          final stateName = row.read<String>('curriculum_state');
          return WordListItem(
            id: row.read<String>('id'),
            lemma: row.read<String>('lemma'),
            partOfSpeech: row.read<String>('part_of_speech'),
            pronunciation: row.readNullable<String>('pronunciation'),
            primaryDefinition: row.readNullable<String>('primary_definition'),
            state: CurriculumState.values.firstWhere(
              (value) => value.name == stateName,
              orElse: () => CurriculumState.unseen,
            ),
            dueDate: LocalDate.tryParse(row.readNullable<String>('due_date')),
          );
        })
        .toList(growable: false);
  }

  Future<WordDetail?> getWordDetail(String wordId) async {
    final wordRow = await (_db.select(
      _db.words,
    )..where((t) => t.id.equals(wordId))).getSingleOrNull();
    if (wordRow == null) return null;

    final senseRows =
        await (_db.select(_db.senses)
              ..where((t) => t.wordId.equals(wordId))
              ..orderBy([(t) => OrderingTerm.asc(t.senseRank)]))
            .get();
    final progressRow =
        await (_db.select(
              _db.wordProgressRows,
            )..where((t) => t.wordId.equals(wordId) & t.userId.equals('local')))
            .getSingleOrNull();

    final relationRows = await _db
        .customSelect(
          '''
      SELECT w.* FROM word_relations r
      JOIN words w ON w.id = r.to_word_id
      WHERE r.from_word_id = ? AND r.relation_type = 'family'
      UNION
      SELECT w.* FROM word_relations r
      JOIN words w ON w.id = r.from_word_id
      WHERE r.to_word_id = ? AND r.relation_type = 'family'
      ''',
          variables: [Variable.withString(wordId), Variable.withString(wordId)],
          readsFrom: {_db.wordRelations, _db.words},
        )
        .get();

    return WordDetail(
      word: Word(
        id: wordRow.id,
        lemma: wordRow.lemma,
        normalizedLemma: wordRow.normalizedLemma,
        pronunciation: wordRow.pronunciation,
        partOfSpeech: wordRow.partOfSpeech,
        frequencyRank: wordRow.frequencyRank,
        sourceId: wordRow.sourceId,
        contentLicense: wordRow.contentLicense,
      ),
      senses: senseRows
          .map(
            (row) => Sense(
              id: row.id,
              wordId: row.wordId,
              definition: row.definition,
              partOfSpeech: row.partOfSpeech,
              example: row.example,
              exampleTranslation: row.exampleTranslation,
              senseRank: row.senseRank,
            ),
          )
          .toList(growable: false),
      family: relationRows
          .map(
            (row) => Word(
              id: row.read<String>('id'),
              lemma: row.read<String>('lemma'),
              normalizedLemma: row.read<String>('normalized_lemma'),
              pronunciation: row.readNullable<String>('pronunciation'),
              partOfSpeech: row.read<String>('part_of_speech'),
              frequencyRank: row.readNullable<int>('frequency_rank'),
              sourceId: row.read<String>('source_id'),
              contentLicense: row.read<String>('content_license'),
            ),
          )
          .toList(growable: false),
      progress: progressRow == null ? null : progressFromRow(progressRow),
    );
  }

  /// 按优先级候选词形在本地词库中查询最匹配的词条详情。
  Future<WordDetail?> lookupByNormalizedLemmas(
    List<String> normalizedCandidates,
  ) async {
    final cleaned = [
      for (final raw in normalizedCandidates)
        if (raw.trim().isNotEmpty) normalizeLemma(raw),
    ];
    if (cleaned.isEmpty) return null;

    final rows = await (_db.select(
      _db.words,
    )..where((t) => t.normalizedLemma.isIn(cleaned))).get();
    if (rows.isEmpty) return null;

    WordRow best = rows.first;
    var bestRank = cleaned.indexOf(best.normalizedLemma);
    if (bestRank < 0) bestRank = cleaned.length;
    for (final row in rows.skip(1)) {
      final rank = cleaned.indexOf(row.normalizedLemma);
      if (rank >= 0 && rank < bestRank) {
        best = row;
        bestRank = rank;
      }
    }
    return getWordDetail(best.id);
  }

  /// 将精听页查到的生词保存到「精听生词本」词书。
  Future<WordDetail> saveListeningWord({
    required String lemma,
    required String definition,
    String? pronunciation,
    String partOfSpeech = 'other',
    String? example,
    String? exampleTranslation,
  }) {
    return _saveWordToDeck(
      deckId: listeningDeckId,
      deckName: listeningDeckName,
      deckDescription: '从听力精听页面实时收藏的生词',
      sourceId: 'listening',
      wordSourceId: 'listening-lookup',
      lemma: lemma,
      definition: definition,
      pronunciation: pronunciation,
      partOfSpeech: partOfSpeech,
      example: example,
      exampleTranslation: exampleTranslation,
    );
  }

  /// 将阅读页查到的生词保存到「阅读生词本」词书。
  Future<WordDetail> saveReadingWord({
    required String lemma,
    required String definition,
    String? pronunciation,
    String partOfSpeech = 'other',
    String? example,
    String? exampleTranslation,
  }) {
    return _saveWordToDeck(
      deckId: readingDeckId,
      deckName: readingDeckName,
      deckDescription: '从文本阅读页面实时收藏的生词',
      sourceId: 'reading',
      wordSourceId: 'reading-lookup',
      lemma: lemma,
      definition: definition,
      pronunciation: pronunciation,
      partOfSpeech: partOfSpeech,
      example: example,
      exampleTranslation: exampleTranslation,
    );
  }

  Future<WordDetail> _saveWordToDeck({
    required String deckId,
    required String deckName,
    required String deckDescription,
    required String sourceId,
    required String wordSourceId,
    required String lemma,
    required String definition,
    String? pronunciation,
    String partOfSpeech = 'other',
    String? example,
    String? exampleTranslation,
  }) async {
    final trimmedLemma = lemma.trim();
    final normalized = normalizeLemma(trimmedLemma);
    if (normalized.isEmpty) {
      throw ArgumentError.value(lemma, 'lemma', '单词不能为空');
    }
    final trimmedDef = definition.trim();
    final cleanPronunciation = _nullIfBlank(pronunciation);
    final cleanExample = _nullIfBlank(example);
    final cleanExampleZh = _nullIfBlank(exampleTranslation);
    final pos = canonicalPartOfSpeech(
      partOfSpeech == 'other' ? trimmedDef : partOfSpeech,
    );
    final now = DateTime.now().toUtc().toIso8601String();

    late String resolvedWordId;
    await _db.transaction(() async {
      await _db
          .into(_db.decks)
          .insert(
            DecksCompanion.insert(
              id: deckId,
              name: deckName,
              description: Value(deckDescription),
              isBuiltin: const Value(false),
              sourceId: Value(sourceId),
              license: const Value('user-collected'),
              createdAt: now,
            ),
            mode: InsertMode.insertOrIgnore,
          );

      final existingWord = await (_db.select(
        _db.words,
      )..where((t) => t.normalizedLemma.equals(normalized))).getSingleOrNull();
      if (existingWord != null) {
        resolvedWordId = existingWord.id;
      } else {
        resolvedWordId = 'w:$normalized';
        await _db
            .into(_db.words)
            .insert(
              WordsCompanion.insert(
                id: resolvedWordId,
                lemma: trimmedLemma,
                normalizedLemma: normalized,
                pronunciation: Value(cleanPronunciation),
                partOfSpeech: pos,
                sourceId: wordSourceId,
                contentLicense: 'user-collected',
                createdAt: now,
              ),
              mode: InsertMode.insertOrIgnore,
            );
        await _db
            .into(_db.senses)
            .insert(
              SensesCompanion.insert(
                id: '$resolvedWordId:s1',
                wordId: resolvedWordId,
                definition: trimmedDef.isEmpty ? trimmedLemma : trimmedDef,
                partOfSpeech: Value(pos),
                example: Value(cleanExample),
                exampleTranslation: Value(cleanExampleZh),
                senseRank: const Value(1),
              ),
              mode: InsertMode.insertOrIgnore,
            );
      }

      final existingLink =
          await (_db.select(_db.deckWords)..where(
                (t) =>
                    t.deckId.equals(deckId) & t.wordId.equals(resolvedWordId),
              ))
              .getSingleOrNull();
      if (existingLink == null) {
        final posRow = await _db
            .customSelect(
              'SELECT COALESCE(MAX(position), -1) + 1 AS next_pos '
              'FROM deck_words WHERE deck_id = ?',
              variables: [Variable.withString(deckId)],
              readsFrom: {_db.deckWords},
            )
            .getSingle();
        final nextPos = posRow.read<int>('next_pos');
        await _db
            .into(_db.deckWords)
            .insert(
              DeckWordsCompanion.insert(
                deckId: deckId,
                wordId: resolvedWordId,
                position: nextPos,
              ),
              mode: InsertMode.insertOrIgnore,
            );
      }
    });

    return (await getWordDetail(resolvedWordId))!;
  }

  static String? _nullIfBlank(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  /// 未来 [days] 天（含今天，已逾期折算到今天）的待复习量预测。
  Future<List<DailyDueForecast>> loadDueForecast({
    required LocalDate today,
    required String deckId,
    int days = 7,
  }) async {
    final end = today.addDays(days - 1);
    final rows = await _db
        .customSelect(
          '''
      SELECT p.due_date AS d, COUNT(*) AS n
      FROM deck_words dw
      JOIN word_progress p
        ON p.word_id = dw.word_id AND p.user_id = 'local'
      WHERE dw.deck_id = ?
        AND p.curriculum_state IN ('learned', 'relearning')
        AND p.due_date IS NOT NULL
        AND p.due_date <= ?
      GROUP BY p.due_date
      ''',
          variables: [
            Variable.withString(deckId),
            Variable.withString(end.toString()),
          ],
          readsFrom: {_db.deckWords, _db.wordProgressRows},
        )
        .get();

    final countsByDay = <LocalDate, int>{};
    for (final row in rows) {
      final date = LocalDate.tryParse(row.readNullable<String>('d'));
      final n = row.read<int>('n');
      if (date == null) continue;
      final bucket = date.isBefore(today) ? today : date;
      countsByDay[bucket] = (countsByDay[bucket] ?? 0) + n;
    }

    return [
      for (var i = 0; i < days; i++)
        DailyDueForecast(
          date: today.addDays(i),
          count: countsByDay[today.addDays(i)] ?? 0,
          isToday: i == 0,
        ),
    ];
  }

  /// 今日指标。除连续天数与正确率外，全部按 [deckId] 隔离，并严格按本地日历日统计。
  Future<TodaySummary> todaySummary({
    required LocalDate today,
    required int dailyNewGoal,
    required DateTime nowUtc,
    String? deckId,
    int dailyReviewLimit = 0,
  }) async {
    var introducedToday = 0;
    var completedToday = 0;
    var reviewedToday = 0;
    var learnedCount = 0;
    var masteredCount = 0;
    var knownCount = 0;
    var unseenCount = 0;
    var dueCount = 0;
    var forecast7d = const <DailyDueForecast>[];

    if (deckId != null) {
      final bounds = today.utcDayBounds();
      final row = await _db
          .customSelect(
            '''
        SELECT
          COALESCE(SUM(CASE WHEN p.first_introduced_at IS NOT NULL
            AND p.first_introduced_at >= ? AND p.first_introduced_at < ?
            THEN 1 ELSE 0 END), 0) AS introduced,
          COALESCE(SUM(CASE WHEN p.base_learning_complete_at IS NOT NULL
            AND p.base_learning_complete_at >= ? AND p.base_learning_complete_at < ?
            THEN 1 ELSE 0 END), 0) AS completed_today,
          COALESCE(SUM(CASE WHEN p.curriculum_state IN
            ('learned', 'relearning') THEN 1 ELSE 0 END), 0) AS learned,
          COALESCE(SUM(CASE WHEN p.curriculum_state = 'mastered'
            THEN 1 ELSE 0 END), 0) AS mastered,
          COALESCE(SUM(CASE WHEN p.curriculum_state = 'known'
            THEN 1 ELSE 0 END), 0) AS known,
          COALESCE(SUM(CASE WHEN p.word_id IS NULL
            OR p.curriculum_state = 'unseen'
            THEN 1 ELSE 0 END), 0) AS unseen_count,
          COALESCE(SUM(CASE WHEN p.curriculum_state IN
            ('learned', 'relearning')
            AND p.due_date IS NOT NULL AND p.due_date <= ?
            THEN 1 ELSE 0 END), 0) AS due
        FROM deck_words dw
        LEFT JOIN word_progress p
          ON p.word_id = dw.word_id AND p.user_id = 'local'
        WHERE dw.deck_id = ?
        ''',
            variables: [
              Variable.withString(bounds.startUtcIso),
              Variable.withString(bounds.endUtcIso),
              Variable.withString(bounds.startUtcIso),
              Variable.withString(bounds.endUtcIso),
              Variable.withString(today.toString()),
              Variable.withString(deckId),
            ],
            readsFrom: {_db.deckWords, _db.wordProgressRows},
          )
          .getSingle();
      introducedToday = row.read<int>('introduced');
      completedToday = row.read<int>('completed_today');
      learnedCount = row.read<int>('learned');
      masteredCount = row.read<int>('mastered');
      knownCount = row.read<int>('known');
      unseenCount = row.read<int>('unseen_count');
      dueCount = row.read<int>('due');

      final reviewRow = await _db
          .customSelect(
            '''
        SELECT COUNT(DISTINCT e.word_id) AS n
        FROM study_events e
        JOIN deck_words dw ON dw.word_id = e.word_id
        WHERE dw.deck_id = ?
          AND e.user_id = 'local'
          AND e.event_type = 'review_answer'
          AND e.voided_at IS NULL
          AND e.created_at >= ?
          AND e.created_at < ?
        ''',
            variables: [
              Variable.withString(deckId),
              Variable.withString(bounds.startUtcIso),
              Variable.withString(bounds.endUtcIso),
            ],
            readsFrom: {_db.studyEvents, _db.deckWords},
          )
          .getSingle();
      reviewedToday = reviewRow.read<int>('n');

      forecast7d = await loadDueForecast(today: today, deckId: deckId, days: 7);
    }

    final accuracy = await _db
        .customSelect(
          '''
      SELECT
        SUM(CASE WHEN was_correct = 1 THEN 1 ELSE 0 END) AS correct,
        COUNT(*) AS total
      FROM study_events
      WHERE user_id = 'local'
        AND was_correct IS NOT NULL
        AND voided_at IS NULL
        AND created_at >= ?
      ''',
          variables: [
            Variable.withString(
              nowUtc
                  .toUtc()
                  .subtract(const Duration(days: 7))
                  .toIso8601String(),
            ),
          ],
          readsFrom: {_db.studyEvents},
        )
        .getSingle();
    final accuracyTotal = accuracy.read<int?>('total') ?? 0;
    final accuracyCorrect = accuracy.read<int?>('correct') ?? 0;

    return TodaySummary(
      introducedToday: introducedToday,
      dailyNewGoal: dailyNewGoal,
      dueCount: dueCount,
      learnedCount: learnedCount,
      masteredCount: masteredCount,
      streakDays: await _streakDays(today),
      accuracy7d: accuracyTotal == 0 ? 0 : accuracyCorrect / accuracyTotal,
      accuracy7dSamples: accuracyTotal,
      completedToday: completedToday,
      reviewedToday: reviewedToday,
      knownCount: knownCount,
      unseenCount: unseenCount,
      dailyReviewLimit: dailyReviewLimit,
      forecast7d: forecast7d,
    );
  }

  /// 连续打卡天数：从今天（或昨天）往前数，每天至少有一条作答记录。
  Future<int> _streakDays(LocalDate today) async {
    final rows = await _db
        .customSelect(
          '''
      SELECT created_at FROM study_events
      WHERE user_id = 'local'
        AND voided_at IS NULL
        AND was_correct IS NOT NULL
      ORDER BY created_at DESC
      LIMIT 4000
      ''',
          readsFrom: {_db.studyEvents},
        )
        .get();
    final days = <String>{};
    for (final row in rows) {
      final raw = row.readNullable<String>('created_at');
      final parsed = raw == null ? null : DateTime.tryParse(raw);
      if (parsed == null) continue;
      days.add(LocalDate.fromDateTime(parsed.toLocal()).toString());
    }
    if (days.isEmpty) return 0;
    var cursor = today;
    if (!days.contains(cursor.toString())) {
      cursor = cursor.addDays(-1);
      if (!days.contains(cursor.toString())) return 0;
    }
    var streak = 0;
    while (days.contains(cursor.toString())) {
      streak++;
      cursor = cursor.addDays(-1);
    }
    return streak;
  }
}
