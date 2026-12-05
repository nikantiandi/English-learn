import 'local_date.dart';

enum CurriculumState {
  unseen,
  learning,
  learned,
  relearning,
  suspended,
  known,
  mastered,
}

enum FsrsState { newCard, learning, review, relearning }

enum Rating { again, hard, good }

extension RatingX on Rating {
  /// 复习界面上用户看到的三档。
  String get reviewLabel => switch (this) {
    Rating.good => '认识',
    Rating.hard => '模糊',
    Rating.again => '忘记了',
  };

  String get reviewHint => switch (this) {
    Rating.good => '瞬间想起词义',
    Rating.hard => '想了一下才想起',
    Rating.again => '完全没印象',
  };

  /// 严重度排序：again(0) < hard(1) < good(2)。
  int get severityOrder => switch (this) {
    Rating.again => 0,
    Rating.hard => 1,
    Rating.good => 2,
  };
}

Rating worstRating(Rating a, Rating b) {
  return a.severityOrder <= b.severityOrder ? a : b;
}

/// 新词挑选顺序。
enum WordOrderMode { sequential, shuffled, frequency }

extension WordOrderModeX on WordOrderMode {
  String get label => switch (this) {
    WordOrderMode.sequential => '词书顺序',
    WordOrderMode.shuffled => '乱序学习',
    WordOrderMode.frequency => '词频优先',
  };

  String get description => switch (this) {
    WordOrderMode.sequential => '按导入词书的原始顺序依次学习',
    WordOrderMode.shuffled => '打散字母顺序，避免同字母词扎堆',
    WordOrderMode.frequency => '优先学高频词（无词频数据时退回词书顺序）',
  };
}

enum QuestionType {
  meaningChoice,
  delayedRecall,
  finalTest,
  wordToMeaning,
  lemmaRecall,
  spelling,
}

extension QuestionTypeX on QuestionType {
  /// 看词想义：给英文，回忆中文。
  bool get isWordToMeaning =>
      this == QuestionType.wordToMeaning ||
      this == QuestionType.delayedRecall ||
      this == QuestionType.finalTest;

  /// 看义想词：给中文，回忆英文。
  bool get isMeaningToWord =>
      this == QuestionType.lemmaRecall || this == QuestionType.spelling;
}

enum SessionKind { learn, review }

enum SessionStatus { active, completed, abandoned }

class Word {
  const Word({
    required this.id,
    required this.lemma,
    required this.normalizedLemma,
    this.pronunciation,
    required this.partOfSpeech,
    this.frequencyRank,
    required this.sourceId,
    required this.contentLicense,
  });

  final String id;
  final String lemma;
  final String normalizedLemma;
  final String? pronunciation;
  final String partOfSpeech;
  final int? frequencyRank;
  final String sourceId;
  final String contentLicense;
}

class Sense {
  const Sense({
    required this.id,
    required this.wordId,
    required this.definition,
    this.partOfSpeech,
    this.example,
    this.exampleTranslation,
    this.senseRank = 1,
  });

  final String id;
  final String wordId;
  final String definition;
  final String? partOfSpeech;
  final String? example;
  final String? exampleTranslation;
  final int senseRank;
}

class Deck {
  const Deck({
    required this.id,
    required this.name,
    this.description,
    this.isBuiltin = false,
    this.sourceId,
    this.license,
  });

  final String id;
  final String name;
  final String? description;
  final bool isBuiltin;
  final String? sourceId;
  final String? license;
}

class VocabularySettings {
  const VocabularySettings({
    required this.dailyNewGoal,
    required this.learnBatchSize,
    required this.reviewBatchSize,
    required this.desiredRetention,
    required this.dailyMinuteBudget,
    required this.learnSpellingEnabled,
    required this.reviewSpellingEnabled,
    required this.reviewMeaningChoiceEnabled,
    required this.autoMasterSuggestion,
    this.dailyReviewLimit = 0,
    this.budgetLimitEnabled = false,
    this.wordOrder = WordOrderMode.sequential,
    this.autoPlayPronunciation = false,
  });

