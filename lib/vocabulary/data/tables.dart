import 'package:drift/drift.dart';

@DataClassName('WordRow')
class Words extends Table {
  @override
  String get tableName => 'words';

  TextColumn get id => text()();
  TextColumn get lemma => text()();
  TextColumn get normalizedLemma => text().unique()();
  TextColumn get pronunciation => text().nullable()();
  TextColumn get partOfSpeech => text()();
  IntColumn get frequencyRank => integer().nullable()();
  TextColumn get sourceId => text()();
  TextColumn get contentLicense => text()();
  TextColumn get createdAt => text()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SenseRow')
class Senses extends Table {
  @override
  String get tableName => 'senses';

  TextColumn get id => text()();
  TextColumn get wordId =>
      text().references(Words, #id, onDelete: KeyAction.cascade)();
  TextColumn get language => text().withDefault(const Constant('zh'))();
  TextColumn get definition => text()();
  TextColumn get partOfSpeech => text().nullable()();
  TextColumn get example => text().nullable()();
  TextColumn get exampleTranslation => text().nullable()();
  IntColumn get senseRank => integer().withDefault(const Constant(1))();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('WordRelationRow')
class WordRelations extends Table {
  @override
  String get tableName => 'word_relations';

  TextColumn get fromWordId =>
      text().references(Words, #id, onDelete: KeyAction.cascade)();
  TextColumn get toWordId =>
      text().references(Words, #id, onDelete: KeyAction.cascade)();
  TextColumn get relationType => text()();
  RealColumn get confidence => real().nullable()();

  @override
  Set<Column> get primaryKey => {fromWordId, toWordId, relationType};
}

@DataClassName('DeckRow')
class Decks extends Table {
  @override
  String get tableName => 'decks';

  TextColumn get id => text()();
  TextColumn get name => text()();
  TextColumn get description => text().nullable()();
  BoolColumn get isBuiltin => boolean().withDefault(const Constant(false))();
  TextColumn get sourceId => text().nullable()();
  TextColumn get license => text().nullable()();
  TextColumn get createdAt => text()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('DeckWordRow')
class DeckWords extends Table {
  @override
  String get tableName => 'deck_words';

  TextColumn get deckId =>
      text().references(Decks, #id, onDelete: KeyAction.cascade)();
  TextColumn get wordId =>
      text().references(Words, #id, onDelete: KeyAction.cascade)();
  IntColumn get position => integer()();

  @override
  Set<Column> get primaryKey => {deckId, wordId};
}

@DataClassName('WordProgressRow')
class WordProgressRows extends Table {
  @override
  String get tableName => 'word_progress';

  TextColumn get userId => text().withDefault(const Constant('local'))();
  TextColumn get wordId =>
      text().references(Words, #id, onDelete: KeyAction.cascade)();
  TextColumn get curriculumState =>
      text().withDefault(const Constant('unseen'))();
  IntColumn get consecutiveCorrect =>
      integer().withDefault(const Constant(0))();
  TextColumn get streakDayKeys => text().withDefault(const Constant('[]'))();
  TextColumn get baseLearningCompleteAt => text().nullable()();
  TextColumn get firstIntroducedAt => text().nullable()();
  TextColumn get lastReviewedAt => text().nullable()();
  TextColumn get dueAt => text().nullable()();
  TextColumn get dueDate => text().nullable()();
  IntColumn get intervalDays => integer().withDefault(const Constant(0))();
  RealColumn get fsrsStability => real().nullable()();
  RealColumn get fsrsDifficulty => real().nullable()();
  TextColumn get fsrsState => text().withDefault(const Constant('newCard'))();
  IntColumn get fsrsStep => integer().withDefault(const Constant(0))();
  IntColumn get fsrsReps => integer().withDefault(const Constant(0))();
  IntColumn get fsrsLapses => integer().withDefault(const Constant(0))();
  IntColumn get reviewCount => integer().withDefault(const Constant(0))();
  IntColumn get lapseCount => integer().withDefault(const Constant(0))();
  TextColumn get lastRating => text().nullable()();
  RealColumn get elapsedDaysAtReview => real().nullable()();
  RealColumn get desiredRetention => real().withDefault(const Constant(0.90))();
  TextColumn get masteredAt => text().nullable()();
  TextColumn get suspendedAt => text().nullable()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {userId, wordId};
}

@DataClassName('StudyEventRow')
class StudyEvents extends Table {
  @override
  String get tableName => 'study_events';

  TextColumn get id => text()();
  TextColumn get userId => text().withDefault(const Constant('local'))();
  TextColumn get wordId => text().withDefault(const Constant(''))();
  TextColumn get sessionId => text().nullable()();
  TextColumn get eventType => text()();
  TextColumn get questionType => text().nullable()();
  BoolColumn get wasCorrect => boolean().nullable()();
  TextColumn get rating => text().nullable()();
  BoolColumn get hintUsed => boolean().withDefault(const Constant(false))();
  IntColumn get responseMs => integer().nullable()();
  TextColumn get fsrsModelVersion => text().nullable()();
  TextColumn get fsrsParametersId => text().nullable()();
  TextColumn get createdAt => text()();
  TextColumn get voidedAt => text().nullable()();
  TextColumn get payloadJson => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('StudySessionRow')
class StudySessions extends Table {
  @override
  String get tableName => 'study_sessions';

  TextColumn get id => text()();
  TextColumn get kind => text()();
  TextColumn get deckId => text().nullable()();
  TextColumn get startedAt => text()();
  TextColumn get finishedAt => text().nullable()();
  TextColumn get status => text().withDefault(const Constant('active'))();
  IntColumn get targetCount => integer().withDefault(const Constant(0))();
  IntColumn get batchSize => integer().nullable()();
  TextColumn get queueJson => text().withDefault(const Constant('[]'))();
  IntColumn get cursor => integer().withDefault(const Constant(0))();
  TextColumn get summaryJson => text().nullable()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('SettingRow')
class Settings extends Table {
  @override
  String get tableName => 'settings';

  TextColumn get key => text()();
  TextColumn get value => text()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {key};
}

@DataClassName('ImportRow')
class Imports extends Table {
  @override
  String get tableName => 'imports';

  TextColumn get id => text()();
  TextColumn get deckId => text()();
  TextColumn get fileName => text()();
  TextColumn get format => text()();
  TextColumn get importedAt => text()();
  IntColumn get wordCount => integer()();
  IntColumn get skippedCount => integer()();
  TextColumn get warningsJson => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}
