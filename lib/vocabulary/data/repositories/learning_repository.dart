import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/learning/daily_load.dart';
import '../../domain/learning/learning_models.dart';
import '../../domain/local_date.dart';
import '../../domain/models.dart';
import '../database.dart';
import '../mappers/progress_mapper.dart';

class LearningRepository {
  LearningRepository(this._db);

  final VocabularyDatabase _db;

  /// 载入一本词书的全部候选词。
  ///
  /// 用 JOIN 而不是 `id IN (...)`：一本词书动辄六千多词，IN 列表会撞上
  /// SQLite 的变量个数上限，而且要把整张表读回内存再拼装。
  Future<List<LearningCandidate>> loadCandidates(String deckId) async {
    final rows = await _db
        .customSelect(
          '''
      SELECT dw.position AS deck_position,
             w.id, w.lemma, w.normalized_lemma, w.pronunciation,
             w.part_of_speech, w.frequency_rank, w.source_id, w.content_license,
             s.id AS sense_id, s.definition,
             s.part_of_speech AS sense_part_of_speech,
             s.example, s.example_translation, s.sense_rank
      FROM deck_words dw
      JOIN words w ON w.id = dw.word_id
      JOIN senses s ON s.word_id = w.id AND s.sense_rank = 1
      WHERE dw.deck_id = ?
      ORDER BY dw.position
      ''',
          variables: [Variable.withString(deckId)],
          readsFrom: {_db.deckWords, _db.words, _db.senses},
        )
        .get();
    if (rows.isEmpty) return const [];

    final progressQuery =
        _db.select(_db.wordProgressRows).join([
          innerJoin(
            _db.deckWords,
            _db.deckWords.wordId.equalsExp(_db.wordProgressRows.wordId),
          ),
        ])..where(
          _db.deckWords.deckId.equals(deckId) &
              _db.wordProgressRows.userId.equals('local'),
        );
    final progressRows = await progressQuery.get();
    final progressByWord = {
      for (final row in progressRows)
        row.readTable(_db.wordProgressRows).wordId: progressFromRow(
          row.readTable(_db.wordProgressRows),
        ),
    };

    final relations = await (_db.select(
      _db.wordRelations,
    )..where((t) => t.relationType.equals('family'))).get();
    final wordIds = rows
        .map((row) => row.read<String>('id'))
        .toList(growable: false);
    final families = _familyKeys(wordIds, relations);

    final candidates = <LearningCandidate>[];
    for (final row in rows) {
      final wordId = row.read<String>('id');
      final definition = row.read<String>('definition').trim();
      if (definition.isEmpty) continue;
      candidates.add(
        LearningCandidate(
          word: Word(
            id: wordId,
            lemma: row.read<String>('lemma'),
            normalizedLemma: row.read<String>('normalized_lemma'),
            pronunciation: row.readNullable<String>('pronunciation'),
            partOfSpeech: row.read<String>('part_of_speech'),
            frequencyRank: row.readNullable<int>('frequency_rank'),
            sourceId: row.read<String>('source_id'),
            contentLicense: row.read<String>('content_license'),
          ),
          sense: Sense(
            id: row.read<String>('sense_id'),
            wordId: wordId,
            definition: definition,
            partOfSpeech: row.readNullable<String>('sense_part_of_speech'),
            example: row.readNullable<String>('example'),
            exampleTranslation: row.readNullable<String>('example_translation'),
            senseRank: row.read<int>('sense_rank'),
          ),
          deckPosition: row.read<int>('deck_position'),
          familyId: families[wordId],
          progress: progressByWord[wordId],
        ),
      );
    }
    return List<LearningCandidate>.unmodifiable(candidates);
  }

  /// 按用户本地日历日统计当日首次引入的新词数。
  Future<int> countIntroducedOn(LocalDate day, {String? deckId}) async {
    if (deckId == null) return 0;
    final bounds = day.utcDayBounds();
    final row = await _db
        .customSelect(
          '''
      SELECT COUNT(*) AS n
      FROM deck_words dw
      JOIN word_progress p
        ON p.word_id = dw.word_id AND p.user_id = 'local'
      WHERE dw.deck_id = ?
        AND p.first_introduced_at IS NOT NULL
        AND p.first_introduced_at >= ?
        AND p.first_introduced_at < ?
      ''',
          variables: [
            Variable.withString(deckId),
            Variable.withString(bounds.startUtcIso),
            Variable.withString(bounds.endUtcIso),
          ],
          readsFrom: {_db.deckWords, _db.wordProgressRows},
        )
        .getSingle();
    return row.read<int>('n');
  }