  const VocabularySettings.defaults()
    : this(
        dailyNewGoal: 10,
        learnBatchSize: 10,
        reviewBatchSize: 20,
        desiredRetention: 0.90,
        dailyMinuteBudget: 15,
        learnSpellingEnabled: false,
        reviewSpellingEnabled: true,
        reviewMeaningChoiceEnabled: true,
        autoMasterSuggestion: true,
        dailyReviewLimit: 0,
        budgetLimitEnabled: false,
        wordOrder: WordOrderMode.sequential,
        autoPlayPronunciation: false,
      );

  final int dailyNewGoal;
  final int learnBatchSize;
  final int reviewBatchSize;
  final double desiredRetention;
  final int dailyMinuteBudget;
  final bool learnSpellingEnabled;
  final bool reviewSpellingEnabled;
  final bool reviewMeaningChoiceEnabled;
  final bool autoMasterSuggestion;

  /// 每日复习上限（0 表示不限），用于逾期积压时控制每日复习负担。
  final int dailyReviewLimit;

  /// 是否按 [dailyMinuteBudget] 自动限制每日新词数。默认关闭，避免隐藏预算锁死新词。
  final bool budgetLimitEnabled;

  /// 新词挑选顺序（词书顺序 / 乱序 / 词频优先）。
  final WordOrderMode wordOrder;

  /// 切换到新卡片时是否自动朗读发音。
  final bool autoPlayPronunciation;

  VocabularySettings copyWith({
    int? dailyNewGoal,
    int? learnBatchSize,
    int? reviewBatchSize,
    double? desiredRetention,
    int? dailyMinuteBudget,
    bool? learnSpellingEnabled,
    bool? reviewSpellingEnabled,
    bool? reviewMeaningChoiceEnabled,
    bool? autoMasterSuggestion,
    int? dailyReviewLimit,
    bool? budgetLimitEnabled,
    WordOrderMode? wordOrder,
    bool? autoPlayPronunciation,
  }) {
    return VocabularySettings(
      dailyNewGoal: dailyNewGoal ?? this.dailyNewGoal,
      learnBatchSize: learnBatchSize ?? this.learnBatchSize,
      reviewBatchSize: reviewBatchSize ?? this.reviewBatchSize,
      desiredRetention: desiredRetention ?? this.desiredRetention,
      dailyMinuteBudget: dailyMinuteBudget ?? this.dailyMinuteBudget,
      learnSpellingEnabled: learnSpellingEnabled ?? this.learnSpellingEnabled,
      reviewSpellingEnabled:
          reviewSpellingEnabled ?? this.reviewSpellingEnabled,
      reviewMeaningChoiceEnabled:
          reviewMeaningChoiceEnabled ?? this.reviewMeaningChoiceEnabled,
      autoMasterSuggestion: autoMasterSuggestion ?? this.autoMasterSuggestion,
      dailyReviewLimit: dailyReviewLimit ?? this.dailyReviewLimit,
      budgetLimitEnabled: budgetLimitEnabled ?? this.budgetLimitEnabled,
      wordOrder: wordOrder ?? this.wordOrder,
      autoPlayPronunciation:
          autoPlayPronunciation ?? this.autoPlayPronunciation,
    );
  }
}

class WordProgress {
  const WordProgress({
    required this.wordId,
    this.curriculumState = CurriculumState.unseen,
    this.consecutiveCorrect = 0,
    this.streakDays = const <LocalDate>[],
    this.baseLearningCompleteAt,
    this.firstIntroducedAt,
    this.lastReviewedAt,
    this.dueAt,
    this.dueDate,
    this.intervalDays = 0,
    this.fsrsStability,
    this.fsrsDifficulty,
    this.fsrsState = FsrsState.newCard,
    this.fsrsStep = 0,
    this.fsrsReps = 0,
    this.fsrsLapses = 0,
    this.reviewCount = 0,
    this.lapseCount = 0,
    this.lastRating,
    this.elapsedDaysAtReview,
    this.desiredRetention = 0.90,
    this.masteredAt,
    this.suspendedAt,
    required this.updatedAt,
  });

  final String wordId;
  final CurriculumState curriculumState;
  final int consecutiveCorrect;
  final List<LocalDate> streakDays;
  final DateTime? baseLearningCompleteAt;
  final DateTime? firstIntroducedAt;
  final DateTime? lastReviewedAt;
  final DateTime? dueAt;
  final LocalDate? dueDate;
  final int intervalDays;
  final double? fsrsStability;
  final double? fsrsDifficulty;
  final FsrsState fsrsState;
  final int fsrsStep;
  final int fsrsReps;
  final int fsrsLapses;
  final int reviewCount;
  final int lapseCount;
  final Rating? lastRating;
  final double? elapsedDaysAtReview;
  final double desiredRetention;
  final DateTime? masteredAt;
  final DateTime? suspendedAt;
  final DateTime updatedAt;

