import 'package:drift/drift.dart';

class ReadingArticles extends Table {
  @override
  String get tableName => 'reading_articles';

  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get content => text()();
  TextColumn get sourceType => text()();
  TextColumn get sourceName => text().nullable()();
  TextColumn get author => text().nullable()();
  TextColumn get publishedAt => text().nullable()();
  TextColumn get summary => text().nullable()();
  TextColumn get siteName => text().nullable()();
  IntColumn get wordCount => integer().withDefault(const Constant(0))();
  TextColumn get difficulty => text().nullable()();
  TextColumn get folder => text().nullable()();
  TextColumn get tags => text().nullable()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();
  TextColumn get deletedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class ReadingProgressRows extends Table {
  @override
  String get tableName => 'reading_progress';

  TextColumn get articleId =>
      text().references(ReadingArticles, #id, onDelete: KeyAction.cascade)();
  IntColumn get paragraphIndex => integer().withDefault(const Constant(0))();
  RealColumn get percent => real().withDefault(const Constant(0))();
  TextColumn get updatedAt => text()();
  TextColumn get completedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {articleId};
}

class ReadingAnnotations extends Table {
  @override
  String get tableName => 'reading_annotations';

  TextColumn get id => text()();
  TextColumn get articleId =>
      text().references(ReadingArticles, #id, onDelete: KeyAction.cascade)();
  IntColumn get paragraphIndex => integer()();
  TextColumn get kind => text()();
  TextColumn get selectedText => text().nullable()();
  TextColumn get note => text().nullable()();
  TextColumn get meaning => text().nullable()();
  TextColumn get color => text().nullable()();
  IntColumn get startOffset => integer().nullable()();
  IntColumn get endOffset => integer().nullable()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {id};
}

class ReadingSavedWords extends Table {
  @override
  String get tableName => 'reading_saved_words';

  TextColumn get id => text()();
  TextColumn get articleId => text().nullable().references(
    ReadingArticles,
    #id,
    onDelete: KeyAction.setNull,
  )();
  TextColumn get sourceType =>
      text().withDefault(const Constant('reading'))();
  TextColumn get sourceId => text().nullable()();
  TextColumn get sourceTitle => text().nullable()();
  TextColumn get wordId => text().nullable()();
  TextColumn get lemma => text()();
  TextColumn get definition => text()();
  TextColumn get pronunciation => text().nullable()();
  TextColumn get contextMeaning => text().nullable()();
  TextColumn get note => text().nullable()();
  TextColumn get sentence => text()();
  TextColumn get sentenceTranslation => text().nullable()();
  IntColumn get paragraphIndex => integer()();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class ReadingDailyStatsRows extends Table {
  @override
  String get tableName => 'reading_daily_stats';

  TextColumn get date => text()();
  IntColumn get activeSeconds => integer().withDefault(const Constant(0))();
  IntColumn get wordsRead => integer().withDefault(const Constant(0))();
  IntColumn get articlesCompleted => integer().withDefault(const Constant(0))();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {date};
}

class ReadingAiCacheRows extends Table {
  @override
  String get tableName => 'reading_ai_cache';

  TextColumn get key => text()();
  TextColumn get kind => text()();
  TextColumn get content => text()();
  TextColumn get createdAt => text()();

  @override
  Set<Column> get primaryKey => {key};
}

class ReadingSettingsRows extends Table {
  @override
  String get tableName => 'reading_settings';

  TextColumn get key => text()();
  TextColumn get value => text()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {key};
}

class ReadingCustomFeeds extends Table {
  @override
  String get tableName => 'reading_custom_feeds';

  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get feedUrl => text()();
  TextColumn get siteUrl => text().nullable()();
  TextColumn get category => text().withDefault(const Constant('society'))();
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<Set<Column>> get uniqueKeys => [
    {feedUrl},
  ];
}

class WordLookupCacheRows extends Table {
  @override
  String get tableName => 'word_lookup_cache';

  TextColumn get key => text()();
  TextColumn get lemma => text()();
  TextColumn get definition => text()();
  TextColumn get pronunciation => text().nullable()();
  TextColumn get pronunciationUk => text().nullable()();
  TextColumn get pronunciationUs => text().nullable()();
  TextColumn get partOfSpeech =>
      text().withDefault(const Constant('other'))();
  TextColumn get example => text().nullable()();
  TextColumn get exampleTranslation => text().nullable()();
  TextColumn get englishDefinition => text().nullable()();
  TextColumn get examTags => text().nullable()();
  IntColumn get collinsStars => integer().withDefault(const Constant(0))();
  BoolColumn get isOxford3000 =>
      boolean().withDefault(const Constant(false))();
  TextColumn get wordForms => text().nullable()();
  TextColumn get examples => text().nullable()();
  TextColumn get source => text()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column> get primaryKey => {key};
}