  /// 按本地日历日统计当日已复习的不同词数（排除已撤回事件）。
  Future<int> countReviewedOn(LocalDate day, {String? deckId}) async {
    if (deckId == null) return 0;
    final bounds = day.utcDayBounds();
    final row = await _db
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
    return row.read<int>('n');
  }

  /// 待续学词数：已引入但尚未完成基础学习（与续学候选池口径完全一致）。
  Future<int> countPendingLearning(String deckId) async {
    final row = await _db
        .customSelect(
          '''
      SELECT COUNT(*) AS n
      FROM deck_words dw
      JOIN word_progress p
        ON p.word_id = dw.word_id AND p.user_id = 'local'
      WHERE dw.deck_id = ?
        AND p.curriculum_state = 'learning'
      ''',
          variables: [Variable.withString(deckId)],
          readsFrom: {_db.deckWords, _db.wordProgressRows},
        )
        .getSingle();
    return row.read<int>('n');
  }

  /// 到期复习数，按词书隔离。
  Future<int> countDue(LocalDate today, {String? deckId}) async {
    if (deckId == null) return 0;
    final row = await _db
        .customSelect(
          '''
      SELECT COUNT(*) AS n
      FROM deck_words dw
      JOIN word_progress p
        ON p.word_id = dw.word_id AND p.user_id = 'local'
      WHERE dw.deck_id = ?
        AND p.curriculum_state IN ('learned', 'relearning')
        AND p.due_date IS NOT NULL
        AND p.due_date <= ?
      ''',
          variables: [
            Variable.withString(deckId),
            Variable.withString(today.toString()),
          ],
          readsFrom: {_db.deckWords, _db.wordProgressRows},
        )
        .getSingle();
    return row.read<int>('n');
  }