  WordProgress copyWith({
    CurriculumState? curriculumState,
    int? consecutiveCorrect,
    List<LocalDate>? streakDays,
    DateTime? baseLearningCompleteAt,
    DateTime? firstIntroducedAt,
    DateTime? lastReviewedAt,
    DateTime? dueAt,
    LocalDate? dueDate,
    int? intervalDays,
    double? fsrsStability,
    double? fsrsDifficulty,
    FsrsState? fsrsState,
    int? fsrsStep,
    int? fsrsReps,
    int? fsrsLapses,
    int? reviewCount,
    int? lapseCount,
    Rating? lastRating,
    double? elapsedDaysAtReview,
    double? desiredRetention,
    DateTime? masteredAt,
    DateTime? suspendedAt,
    DateTime? updatedAt,

    /// `copyWith` 无法用 null 表达「清空」，掌握、标熟或重置词条时显式清掉对应字段。
    bool clearDueAt = false,
    bool clearDueDate = false,
    bool clearMasteredAt = false,
    bool clearSuspendedAt = false,
    bool clearFsrs = false,
    bool clearBaseLearningCompleteAt = false,
    bool clearFirstIntroducedAt = false,
    bool clearLastReviewedAt = false,
    bool clearLastRating = false,
    bool clearElapsedDays = false,
  }) {
    return WordProgress(
      wordId: wordId,
      curriculumState: curriculumState ?? this.curriculumState,
      consecutiveCorrect: consecutiveCorrect ?? this.consecutiveCorrect,
      streakDays: streakDays ?? this.streakDays,
      baseLearningCompleteAt: clearBaseLearningCompleteAt
          ? null
          : baseLearningCompleteAt ?? this.baseLearningCompleteAt,
      firstIntroducedAt: clearFirstIntroducedAt
          ? null
          : firstIntroducedAt ?? this.firstIntroducedAt,
      lastReviewedAt: clearLastReviewedAt
          ? null
          : lastReviewedAt ?? this.lastReviewedAt,
      dueAt: clearDueAt ? null : dueAt ?? this.dueAt,
      dueDate: clearDueDate ? null : dueDate ?? this.dueDate,
      intervalDays: intervalDays ?? this.intervalDays,
      fsrsStability: clearFsrs ? null : fsrsStability ?? this.fsrsStability,
      fsrsDifficulty: clearFsrs ? null : fsrsDifficulty ?? this.fsrsDifficulty,
      fsrsState: fsrsState ?? this.fsrsState,
      fsrsStep: fsrsStep ?? this.fsrsStep,
      fsrsReps: fsrsReps ?? this.fsrsReps,
      fsrsLapses: fsrsLapses ?? this.fsrsLapses,
      reviewCount: reviewCount ?? this.reviewCount,
      lapseCount: lapseCount ?? this.lapseCount,
      lastRating: clearLastRating ? null : lastRating ?? this.lastRating,
      elapsedDaysAtReview: clearElapsedDays
          ? null
          : elapsedDaysAtReview ?? this.elapsedDaysAtReview,
      desiredRetention: desiredRetention ?? this.desiredRetention,
      masteredAt: clearMasteredAt ? null : masteredAt ?? this.masteredAt,
      suspendedAt: clearSuspendedAt ? null : suspendedAt ?? this.suspendedAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'wordId': wordId,
      'curriculumState': curriculumState.name,
      'consecutiveCorrect': consecutiveCorrect,
      'streakDays': streakDays.map((d) => d.toString()).toList(),
      'baseLearningCompleteAt': baseLearningCompleteAt?.toIso8601String(),
      'firstIntroducedAt': firstIntroducedAt?.toIso8601String(),
      'lastReviewedAt': lastReviewedAt?.toIso8601String(),
      'dueAt': dueAt?.toIso8601String(),
      'dueDate': dueDate?.toString(),
      'intervalDays': intervalDays,
      'fsrsStability': fsrsStability,
      'fsrsDifficulty': fsrsDifficulty,
      'fsrsState': fsrsState.name,
      'fsrsStep': fsrsStep,
      'fsrsReps': fsrsReps,
      'fsrsLapses': fsrsLapses,
      'reviewCount': reviewCount,
      'lapseCount': lapseCount,
      'lastRating': lastRating?.name,
      'elapsedDaysAtReview': elapsedDaysAtReview,
      'desiredRetention': desiredRetention,
      'masteredAt': masteredAt?.toIso8601String(),
      'suspendedAt': suspendedAt?.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  factory WordProgress.fromJson(Map<String, dynamic> json) {
    DateTime? readDate(Object? value) {
      if (value is! String || value.isEmpty) return null;
      return DateTime.parse(value).toUtc();
    }

    T? readEnum<T extends Enum>(List<T> values, Object? raw) {
      if (raw is! String) return null;
      for (final value in values) {
        if (value.name == raw) return value;
      }
      return null;
    }

    return WordProgress(
      wordId: json['wordId'] as String,
      curriculumState:
          readEnum(CurriculumState.values, json['curriculumState']) ??
          CurriculumState.unseen,
      consecutiveCorrect: (json['consecutiveCorrect'] as num?)?.toInt() ?? 0,
      streakDays: (json['streakDays'] as List<dynamic>? ?? const [])
          .map((raw) => LocalDate.tryParse(raw as String?))
          .whereType<LocalDate>()
          .toList(growable: false),
      baseLearningCompleteAt: readDate(json['baseLearningCompleteAt']),
      firstIntroducedAt: readDate(json['firstIntroducedAt']),
      lastReviewedAt: readDate(json['lastReviewedAt']),
      dueAt: readDate(json['dueAt']),
      dueDate: LocalDate.tryParse(json['dueDate'] as String?),
      intervalDays: (json['intervalDays'] as num?)?.toInt() ?? 0,
      fsrsStability: (json['fsrsStability'] as num?)?.toDouble(),
      fsrsDifficulty: (json['fsrsDifficulty'] as num?)?.toDouble(),
      fsrsState:
          readEnum(FsrsState.values, json['fsrsState']) ?? FsrsState.newCard,
      fsrsStep: (json['fsrsStep'] as num?)?.toInt() ?? 0,
      fsrsReps: (json['fsrsReps'] as num?)?.toInt() ?? 0,
      fsrsLapses: (json['fsrsLapses'] as num?)?.toInt() ?? 0,
      reviewCount: (json['reviewCount'] as num?)?.toInt() ?? 0,
      lapseCount: (json['lapseCount'] as num?)?.toInt() ?? 0,
      lastRating: readEnum(Rating.values, json['lastRating']),
      elapsedDaysAtReview: (json['elapsedDaysAtReview'] as num?)?.toDouble(),
      desiredRetention: (json['desiredRetention'] as num?)?.toDouble() ?? 0.90,
      masteredAt: readDate(json['masteredAt']),
      suspendedAt: readDate(json['suspendedAt']),
      updatedAt:
          readDate(json['updatedAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

class StudyEventRecord {
  const StudyEventRecord({
    required this.id,
    required this.wordId,
    required this.eventType,
    required this.createdAt,
    this.sessionId,
    this.questionType,
    this.wasCorrect,
    this.rating,
    this.hintUsed = false,
    this.responseMs,
    this.payloadJson,
  });

  final String id;
  final String wordId;
  final String eventType;
  final DateTime createdAt;
  final String? sessionId;
  final QuestionType? questionType;
  final bool? wasCorrect;
  final Rating? rating;
  final bool hintUsed;
  final int? responseMs;
  final String? payloadJson;
}

class StudySessionRecord {
  const StudySessionRecord({
    required this.id,
    required this.kind,
    required this.status,
    required this.startedAt,
    required this.queueJson,
    required this.cursor,
    this.deckId,
    this.finishedAt,
    this.targetCount = 0,
    this.batchSize,
    this.summaryJson,
  });

  final String id;
  final SessionKind kind;
  final SessionStatus status;
  final DateTime startedAt;
  final String queueJson;
  final int cursor;
  final String? deckId;
  final DateTime? finishedAt;
  final int targetCount;
  final int? batchSize;
  final String? summaryJson;
}
