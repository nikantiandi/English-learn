import 'dart:convert';
import 'dart:math' as math;

import '../curriculum.dart';
import '../local_date.dart';
import '../models.dart';

class LearningCandidate {
  const LearningCandidate({
    required this.word,
    required this.sense,
    required this.deckPosition,
    this.familyId,
    this.progress,
  });

  final Word word;
  final Sense sense;
  final int deckPosition;
  final String? familyId;
  final WordProgress? progress;
}

class LearningSelection {
  const LearningSelection({
    required this.continuation,
    required this.newWords,
  });

  final List<LearningCandidate> continuation;
  final List<LearningCandidate> newWords;

  bool get isEmpty => continuation.isEmpty && newWords.isEmpty;
  int get length => continuation.length + newWords.length;
}

/// 学习阶段的卡片类型（3 个差异化认知关卡）：
///
/// * 第 1 关（Level 0）：`meaningChoice`（英→中形近词四选一，支持「不认识先学」）；
/// * 第 2 关（Level 1）：
///   - 开启学习拼写 → `spelling`（中→英看义拼写）；
///   - 词条有例句 → `delayedRecall`（例句语境回忆）；
///   - 词条无例句 → `lemmaRecall`（中→英看义想词，反向提取，避免重复空白词卡）；
/// * 第 3 关（Level 2）：`finalTest`（无提示英→中盲判终测）。
/// * `wordCard` 用于单字词书兜底，或收尾时的穿插巩固卡（`isFiller: true`）。
enum LearningStepKind {
  meaningChoice,
  wordCard,
  lemmaRecall,
  delayedRecall,
  spelling,
  finalTest,
}

extension LearningStepKindX on LearningStepKind {
  bool get isScored => true;

  QuestionType get questionType => switch (this) {
    LearningStepKind.meaningChoice => QuestionType.meaningChoice,
    LearningStepKind.wordCard => QuestionType.wordToMeaning,
    LearningStepKind.lemmaRecall => QuestionType.lemmaRecall,
    LearningStepKind.delayedRecall => QuestionType.delayedRecall,
    LearningStepKind.spelling => QuestionType.spelling,
    LearningStepKind.finalTest => QuestionType.finalTest,
  };

  String get label => switch (this) {
    LearningStepKind.meaningChoice => '释义辨析',
    LearningStepKind.wordCard => '词卡自评',
    LearningStepKind.lemmaRecall => '看义想词',
    LearningStepKind.delayedRecall => '例句回忆',
    LearningStepKind.spelling => '看义拼写',
    LearningStepKind.finalTest => '无提示终测',
  };

  /// 连对 n 次之后该出哪种卡。
  static LearningStepKind forLevel(
    int level, {
    required bool spelling,
    bool hasExample = false,
  }) {
    return switch (level.clamp(0, kRequiredConsecutiveCorrect - 1)) {
      0 => LearningStepKind.meaningChoice,
      1 => spelling
          ? LearningStepKind.spelling
          : (hasExample
                ? LearningStepKind.delayedRecall
                : LearningStepKind.lemmaRecall),
      _ => LearningStepKind.finalTest,
    };
  }
}

class LearningWordSnapshot {
  const LearningWordSnapshot({
    required this.wordId,
    required this.lemma,
    required this.partOfSpeech,
    required this.definition,
    this.pronunciation,
    this.example,
    this.exampleTranslation,
    required this.isNew,
    this.initialLevel = 0,
  });

  final String wordId;
  final String lemma;
  final String partOfSpeech;
  final String definition;
  final String? pronunciation;
  final String? example;
  final String? exampleTranslation;
  final bool isNew;

  /// 该词进入本次会话时的初始关卡（0–2），用于续学词从待入队池滑入窗口时保留已有进度。
  final int initialLevel;

  bool get hasExample => example != null && example!.trim().isNotEmpty;

