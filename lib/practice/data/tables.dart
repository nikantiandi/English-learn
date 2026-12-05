import 'package:drift/drift.dart';

@DataClassName('PracticeAttemptRow')
class PracticeAttempts extends Table {
  @override
  String get tableName => 'practice_attempts';

  IntColumn get id => integer().autoIncrement()();
  TextColumn get mode => text()();
  TextColumn get paperId => text()();
  TextColumn get unitId => text().nullable()();
  TextColumn get status => text()();
  TextColumn get timerMode => text()();
  IntColumn get timeLimitSeconds => integer().nullable()();
  IntColumn get elapsedSeconds => integer().withDefault(const Constant(0))();
  RealColumn get objectiveScore => real().nullable()();
  RealColumn get objectiveMaxScore => real().withDefault(const Constant(0.0))();
  RealColumn get subjectiveScore => real().nullable()();
  RealColumn get subjectiveMaxScore =>
      real().withDefault(const Constant(0.0))();
  IntColumn get totalObjectiveCount =>
      integer().withDefault(const Constant(0))();
  IntColumn get correctObjectiveCount =>
      integer().withDefault(const Constant(0))();
  IntColumn get startedAt => integer()();
  IntColumn get updatedAt => integer()();
  IntColumn get submittedAt => integer().nullable()();
}

@DataClassName('AttemptAnswerRow')
class AttemptAnswers extends Table {
  @override
  String get tableName => 'attempt_answers';

  IntColumn get attemptId => integer().references(
    PracticeAttempts,
    #id,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get questionKey => text()();
  TextColumn get unitId => text()();
  TextColumn get answerText => text().withDefault(const Constant(''))();
  BoolColumn get isFlagged => boolean().withDefault(const Constant(false))();
  BoolColumn get isCorrect => boolean().nullable()();
  RealColumn get awardedScore => real().nullable()();
  TextColumn get scoreSource => text().nullable()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {attemptId, questionKey};
}

@DataClassName('WrongBookEntryRow')
class WrongBookEntries extends Table {
  @override
  String get tableName => 'wrong_book_entries';

  TextColumn get questionKey => text()();
  TextColumn get paperId => text()();
  TextColumn get unitId => text()();
  TextColumn get examType => text()();
  IntColumn get year => integer()();
  TextColumn get sectionKind => text()();
  IntColumn get questionNumber => integer()();
  IntColumn get wrongCount => integer().withDefault(const Constant(1))();
  TextColumn get lastWrongAnswer => text().withDefault(const Constant(''))();
  IntColumn get lastWrongAt => integer()();
  TextColumn get status => text().withDefault(const Constant('active'))();
  IntColumn get masteredAt => integer().nullable()();
  TextColumn get userNote => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {questionKey};
}

@DataClassName('AiExplanationRow')
class AiExplanations extends Table {
  @override
  String get tableName => 'ai_explanations';

  TextColumn get cacheKey => text()();
  TextColumn get kind => text()();
  TextColumn get questionKey => text()();
  TextColumn get modelName => text()();
  TextColumn get contentMarkdown => text()();
  RealColumn get suggestedScore => real().nullable()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {cacheKey};
}

@DataClassName('PracticeSettingsRow')
class PracticeSettingsRows extends Table {
  @override
  String get tableName => 'practice_settings';

  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}
