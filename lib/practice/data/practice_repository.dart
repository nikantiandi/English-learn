import 'dart:convert';

import 'package:drift/drift.dart';

import '../domain/models.dart';
import '../domain/scoring.dart';
import 'database.dart';

class PracticeRepository {
  PracticeRepository(this._db);

  final PracticeDatabase _db;

  Future<PracticeAttempt> createAttempt({
    required AttemptMode mode,
    required String paperId,
    String? unitId,
    required TimerMode timerMode,
    int? timeLimitSeconds,
    required double objectiveMaxScore,
    required double subjectiveMaxScore,
    required int totalObjectiveCount,
    required DateTime nowUtc,
  }) async {
    final ts = nowUtc.toUtc().millisecondsSinceEpoch;
    final id = await _db.into(_db.practiceAttempts).insert(
          PracticeAttemptsCompanion.insert(
            mode: mode.code,
            paperId: paperId,
            unitId: Value(unitId),
            status: AttemptStatus.inProgress.code,
            timerMode: timerMode.code,
            timeLimitSeconds: Value(timeLimitSeconds),
            elapsedSeconds: const Value(0),
            objectiveMaxScore: Value(objectiveMaxScore),
            subjectiveMaxScore: Value(subjectiveMaxScore),
            totalObjectiveCount: Value(totalObjectiveCount),
            correctObjectiveCount: const Value(0),
            startedAt: ts,
            updatedAt: ts,
          ),
        );
    final row = await (_db.select(_db.practiceAttempts)
          ..where((t) => t.id.equals(id)))
        .getSingle();
    return _mapAttempt(row);
  }

  Future<({PracticeAttempt attempt, Map<String, AttemptAnswer> answers})?>
      loadAttemptWithAnswers(int attemptId) async {
    final row = await (_db.select(_db.practiceAttempts)
          ..where((t) => t.id.equals(attemptId)))
        .getSingleOrNull();
    if (row == null) return null;
    final answerRows = await (_db.select(_db.attemptAnswers)
          ..where((t) => t.attemptId.equals(attemptId)))
        .get();
    final map = <String, AttemptAnswer>{
      for (final a in answerRows) a.questionKey: _mapAnswer(a),
    };
    return (attempt: _mapAttempt(row), answers: map);
  }