  /// 读取未来 [horizonDays] 天内每天已排期的词数，供 FSRS 负载平滑抖动参考。
  Future<Map<LocalDate, int>> loadUpcomingDueLoad(
    LocalDate today, {
    required String deckId,
    int horizonDays = 95,
  }) async {
    final end = today.addDays(horizonDays);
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
        AND p.due_date >= ?
        AND p.due_date <= ?
      GROUP BY p.due_date
      ''',
          variables: [
            Variable.withString(deckId),
            Variable.withString(today.toString()),
            Variable.withString(end.toString()),
          ],
          readsFrom: {_db.deckWords, _db.wordProgressRows},
        )
        .get();
    final map = <LocalDate, int>{};
    for (final row in rows) {
      final date = LocalDate.tryParse(row.readNullable<String>('d'));
      if (date != null) {
        map[date] = row.read<int>('n');
      }
    }
    return map;
  }

  Future<DailyLoadHistory> loadLoadHistory({
    required LocalDate today,
    required DateTime nowUtc,
    String? deckId,
  }) async {
    final dueCount = await countDue(today, deckId: deckId);

    final cutoff = nowUtc
        .toUtc()
        .subtract(const Duration(days: 7))
        .toIso8601String();
    final reviewRows = await _db
        .customSelect(
          '''
      SELECT response_ms FROM study_events
      WHERE event_type = 'review_answer'
        AND voided_at IS NULL
        AND response_ms IS NOT NULL
        AND created_at >= ?
      ''',
          variables: [Variable.withString(cutoff)],
          readsFrom: {_db.studyEvents},
        )
        .get();
    final reviewSeconds = reviewRows
        .map((row) => (row.read<int>('response_ms') / 1000).round())
        .where((value) => value > 0)
        .toList(growable: false);

    final learnRows = await _db
        .customSelect(
          '''
      SELECT word_id, session_id, response_ms, created_at
      FROM study_events
      WHERE event_type = 'learn_answer'
        AND voided_at IS NULL
        AND response_ms IS NOT NULL
        AND created_at >= ?
      ORDER BY created_at, id
      ''',
          variables: [Variable.withString(cutoff)],
          readsFrom: {_db.studyEvents},
        )
        .get();
    final firstSession = <String, String?>{};
    for (final row in learnRows) {
      firstSession.putIfAbsent(
        row.read<String>('word_id'),
        () => row.readNullable<String>('session_id'),
      );
    }
    final totals = <String, int>{};
    for (final row in learnRows) {
      final wordId = row.read<String>('word_id');
      final sessionId = row.readNullable<String>('session_id');
      if (firstSession[wordId] != sessionId) continue;
      final key = '$wordId\u0000${sessionId ?? ''}';
      totals[key] =
          (totals[key] ?? 0) + (row.read<int>('response_ms') / 1000).round();
    }

    return DailyLoadHistory(
      dueCount: dueCount,
      reviewResponseSeconds: List<int>.unmodifiable(reviewSeconds),
      newWordSessionSeconds: List<int>.unmodifiable(totals.values),
    );
  }

  Future<StudySessionRecord?> findActiveLearningSession({String? deckId}) =>
      findActiveSession(SessionKind.learn, deckId: deckId);

  Future<StudySessionRecord?> findActiveReviewSession({String? deckId}) =>
      findActiveSession(SessionKind.review, deckId: deckId);

  Future<StudySessionRecord?> findActiveSession(
    SessionKind kind, {
    String? deckId,
  }) async {
    final query = _db.select(_db.studySessions);
    if (deckId == null) {
      query.where(
        (t) =>
            t.kind.equals(kind.name) &
            t.status.equals(SessionStatus.active.name),
      );
    } else {
      query.where(
        (t) =>
            t.kind.equals(kind.name) &
            t.status.equals(SessionStatus.active.name) &
            t.deckId.equals(deckId),
      );
    }
    query
      ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])
      ..limit(1);
    final row = await query.getSingleOrNull();
    return row == null ? null : _sessionFromRow(row);
  }

  Future<void> insertLearningSession(StudySessionRecord record) async {
    await _db
        .into(_db.studySessions)
        .insert(
          StudySessionsCompanion.insert(
            id: record.id,
            kind: record.kind.name,
            deckId: Value(record.deckId),
            startedAt: record.startedAt.toUtc().toIso8601String(),
            finishedAt: Value(record.finishedAt?.toUtc().toIso8601String()),
            status: Value(record.status.name),
            targetCount: Value(record.targetCount),
            batchSize: Value(record.batchSize),
            queueJson: Value(record.queueJson),
            cursor: Value(record.cursor),
            summaryJson: Value(record.summaryJson),
            updatedAt: record.startedAt.toUtc().toIso8601String(),
          ),
        );
  }

  Future<void> saveLearningSession({
    required String id,
    required String queueJson,
    required int cursor,
    required DateTime updatedAt,
  }) async {
    await (_db.update(_db.studySessions)..where((t) => t.id.equals(id))).write(
      StudySessionsCompanion(
        queueJson: Value(queueJson),
        cursor: Value(cursor),
        updatedAt: Value(updatedAt.toUtc().toIso8601String()),
      ),
    );
  }

  Future<void> finishLearningSession({
    required String id,
    required String queueJson,
    required int cursor,
    required String summaryJson,
    required DateTime finishedAt,
  }) async {
    final iso = finishedAt.toUtc().toIso8601String();
    await (_db.update(_db.studySessions)..where((t) => t.id.equals(id))).write(
      StudySessionsCompanion(
        queueJson: Value(queueJson),
        cursor: Value(cursor),
        status: Value(SessionStatus.completed.name),
        summaryJson: Value(summaryJson),
        finishedAt: Value(iso),
        updatedAt: Value(iso),
      ),
    );
  }

  Future<void> abandonLearningSession(String id, DateTime nowUtc) async {
    final iso = nowUtc.toUtc().toIso8601String();
    await (_db.update(_db.studySessions)..where((t) => t.id.equals(id))).write(
      StudySessionsCompanion(
        status: Value(SessionStatus.abandoned.name),
        finishedAt: Value(iso),
        updatedAt: Value(iso),
      ),
    );
  }

  Future<bool> introduceWord({
    required String sessionId,
    required LearningWordSnapshot word,
    required String eventId,
    required DateTime nowUtc,
  }) async {
    return _db.transaction(() async {
      final seen = await (_db.select(
        _db.studyEvents,
      )..where((t) => t.id.equals(eventId))).getSingleOrNull();
      if (seen != null) return false;

      final existing =
          await (_db.select(_db.wordProgressRows)..where(
                (t) => t.userId.equals('local') & t.wordId.equals(word.wordId),
              ))
              .getSingleOrNull();
      if (existing?.firstIntroducedAt != null) return false;

      final now = nowUtc.toUtc();
      final nowIso = now.toIso8601String();
      final today = LocalDate.fromDateTime(now.toLocal());
      if (existing == null) {
        final progress = WordProgress(
          wordId: word.wordId,
          curriculumState: CurriculumState.learning,
          firstIntroducedAt: now,
          dueAt: now,
          dueDate: today,
          updatedAt: now,
        );
        await _db
            .into(_db.wordProgressRows)
            .insert(progressToCompanion(progress));
      } else {
        await (_db.update(_db.wordProgressRows)..where(
              (t) => t.userId.equals('local') & t.wordId.equals(word.wordId),
            ))
            .write(
              WordProgressRowsCompanion(
                curriculumState: const Value('learning'),
                firstIntroducedAt: Value(nowIso),
                dueAt: Value(nowIso),
                dueDate: Value(today.toString()),
                updatedAt: Value(nowIso),
              ),
            );
      }

      await _db
          .into(_db.studyEvents)
          .insert(
            StudyEventsCompanion.insert(
              id: eventId,
              sessionId: Value(sessionId),
              wordId: Value(word.wordId),
              eventType: 'introduced',
              createdAt: nowIso,
              payloadJson: Value(jsonEncode({'wordId': word.wordId})),
            ),
          );
      return true;
    });
  }

  Future<bool> submitLearnAnswer({
    required String sessionId,
    required String queueJson,
    required StudyEventRecord event,
    required WordProgress progress,
    required DateTime updatedAt,
  }) {
    return submitAnswer(
      sessionId: sessionId,
      queueJson: queueJson,
      event: event,
      progress: progress,
      updatedAt: updatedAt,
    );
  }

  /// 写入一条作答事件、更新该词进度、同步会话快照。三者同一事务。
  Future<bool> submitAnswer({
    required String sessionId,
    required String queueJson,
    required StudyEventRecord event,
    required WordProgress progress,
    required DateTime updatedAt,
  }) async {
    return _db.transaction(() async {
      final seen = await (_db.select(
        _db.studyEvents,
      )..where((t) => t.id.equals(event.id))).getSingleOrNull();
      if (seen != null && seen.voidedAt == null) return false;

      if (seen != null) {
        // 先前被撤回的同题再次作答：覆盖更新事件并清除 voided_at。
        await (_db.update(
          _db.studyEvents,
        )..where((t) => t.id.equals(event.id))).write(
          StudyEventsCompanion(
            questionType: Value(event.questionType?.name),
            wasCorrect: Value(event.wasCorrect),
            rating: Value(event.rating?.name),
            hintUsed: Value(event.hintUsed),
            responseMs: Value(event.responseMs),
            createdAt: Value(event.createdAt.toUtc().toIso8601String()),
            voidedAt: const Value(null),
            payloadJson: Value(event.payloadJson),
          ),
        );
      } else {
        await _db
            .into(_db.studyEvents)
            .insert(
              StudyEventsCompanion.insert(
                id: event.id,
                wordId: Value(event.wordId),
                sessionId: Value(event.sessionId ?? sessionId),
                eventType: event.eventType,
                questionType: Value(event.questionType?.name),
                wasCorrect: Value(event.wasCorrect),
                rating: Value(event.rating?.name),
                hintUsed: Value(event.hintUsed),
                responseMs: Value(event.responseMs),
                createdAt: event.createdAt.toUtc().toIso8601String(),
                payloadJson: Value(event.payloadJson),
              ),
            );
      }
      await _db
          .into(_db.wordProgressRows)
          .insertOnConflictUpdate(progressToCompanion(progress));
      await (_db.update(
        _db.studySessions,
      )..where((t) => t.id.equals(sessionId))).write(
        StudySessionsCompanion(
          queueJson: Value(queueJson),
          updatedAt: Value(updatedAt.toUtc().toIso8601String()),
        ),
      );
      return true;
    });
  }

  /// 撤回刚刚提交的复习作答：作废事件、恢复词条进度、回退会话快照。
  Future<void> undoAnswer({
    required String sessionId,
    required String queueJson,
    required String eventId,
    required WordProgress previousProgress,
    required DateTime nowUtc,
  }) async {
    final iso = nowUtc.toUtc().toIso8601String();
    await _db.transaction(() async {
      await (_db.update(_db.studyEvents)..where((t) => t.id.equals(eventId)))
          .write(StudyEventsCompanion(voidedAt: Value(iso)));
      await _db
          .into(_db.wordProgressRows)
          .insertOnConflictUpdate(progressToCompanion(previousProgress));
      await (_db.update(
        _db.studySessions,
      )..where((t) => t.id.equals(sessionId))).write(
        StudySessionsCompanion(
          queueJson: Value(queueJson),
          updatedAt: Value(iso),
        ),
      );
    });
  }

  /// 直接写入词条进度（用于词库里的标熟/暂停/重置操作）。
  Future<void> upsertWordProgress(
    WordProgress progress, {
    StudyEventRecord? event,
    String? sessionId,
    String? queueJson,
  }) async {
    await _db.transaction(() async {
      await _db
          .into(_db.wordProgressRows)
          .insertOnConflictUpdate(progressToCompanion(progress));
      if (event != null) {
        await _db
            .into(_db.studyEvents)
            .insert(
              StudyEventsCompanion.insert(
                id: event.id,
                wordId: Value(event.wordId),
                sessionId: Value(event.sessionId ?? sessionId),
                eventType: event.eventType,
                questionType: Value(event.questionType?.name),
                wasCorrect: Value(event.wasCorrect),
                rating: Value(event.rating?.name),
                hintUsed: Value(event.hintUsed),
                responseMs: Value(event.responseMs),
                createdAt: event.createdAt.toUtc().toIso8601String(),
                payloadJson: Value(event.payloadJson),
              ),
              mode: InsertMode.insertOrReplace,
            );
      }
      if (sessionId != null && queueJson != null) {
        await (_db.update(
          _db.studySessions,
        )..where((t) => t.id.equals(sessionId))).write(
          StudySessionsCompanion(
            queueJson: Value(queueJson),
            updatedAt: Value(progress.updatedAt.toUtc().toIso8601String()),
          ),
        );
      }
    });
  }

  Future<Map<String, WordProgress>> loadProgressFor(Set<String> wordIds) async {
    if (wordIds.isEmpty) return const {};
    final ids = wordIds.toList(growable: false);
    final rows = await (_db.select(
      _db.wordProgressRows,
    )..where((t) => t.userId.equals('local') & t.wordId.isIn(ids))).get();
    return {for (final row in rows) row.wordId: progressFromRow(row)};
  }

  Map<String, String> _familyKeys(
    List<String> wordIds,
    List<WordRelationRow> relations,
  ) {
    final parent = <String, String>{for (final id in wordIds) id: id};
    String find(String id) {
      var current = id;
      while (parent[current] != current) {
        current = parent[current]!;
      }
      return current;
    }

    void union(String a, String b) {
      final rootA = find(a);
      final rootB = find(b);
      if (rootA == rootB) return;
      if (rootA.compareTo(rootB) < 0) {
        parent[rootB] = rootA;
      } else {
        parent[rootA] = rootB;
      }
    }

    for (final relation in relations) {
      if (parent.containsKey(relation.fromWordId) &&
          parent.containsKey(relation.toWordId)) {
        union(relation.fromWordId, relation.toWordId);
      }
    }
    return {for (final id in wordIds) id: find(id)};
  }

  StudySessionRecord _sessionFromRow(StudySessionRow row) {
    final kind = SessionKind.values.firstWhere(
      (value) => value.name == row.kind,
      orElse: () => SessionKind.learn,
    );
    final status = SessionStatus.values.firstWhere(
      (value) => value.name == row.status,
      orElse: () => SessionStatus.active,
    );
    return StudySessionRecord(
      id: row.id,
      kind: kind,
      status: status,
      startedAt: DateTime.parse(row.startedAt).toUtc(),
      queueJson: row.queueJson,
      cursor: row.cursor,
      deckId: row.deckId,
      finishedAt: row.finishedAt == null
          ? null
          : DateTime.tryParse(row.finishedAt!)?.toUtc(),
      targetCount: row.targetCount,
      batchSize: row.batchSize,
      summaryJson: row.summaryJson,
    );
  }
}