  LearningWordSnapshot copyWith({int? initialLevel}) {
    return LearningWordSnapshot(
      wordId: wordId,
      lemma: lemma,
      partOfSpeech: partOfSpeech,
      definition: definition,
      pronunciation: pronunciation,
      example: example,
      exampleTranslation: exampleTranslation,
      isNew: isNew,
      initialLevel: initialLevel ?? this.initialLevel,
    );
  }

  Map<String, Object?> toJson() => {
    'wordId': wordId,
    'lemma': lemma,
    'partOfSpeech': partOfSpeech,
    'definition': definition,
    'pronunciation': pronunciation,
    'example': example,
    'exampleTranslation': exampleTranslation,
    'isNew': isNew,
    'initialLevel': initialLevel,
  };

  factory LearningWordSnapshot.fromJson(Map<String, dynamic> json) {
    return LearningWordSnapshot(
      wordId: json['wordId'] as String,
      lemma: json['lemma'] as String,
      partOfSpeech: json['partOfSpeech'] as String? ?? 'other',
      definition: json['definition'] as String? ?? '',
      pronunciation: json['pronunciation'] as String?,
      example: json['example'] as String?,
      exampleTranslation: json['exampleTranslation'] as String?,
      isNew: json['isNew'] as bool? ?? false,
      initialLevel: (json['initialLevel'] as num?)?.toInt() ?? 0,
    );
  }
}

class LearningQueueItem {
  const LearningQueueItem({
    required this.id,
    required this.wordId,
    required this.kind,
    required this.round,
    this.options = const [],
    this.optionLemmas = const [],
    this.correctOptionIndex,
    this.hintUsed = false,
    this.submitted = false,
    this.selectedOptionIndex,
    this.typedAnswer,
    this.wasCorrect,
    this.skipped = false,
    this.skipReason,
    this.isFiller = false,
    this.dueTurn = 0,
  });

  final String id;
  final String wordId;
  final LearningStepKind kind;

  /// 该词当前是第几关（1–3），穿插巩固卡为 0。
  final int round;
  final List<String> options;

  /// 与 [options] 一一对应的英文词形，答错后显示。
  final List<String> optionLemmas;
  final int? correctOptionIndex;
  final bool hintUsed;
  final bool submitted;
  final int? selectedOptionIndex;
  final String? typedAnswer;
  final bool? wasCorrect;
  final bool skipped;
  final String? skipReason;

  /// 是否是队列收尾时插入的「穿插巩固卡」（不计分、不改动排期，用于打破原地连点）。
  final bool isFiller;

  /// 渐进间隔调度目标轮次：最早在第几张卡时重新出现。
  final int dueTurn;

  /// 四选一已经作答，且选错了（主动点「不认识」时 selectedOptionIndex 为 null，同样视为答错展示英文对照）。
  bool get answeredWrong {
    if (!submitted) return false;
    if (wasCorrect == false) return true;
    final correct = correctOptionIndex;
    if (correct == null) return false;
    return selectedOptionIndex != correct;
  }

