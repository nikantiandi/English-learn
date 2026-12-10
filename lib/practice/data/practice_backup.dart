import 'dart:convert';

import 'package:drift/drift.dart';

import 'database.dart';

/// 考研练习全量备份解析与前置强校验。
///
/// 在改动任何本地数据库前先校验 JSON 结构、版本号与每条记录字段类型，
/// 避免不合法备份导致半恢复状态或抛出未包装的 [TypeError]。
class PracticeBackupDocument {
  const PracticeBackupDocument._({
    required this.attempts,
    required this.answers,
    required this.wrongBook,
    required this.aiExplanations,
    required this.settings,
  });

  static const format = 'english-learn-practice';
  static const version = 1;

  final List<PracticeAttemptsCompanion> attempts;
  final List<AttemptAnswersCompanion> answers;
  final List<WrongBookEntriesCompanion> wrongBook;
  final List<AiExplanationsCompanion> aiExplanations;
  final List<PracticeSettingsRowsCompanion> settings;

  factory PracticeBackupDocument.fromRaw(String raw) {
    final dynamic decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw const FormatException('练习备份文件不是有效的 JSON。');
    }
    if (decoded is! Map ||
        decoded['format'] != format ||
        decoded['version'] != version) {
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

    final attempts = [
      for (final row in readRows('attempts'))
        PracticeAttemptsCompanion.insert(
          id: Value(_reqInt(row, 'id')),
          mode: _reqString(row, 'mode'),
          paperId: _reqString(row, 'paperId'),
          unitId: Value(_optString(row, 'unitId')),
          status: _reqString(row, 'status'),
          timerMode: _reqString(row, 'timerMode'),
          timeLimitSeconds: Value(_optInt(row, 'timeLimitSeconds')),
          elapsedSeconds: Value(_optNumAsInt(row, 'elapsedSeconds') ?? 0),
          objectiveScore: Value(_optNumAsDouble(row, 'objectiveScore')),
          objectiveMaxScore: Value(
            _optNumAsDouble(row, 'objectiveMaxScore') ?? 0.0,
          ),
          subjectiveScore: Value(_optNumAsDouble(row, 'subjectiveScore')),
          subjectiveMaxScore: Value(
            _optNumAsDouble(row, 'subjectiveMaxScore') ?? 0.0,
          ),
          totalObjectiveCount: Value(
            _optNumAsInt(row, 'totalObjectiveCount') ?? 0,
          ),
          correctObjectiveCount: Value(
            _optNumAsInt(row, 'correctObjectiveCount') ?? 0,
          ),
          startedAt: _reqInt(row, 'startedAt'),
          updatedAt: _reqInt(row, 'updatedAt'),
          submittedAt: Value(_optInt(row, 'submittedAt')),
        ),
    ];

    final answers = [
      for (final row in readRows('answers'))
        AttemptAnswersCompanion.insert(
          attemptId: _reqInt(row, 'attemptId'),
          questionKey: _reqString(row, 'questionKey'),
          unitId: _reqString(row, 'unitId'),
          answerText: Value(_optString(row, 'answerText') ?? ''),
          isFlagged: Value(_optBool(row, 'isFlagged') ?? false),
          isCorrect: Value(_optBool(row, 'isCorrect')),
          awardedScore: Value(_optNumAsDouble(row, 'awardedScore')),
          scoreSource: Value(_optString(row, 'scoreSource')),
          updatedAt: _reqInt(row, 'updatedAt'),
        ),
    ];

    final wrongBook = [
      for (final row in readRows('wrongBook'))
        WrongBookEntriesCompanion.insert(
          questionKey: _reqString(row, 'questionKey'),
          paperId: _reqString(row, 'paperId'),
          unitId: _reqString(row, 'unitId'),
          examType: _reqString(row, 'examType'),
          year: _reqInt(row, 'year'),
          sectionKind: _reqString(row, 'sectionKind'),
          questionNumber: _reqInt(row, 'questionNumber'),
          wrongCount: Value(_optNumAsInt(row, 'wrongCount') ?? 1),
          lastWrongAnswer: Value(_optString(row, 'lastWrongAnswer') ?? ''),
          lastWrongAt: _reqInt(row, 'lastWrongAt'),
          status: Value(_optString(row, 'status') ?? 'active'),
          masteredAt: Value(_optInt(row, 'masteredAt')),
          userNote: Value(_optString(row, 'userNote') ?? ''),
        ),
    ];

    final aiExplanations = [
      for (final row in readRows('aiExplanations'))
        AiExplanationsCompanion.insert(
          cacheKey: _reqString(row, 'cacheKey'),
          kind: _reqString(row, 'kind'),
          questionKey: _reqString(row, 'questionKey'),
          modelName: _reqString(row, 'modelName'),
          contentMarkdown: _reqString(row, 'contentMarkdown'),
          suggestedScore: Value(_optNumAsDouble(row, 'suggestedScore')),
          createdAt: _reqInt(row, 'createdAt'),
        ),
    ];

    final settings = [
      for (final row in readRows('settings'))
        PracticeSettingsRowsCompanion.insert(
          key: _reqString(row, 'key'),
          value: _reqString(row, 'value'),
        ),
    ];

    return PracticeBackupDocument._(
      attempts: attempts,
      answers: answers,
      wrongBook: wrongBook,
      aiExplanations: aiExplanations,
      settings: settings,
    );
  }
}

String _reqString(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value is! String) {
    throw FormatException('练习备份字段 $key 无效。');
  }
  return value;
}

String? _optString(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value == null) return null;
  if (value is! String) {
    throw FormatException('练习备份字段 $key 无效。');
  }
  return value;
}

int _reqInt(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value is! int) {
    throw FormatException('练习备份字段 $key 无效。');
  }
  return value;
}

int? _optInt(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value == null) return null;
  if (value is! int) {
    throw FormatException('练习备份字段 $key 无效。');
  }
  return value;
}

int? _optNumAsInt(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value == null) return null;
  if (value is! num) {
    throw FormatException('练习备份字段 $key 无效。');
  }
  return value.toInt();
}

double? _optNumAsDouble(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value == null) return null;
  if (value is! num) {
    throw FormatException('练习备份字段 $key 无效。');
  }
  return value.toDouble();
}

bool? _optBool(Map<String, dynamic> row, String key) {
  final value = row[key];
  if (value == null) return null;
  if (value is! bool) {
    throw FormatException('练习备份字段 $key 无效。');
  }
  return value;
}
