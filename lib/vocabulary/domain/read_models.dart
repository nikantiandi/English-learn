import 'local_date.dart';
import 'models.dart';

class DeckCounts {
  const DeckCounts({
    required this.total,
    required this.unseen,
    required this.learning,
    required this.learned,
    required this.relearning,
    required this.suspended,
    required this.known,
    required this.mastered,
  });

  final int total;
  final int unseen;
  final int learning;
  final int learned;
  final int relearning;
  final int suspended;
  final int known;
  final int mastered;
}

/// 词书列表用的轻量统计，供切换器与词书管理直接展示。
class DeckSummary {
  const DeckSummary({
    required this.deck,
    required this.total,
    required this.learned,
    required this.mastered,
    required this.due,
  });

  final Deck deck;
  final int total;

  /// 已完成基础学习（含标熟、已掌握）的词数。
  final int learned;
  final int mastered;
  final int due;

  String get id => deck.id;
  String get name => deck.name;

  double get progress => total == 0 ? 0 : learned / total;
}

class WordListItem {
  const WordListItem({
    required this.id,
    required this.lemma,
    required this.partOfSpeech,
    required this.state,
    this.pronunciation,
    this.primaryDefinition,
    this.dueDate,
  });

  final String id;
  final String lemma;
  final String partOfSpeech;
  final CurriculumState state;
  final String? pronunciation;
  final String? primaryDefinition;
  final LocalDate? dueDate;
}

class WordDetail {
  const WordDetail({
    required this.word,
    required this.senses,
    required this.family,
    this.progress,
  });

  final Word word;
  final List<Sense> senses;
  final List<Word> family;
  final WordProgress? progress;
}

/// 未来单日待复习量预测，用于今日页柱状图与 FSRS 负载平滑。
class DailyDueForecast {
  const DailyDueForecast({
    required this.date,
    required this.count,
    this.isToday = false,
  });

  final LocalDate date;
  final int count;
  final bool isToday;
}

class TodaySummary {
  const TodaySummary({
    required this.introducedToday,
    required this.dailyNewGoal,
    required this.dueCount,
    required this.learnedCount,
    required this.masteredCount,
    required this.streakDays,
    required this.accuracy7d,
    this.accuracy7dSamples = 0,
    this.completedToday = 0,
    this.reviewedToday = 0,
    this.knownCount = 0,
    this.unseenCount = 0,
    this.dailyReviewLimit = 0,
    this.forecast7d = const [],
  });

  final int introducedToday;
  final int dailyNewGoal;
  final int dueCount;
  final int learnedCount;
  final int masteredCount;
  final int streakDays;
  final double accuracy7d;

  /// 近 7 天参与统计的作答数。为 0 时正确率没有意义，界面上显示「—」。
  final int accuracy7dSamples;

  /// 今日真正完成基础学习的新词数。
  final int completedToday;

  /// 今日已复习的不同词数（用于配合每日复习上限显示进度）。
  final int reviewedToday;

  /// 标熟（斩词）的词数。
  final int knownCount;

  /// 当前词书剩余未学（unseen）词数。
  final int unseenCount;

  /// 每日复习上限（0 表示不限）。
  final int dailyReviewLimit;

  /// 未来 7 天（含今天，已逾期折算到今天）的待复习量预测。
  final List<DailyDueForecast> forecast7d;

  bool get hasAccuracy7d => accuracy7dSamples > 0;
}