  Future<PracticeAttempt?> loadLatestInProgressAttempt() async {
    final rows = await (_db.select(_db.practiceAttempts)
          ..where((t) => t.status.equals(AttemptStatus.inProgress.code))
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)])
          ..limit(1))
        .get();
    if (rows.isEmpty) return null;
    return _mapAttempt(rows.first);
  }

  Future<List<PracticeAttempt>> loadAllAttempts() async {
    final rows = await (_db.select(_db.practiceAttempts)
          ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]))
        .get();
    return rows.map(_mapAttempt).toList(growable: false);
  }

  Future<void> upsertAnswer({
    required int attemptId,
    required String questionKey,
    required String unitId,
    required String answerText,
    required bool isFlagged,
    required DateTime nowUtc,
  }) async {
    final ts = nowUtc.toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      await _db.into(_db.attemptAnswers).insertOnConflictUpdate(
            AttemptAnswersCompanion.insert(
              attemptId: attemptId,
              questionKey: questionKey,
              unitId: unitId,
              answerText: Value(answerText),
              isFlagged: Value(isFlagged),
              updatedAt: ts,
            ),
          );
      await (_db.update(_db.practiceAttempts)
            ..where((t) => t.id.equals(attemptId)))
          .write(PracticeAttemptsCompanion(updatedAt: Value(ts)));
    });
  }

  Future<void> updateElapsedSeconds(
    int attemptId,
    int elapsedSeconds,
    DateTime nowUtc,
  ) async {
    await (_db.update(_db.practiceAttempts)
          ..where((t) => t.id.equals(attemptId)))
        .write(
      PracticeAttemptsCompanion(
        elapsedSeconds: Value(elapsedSeconds),
        updatedAt: Value(nowUtc.toUtc().millisecondsSinceEpoch),
      ),
    );
  }

  Future<void> updateAttemptTimer(
    int attemptId,
    TimerMode timerMode,
    int? timeLimitSeconds,
    DateTime nowUtc,
  ) async {
    await (_db.update(_db.practiceAttempts)
          ..where((t) => t.id.equals(attemptId)))
        .write(
      PracticeAttemptsCompanion(
        timerMode: Value(timerMode.code),
        timeLimitSeconds: Value(timeLimitSeconds),
        updatedAt: Value(nowUtc.toUtc().millisecondsSinceEpoch),
      ),
    );
  }

  Future<void> submitAttempt({
    required int attemptId,
    required int elapsedSeconds,
    required double objectiveScore,
    double? subjectiveScore,
    required int correctObjectiveCount,
    required List<AttemptAnswer> gradedAnswers,
    required DateTime nowUtc,
  }) async {
    final ts = nowUtc.toUtc().millisecondsSinceEpoch;
    await _db.transaction(() async {
      for (final ans in gradedAnswers) {
        await _db.into(_db.attemptAnswers).insertOnConflictUpdate(
              AttemptAnswersCompanion.insert(
                attemptId: attemptId,
                questionKey: ans.questionKey,
                unitId: ans.unitId,
                answerText: Value(ans.answerText),
                isFlagged: Value(ans.isFlagged),
                isCorrect: Value(ans.isCorrect),
                awardedScore: Value(ans.awardedScore),
                scoreSource: Value(ans.scoreSource?.code),
                updatedAt: ts,
              ),
            );
      }
      await (_db.update(_db.practiceAttempts)
            ..where((t) => t.id.equals(attemptId)))
          .write(
        PracticeAttemptsCompanion(
          status: Value(AttemptStatus.submitted.code),
          elapsedSeconds: Value(elapsedSeconds),
          objectiveScore: Value(objectiveScore),
          subjectiveScore: Value(subjectiveScore),
          correctObjectiveCount: Value(correctObjectiveCount),
          updatedAt: Value(ts),
          submittedAt: Value(ts),
        ),
      );
    });
  }

  Future<PracticeAttempt?> updateSubjectiveScore({
    required int attemptId,
    required String questionKey,
    required String unitId,
    required double score,
    required ScoreSource source,
    required DateTime nowUtc,
  }) async {
    final ts = nowUtc.toUtc().millisecondsSinceEpoch;
    return _db.transaction(() async {
      final existingAns = await (_db.select(_db.attemptAnswers)
            ..where(
              (t) =>
                  t.attemptId.equals(attemptId) &
                  t.questionKey.equals(questionKey),
            ))
          .getSingleOrNull();
      await _db.into(_db.attemptAnswers).insertOnConflictUpdate(
            AttemptAnswersCompanion.insert(
              attemptId: attemptId,
              questionKey: questionKey,
              unitId: unitId,
              answerText: Value(existingAns?.answerText ?? ''),
              isFlagged: Value(existingAns?.isFlagged ?? false),
              isCorrect: Value(existingAns?.isCorrect),
              awardedScore: Value(score),
              scoreSource: Value(source.code),
              updatedAt: ts,
            ),
          );

      final allAns = await (_db.select(_db.attemptAnswers)
            ..where((t) => t.attemptId.equals(attemptId)))
          .get();
      final subjSum = computeSubjectiveTotal(
        allAns
            .where((a) =>
                a.unitId == 'translation' ||
                a.unitId == 'writing_a' ||
                a.unitId == 'writing_b')
            .map((a) => a.awardedScore),
      );

      await (_db.update(_db.practiceAttempts)
            ..where((t) => t.id.equals(attemptId)))
          .write(
        PracticeAttemptsCompanion(
          subjectiveScore: Value(subjSum),
          updatedAt: Value(ts),
        ),
      );

      final row = await (_db.select(_db.practiceAttempts)
            ..where((t) => t.id.equals(attemptId)))
          .getSingleOrNull();
      return row == null ? null : _mapAttempt(row);
    });
  }

  Future<void> deleteAttempt(int attemptId) async {
    await (_db.delete(_db.practiceAttempts)
          ..where((t) => t.id.equals(attemptId)))
        .go();
  }

  Future<List<WrongBookEntry>> loadWrongBookEntries() async {
    final rows = await (_db.select(_db.wrongBookEntries)
          ..orderBy([(t) => OrderingTerm.desc(t.lastWrongAt)]))
        .get();
    return rows.map(_mapWrongEntry).toList(growable: false);
  }

  Future<void> upsertWrongBookEntries(List<WrongBookEntry> entries) async {
    if (entries.isEmpty) return;
    await _db.transaction(() async {
      for (final e in entries) {
        await _db.into(_db.wrongBookEntries).insertOnConflictUpdate(
              WrongBookEntriesCompanion.insert(
                questionKey: e.questionKey,
                paperId: e.paperId,
                unitId: e.unitId,
                examType: e.examType.code,
                year: e.year,
                sectionKind: e.sectionKind.jsonKey,
                questionNumber: e.questionNumber,
                wrongCount: Value(e.wrongCount),
                lastWrongAnswer: Value(e.lastWrongAnswer),
                lastWrongAt: e.lastWrongAtUtc.toUtc().millisecondsSinceEpoch,
                status: Value(e.status.code),
                masteredAt: Value(
                  e.masteredAtUtc?.toUtc().millisecondsSinceEpoch,
                ),
                userNote: Value(e.userNote),
              ),
            );
      }
    });
  }

  Future<void> setWrongBookStatus(
    String questionKey,
    WrongEntryStatus status,
    DateTime nowUtc,
  ) async {
    await (_db.update(_db.wrongBookEntries)
          ..where((t) => t.questionKey.equals(questionKey)))
        .write(
      WrongBookEntriesCompanion(
        status: Value(status.code),
        masteredAt: Value(
          status == WrongEntryStatus.mastered
              ? nowUtc.toUtc().millisecondsSinceEpoch
              : null,
        ),
      ),
    );
  }

  Future<void> updateWrongBookNote(String questionKey, String note) async {
    await (_db.update(_db.wrongBookEntries)
          ..where((t) => t.questionKey.equals(questionKey)))
        .write(WrongBookEntriesCompanion(userNote: Value(note)));
  }

  Future<AiExplanationRecord?> loadAiExplanation(String cacheKey) async {
    final row = await (_db.select(_db.aiExplanations)
          ..where((t) => t.cacheKey.equals(cacheKey)))
        .getSingleOrNull();
    if (row == null) return null;
    return AiExplanationRecord(
      cacheKey: row.cacheKey,
      kind: row.kind,
      questionKey: row.questionKey,
      modelName: row.modelName,
      contentMarkdown: row.contentMarkdown,
      suggestedScore: row.suggestedScore,
      createdAtUtc:
          DateTime.fromMillisecondsSinceEpoch(row.createdAt, isUtc: true),
    );
  }

  Future<void> saveAiExplanation(AiExplanationRecord record) async {
    await _db.into(_db.aiExplanations).insertOnConflictUpdate(
          AiExplanationsCompanion.insert(
            cacheKey: record.cacheKey,
            kind: record.kind,
            questionKey: record.questionKey,
            modelName: record.modelName,
            contentMarkdown: record.contentMarkdown,
            suggestedScore: Value(record.suggestedScore),
            createdAt: record.createdAtUtc.toUtc().millisecondsSinceEpoch,
          ),
        );
  }

  Future<void> clearAiCache() async {
    await _db.delete(_db.aiExplanations).go();
  }

  Future<PracticeSettings> loadSettings() async {
    final rows = await _db.select(_db.practiceSettingsRows).get();
    final map = <String, String>{for (final r in rows) r.key: r.value};
    return PracticeSettings(
      sourcePdfDir:
          map['source_pdf_dir'] ?? PracticeSettings.defaultSourcePdfDir,
      defaultExamType:
          ExamType.fromCode(map['default_exam_type'] ?? 'english1'),
      defaultTimerMode:
          TimerMode.fromCode(map['default_timer_mode'] ?? 'countdown'),
      readingFontSize:
          double.tryParse(map['reading_font_size'] ?? '') ?? 15.0,
      lookupInUnitMode: map['lookup_in_unit_mode'] == 'true',
      lookupInReviewMode: map['lookup_in_review_mode'] != 'false',
    );
  }

  Future<void> saveSettings(PracticeSettings settings) async {
    final pairs = <String, String>{
      'source_pdf_dir': settings.sourcePdfDir,
      'default_exam_type': settings.defaultExamType.code,
      'default_timer_mode': settings.defaultTimerMode.code,
      'reading_font_size': settings.readingFontSize.toStringAsFixed(1),
      'lookup_in_unit_mode': settings.lookupInUnitMode.toString(),
      'lookup_in_review_mode': settings.lookupInReviewMode.toString(),
    };
    await _db.transaction(() async {
      for (final entry in pairs.entries) {
        await _db.into(_db.practiceSettingsRows).insertOnConflictUpdate(
              PracticeSettingsRowsCompanion.insert(
                key: entry.key,
                value: entry.value,
              ),
            );
      }
    });
  }

  Future<Map<String, PaperProgressSummary>> loadPaperProgressSummaries() async {
    final attempts = await loadAllAttempts();
    final wrongRows = await (_db.select(_db.wrongBookEntries)
          ..where((t) => t.status.equals(WrongEntryStatus.active.code)))
        .get();

    final wrongCounts = <String, int>{};
    for (final w in wrongRows) {
      wrongCounts[w.paperId] = (wrongCounts[w.paperId] ?? 0) + 1;
    }

    final map = <String, PaperProgressSummary>{};
    final fullAttemptsByPaper = <String, List<PracticeAttempt>>{};
    for (final a in attempts) {
      if (a.mode == AttemptMode.fullPaper) {
        fullAttemptsByPaper.putIfAbsent(a.paperId, () => []).add(a);
      }
    }

    final paperIds = {...fullAttemptsByPaper.keys, ...wrongCounts.keys};
    for (final pid in paperIds) {
      final list = fullAttemptsByPaper[pid] ?? const [];
      AttemptStatus? latestStatus;
      int? latestAttemptId;
      int? draftAttemptId;
      double? bestObj;
      double? bestTotal;
      for (final a in list) {
        latestStatus ??= a.status;
        if (a.status == AttemptStatus.inProgress && draftAttemptId == null) {
          draftAttemptId = a.id;
        }
        if (a.status == AttemptStatus.submitted) {
          latestAttemptId ??= a.id;
          final obj = a.objectiveScore;
          if (obj != null && (bestObj == null || obj > bestObj)) {
            bestObj = obj;
          }
          final tot = a.totalScore;
          if (tot != null && (bestTotal == null || tot > bestTotal)) {
            bestTotal = tot;
          }
        }
      }
      map[pid] = PaperProgressSummary(
        paperId: pid,
        latestStatus: latestStatus,
        bestObjectiveScore: bestObj,
        bestTotalScore: bestTotal,
        activeWrongCount: wrongCounts[pid] ?? 0,
        latestAttemptId: latestAttemptId,
        draftAttemptId: draftAttemptId,
      );
    }
    return map;
  }

  Future<List<SectionAccuracyStat>> loadSectionAccuracyStats() async {
    final rows = await (_db.select(_db.attemptAnswers)
          ..where((t) => t.isCorrect.isNotNull()))
        .get();
    final outcomes = <({SectionKind sectionKind, bool isCorrect})>[];
    for (final r in rows) {
      final kind = switch (r.unitId) {
        'cloze' => SectionKind.cloze,
        'part_b' => SectionKind.partB,
        _ when r.unitId.startsWith('reading_') => SectionKind.reading,
        _ => null,
      };
      if (kind != null && r.isCorrect != null) {
        outcomes.add((sectionKind: kind, isCorrect: r.isCorrect!));
      }
    }
    return computeSectionStats(outcomes);
  }

  Future<String> exportAllData() async {
    final attempts = await _db.select(_db.practiceAttempts).get();
    final answers = await _db.select(_db.attemptAnswers).get();
    final wrongBook = await _db.select(_db.wrongBookEntries).get();
    final aiExplanations = await _db.select(_db.aiExplanations).get();
    final settings = await _db.select(_db.practiceSettingsRows).get();

    final payload = <String, Object?>{
      'format': 'english-learn-practice',
      'version': 1,
      'exportedAt': DateTime.now().toUtc().toIso8601String(),
      'attempts': [
        for (final row in attempts)
          {
            'id': row.id,
            'mode': row.mode,
            'paperId': row.paperId,
            'unitId': row.unitId,
            'status': row.status,
            'timerMode': row.timerMode,
            'timeLimitSeconds': row.timeLimitSeconds,
            'elapsedSeconds': row.elapsedSeconds,
            'objectiveScore': row.objectiveScore,
            'objectiveMaxScore': row.objectiveMaxScore,
            'subjectiveScore': row.subjectiveScore,
            'subjectiveMaxScore': row.subjectiveMaxScore,
            'totalObjectiveCount': row.totalObjectiveCount,
            'correctObjectiveCount': row.correctObjectiveCount,
            'startedAt': row.startedAt,
            'updatedAt': row.updatedAt,
            'submittedAt': row.submittedAt,
          },
      ],
      'answers': [
        for (final row in answers)
          {
            'attemptId': row.attemptId,
            'questionKey': row.questionKey,
            'unitId': row.unitId,
            'answerText': row.answerText,
            'isFlagged': row.isFlagged,
            'isCorrect': row.isCorrect,
            'awardedScore': row.awardedScore,
            'scoreSource': row.scoreSource,
            'updatedAt': row.updatedAt,
          },
      ],
      'wrongBook': [
        for (final row in wrongBook)
          {
            'questionKey': row.questionKey,
            'paperId': row.paperId,
            'unitId': row.unitId,
            'examType': row.examType,
            'year': row.year,
            'sectionKind': row.sectionKind,
            'questionNumber': row.questionNumber,
            'wrongCount': row.wrongCount,
            'lastWrongAnswer': row.lastWrongAnswer,
            'lastWrongAt': row.lastWrongAt,
            'status': row.status,
            'masteredAt': row.masteredAt,
            'userNote': row.userNote,
          },
      ],
      'aiExplanations': [
        for (final row in aiExplanations)
          {
            'cacheKey': row.cacheKey,
            'kind': row.kind,
            'questionKey': row.questionKey,
            'modelName': row.modelName,
            'contentMarkdown': row.contentMarkdown,
            'suggestedScore': row.suggestedScore,
            'createdAt': row.createdAt,
          },
      ],
      'settings': [
        for (final row in settings) {'key': row.key, 'value': row.value},
      ],
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<void> importAllData(String raw) async {
    final dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw const FormatException('练习备份文件不是有效的 JSON。');
    }
    if (decoded is! Map ||
        decoded['format'] != 'english-learn-practice' ||
        decoded['version'] != 1) {
      throw const FormatException('不是受支持的考研练习备份文件。');
    }
    List<Map<String, dynamic>> readRows(String key) {
      final list = decoded[key];
      if (list is! List || list.any((item) => item is! Map)) {
        throw FormatException('练习备份缺少有效的 $key 数据。');
      }
      return list
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList(growable: false);
    }

    final attempts = readRows('attempts');
    final answers = readRows('answers');
    final wrongBook = readRows('wrongBook');
    final aiExplanations = readRows('aiExplanations');
    final settings = readRows('settings');

    await _db.transaction(() async {
      await _db.delete(_db.attemptAnswers).go();
      await _db.delete(_db.practiceAttempts).go();
      await _db.delete(_db.wrongBookEntries).go();
      await _db.delete(_db.aiExplanations).go();
      await _db.delete(_db.practiceSettingsRows).go();

      for (final row in attempts) {
        await _db.into(_db.practiceAttempts).insert(
              PracticeAttemptsCompanion.insert(
                id: Value(row['id'] as int),
                mode: row['mode'] as String,
                paperId: row['paperId'] as String,
                unitId: Value(row['unitId'] as String?),
                status: row['status'] as String,
                timerMode: row['timerMode'] as String,
                timeLimitSeconds: Value(row['timeLimitSeconds'] as int?),
                elapsedSeconds: Value((row['elapsedSeconds'] as num?)?.toInt() ?? 0),
                objectiveScore: Value((row['objectiveScore'] as num?)?.toDouble()),
                objectiveMaxScore:
                    Value((row['objectiveMaxScore'] as num?)?.toDouble() ?? 0.0),
                subjectiveScore: Value((row['subjectiveScore'] as num?)?.toDouble()),
                subjectiveMaxScore:
                    Value((row['subjectiveMaxScore'] as num?)?.toDouble() ?? 0.0),
                totalObjectiveCount:
                    Value((row['totalObjectiveCount'] as num?)?.toInt() ?? 0),
                correctObjectiveCount:
                    Value((row['correctObjectiveCount'] as num?)?.toInt() ?? 0),
                startedAt: row['startedAt'] as int,
                updatedAt: row['updatedAt'] as int,
                submittedAt: Value(row['submittedAt'] as int?),
              ),
            );
      }
      for (final row in answers) {
        await _db.into(_db.attemptAnswers).insert(
              AttemptAnswersCompanion.insert(
                attemptId: row['attemptId'] as int,
                questionKey: row['questionKey'] as String,
                unitId: row['unitId'] as String,
                answerText: Value(row['answerText'] as String? ?? ''),
                isFlagged: Value(row['isFlagged'] as bool? ?? false),
                isCorrect: Value(row['isCorrect'] as bool?),
                awardedScore: Value((row['awardedScore'] as num?)?.toDouble()),
                scoreSource: Value(row['scoreSource'] as String?),
                updatedAt: row['updatedAt'] as int,
              ),
            );
      }
      for (final row in wrongBook) {
        await _db.into(_db.wrongBookEntries).insert(
              WrongBookEntriesCompanion.insert(
                questionKey: row['questionKey'] as String,
                paperId: row['paperId'] as String,
                unitId: row['unitId'] as String,
                examType: row['examType'] as String,
                year: row['year'] as int,
                sectionKind: row['sectionKind'] as String,
                questionNumber: row['questionNumber'] as int,
                wrongCount: Value((row['wrongCount'] as num?)?.toInt() ?? 1),
                lastWrongAnswer: Value(row['lastWrongAnswer'] as String? ?? ''),
                lastWrongAt: row['lastWrongAt'] as int,
                status: Value(row['status'] as String? ?? 'active'),
                masteredAt: Value(row['masteredAt'] as int?),
                userNote: Value(row['userNote'] as String? ?? ''),
              ),
            );
      }
      for (final row in aiExplanations) {
        await _db.into(_db.aiExplanations).insert(
              AiExplanationsCompanion.insert(
                cacheKey: row['cacheKey'] as String,
                kind: row['kind'] as String,
                questionKey: row['questionKey'] as String,
                modelName: row['modelName'] as String,
                contentMarkdown: row['contentMarkdown'] as String,
                suggestedScore: Value((row['suggestedScore'] as num?)?.toDouble()),
                createdAt: row['createdAt'] as int,
              ),
            );
      }
      for (final row in settings) {
        await _db.into(_db.practiceSettingsRows).insert(
              PracticeSettingsRowsCompanion.insert(
                key: row['key'] as String,
                value: row['value'] as String,
              ),
            );
      }
    });
  }

  PracticeAttempt _mapAttempt(PracticeAttemptRow row) {
    return PracticeAttempt(
      id: row.id,
      mode: AttemptMode.fromCode(row.mode),
      paperId: row.paperId,
      unitId: row.unitId,
      status: AttemptStatus.fromCode(row.status),
      timerMode: TimerMode.fromCode(row.timerMode),
      timeLimitSeconds: row.timeLimitSeconds,
      elapsedSeconds: row.elapsedSeconds,
      objectiveScore: row.objectiveScore,
      objectiveMaxScore: row.objectiveMaxScore,
      subjectiveScore: row.subjectiveScore,
      subjectiveMaxScore: row.subjectiveMaxScore,
      totalObjectiveCount: row.totalObjectiveCount,
      correctObjectiveCount: row.correctObjectiveCount,
      startedAtUtc:
          DateTime.fromMillisecondsSinceEpoch(row.startedAt, isUtc: true),
      updatedAtUtc:
          DateTime.fromMillisecondsSinceEpoch(row.updatedAt, isUtc: true),
      submittedAtUtc: row.submittedAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(row.submittedAt!, isUtc: true),
    );
  }

  AttemptAnswer _mapAnswer(AttemptAnswerRow row) {
    return AttemptAnswer(
      attemptId: row.attemptId,
      questionKey: row.questionKey,
      unitId: row.unitId,
      answerText: row.answerText,
      isFlagged: row.isFlagged,
      isCorrect: row.isCorrect,
      awardedScore: row.awardedScore,
      scoreSource: ScoreSource.fromCode(row.scoreSource),
      updatedAtUtc:
          DateTime.fromMillisecondsSinceEpoch(row.updatedAt, isUtc: true),
    );
  }

  WrongBookEntry _mapWrongEntry(WrongBookEntryRow row) {
    return WrongBookEntry(
      questionKey: row.questionKey,
      paperId: row.paperId,
      unitId: row.unitId,
      examType: ExamType.fromCode(row.examType),
      year: row.year,
      sectionKind: SectionKind.fromJsonKey(row.sectionKind),
      questionNumber: row.questionNumber,
      wrongCount: row.wrongCount,
      lastWrongAnswer: row.lastWrongAnswer,
      lastWrongAtUtc:
          DateTime.fromMillisecondsSinceEpoch(row.lastWrongAt, isUtc: true),
      status: WrongEntryStatus.fromCode(row.status),
      masteredAtUtc: row.masteredAt == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(row.masteredAt!, isUtc: true),
      userNote: row.userNote,
    );
  }
}
