import 'dart:convert';

import '../curriculum.dart';
import '../local_date.dart';
import '../models.dart';
import 'learning_models.dart';

/// 复习题型的渐进升级规则（合意困难）：
///
/// * 首次复习 / 上次「忘记了」→ 看词想义 (`wordToMeaning`)；
/// * 上次「模糊」→ 四选一 (`meaningChoice`，若开启释义选择)；
/// * 上次「认识」：
///   - 间隔未满 14 天 → 看义想词 (`lemmaRecall`，若开启进阶/拼写)；
///   - 间隔满 14 天 → 看义拼写 (`spelling`，真正打字拼写，若开启拼写)。
///
/// 关闭两个开关后全部退回「看词想义」，方便快速刷词。
QuestionType reviewQuestionFor(
  Rating? lastRating, {
  int intervalDays = 0,
  bool meaningChoice = true,
  bool spelling = true,
}) {
  return switch (lastRating) {
    Rating.good when spelling && intervalDays >= 14 => QuestionType.spelling,
    Rating.good when spelling => QuestionType.lemmaRecall,
    Rating.hard when meaningChoice => QuestionType.meaningChoice,
    _ => QuestionType.wordToMeaning,
  };
}

class ReviewQueueItem {
  const ReviewQueueItem({
    required this.id,
    required this.wordId,
    required this.kind,
    this.options = const [],
    this.optionLemmas = const [],
    this.correctOptionIndex,
    this.submitted = false,
    this.selectedOptionIndex,
    this.typedAnswer,
    this.grade,
    this.skipped = false,
    this.isFiller = false,
  });

  final String id;
  final String wordId;
  final QuestionType kind;
  final List<String> options;

  /// 与 [options] 一一对应的英文词形，答错后显示。
  final List<String> optionLemmas;
  final int? correctOptionIndex;
  final bool submitted;
  final int? selectedOptionIndex;
  final String? typedAnswer;
  final Rating? grade;
  final bool skipped;

  /// 收尾阶段插入的穿插巩固卡，避免忘记的词紧挨着立刻再次出现。
  final bool isFiller;

  /// 四选一已经作答，且选错了。
  bool get answeredWrong {
    if (!submitted) return false;
    final correct = correctOptionIndex;
    if (correct == null) return false;
    return selectedOptionIndex != correct;
  }