  LearningQueueItem copyWith({
    List<String>? options,
    List<String>? optionLemmas,
    int? correctOptionIndex,
    bool? hintUsed,
    bool? submitted,
    int? selectedOptionIndex,
    String? typedAnswer,
    bool? wasCorrect,
    bool? skipped,
    String? skipReason,
    bool? isFiller,
    int? dueTurn,
  }) {
    return LearningQueueItem(
      id: id,
      wordId: wordId,
      kind: kind,
      round: round,
      options: options ?? this.options,
      optionLemmas: optionLemmas ?? this.optionLemmas,
      correctOptionIndex: correctOptionIndex ?? this.correctOptionIndex,
      hintUsed: hintUsed ?? this.hintUsed,
      submitted: submitted ?? this.submitted,
      selectedOptionIndex:
          selectedOptionIndex ?? this.selectedOptionIndex,
      typedAnswer: typedAnswer ?? this.typedAnswer,
      wasCorrect: wasCorrect ?? this.wasCorrect,
      skipped: skipped ?? this.skipped,
      skipReason: skipReason ?? this.skipReason,
      isFiller: isFiller ?? this.isFiller,
      dueTurn: dueTurn ?? this.dueTurn,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'wordId': wordId,
    'kind': kind.name,
    'round': round,
    'options': options,
    'optionLemmas': optionLemmas,
    'correctOptionIndex': correctOptionIndex,
    'hintUsed': hintUsed,
    'submitted': submitted,
    'selectedOptionIndex': selectedOptionIndex,
    'typedAnswer': typedAnswer,
    'wasCorrect': wasCorrect,
    'skipped': skipped,
    'skipReason': skipReason,
    'isFiller': isFiller,
    'dueTurn': dueTurn,
  };

  factory LearningQueueItem.fromJson(Map<String, dynamic> json) {
    final kindName = json['kind'] as String? ?? '';
    return LearningQueueItem(
      id: json['id'] as String,
      wordId: json['wordId'] as String,
      kind: LearningStepKind.values.firstWhere(
        (kind) => kind.name == kindName,
        orElse: () => LearningStepKind.wordCard,
      ),
      round: (json['round'] as num?)?.toInt() ?? 1,
      options: (json['options'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(growable: false),
      optionLemmas: (json['optionLemmas'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(growable: false),
      correctOptionIndex: (json['correctOptionIndex'] as num?)?.toInt(),
      hintUsed: json['hintUsed'] as bool? ?? false,
      submitted: json['submitted'] as bool? ?? false,
      selectedOptionIndex: (json['selectedOptionIndex'] as num?)?.toInt(),
      typedAnswer: json['typedAnswer'] as String?,
      wasCorrect: json['wasCorrect'] as bool?,
      skipped: json['skipped'] as bool? ?? false,
      skipReason: json['skipReason'] as String?,
      isFiller: json['isFiller'] as bool? ?? false,
      dueTurn: (json['dueTurn'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 单个词在一次学习会话内的累计表现。
class LearningWordStats {
  const LearningWordStats({
    this.answers = 0,
    this.correct = 0,
    this.fails = 0,
    this.hintUsed = false,
    this.lastAnswerMs = 0,
  });

  final int answers;
  final int correct;
  final int fails;
  final bool hintUsed;
  final int lastAnswerMs;

  LearningWordStats record({
    required bool wasCorrect,
    required bool usedHint,
    required int elapsedMs,
  }) {
    return LearningWordStats(
      answers: answers + 1,
      correct: correct + (wasCorrect ? 1 : 0),
      fails: fails + (wasCorrect ? 0 : 1),
      hintUsed: hintUsed || usedHint,
      lastAnswerMs: elapsedMs,
    );
  }

  Map<String, Object?> toJson() => {
    'answers': answers,
    'correct': correct,
    'fails': fails,
    'hintUsed': hintUsed,
    'lastAnswerMs': lastAnswerMs,
  };

  factory LearningWordStats.fromJson(Map<String, dynamic> json) {
    return LearningWordStats(
      answers: (json['answers'] as num?)?.toInt() ?? 0,
      correct: (json['correct'] as num?)?.toInt() ?? 0,
      fails: (json['fails'] as num?)?.toInt() ?? 0,
      hintUsed: json['hintUsed'] as bool? ?? false,
      lastAnswerMs: (json['lastAnswerMs'] as num?)?.toInt() ?? 0,
    );
  }
}

class LearningSessionPlan {
  const LearningSessionPlan({
    required this.id,
    required this.deckId,
    required this.startedAt,
    required this.targetCount,
    required this.batchSize,
    required this.words,
    required this.queue,
    this.pendingWordIds = const [],
    this.windowSize = 4,
    this.turn = 0,
    this.stats = const {},
    this.finishedWordIds = const [],
    this.knownWordIds = const [],
  });

  final String id;
  final String deckId;
  final DateTime startedAt;
  final int targetCount;
  final int batchSize;
  final List<LearningWordSnapshot> words;

  /// 当前滑动窗口内的待作答卡片，队首即当前题。
  final List<LearningQueueItem> queue;

  /// 本次会话尚未滑入工作窗口的候选词（随窗口空出自动补位）。
  final List<String> pendingWordIds;

  /// 陌生词（L0/L1）滑动工作窗口的目标容量（默认 4，冷却期临时扩至 5）。
  final int windowSize;

  /// 已推进的答题步数，用于计算渐进拉长间隔的 `dueTurn`。
  final int turn;

  final Map<String, LearningWordStats> stats;

  /// 本次会话里已经学完（连对 3 次）的词。
  final List<String> finishedWordIds;

  /// 本次会话里用户直接「标熟（斩词）」跳过的词。
  final List<String> knownWordIds;

  int get finishedCount => finishedWordIds.length + knownWordIds.length;
  bool get isFinished => queue.isEmpty && pendingWordIds.isEmpty;
  double get progress =>
      targetCount == 0 ? 0 : (finishedCount / targetCount).clamp(0.0, 1.0);

  /// 当前正在队列中循环（尚未学完/标熟）的去重词数（含 L2 待终测词）。
  int get inFlightCount {
    final active = <String>{};
    for (final item in queue) {
      if (item.isFiller) continue;
      if (finishedWordIds.contains(item.wordId) ||
          knownWordIds.contains(item.wordId)) {
        continue;
      }
      active.add(item.wordId);
    }
    return active.length;
  }

  /// 当前处于 L0/L1 陌生巩固阶段的去重词数（即 4–5 词滑动工作窗口占用数）。
  int get activeLearningCount {
    final active = <String>{};
    for (final item in queue) {
      if (item.isFiller || item.round > 2) continue;
      if (finishedWordIds.contains(item.wordId) ||
          knownWordIds.contains(item.wordId)) {
        continue;
      }
      active.add(item.wordId);
    }
    return active.length;
  }

  LearningSessionPlan copyWith({
    int? targetCount,
    List<LearningWordSnapshot>? words,
    List<LearningQueueItem>? queue,
    List<String>? pendingWordIds,
    int? windowSize,
    int? turn,
    Map<String, LearningWordStats>? stats,
    List<String>? finishedWordIds,
    List<String>? knownWordIds,
  }) {
    return LearningSessionPlan(
      id: id,
      deckId: deckId,
      startedAt: startedAt,
      targetCount: targetCount ?? this.targetCount,
      batchSize: batchSize,
      words: words ?? this.words,
      queue: queue ?? this.queue,
      pendingWordIds: pendingWordIds ?? this.pendingWordIds,
      windowSize: windowSize ?? this.windowSize,
      turn: turn ?? this.turn,
      stats: stats ?? this.stats,
      finishedWordIds: finishedWordIds ?? this.finishedWordIds,
      knownWordIds: knownWordIds ?? this.knownWordIds,
    );
  }

  LearningWordSnapshot? wordFor(String wordId) {
    for (final word in words) {
      if (word.wordId == wordId) return word;
    }
    return null;
  }

  LearningWordStats statsFor(String wordId) =>
      stats[wordId] ?? const LearningWordStats();

  String toJson() {
    return jsonEncode({
      'version': 3,
      'id': id,
      'deckId': deckId,
      'startedAt': startedAt.toUtc().toIso8601String(),
      'targetCount': targetCount,
      'batchSize': batchSize,
      'words': words.map((word) => word.toJson()).toList(growable: false),
      'queue': queue.map((item) => item.toJson()).toList(growable: false),
      'pendingWordIds': pendingWordIds,
      'windowSize': windowSize,
      'turn': turn,
      'stats': {
        for (final entry in stats.entries) entry.key: entry.value.toJson(),
      },
      'finishedWordIds': finishedWordIds,
      'knownWordIds': knownWordIds,
    });
  }

  /// 是否源自旧版 `version: 2` 队列快照（用于恢复会话时立即回写迁移后的 `version: 3`）。
  static bool isLegacyVersion2Json(String source) {
    try {
      final json = jsonDecode(source);
      return json is Map<String, dynamic> &&
          (json['version'] as num?)?.toInt() == 2;
    } catch (_) {
      return false;
    }
  }

  static LearningSessionPlan? tryParse(String source) {
    final json = jsonDecode(source) as Map<String, dynamic>;
    final version = (json['version'] as num?)?.toInt();
    if (version != 2 && version != 3) return null;
    final words = (json['words'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(LearningWordSnapshot.fromJson)
        .toList(growable: false);
    final queue = (json['queue'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(LearningQueueItem.fromJson)
        .toList(growable: false);
    final pendingWordIds = (json['pendingWordIds'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .toList(growable: false);
    final windowSize = math.max(1, (json['windowSize'] as num?)?.toInt() ?? 4);
    final turn = (json['turn'] as num?)?.toInt() ?? 0;
    final stats = {
      for (final entry
          in (json['stats'] as Map<String, dynamic>? ?? const {}).entries)
        if (entry.value is Map<String, dynamic>)
          entry.key: LearningWordStats.fromJson(
            entry.value as Map<String, dynamic>,
          ),
    };
    final finishedWordIds =
        (json['finishedWordIds'] as List<dynamic>? ?? const [])
            .whereType<String>()
            .toList(growable: false);
    final knownWordIds = (json['knownWordIds'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .toList(growable: false);

    final parsed = LearningSessionPlan(
      id: json['id'] as String,
      deckId: json['deckId'] as String? ?? '',
      startedAt: DateTime.parse(json['startedAt'] as String).toUtc(),
      targetCount: (json['targetCount'] as num?)?.toInt() ?? 0,
      batchSize: (json['batchSize'] as num?)?.toInt() ?? 0,
      words: words,
      queue: queue,
      pendingWordIds: pendingWordIds,
      windowSize: windowSize,
      turn: turn,
      stats: stats,
      finishedWordIds: finishedWordIds,
      knownWordIds: knownWordIds,
    );

    if (version == 2) {
      return _migrateLegacyV2(
        parsed,
        hadPendingField: json.containsKey('pendingWordIds'),
      );
    }
    return parsed;
  }

  /// 将旧版 `version: 2` 平铺大队列（例如 10 词一次全入队）无损迁移为 4–5 词滑动窗口：
  /// 保留队首及最多 4–5 个活跃词，其余词保留当前关卡后平滑退回 `pendingWordIds`。
  static LearningSessionPlan _migrateLegacyV2(
    LearningSessionPlan plan, {
    required bool hadPendingField,
  }) {
    final maxKeep = hadPendingField ? math.max(5, plan.windowSize + 1) : plan.windowSize;
    final nonFillerCount = plan.queue.where((item) => !item.isFiller).length;
    if (nonFillerCount <= maxKeep) {
      return plan;
    }

    final keptQueue = <LearningQueueItem>[];
    final keptWordIds = <String>{};
    final movedIds = <String>[];
    final movedLevels = <String, int>{};

    var dueCursor = plan.turn;
    for (var i = 0; i < plan.queue.length; i++) {
      final item = plan.queue[i];
      if (i == 0 || item.isFiller || keptWordIds.contains(item.wordId)) {
        keptQueue.add(item.copyWith(dueTurn: dueCursor));
        if (!item.isFiller) keptWordIds.add(item.wordId);
        dueCursor++;
      } else if (keptWordIds.length < maxKeep) {
        keptQueue.add(item.copyWith(dueTurn: dueCursor));
        keptWordIds.add(item.wordId);
        dueCursor++;
      } else {
        if (!movedIds.contains(item.wordId) &&
            !plan.pendingWordIds.contains(item.wordId)) {
          movedIds.add(item.wordId);
        }
        movedLevels[item.wordId] =
            (item.round - 1).clamp(0, kRequiredConsecutiveCorrect - 1);
      }
    }

    final updatedWords = [
      for (final word in plan.words)
        if (movedLevels.containsKey(word.wordId))
          word.copyWith(initialLevel: movedLevels[word.wordId])
        else
          word,
    ];
    final mergedPending = <String>[...movedIds, ...plan.pendingWordIds];

    return plan.copyWith(
      words: List<LearningWordSnapshot>.unmodifiable(updatedWords),
      queue: List<LearningQueueItem>.unmodifiable(keptQueue),
      pendingWordIds: List<String>.unmodifiable(mergedPending),
    );
  }
}

class LearningFeedback {
  const LearningFeedback({
    required this.itemId,
    required this.wordId,
    required this.wasCorrect,
    required this.hintUsed,
    required this.counted,
    required this.consecutiveCorrect,
    required this.baseLearningComplete,
    this.nextDueLabel,
    this.nextGapCards,
    this.isFiller = false,
  });

  final String itemId;
  final String wordId;
  final bool wasCorrect;
  final bool hintUsed;
  final bool counted;
  final int consecutiveCorrect;
  final bool baseLearningComplete;

  /// 学完时给出的「X 天后复习」，未学完时为 null。
  final String? nextDueLabel;

  /// 未学完时该词预计在多少张卡后再次出现（渐进拉长间隔提示）。
  final int? nextGapCards;

  /// 穿插巩固卡的轻反馈。
  final bool isFiller;
}

class LearningSummaryEntry {
  const LearningSummaryEntry({
    required this.wordId,
    required this.lemma,
    required this.definition,
    required this.scoredCount,
    required this.correctCount,
    required this.failCount,
    required this.consecutiveCorrect,
    required this.baseLearningComplete,
    this.markedKnown = false,
    this.dueAt,
    this.intervalDays,
  });

  final String wordId;
  final String lemma;
  final String definition;
  final int scoredCount;
  final int correctCount;
  final int failCount;
  final int consecutiveCorrect;
  final bool baseLearningComplete;
  final bool markedKnown;
  final DateTime? dueAt;
  final int? intervalDays;

  int get remainingCorrect => markedKnown
      ? 0
      : math.max(0, kRequiredConsecutiveCorrect - consecutiveCorrect);

  Map<String, Object?> toJson() => {
    'wordId': wordId,
    'lemma': lemma,
    'definition': definition,
    'scoredCount': scoredCount,
    'correctCount': correctCount,
    'failCount': failCount,
    'consecutiveCorrect': consecutiveCorrect,
    'baseLearningComplete': baseLearningComplete,
    'markedKnown': markedKnown,
    'dueAt': dueAt?.toUtc().toIso8601String(),
    'intervalDays': intervalDays,
  };

  factory LearningSummaryEntry.fromJson(Map<String, dynamic> json) {
    final rawDue = json['dueAt'] as String?;
    return LearningSummaryEntry(
      wordId: json['wordId'] as String,
      lemma: json['lemma'] as String? ?? '',
      definition: json['definition'] as String? ?? '',
      scoredCount: (json['scoredCount'] as num?)?.toInt() ?? 0,
      correctCount: (json['correctCount'] as num?)?.toInt() ?? 0,
      failCount: (json['failCount'] as num?)?.toInt() ?? 0,
      consecutiveCorrect: (json['consecutiveCorrect'] as num?)?.toInt() ?? 0,
      baseLearningComplete: json['baseLearningComplete'] as bool? ?? false,
      markedKnown: json['markedKnown'] as bool? ?? false,
      dueAt: rawDue == null ? null : DateTime.tryParse(rawDue)?.toUtc(),
      intervalDays: (json['intervalDays'] as num?)?.toInt(),
    );
  }
}

class LearningSummary {
  const LearningSummary({
    required this.sessionId,
    required this.deckId,
    required this.finishedAt,
    required this.entries,
  });

  final String sessionId;
  final String deckId;
  final DateTime finishedAt;
  final List<LearningSummaryEntry> entries;

  int get scoredCount =>
      entries.fold(0, (sum, entry) => sum + entry.scoredCount);
  int get correctCount =>
      entries.fold(0, (sum, entry) => sum + entry.correctCount);
  int get completedCount =>
      entries.where((entry) => entry.baseLearningComplete).length;
  int get knownCount => entries.where((entry) => entry.markedKnown).length;

  String toJson() {
    return jsonEncode({
      'version': 2,
      'sessionId': sessionId,
      'deckId': deckId,
      'finishedAt': finishedAt.toUtc().toIso8601String(),
      'entries': entries.map((entry) => entry.toJson()).toList(growable: false),
    });
  }

  static LearningSummary? tryParse(String source) {
    final json = jsonDecode(source) as Map<String, dynamic>;
    if ((json['version'] as num?)?.toInt() != 2) return null;
    return LearningSummary(
      sessionId: json['sessionId'] as String,
      deckId: json['deckId'] as String? ?? '',
      finishedAt: DateTime.parse(json['finishedAt'] as String).toUtc(),
      entries: (json['entries'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LearningSummaryEntry.fromJson)
          .toList(growable: false),
    );
  }
}

LearningSummary buildLearningSummary({
  required LearningSessionPlan plan,
  required Map<String, WordProgress> progressByWordId,
  required DateTime finishedAt,
  bool onlyTouched = false,
}) {
  final entries = <LearningSummaryEntry>[];
  for (final word in plan.words) {
    final stats = plan.statsFor(word.wordId);
    final progress = progressByWordId[word.wordId];
    final known =
        plan.knownWordIds.contains(word.wordId) ||
        progress?.curriculumState == CurriculumState.known;
    final complete =
        !known && progress != null && isBaseLearningComplete(progress);
    if (onlyTouched && !known && !complete && stats.answers == 0) {
      continue;
    }
    entries.add(
      LearningSummaryEntry(
        wordId: word.wordId,
        lemma: word.lemma,
        definition: word.definition,
        scoredCount: stats.answers,
        correctCount: stats.correct,
        failCount: stats.fails,
        consecutiveCorrect: progress?.consecutiveCorrect ?? 0,
        baseLearningComplete: complete,
        markedKnown: known,
        dueAt: complete ? progress.dueAt : null,
        intervalDays: complete ? progress.intervalDays : null,
      ),
    );
  }
  entries.sort((a, b) {
    if (a.markedKnown != b.markedKnown) return a.markedKnown ? 1 : -1;
    if (a.baseLearningComplete != b.baseLearningComplete) {
      return a.baseLearningComplete ? -1 : 1;
    }
    final aDays = a.intervalDays ?? 1 << 30;
    final bDays = b.intervalDays ?? 1 << 30;
    return aDays.compareTo(bDays);
  });
  return LearningSummary(
    sessionId: plan.id,
    deckId: plan.deckId,
    finishedAt: finishedAt.toUtc(),
    entries: entries,
  );
}

/// 「X 天后复习」的展示文案。小结页与反馈面板共用。
String dueLabel(DateTime? dueAt, LocalDate today) {
  if (dueAt == null) return '尚未排期';
  final due = LocalDate.fromDateTime(dueAt.toLocal());
  final days = due.daysSince(today);
  if (days == 0) return '今天';
  if (days == 1) return '明天';
  if (days > 1) return '$days 天后';
  return '已逾期 ${-days} 天';
}