  ReviewQueueItem copyWith({
    List<String>? optionLemmas,
    bool? submitted,
    int? selectedOptionIndex,
    String? typedAnswer,
    Rating? grade,
    bool? skipped,
    bool? isFiller,
  }) {
    return ReviewQueueItem(
      id: id,
      wordId: wordId,
      kind: kind,
      options: options,
      optionLemmas: optionLemmas ?? this.optionLemmas,
      correctOptionIndex: correctOptionIndex,
      submitted: submitted ?? this.submitted,
      selectedOptionIndex: selectedOptionIndex ?? this.selectedOptionIndex,
      typedAnswer: typedAnswer ?? this.typedAnswer,
      grade: grade ?? this.grade,
      skipped: skipped ?? this.skipped,
      isFiller: isFiller ?? this.isFiller,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'wordId': wordId,
    'kind': kind.name,
    'options': options,
    'optionLemmas': optionLemmas,
    'correctOptionIndex': correctOptionIndex,
    'submitted': submitted,
    'selectedOptionIndex': selectedOptionIndex,
    'typedAnswer': typedAnswer,
    'grade': grade?.name,
    'skipped': skipped,
    'isFiller': isFiller,
  };

  factory ReviewQueueItem.fromJson(Map<String, dynamic> json) {
    final kindName = json['kind'] as String? ?? '';
    final gradeName = json['grade'] as String?;
    return ReviewQueueItem(
      id: json['id'] as String,
      wordId: json['wordId'] as String,
      kind: QuestionType.values.firstWhere(
        (kind) => kind.name == kindName,
        orElse: () => QuestionType.wordToMeaning,
      ),
      options: (json['options'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(growable: false),
      optionLemmas: (json['optionLemmas'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(growable: false),
      correctOptionIndex: (json['correctOptionIndex'] as num?)?.toInt(),
      submitted: json['submitted'] as bool? ?? false,
      selectedOptionIndex: (json['selectedOptionIndex'] as num?)?.toInt(),
      typedAnswer: json['typedAnswer'] as String?,
      grade: gradeName == null
          ? null
          : Rating.values.firstWhere(
              (rating) => rating.name == gradeName,
              orElse: () => Rating.again,
            ),
      skipped: json['skipped'] as bool? ?? false,
      isFiller: json['isFiller'] as bool? ?? false,
    );
  }
}

/// 一个词在一次复习会话内的状态。
///
/// [firstGrade] 记录本轮首次作答的真实记忆表现：
/// 即使几分钟后重考通过，FSRS 排期仍按 [firstGrade] 与本次评级的最差值结算，
/// 杜绝「先忘后认反而间隔暴涨」的排期漏洞。
class ReviewWordState {
  const ReviewWordState({
    this.firstGrade,
    this.lastGrade,
    this.consecutiveFails = 0,
    this.exposures = 0,
  });

  final Rating? firstGrade;
  final Rating? lastGrade;
  final int consecutiveFails;
  final int exposures;

  Map<String, Object?> toJson() => {
    'firstGrade': firstGrade?.name,
    'lastGrade': lastGrade?.name,
    'consecutiveFails': consecutiveFails,
    'exposures': exposures,
  };

  factory ReviewWordState.fromJson(Map<String, dynamic> json) {
    Rating? readRating(Object? raw) {
      if (raw is! String) return null;
      return Rating.values.firstWhere(
        (rating) => rating.name == raw,
        orElse: () => Rating.again,
      );
    }

    return ReviewWordState(
      firstGrade: readRating(json['firstGrade']),
      lastGrade: readRating(json['lastGrade']),
      consecutiveFails: (json['consecutiveFails'] as num?)?.toInt() ?? 0,
      exposures: (json['exposures'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 一个词复习通过后的排期结果，供小结页展示。
class ReviewDoneEntry {
  const ReviewDoneEntry({
    required this.wordId,
    required this.grade,
    required this.intervalDays,
    required this.dueDate,
    required this.mastered,
    this.markedKnown = false,
  });

  final String wordId;
  final Rating grade;
  final int intervalDays;
  final LocalDate dueDate;
  final bool mastered;
  final bool markedKnown;

  Map<String, Object?> toJson() => {
    'wordId': wordId,
    'grade': grade.name,
    'intervalDays': intervalDays,
    'dueDate': dueDate.toString(),
    'mastered': mastered,
    'markedKnown': markedKnown,
  };

  factory ReviewDoneEntry.fromJson(Map<String, dynamic> json) {
    final gradeName = json['grade'] as String?;
    return ReviewDoneEntry(
      wordId: json['wordId'] as String,
      grade: Rating.values.firstWhere(
        (rating) => rating.name == gradeName,
        orElse: () => Rating.good,
      ),
      intervalDays: (json['intervalDays'] as num?)?.toInt() ?? 1,
      dueDate:
          LocalDate.tryParse(json['dueDate'] as String?) ??
          const LocalDate(1970, 1, 1),
      mastered: json['mastered'] as bool? ?? false,
      markedKnown: json['markedKnown'] as bool? ?? false,
    );
  }
}

class ReviewSessionPlan {
  const ReviewSessionPlan({
    required this.id,
    required this.deckId,
    required this.startedAt,
    required this.words,
    required this.queue,
    this.states = const {},
    this.done = const [],
    this.meaningChoiceEnabled = true,
    this.spellingEnabled = true,
  });

  final String id;
  final String deckId;
  final DateTime startedAt;
  final List<LearningWordSnapshot> words;

  /// 剩余待作答的卡片，队首即当前题。
  final List<ReviewQueueItem> queue;
  final Map<String, ReviewWordState> states;
  final List<ReviewDoneEntry> done;

  /// 本次复习是否启用四选一 / 拼写题，随会话一起持久化。
  final bool meaningChoiceEnabled;
  final bool spellingEnabled;

  int get targetCount => words.length;
  int get finishedCount => done.length;
  bool get isFinished => queue.isEmpty;
  double get progress => targetCount == 0 ? 0 : done.length / targetCount;

  ReviewSessionPlan copyWith({
    List<ReviewQueueItem>? queue,
    Map<String, ReviewWordState>? states,
    List<ReviewDoneEntry>? done,
  }) {
    return ReviewSessionPlan(
      id: id,
      deckId: deckId,
      startedAt: startedAt,
      words: words,
      queue: queue ?? this.queue,
      states: states ?? this.states,
      done: done ?? this.done,
      meaningChoiceEnabled: meaningChoiceEnabled,
      spellingEnabled: spellingEnabled,
    );
  }

  LearningWordSnapshot? wordFor(String wordId) {
    for (final word in words) {
      if (word.wordId == wordId) return word;
    }
    return null;
  }

  ReviewWordState stateFor(String wordId) =>
      states[wordId] ?? const ReviewWordState();

  /// 如果现在以 [grade] 通过该词，实际写入 FSRS 的有效评级。
  Rating effectiveGradeFor(String wordId, Rating grade) {
    final first = stateFor(wordId).firstGrade;
    if (first == null) return grade;
    return worstRating(first, grade);
  }

  String toJson() {
    return jsonEncode({
      'version': 1,
      'id': id,
      'deckId': deckId,
      'startedAt': startedAt.toUtc().toIso8601String(),
      'words': words.map((word) => word.toJson()).toList(growable: false),
      'queue': queue.map((item) => item.toJson()).toList(growable: false),
      'states': {
        for (final entry in states.entries) entry.key: entry.value.toJson(),
      },
      'done': done.map((entry) => entry.toJson()).toList(growable: false),
      'meaningChoiceEnabled': meaningChoiceEnabled,
      'spellingEnabled': spellingEnabled,
    });
  }

  static ReviewSessionPlan? tryParse(String source) {
    final json = jsonDecode(source) as Map<String, dynamic>;
    if ((json['version'] as num?)?.toInt() != 1) return null;
    return ReviewSessionPlan(
      id: json['id'] as String,
      deckId: json['deckId'] as String? ?? '',
      startedAt: DateTime.parse(json['startedAt'] as String).toUtc(),
      words: (json['words'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LearningWordSnapshot.fromJson)
          .toList(growable: false),
      queue: (json['queue'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ReviewQueueItem.fromJson)
          .toList(growable: false),
      states: {
        for (final entry
            in (json['states'] as Map<String, dynamic>? ?? const {}).entries)
          if (entry.value is Map<String, dynamic>)
            entry.key: ReviewWordState.fromJson(
              entry.value as Map<String, dynamic>,
            ),
      },
      done: (json['done'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ReviewDoneEntry.fromJson)
          .toList(growable: false),
      meaningChoiceEnabled: json['meaningChoiceEnabled'] as bool? ?? true,
      spellingEnabled: json['spellingEnabled'] as bool? ?? true,
    );
  }
}

class ReviewAnswerResult {
  const ReviewAnswerResult({
    required this.plan,
    required this.progress,
    required this.passed,
    required this.grade,
    required this.effectiveGrade,
    required this.exposures,
    this.intervalDays,
    this.dueDate,
    this.mastered = false,
    this.isFiller = false,
  });

  final ReviewSessionPlan plan;
  final WordProgress progress;

  /// 该词是否在本轮通过、移出队列。
  final bool passed;

  /// 本次界面上用户点击的评级。
  final Rating grade;

  /// 实际写入 FSRS 的有效评级（综合本轮首次评级与本次评级的最差值）。
  final Rating effectiveGrade;
  final int exposures;
  final int? intervalDays;
  final LocalDate? dueDate;
  final bool mastered;
  final bool isFiller;

  String? get dueLabel {
    if (mastered) return '已掌握';
    final days = intervalDays;
    if (days == null) return null;
    if (days == 1) return '明天';
    return '$days 天后';
  }
}

/// 复习队列的推进逻辑（配合 FSRS-6 跨天排期）：
///
/// * 用户看到三档：认识 / 模糊 / 忘记了；
/// * 「认识」通过本轮；「模糊」「忘记了」换更简单的题型插回队列巩固；
/// * **首答定排期**：即使本轮重考通过，FSRS 排期仍按首次作答与本次评级的
///   最差值结算（先忘后认仍按遗忘重置明天重学，先模糊后认按模糊温和增长）；
/// * 队列收尾只剩 1 个失败词时，穿插 1 张本轮已通过词的巩固卡，防止原地连点；
/// * 连错 3 次或同一词被问满 4 次仍未通过，按最差评级放行，避免卡死。
abstract final class ReviewEngine {
  static const int failInsertPos = 10;
  static const int softInsertPos = 15;
  static const int maxExposures = 4;
  static const int maxConsecutiveFails = 3;

  static String itemId(String wordId, QuestionType kind, int exposures) {
    return '$wordId|${kind.name}|E$exposures';
  }

  static ReviewSessionPlan buildPlan({
    required String id,
    required String deckId,
    required DateTime startedAt,
    required List<LearningCandidate> candidates,
    required ReviewQueueItem Function(
      LearningCandidate candidate,
      String itemId,
      QuestionType kind,
    )
    itemBuilder,
    bool meaningChoiceEnabled = true,
    bool spellingEnabled = true,
  }) {
    final snapshots = [
      for (final candidate in candidates)
        LearningWordSnapshot(
          wordId: candidate.word.id,
          lemma: candidate.word.lemma,
          pronunciation: candidate.word.pronunciation,
          partOfSpeech: candidate.word.partOfSpeech,
          definition: candidate.sense.definition,
          example: candidate.sense.example,
          exampleTranslation: candidate.sense.exampleTranslation,
          isNew: false,
        ),
    ];
    final queue = <ReviewQueueItem>[];
    for (final candidate in candidates) {
      final kind = reviewQuestionFor(
        candidate.progress?.lastRating,
        intervalDays: candidate.progress?.intervalDays ?? 0,
        meaningChoice: meaningChoiceEnabled,
        spelling: spellingEnabled,
      );
      queue.add(
        itemBuilder(
          candidate,
          itemId(candidate.word.id, kind, 0),
          kind,
        ),
      );
    }
    return ReviewSessionPlan(
      id: id,
      deckId: deckId,
      startedAt: startedAt.toUtc(),
      words: List<LearningWordSnapshot>.unmodifiable(snapshots),
      queue: List<ReviewQueueItem>.unmodifiable(queue),
      meaningChoiceEnabled: meaningChoiceEnabled,
      spellingEnabled: spellingEnabled,
    );
  }

  /// 应用一次复习作答。
  static ReviewAnswerResult apply({
    required ReviewSessionPlan plan,
    required WordProgress progress,
    required Rating grade,
    required DateTime nowUtc,
    required LocalDate today,
    required ReviewQueueItem Function(
      String wordId,
      QuestionType kind,
      int exposures,
    )
    itemBuilder,
    int? selectedOptionIndex,
    String? typedAnswer,
    double? desiredRetention,
    bool enableFuzz = true,
    Map<LocalDate, int>? dailyLoadCounts,
  }) {
    final head = plan.queue.isEmpty ? null : plan.queue.first;
    final wordId = head?.wordId ?? progress.wordId;

    // 穿插巩固卡：只标记已答，不改动 FSRS 排期，也不再重排。
    if (head != null && head.isFiller) {
      final queue = <ReviewQueueItem>[
        head.copyWith(
          submitted: true,
          grade: grade,
          selectedOptionIndex: selectedOptionIndex,
          typedAnswer: typedAnswer,
        ),
        ...plan.queue.skip(1),
      ];
      return ReviewAnswerResult(
        plan: plan.copyWith(queue: List<ReviewQueueItem>.unmodifiable(queue)),
        progress: progress,
        passed: true,
        grade: grade,
        effectiveGrade: grade,
        exposures: plan.stateFor(wordId).exposures,
        isFiller: true,
      );
    }

    final previous = plan.stateFor(wordId);
    final exposures = previous.exposures + 1;
    final firstGrade = previous.firstGrade ?? grade;
    final effectiveGrade = worstRating(firstGrade, grade);
    final fails = grade == Rating.again ? previous.consecutiveFails + 1 : 0;

    final passed =
        grade == Rating.good ||
        fails >= maxConsecutiveFails ||
        exposures >= maxExposures;

    final queue = <ReviewQueueItem>[];
    for (var index = 0; index < plan.queue.length; index++) {
      final item = plan.queue[index];
      if (index == 0) {
        queue.add(
          item.copyWith(
            submitted: true,
            grade: grade,
            selectedOptionIndex: selectedOptionIndex,
            typedAnswer: typedAnswer,
          ),
        );
      } else if (passed && item.wordId == wordId) {
        continue;
      } else {
        queue.add(item);
      }
    }

    var updated = progress;
    ReviewDoneEntry? doneEntry;
    if (passed) {
      updated = applyReviewRating(
        progress,
        rating: effectiveGrade,
        today: today,
        nowUtc: nowUtc,
        desiredRetention: desiredRetention,
        enableFuzz: enableFuzz,
        dailyLoadCounts: dailyLoadCounts,
      );
      doneEntry = ReviewDoneEntry(
        wordId: wordId,
        grade: effectiveGrade,
        intervalDays: updated.intervalDays,
        dueDate: updated.dueDate ?? today,
        mastered: updated.curriculumState == CurriculumState.mastered,
      );
    } else {
      final nextKind = reviewQuestionFor(
        grade,
        intervalDays: 0,
        meaningChoice: plan.meaningChoiceEnabled,
        spelling: plan.spellingEnabled,
      );
      final upcomingIsEmpty = queue.length == 1;
      if (upcomingIsEmpty) {
        final fillerWordId = _pickFillerWordId(
          plan: plan,
          excludeWordId: wordId,
          stepIndex: exposures,
        );
        if (fillerWordId != null) {
          queue.add(
            ReviewQueueItem(
              id: '$fillerWordId|filler|$wordId|E$exposures',
              wordId: fillerWordId,
              kind: QuestionType.wordToMeaning,
              isFiller: true,
            ),
          );
        }
      }
      final insertAt = grade == Rating.again ? failInsertPos : softInsertPos;
      final position = insertAt.clamp(1, queue.length);
      queue.insert(position, itemBuilder(wordId, nextKind, exposures));
    }

    final done = doneEntry == null
        ? plan.done
        : <ReviewDoneEntry>[
            ...plan.done.where((entry) => entry.wordId != wordId),
            doneEntry,
          ];

    return ReviewAnswerResult(
      plan: plan.copyWith(
        queue: List<ReviewQueueItem>.unmodifiable(queue),
        states: {
          ...plan.states,
          wordId: ReviewWordState(
            firstGrade: firstGrade,
            lastGrade: grade,
            consecutiveFails: fails,
            exposures: exposures,
          ),
        },
        done: List<ReviewDoneEntry>.unmodifiable(done),
      ),
      progress: updated,
      passed: passed,
      grade: grade,
      effectiveGrade: effectiveGrade,
      exposures: exposures,
      intervalDays: passed ? updated.intervalDays : null,
      dueDate: passed ? updated.dueDate : null,
      mastered: updated.curriculumState == CurriculumState.mastered,
    );
  }

  /// 将复习队列中的词标熟（斩词），移出队列并记为本轮已处理。
  static ReviewSessionPlan markKnown(
    ReviewSessionPlan plan,
    String wordId,
    LocalDate today,
  ) {
    final queue = plan.queue
        .where((item) => item.wordId != wordId)
        .toList(growable: false);
    final done = <ReviewDoneEntry>[
      ...plan.done.where((entry) => entry.wordId != wordId),
      ReviewDoneEntry(
        wordId: wordId,
        grade: Rating.good,
        intervalDays: 0,
        dueDate: today,
        mastered: false,
        markedKnown: true,
      ),
    ];
    return plan.copyWith(
      queue: List<ReviewQueueItem>.unmodifiable(queue),
      done: List<ReviewDoneEntry>.unmodifiable(done),
    );
  }

  static ReviewSessionPlan advance(ReviewSessionPlan plan) {
    if (plan.queue.isEmpty) return plan;
    return plan.copyWith(
      queue: List<ReviewQueueItem>.unmodifiable(
        plan.queue.skip(1).toList(growable: false),
      ),
    );
  }

  static String? _pickFillerWordId({
    required ReviewSessionPlan plan,
    required String excludeWordId,
    required int stepIndex,
  }) {
    final pool = plan.done
        .where((entry) => !entry.markedKnown && entry.wordId != excludeWordId)
        .map((entry) => entry.wordId)
        .toList(growable: false);
    if (pool.isEmpty) return null;
    return pool[stepIndex % pool.length];
  }
}

/// 复习小结：逐词显示本次有效评级与下次复习时间。
class ReviewSummaryEntry {
  const ReviewSummaryEntry({
    required this.wordId,
    required this.lemma,
    required this.definition,
    required this.grade,
    required this.intervalDays,
    required this.mastered,
    required this.exposures,
    this.markedKnown = false,
  });

  final String wordId;
  final String lemma;
  final String definition;
  final Rating grade;
  final int intervalDays;
  final bool mastered;
  final int exposures;
  final bool markedKnown;

  String get dueLabel {
    if (markedKnown) return '已标熟';
    if (mastered) return '已掌握';
    if (intervalDays == 1) return '明天';
    return '$intervalDays 天后';
  }
}

class ReviewSummary {
  const ReviewSummary({
    required this.sessionId,
    required this.finishedAt,
    required this.entries,
  });

  final String sessionId;
  final DateTime finishedAt;
  final List<ReviewSummaryEntry> entries;

  int get knowCount => entries
      .where((entry) => !entry.markedKnown && entry.grade == Rating.good)
      .length;
  int get dimCount => entries
      .where((entry) => !entry.markedKnown && entry.grade == Rating.hard)
      .length;
  int get unknownCount => entries
      .where((entry) => !entry.markedKnown && entry.grade == Rating.again)
      .length;
  int get masteredCount => entries.where((entry) => entry.mastered).length;
  int get knownCount => entries.where((entry) => entry.markedKnown).length;

  ReviewSummaryEntry? entryFor(String wordId) {
    for (final entry in entries) {
      if (entry.wordId == wordId) return entry;
    }
    return null;
  }
}

ReviewSummary buildReviewSummary({
  required ReviewSessionPlan plan,
  required DateTime finishedAt,
}) {
  final entries = <ReviewSummaryEntry>[];
  for (final done in plan.done) {
    final word = plan.wordFor(done.wordId);
    if (word == null) continue;
    entries.add(
      ReviewSummaryEntry(
        wordId: done.wordId,
        lemma: word.lemma,
        definition: word.definition,
        grade: done.grade,
        intervalDays: done.intervalDays,
        mastered: done.mastered,
        markedKnown: done.markedKnown,
        exposures: plan.stateFor(done.wordId).exposures,
      ),
    );
  }
  entries.sort((a, b) {
    if (a.markedKnown != b.markedKnown) return a.markedKnown ? 1 : -1;
    return a.intervalDays.compareTo(b.intervalDays);
  });
  return ReviewSummary(
    sessionId: plan.id,
    finishedAt: finishedAt.toUtc(),
    entries: entries,
  );
}

/// 一次复习作答后给 UI 的反馈。
class ReviewFeedback {
  const ReviewFeedback({
    required this.itemId,
    required this.wordId,
    required this.passed,
    required this.grade,
    Rating? effectiveGrade,
    this.intervalDays,
    this.dueLabel,
    this.exposures = 1,
    this.isFiller = false,
    this.canUndo = false,
  }) : effectiveGrade = effectiveGrade ?? grade;

  final String itemId;
  final String wordId;
  final bool passed;
  final Rating grade;
  final Rating effectiveGrade;
  final int? intervalDays;
  final String? dueLabel;
  final int exposures;
  final bool isFiller;
  final bool canUndo;

  /// 本轮之前曾遗忘或模糊，因此即使本次通过仍按首次表现排期。
  bool get downgradedByFirstAttempt =>
      passed && !isFiller && effectiveGrade != grade;
}
