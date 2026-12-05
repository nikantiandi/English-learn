# Vocabulary Phase B Learning Loop Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship the vocabulary learning loop: selection from continuation and new-word pools, deterministic interleaved question sessions, hint/scoring with the four-streak rule, resumable session persistence, a learning summary, and the Today-page entry.

**Architecture:** Keep all selection, queue construction, question generation, and summary logic in pure Dart under `lib/vocabulary/domain/learning/`. Persist sessions and idempotent events through a dedicated Drift repository. Extend `VocabularyController` with session orchestration; add a focused session UI and summary UI. The existing listening module is untouched.

**Tech Stack:** Flutter 3.50 / Dart 3.14, Provider, Drift 2.35, SQLite, `uuid`, existing `AppColors`, `FixedClock`, deterministic seeds.

**Spec:** `docs/superpowers/specs/2026-11-21-vocabulary-mvp-design.md` sections 5.6-5.7, 6, 7, 8, 10.2, 12.1, 12.3, 13, 14.1, 14.3, 14.4, 15 Phase B.

## Global Constraints

- This project is not a git repository. Do not create commits; use the listed analyze/test checkpoints.
- Work from `D:\English-learn\app`.
- Do not change listening, pipeline, AppState listening behavior, or existing preferences.
- Phase B is learning only. Do not build the Phase C review queue, FSRS rating UI, undo-review, mastery suggestion, import/export, statistics, or settings controls.
- Domain code must not use Flutter, Drift, Provider, `DateTime.now()`, wall-clock randomness, or network.
- All local-date decisions go through `Clock` and `LocalDate`.
- Question order and option order must be deterministic from `sessionId + wordId + phase`.
- Each `learn_answer` event id is deterministic and idempotent. Progress, event, and session queue update happen in one transaction.
- Each learning word has at most three scored stages per session. The fourth correct extraction normally arrives in a later session or review.
- A correct answer increments the streak only when no hint was used. A wrong answer always resets. A hint-assisted correct neither increments nor resets.
- Base learning completes only at `consecutiveCorrect >= 4` AND at least two distinct local dates. Do not lower either condition.
- The terminal test shows only the lemma and 认识/不认识 before submission.
- Use visible text plus icons for correct/incorrect. Do not rely on color alone.
- Use max content width 640 for the learning card and keep all content scrollable.

---

## File Structure

Create:

- `lib/vocabulary/domain/learning/learning_models.dart` - queue/session/summary value types and JSON.
- `lib/vocabulary/domain/learning/learning_planner.dart` - pool selection, family run limit, queue construction.
- `lib/vocabulary/domain/learning/learning_question_factory.dart` - distractors and deterministic option shuffling.
- `lib/vocabulary/domain/learning/daily_load.dart` - median estimates and new-word budget.
- `lib/vocabulary/data/mappers/progress_mapper.dart` - single row/domain mapper.
- `lib/vocabulary/data/repositories/learning_repository.dart` - candidates, sessions, intro, answers, status.
- `lib/vocabulary/presentation/learning_view.dart` - active question flow.
- `lib/vocabulary/presentation/learning_summary_view.dart` - session result.

Modify:

- `lib/vocabulary/application/vocabulary_controller.dart` - session state and methods.
- `lib/vocabulary/data/repositories/word_repository.dart` - reuse `progress_mapper`.
- `lib/vocabulary/presentation/today_view.dart` - start/continue/restart entry.
- `lib/vocabulary/presentation/vocabulary_view.dart` - render active session/summary.

Tests:

- `test/vocabulary/learning_models_test.dart`
- `test/vocabulary/learning_planner_test.dart`
- `test/vocabulary/daily_load_test.dart`
- `test/vocabulary/learning_repository_test.dart`
- `test/vocabulary/learning_controller_start_test.dart`
- `test/vocabulary/learning_controller_answer_test.dart`
- `test/vocabulary/learning_view_test.dart`
- update `test/vocabulary/vocabulary_view_test.dart` and any copy assertions in `test/shell_test.dart`.

---

### Task 1: Domain learning models and summary builder

**Files:**
- Create: `lib/vocabulary/domain/learning/learning_models.dart`
- Test: `test/vocabulary/learning_models_test.dart`

**Interfaces:**
- Consumes: `WordProgress`, `QuestionType`, `SessionKind`, `SessionStatus`, `isBaseLearningComplete` from `domain/models.dart` and `domain/curriculum.dart`.
- Produces: `LearningStepKind`, `LearningWordSnapshot`, `LearningQueueItem`, `LearningSessionPlan`, `LearningFeedback`, `LearningSummaryEntry`, `LearningSummary`, `buildLearningSummary()`.

- [ ] **Step 1: Write the failing JSON round-trip and summary tests**

Create `test/vocabulary/learning_models_test.dart`:

```dart
import 'package:bilisub_studio/vocabulary/domain/learning/learning_models.dart';
import 'package:bilisub_studio/vocabulary/domain/local_date.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

WordProgress _progress({
  int correct = 2,
  List<LocalDate> days = const [],
  CurriculumState state = CurriculumState.learning,
}) {
  return WordProgress(
    wordId: 'w1',
    curriculumState: state,
    consecutiveCorrect: correct,
    streakDays: days,
    updatedAt: DateTime.utc(2026, 11, 21, 1),
  );
}

void main() {
  test('session plan preserves answers, hints, options and skips', () {
    const plan = LearningSessionPlan(
      id: 's1',
      deckId: 'd1',
      startedAt: DateTime.utc(2026, 11, 21, 1),
      targetCount: 1,
      batchSize: 10,
      words: [
        LearningWordSnapshot(
          wordId: 'w1',
          lemma: 'abandon',
          partOfSpeech: 'v.',
          definition: '放弃；抛弃',
          example: 'They abandon it.',
          exampleTranslation: '他们放弃它。',
          isNew: true,
        ),
      ],
      queue: [
        LearningQueueItem(
          id: 'w0-r1-choice',
          wordId: 'w1',
          kind: LearningStepKind.meaningChoice,
          round: 1,
          options: ['放弃；抛弃', '能力'],
          correctOptionIndex: 0,
          hintUsed: true,
          submitted: true,
          selectedOptionIndex: 0,
          wasCorrect: true,
        ),
        LearningQueueItem(
          id: 'w0-r3-final',
          wordId: 'w1',
          kind: LearningStepKind.finalTest,
          round: 3,
          skipped: true,
          skipReason: 'learned',
        ),
      ],
    );

    final decoded = LearningSessionPlan.fromJson(plan.toJson());

    expect(decoded.id, 's1');
    expect(decoded.words.single.lemma, 'abandon');
    expect(decoded.queue.first.hintUsed, isTrue);
    expect(decoded.queue.first.selectedOptionIndex, 0);
    expect(decoded.queue.last.skipped, isTrue);
    expect(decoded.queue.last.skipReason, 'learned');
    expect(decoded.wordFor('w1')?.definition, '放弃；抛弃');
  });

  test('summary counts only submitted scored items and explains remaining work', () {
    final plan = LearningSessionPlan(
      id: 's1',
      deckId: 'd1',
      startedAt: DateTime.utc(2026, 11, 21, 1),
      targetCount: 2,
      batchSize: 10,
      words: const [
        LearningWordSnapshot(
          wordId: 'w1',
          lemma: 'abandon',
          partOfSpeech: 'v.',
          definition: '放弃',
          isNew: true,
        ),
        LearningWordSnapshot(
          wordId: 'w2',
          lemma: 'ability',
          partOfSpeech: 'n.',
          definition: '能力',
          isNew: true,
        ),
      ],
      queue: const [
        LearningQueueItem(
          id: 'a',
          wordId: 'w1',
          kind: LearningStepKind.meaningChoice,
          round: 1,
          submitted: true,
          wasCorrect: true,
        ),
        LearningQueueItem(
          id: 'b',
          wordId: 'w1',
          kind: LearningStepKind.delayedRecall,
          round: 2,
          submitted: true,
          wasCorrect: false,
        ),
        LearningQueueItem(
          id: 'c',
          wordId: 'w1',
          kind: LearningStepKind.finalTest,
          round: 3,
          skipped: true,
        ),
        LearningQueueItem(
          id: 'd',
          wordId: 'w2',
          kind: LearningStepKind.finalTest,
          round: 3,
          submitted: true,
          wasCorrect: true,
        ),
      ],
    );
    final summary = buildLearningSummary(
      plan: plan,
      progressByWordId: {
        'w1': _progress(correct: 1),
        'w2': _progress(
          correct: 4,
          days: const [
            LocalDate(2026, 11, 20),
            LocalDate(2026, 11, 21),
          ],
          state: CurriculumState.learned,
        ),
      },
      finishedAt: DateTime.utc(2026, 11, 21, 2),
    );

    expect(summary.entries.length, 2);
    expect(summary.entries.first.scoredCount, 2);
    expect(summary.entries.first.correctCount, 1);
    expect(summary.entries.first.skippedCount, 1);
    expect(summary.entries.first.remainingCorrect, 3);
    final learned = summary.entries.last;
    expect(learned.baseLearningComplete, isTrue);
    expect(learned.remainingCorrect, 0);
    expect(learned.needsCrossDay, isFalse);
    expect(LearningSummary.fromJson(summary.toJson()).entries.length, 2);
  });

  test('four correct on one date still needs a cross-day event', () {
    final progress = _progress(
      correct: 4,
      days: const [LocalDate(2026, 11, 21)],
    );
    final plan = LearningSessionPlan(
      id: 's1',
      deckId: 'd1',
      startedAt: DateTime.utc(2026, 11, 21, 1),
      targetCount: 1,
      batchSize: 1,
      words: const [
        LearningWordSnapshot(
          wordId: 'w1',
          lemma: 'abandon',
          partOfSpeech: 'v.',
          definition: '放弃',
          isNew: true,
        ),
      ],
      queue: const [],
    );
    final entry = buildLearningSummary(
      plan: plan,
      progressByWordId: {'w1': progress},
      finishedAt: DateTime.utc(2026, 11, 21, 2),
    ).entries.single;

    expect(entry.needsCrossDay, isTrue);
    expect(entry.remainingCorrect, 0);
    expect(entry.baseLearningComplete, isFalse);
  });
}
```

- [ ] **Step 2: Run the test and verify failure**

Run:

```bash
cd /d/English-learn/app
flutter test test/vocabulary/learning_models_test.dart
```

Expected: compilation failure because `learning_models.dart` does not exist.

- [ ] **Step 3: Implement the domain types**

Create `lib/vocabulary/domain/learning/learning_models.dart` with:

```dart
import 'dart:math' as math;

import '../curriculum.dart';
import '../models.dart';

enum LearningStepKind {
  wordCard,
  meaningChoice,
  delayedRecall,
  spelling,
  finalTest,
}

extension LearningStepKindX on LearningStepKind {
  bool get isScored => this != LearningStepKind.wordCard;

  QuestionType? get questionType => switch (this) {
    LearningStepKind.wordCard => null,
    LearningStepKind.meaningChoice => QuestionType.meaningChoice,
    LearningStepKind.delayedRecall => QuestionType.delayedRecall,
    LearningStepKind.spelling => QuestionType.spelling,
    LearningStepKind.finalTest => QuestionType.finalTest,
  };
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
  });

  final String wordId;
  final String lemma;
  final String partOfSpeech;
  final String definition;
  final String? pronunciation;
  final String? example;
  final String? exampleTranslation;
  final bool isNew;

  Map<String, Object?> toJson() => {
    'wordId': wordId,
    'lemma': lemma,
    'partOfSpeech': partOfSpeech,
    'definition': definition,
    'pronunciation': pronunciation,
    'example': example,
    'exampleTranslation': exampleTranslation,
    'isNew': isNew,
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
    this.correctOptionIndex,
    this.hintUsed = false,
    this.submitted = false,
    this.selectedOptionIndex,
    this.typedAnswer,
    this.wasCorrect,
    this.skipped = false,
    this.skipReason,
  });

  final String id;
  final String wordId;
  final LearningStepKind kind;
  final int round;
  final List<String> options;
  final int? correctOptionIndex;
  final bool hintUsed;
  final bool submitted;
  final int? selectedOptionIndex;
  final String? typedAnswer;
  final bool? wasCorrect;
  final bool skipped;
  final String? skipReason;

  LearningQueueItem copyWith({
    List<String>? options,
    int? correctOptionIndex,
    bool? hintUsed,
    bool? submitted,
    int? selectedOptionIndex,
    String? typedAnswer,
    bool? wasCorrect,
    bool? skipped,
    String? skipReason,
  }) {
    return LearningQueueItem(
      id: id,
      wordId: wordId,
      kind: kind,
      round: round,
      options: options ?? this.options,
      correctOptionIndex: correctOptionIndex ?? this.correctOptionIndex,
      hintUsed: hintUsed ?? this.hintUsed,
      submitted: submitted ?? this.submitted,
      selectedOptionIndex:
          selectedOptionIndex ?? this.selectedOptionIndex,
      typedAnswer: typedAnswer ?? this.typedAnswer,
      wasCorrect: wasCorrect ?? this.wasCorrect,
      skipped: skipped ?? this.skipped,
      skipReason: skipReason ?? this.skipReason,
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'wordId': wordId,
    'kind': kind.name,
    'round': round,
    'options': options,
    'correctOptionIndex': correctOptionIndex,
    'hintUsed': hintUsed,
    'submitted': submitted,
    'selectedOptionIndex': selectedOptionIndex,
    'typedAnswer': typedAnswer,
    'wasCorrect': wasCorrect,
    'skipped': skipped,
    'skipReason': skipReason,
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
      correctOptionIndex:
          (json['correctOptionIndex'] as num?)?.toInt(),
      hintUsed: json['hintUsed'] as bool? ?? false,
      submitted: json['submitted'] as bool? ?? false,
      selectedOptionIndex:
          (json['selectedOptionIndex'] as num?)?.toInt(),
      typedAnswer: json['typedAnswer'] as String?,
      wasCorrect: json['wasCorrect'] as bool?,
      skipped: json['skipped'] as bool? ?? false,
      skipReason: json['skipReason'] as String?,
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
  });

  final String id;
  final String deckId;
  final DateTime startedAt;
  final int targetCount;
  final int batchSize;
  final List<LearningWordSnapshot> words;
  final List<LearningQueueItem> queue;

  LearningSessionPlan copyWith({List<LearningQueueItem>? queue}) {
    return LearningSessionPlan(
      id: id,
      deckId: deckId,
      startedAt: startedAt,
      targetCount: targetCount,
      batchSize: batchSize,
      words: words,
      queue: queue ?? this.queue,
    );
  }

  LearningWordSnapshot? wordFor(String wordId) {
    for (final word in words) {
      if (word.wordId == wordId) return word;
    }
    return null;
  }

  String toJson() {
    return '{"version":1,"id":"$id","deckId":"$deckId",'
        '"startedAt":"${startedAt.toUtc().toIso8601String()}",'
        '"targetCount":$targetCount,"batchSize":$batchSize,'
        '"words":[${words.map((w) => _jsonObject(w.toJson())).join(',')}],'
        '"queue":[${queue.map((q) => _jsonObject(q.toJson())).join(',')}]}';
  }

  factory LearningSessionPlan.fromJson(String source) {
    final json = _decodeObject(source);
    return LearningSessionPlan(
      id: json['id'] as String,
      deckId: json['deckId'] as String? ?? '',
      startedAt:
          DateTime.parse(json['startedAt'] as String).toUtc(),
      targetCount: (json['targetCount'] as num?)?.toInt() ?? 0,
      batchSize: (json['batchSize'] as num?)?.toInt() ?? 0,
      words: (json['words'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LearningWordSnapshot.fromJson)
          .toList(growable: false),
      queue: (json['queue'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(LearningQueueItem.fromJson)
          .toList(growable: false),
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
    required this.streakDayCount,
    required this.baseLearningComplete,
  });

  final String itemId;
  final String wordId;
  final bool wasCorrect;
  final bool hintUsed;
  final bool counted;
  final int consecutiveCorrect;
  final int streakDayCount;
  final bool baseLearningComplete;
}

class LearningSummaryEntry {
  const LearningSummaryEntry({
    required this.wordId,
    required this.lemma,
    required this.definition,
    required this.scoredCount,
    required this.correctCount,
    required this.skippedCount,
    required this.consecutiveCorrect,
    required this.streakDayCount,
    required this.baseLearningComplete,
    this.dueAt,
  });

  final String wordId;
  final String lemma;
  final String definition;
  final int scoredCount;
  final int correctCount;
  final int skippedCount;
  final int consecutiveCorrect;
  final int streakDayCount;
  final bool baseLearningComplete;
  final DateTime? dueAt;

  int get remainingCorrect => math.max(0, 4 - consecutiveCorrect);
  bool get needsCrossDay =>
      consecutiveCorrect >= 4 && streakDayCount < 2;

  Map<String, Object?> toJson() => {
    'wordId': wordId,
    'lemma': lemma,
    'definition': definition,
    'scoredCount': scoredCount,
    'correctCount': correctCount,
    'skippedCount': skippedCount,
    'consecutiveCorrect': consecutiveCorrect,
    'streakDayCount': streakDayCount,
    'baseLearningComplete': baseLearningComplete,
    'dueAt': dueAt?.toUtc().toIso8601String(),
  };

  factory LearningSummaryEntry.fromJson(Map<String, dynamic> json) {
    final rawDue = json['dueAt'] as String?;
    return LearningSummaryEntry(
      wordId: json['wordId'] as String,
      lemma: json['lemma'] as String? ?? '',
      definition: json['definition'] as String? ?? '',
      scoredCount: (json['scoredCount'] as num?)?.toInt() ?? 0,
      correctCount: (json['correctCount'] as num?)?.toInt() ?? 0,
      skippedCount: (json['skippedCount'] as num?)?.toInt() ?? 0,
      consecutiveCorrect:
          (json['consecutiveCorrect'] as num?)?.toInt() ?? 0,
      streakDayCount:
          (json['streakDayCount'] as num?)?.toInt() ?? 0,
      baseLearningComplete:
          json['baseLearningComplete'] as bool? ?? false,
      dueAt: rawDue == null ? null : DateTime.tryParse(rawDue)?.toUtc(),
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

  String toJson() {
    return '{"version":1,"sessionId":"$sessionId","deckId":"$deckId",'
        '"finishedAt":"${finishedAt.toUtc().toIso8601String()}",'
        '"entries":[${entries.map((e) => _jsonObject(e.toJson())).join(',')}]}';
  }

  factory LearningSummary.fromJson(String source) {
    final json = _decodeObject(source);
    return LearningSummary(
      sessionId: json['sessionId'] as String,
      deckId: json['deckId'] as String? ?? '',
      finishedAt:
          DateTime.parse(json['finishedAt'] as String).toUtc(),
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
}) {
  final entries = <LearningSummaryEntry>[];
  for (final word in plan.words) {
    final items = plan.queue.where((item) => item.wordId == word.wordId);
    final submittedScored = items.where(
      (item) => item.kind.isScored && item.submitted,
    );
    final progress = progressByWordId[word.wordId];
    final correct = submittedScored.where(
      (item) => item.wasCorrect == true,
    ).length;
    entries.add(
      LearningSummaryEntry(
        wordId: word.wordId,
        lemma: word.lemma,
        definition: word.definition,
        scoredCount: submittedScored.length,
        correctCount: correct,
        skippedCount: items.where((item) => item.skipped).length,
        consecutiveCorrect: progress?.consecutiveCorrect ?? 0,
        streakDayCount:
            progress?.streakDays.map((d) => d.toString()).toSet().length ??
            0,
        baseLearningComplete:
            progress != null && isBaseLearningComplete(progress),
        dueAt: progress?.fsrsState == FsrsState.newCard
            ? null
            : progress?.dueAt,
      ),
    );
  }
  return LearningSummary(
    sessionId: plan.id,
    deckId: plan.deckId,
    finishedAt: finishedAt.toUtc(),
    entries: entries,
  );
}

String _jsonObject(Map<String, Object?> value) {
  return const JsonCodec().encode(value);
}

Map<String, dynamic> _decodeObject(String source) {
  return const JsonCodec().decode(source) as Map<String, dynamic>;
}
```

Add `import 'dart:convert';` at the top, and use `jsonEncode` / `jsonDecode` directly instead of a private `JsonCodec` if preferred:

```dart
String _jsonObject(Map<String, Object?> value) => jsonEncode(value);
Map<String, dynamic> _decodeObject(String source) =>
    jsonDecode(source) as Map<String, dynamic>;
```

- [ ] **Step 4: Run the model tests**

```bash
flutter test test/vocabulary/learning_models_test.dart
flutter analyze
```

Expected: all model tests pass; no analyzer errors.

---

### Task 2: Planner, question factory and daily load

**Files:**
- Create: `lib/vocabulary/domain/learning/learning_planner.dart`
- Create: `lib/vocabulary/domain/learning/learning_question_factory.dart`
- Create: `lib/vocabulary/domain/learning/daily_load.dart`
- Test: `test/vocabulary/learning_planner_test.dart`
- Test: `test/vocabulary/daily_load_test.dart`

**Interfaces:**
- Consumes: domain models and Task 1 types.
- Produces: `LearningCandidate`, `LearningSelection`, `LearningPlanner.select()`, `LearningPlanner.buildPlan()`, `LearningQuestionFactory.meaningChoice()`, `DailyLoadEstimator`, `DailyLoadHistory`.

- [ ] **Step 1: Write the failing planner and budget tests**

Create `test/vocabulary/learning_planner_test.dart` with these cases:

```dart
import 'package:bilisub_studio/vocabulary/domain/learning/learning_models.dart';
import 'package:bilisub_studio/vocabulary/domain/learning/learning_planner.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

LearningCandidate _candidate(
  String id, {
  String pos = 'v.',
  int rank = 1000,
  String? family,
  int position = 0,
  WordProgress? progress,
}) {
  return LearningCandidate(
    word: Word(
      id: id,
      lemma: id,
      normalizedLemma: id,
      partOfSpeech: pos,
      frequencyRank: rank,
      sourceId: 'test',
      contentLicense: 'original',
    ),
    sense: Sense(
      id: 's-$id',
      wordId: id,
      definition: '释义-$id',
    ),
    deckPosition: position,
    familyId: family,
    progress: progress,
  );
}

void main() {
  test('continuation takes the batch first and new words fill the rest', () {
    final continuation = [
      _candidate('c1'),
      _candidate('c2'),
    ];
    final fresh = [
      _candidate('n1', position: 0),
      _candidate('n2', position: 1),
      _candidate('n3', position: 2),
    ];
    final selection = LearningPlanner.select(
      continuationPool: continuation,
      newWordPool: fresh,
      introducedToday: 2,
      dailyNewGoal: 10,
      batchSize: 3,
      maxNewByBudget: 10,
    );
    expect(selection.continuation.map((c) => c.word.id), ['c1', 'c2']);
    expect(selection.newWords.map((c) => c.word.id), ['n1']);
  });

  test('new words respect remaining goal and minute budget', () {
    final fresh = [
      _candidate('n1', position: 0),
      _candidate('n2', position: 1),
      _candidate('n3', position: 2),
    ];
    final selection = LearningPlanner.select(
      continuationPool: const [],
      newWordPool: fresh,
      introducedToday: 8,
      dailyNewGoal: 10,
      batchSize: 10,
      maxNewByBudget: 1,
    );
    expect(selection.newWords.length, 1);
    expect(selection.newWords.single.word.id, 'n1');
  });

  test('a family run stops at two and defers to another family', () {
    final family = [
      _candidate('f1', family: 'fam', position: 0),
      _candidate('f2', family: 'fam', position: 1),
      _candidate('f3', family: 'fam', position: 2),
      _candidate('a1', family: 'other', position: 3),
    ];
    final selection = LearningPlanner.select(
      continuationPool: const [],
      newWordPool: family,
      introducedToday: 0,
      dailyNewGoal: 10,
      batchSize: 3,
      maxNewByBudget: 10,
    );
    expect(selection.newWords.map((c) => c.word.id), ['f1', 'f2', 'a1']);
  });

  test('family may repeat only when no other family is available', () {
    final onlyFamily = [
      _candidate('f1', family: 'fam', position: 0),
      _candidate('f2', family: 'fam', position: 1),
      _candidate('f3', family: 'fam', position: 2),
    ];
    final selection = LearningPlanner.select(
      continuationPool: const [],
      newWordPool: onlyFamily,
      introducedToday: 0,
      dailyNewGoal: 10,
      batchSize: 3,
      maxNewByBudget: 10,
    );
    expect(selection.newWords.map((c) => c.word.id), ['f1', 'f2', 'f3']);
  });

  test('plan interleaves rounds, gives each word three scored stages, '
      'and can toggle spelling', () {
    final pool = [
      _candidate('w1', pos: 'v.', rank: 900, position: 0),
      _candidate('w2', pos: 'v.', rank: 950, position: 1),
      _candidate('w3', pos: 'n.', rank: 980, position: 2),
      _candidate('w4', pos: 'n.', rank: 1000, position: 3),
    ];
    final selection = LearningPlanner.select(
      continuationPool: const [],
      newWordPool: pool,
      introducedToday: 0,
      dailyNewGoal: 10,
      batchSize: 2,
      maxNewByBudget: 10,
    );
    final plan = LearningPlanner.buildPlan(
      sessionId: 's1',
      deckId: 'd1',
      startedAt: DateTime.utc(2026, 11, 21),
      batchSize: 2,
      selection: selection,
      distractorPool: pool,
      spellingEnabled: false,
    );

    expect(plan.targetCount, 2);
    expect(
      plan.queue.where((i) => i.kind.isScored).length,
      6,
    );
    expect(plan.queue[4].kind, LearningStepKind.delayedRecall);
    expect(plan.queue[4].wordId, 'w1');
    expect(plan.queue[6].kind, LearningStepKind.finalTest);

    final spelled = LearningPlanner.buildPlan(
      sessionId: 's1',
      deckId: 'd1',
      startedAt: DateTime.utc(2026, 11, 21),
      batchSize: 2,
      selection: selection,
      distractorPool: pool,
      spellingEnabled: true,
    );
    expect(
      spelled.queue.where((i) => i.kind == LearningStepKind.spelling).length,
      2,
    );
    expect(
      spelled.queue.where((i) => i.kind == LearningStepKind.delayedRecall),
      isEmpty,
    );
  });

  test('meaning choice is skipped when no credible distractor exists', () {
    final one = [_candidate('w1', position: 0)];
    final selection = LearningPlanner.select(
      continuationPool: const [],
      newWordPool: one,
      introducedToday: 0,
      dailyNewGoal: 1,
      batchSize: 1,
      maxNewByBudget: 1,
    );
    final plan = LearningPlanner.buildPlan(
      sessionId: 's1',
      deckId: 'd1',
      startedAt: DateTime.utc(2026, 11, 21),
      batchSize: 1,
      selection: selection,
      distractorPool: one,
      spellingEnabled: false,
    );
    expect(
      plan.queue.where((i) => i.kind == LearningStepKind.meaningChoice),
      isEmpty,
    );
    expect(plan.queue.where((i) => i.kind.isScored).length, 2);
  });

  group('meaning choice', () {
    final word = _candidate('w1', pos: 'v.', rank: 900, position: 0);
    final pool = [
      word,
      _candidate('w2', pos: 'v.', rank: 950, position: 1),
      _candidate('w3', pos: 'v.', rank: 970, position: 2),
      _candidate('w4', pos: 'n.', rank: 2000, position: 3),
      _candidate('w5', pos: 'n.', rank: 2100, position: 4),
    ];

    test('options are unique and deterministic from session and word', () {
      final a = LearningQuestionFactory.meaningChoice(
        sessionId: 's1',
        itemId: 'i1',
        word: word,
        distractorPool: pool,
      );
      final b = LearningQuestionFactory.meaningChoice(
        sessionId: 's1',
        itemId: 'i1',
        word: word,
        distractorPool: pool,
      );
      final c = LearningQuestionFactory.meaningChoice(
        sessionId: 's2',
        itemId: 'i1',
        word: word,
        distractorPool: pool,
      );
      expect(a, isNotNull);
      expect(a!.options, b!.options);
      expect(a.options.toSet().length, a.options.length);
      expect(a.options[a.correctOptionIndex!], '释义-w1');
      expect(a.options, isNot(c!.options));
    });

    test('prefers same part of speech and degrades to fewer options', () {
      final item = LearningQuestionFactory.meaningChoice(
        sessionId: 's1',
        itemId: 'i1',
        word: word,
        distractorPool: pool.take(3).toList(),
      );
      expect(item, isNotNull);
      expect(item!.options.length, 3);
      expect(item.options, containsAll(['释义-w2', '释义-w3']));

      final degraded = LearningQuestionFactory.meaningChoice(
        sessionId: 's1',
        itemId: 'i1',
        word: word,
        distractorPool: [word, pool[1]],
      );
      expect(degraded!.options.length, 2);
    });
  });
}
```

Create `test/vocabulary/daily_load_test.dart`:

```dart
import 'package:bilisub_studio/vocabulary/domain/learning/daily_load.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cold start uses 45 and 90 second defaults', () {
    expect(DailyLoadEstimator.medianSeconds(const [], fallback: 45), 45);
    expect(DailyLoadEstimator.medianSeconds([70, 80], fallback: 90), 90);
  });

  test('median uses middle value and averages an even sample', () {
    expect(
      DailyLoadEstimator.medianSeconds([40, 50, 60], fallback: 0),
      50,
    );
    expect(
      DailyLoadEstimator.medianSeconds([40, 50, 60, 70], fallback: 0),
      55,
    );
  });

  test('due work consumes the budget before new words', () {
    final allowed = DailyLoadEstimator.allowedNewWords(
      budgetMinutes: 15,
      dueCount: 20,
      reviewSeconds: 45,
      newWordSeconds: 90,
      remainingGoal: 10,
    );
    expect(allowed, 0);
  });

  test('new-word allowance never exceeds the remaining goal', () {
    final allowed = DailyLoadEstimator.allowedNewWords(
      budgetMinutes: 15,
      dueCount: 0,
      reviewSeconds: 45,
      newWordSeconds: 90,
      remainingGoal: 4,
    );
    expect(allowed, 4);
  });
}
```

- [ ] **Step 2: Run tests and verify failure**

```bash
flutter test test/vocabulary/learning_planner_test.dart test/vocabulary/daily_load_test.dart
```

Expected: missing implementation failures.

- [ ] **Step 3: Implement `daily_load.dart`**

```dart
import 'dart:math' as math;

class DailyLoadHistory {
  const DailyLoadHistory({
    required this.dueCount,
    required this.reviewResponseSeconds,
    required this.newWordSessionSeconds,
  });

  final int dueCount;
  final List<int> reviewResponseSeconds;
  final List<int> newWordSessionSeconds;
}

abstract final class DailyLoadEstimator {
  static const defaultReviewSeconds = 45;
  static const defaultNewWordSeconds = 90;

  static int medianSeconds(
    List<int> values, {
    required int fallback,
  }) {
    if (values.isEmpty) return fallback;
    final sorted = [...values]..sort();
    final middle = sorted.length ~/ 2;
    if (sorted.length.isOdd) return sorted[middle];
    return ((sorted[middle - 1] + sorted[middle]) / 2).round();
  }

  static int allowedNewWords({
    required int budgetMinutes,
    required int dueCount,
    required int reviewSeconds,
    required int newWordSeconds,
    required int remainingGoal,
  }) {
    if (remainingGoal <= 0 || newWordSeconds <= 0) return 0;
    final dueSeconds = dueCount * reviewSeconds;
    final available = budgetMinutes * 60 - dueSeconds;
    if (available <= 0) return 0;
    final byBudget = available ~/ newWordSeconds;
    return math.max(0, math.min(remainingGoal, byBudget));
  }
}
```

- [ ] **Step 4: Implement `learning_planner.dart`**

Use these exact public shapes:

```dart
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

abstract final class LearningPlanner {
  static LearningSelection select({
    required List<LearningCandidate> continuationPool,
    required List<LearningCandidate> newWordPool,
    required int introducedToday,
    required int dailyNewGoal,
    required int batchSize,
    required int maxNewByBudget,
  }) { ... }

  static LearningSessionPlan buildPlan({
    required String sessionId,
    required String deckId,
    required DateTime startedAt,
    required int batchSize,
    required LearningSelection selection,
    required List<LearningCandidate> distractorPool,
    required bool spellingEnabled,
  }) { ... }
}
```

Implementation rules:

- Sort continuation by `progress?.dueAt ?? progress?.firstIntroducedAt ?? epoch`; break ties by word id. Take at most `batchSize`.
- Sort new words by `deckPosition` then word id.
- `newCapacity = max(0, min(remainingGoal, min(maxNewByBudget, batchSize - continuation.length)))`, where `remainingGoal = max(0, dailyNewGoal - introducedToday)`.
- Apply the family run algorithm: choose in order; if the candidate's `familyId` equals the current run and the run is already 2, put it in a deferred list; otherwise choose it. If the chosen list is short, append deferred candidates. A null family resets the run.
- Create one `LearningWordSnapshot` per selected word; `isNew` is true only for the new pool.
- Queue order:
  1. For each word in selected order, add `wordCard` then optional `meaningChoice`.
  2. For each word, add `delayedRecall` or `spelling`.
  3. For each word, add `finalTest`.
- Queue ids: `w$index-r1-card`, `w$index-r1-choice`, `w$index-r2`, `w$index-r3`.
- Card round 1, choice round 1, recall/spelling round 2, final round 3.
- Choice uses `LearningQuestionFactory.meaningChoice`; omit on null.
- `targetCount = selection.length`; `batchSize` is passed through.
- Add a `fromCandidate` helper to `LearningWordSnapshot` in Task 1 or construct locally.

- [ ] **Step 5: Implement `learning_question_factory.dart`**

Public API:

```dart
abstract final class LearningQuestionFactory {
  static LearningQueueItem? meaningChoice({
    required String sessionId,
    required String itemId,
    required LearningCandidate word,
    required List<LearningCandidate> distractorPool,
  });
}
```

Rules:

- Exclude the target word, duplicate lemmas, and duplicate definitions.
- Sort candidates by:
  1. same part of speech first,
  2. absolute frequency-rank distance ascending (missing rank sorts last),
  3. same family first,
  4. lemma ascending.
- Take at most 3; if none remain, return null.
- Build `[correctDefinition, ...distractors]`, shuffle with `Random(_fnv1a('$sessionId:${word.word.id}:r1') & 0x7fffffff)`, and compute the new correct index.
- Use FNV-1a 32-bit over UTF-16 code units. `itemId` is stored unchanged; the seed does not use it.
- Return a `LearningQueueItem` with kind `meaningChoice`, round 1, options and correct index.

- [ ] **Step 6: Run domain tests and analyzer**

```bash
flutter test test/vocabulary/learning_models_test.dart test/vocabulary/learning_planner_test.dart test/vocabulary/daily_load_test.dart
flutter analyze
```

Expected: all pass.

---

### Task 3: Progress mapper and learning repository

**Files:**
- Create: `lib/vocabulary/data/mappers/progress_mapper.dart`
- Create: `lib/vocabulary/data/repositories/learning_repository.dart`
- Modify: `lib/vocabulary/data/repositories/word_repository.dart` (replace inline progress mapping with mapper)
- Test: `test/vocabulary/learning_repository_test.dart`

**Interfaces:**
- Consumes: `VocabularyDatabase`, `WordProgressRow`, Task 1/2 types.
- Produces:
  - `WordProgress progressFromRow(WordProgressRow row)`
  - `WordProgressRowsCompanion progressToCompanion(WordProgress progress)`
  - `LearningRepository.loadCandidates(String deckId)`
  - `countIntroducedOn(LocalDate day)`
  - `countPendingLearning(String deckId)`
  - `loadLoadHistory({required DateTime nowUtc})`
  - `findActiveLearningSession()`
  - `insertLearningSession(StudySessionRecord record)`
  - `saveLearningSession({required String id, required String queueJson, required int cursor, required DateTime updatedAt})`
  - `finishLearningSession({required String id, required String queueJson, required int cursor, required String summaryJson, required DateTime finishedAt})`
  - `abandonLearningSession(String id, DateTime now)`
  - `introduceWord({required String sessionId, required LearningWordSnapshot word, required String eventId, required DateTime nowUtc})`
  - `submitLearnAnswer({required String sessionId, required String queueJson, required StudyEventRecord event, required WordProgress progress, required DateTime updatedAt}) -> Future<bool>`
  - `loadProgressFor(Set<String> wordIds)`

- [ ] **Step 1: Write failing repository tests**

Seed a test DB with four words, one family, one deck, and settings.

Test exact behaviors:

```dart
test('loads candidates with primary senses, progress and family groups', ...);
test('introduceWord is idempotent and sets first_introduced_at', ...);
test('answer transaction writes event, progress and queue together', ...);
test('duplicate answer event id returns false and does not double count', ...);
test('active learning session resumes cursor and queue', ...);
test('pending learning excludes unseen and learned words', ...);
test('loadLoadHistory returns medians inputs and due count', ...);
```

Use `BuiltinSeeder(db).seedFromJson(seedJson)` for content. Use `StudySessionRecord` with a valid plan JSON produced by `LearningPlanner.buildPlan` or `'[]'` when the test only checks cursor.

Important assertions:

- After `introduceWord` twice, one `introduced` event and one progress row; `firstIntroducedAt` unchanged.
- After a first `submitLearnAnswer`, progress `consecutiveCorrect` is 1 and queue JSON contains the submitted item.
- The second call with the same event id returns `false`, and progress stays at 1.
- `findActiveLearningSession()` returns the newest active learn session; abandoned/completed rows are excluded.
- `countPendingLearning` counts `curriculumState == learning && fsrsState == newCard && lastReviewedAt == null` and `relearning && newCard`.
- Due count counts only `learning/review/relearning` FSRS rows whose due date/time has arrived; `newCard` is excluded.

- [ ] **Step 2: Run the repository tests and verify failure**

```bash
flutter test test/vocabulary/learning_repository_test.dart
```

- [ ] **Step 3: Implement `progress_mapper.dart`**

Map every `WordProgress` field, including streak day JSON, enums, dates and nullable FSRS fields. Use epoch UTC as the missing `updated_at` fallback, matching the Phase A domain behavior. Example core:

```dart
WordProgress progressFromRow(WordProgressRow row) {
  final state = CurriculumState.values.firstWhere(
    (value) => value.name == row.curriculumState,
    orElse: () => CurriculumState.unseen,
  );
  final fsrsState = FsrsState.values.firstWhere(
    (value) => value.name == row.fsrsState,
    orElse: () => FsrsState.newCard,
  );
  final streak = <LocalDate>[];
  try {
    for (final raw in jsonDecode(row.streakDayKeys) as List<dynamic>) {
      final day = LocalDate.tryParse(raw as String?);
      if (day != null) streak.add(day);
    }
  } catch (_) {}
  return WordProgress(
    wordId: row.wordId,
    curriculumState: state,
    consecutiveCorrect: row.consecutiveCorrect,
    streakDays: List.unmodifiable(streak),
    baseLearningCompleteAt: _date(row.baseLearningCompleteAt),
    firstIntroducedAt: _date(row.firstIntroducedAt),
    lastReviewedAt: _date(row.lastReviewedAt),
    dueAt: _date(row.dueAt),
    dueDate: LocalDate.tryParse(row.dueDate),
    intervalDays: row.intervalDays,
    fsrsStability: row.fsrsStability,
    fsrsDifficulty: row.fsrsDifficulty,
    fsrsState: fsrsState,
    fsrsStep: row.fsrsStep,
    fsrsReps: row.fsrsReps,
    fsrsLapses: row.fsrsLapses,
    reviewCount: row.reviewCount,
    lapseCount: row.lapseCount,
    lastRating: _rating(row.lastRating),
    elapsedDaysAtReview: row.elapsedDaysAtReview,
    desiredRetention: row.desiredRetention,
    masteredAt: _date(row.masteredAt),
    suspendedAt: _date(row.suspendedAt),
    updatedAt: _date(row.updatedAt) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
  );
}
```

`progressToCompanion` writes `userId: const Value('local')`, all fields, and `updatedAt` ISO.

Update `word_repository.dart` progress construction to `progressFromRow(progressRow)`.

- [ ] **Step 4: Implement `loadCandidates`**

Use Drift select queries, not a giant raw SQL join:

1. Read deck words for the deck ordered by position.
2. Read words for those ids.
3. Read senses and keep the lowest `senseRank` per word.
4. Read `word_progress` for `local`.
5. Read all family relations; build components by union-find over the deck word ids; `familyId` is the component's smallest word id.
6. Return only words with a non-empty definition.

`LearningCandidate.deckPosition` comes from `deck_words.position`.

- [ ] **Step 5: Implement session persistence and idempotent writes**

`introduceWord` transaction:

```dart
return _db.transaction(() async {
  final seen = await (_db.select(_db.studyEvents)
        ..where((t) => t.id.equals(eventId)))
      .getSingleOrNull();
  if (seen != null) return false;
  final existing = await (_db.select(_db.wordProgressRows)
        ..where((t) => t.userId.equals('local') & t.wordId.equals(word.wordId)))
      .getSingleOrNull();
  final nowIso = nowUtc.toUtc().toIso8601String();
  if (existing == null) {
    final progress = WordProgress(
      wordId: word.wordId,
      curriculumState: CurriculumState.learning,
      firstIntroducedAt: nowUtc.toUtc(),
      dueAt: nowUtc.toUtc(),
      dueDate: LocalDate.fromDateTime(nowUtc.toLocal()),
      updatedAt: nowUtc.toUtc(),
    );
    await _db.into(_db.wordProgressRows).insert(
      progressToCompanion(progress),
    );
  } else if (existing.firstIntroducedAt == null) {
    await (_db.update(_db.wordProgressRows)
          ..where((t) => t.userId.equals('local') & t.wordId.equals(word.wordId)))
        .write(WordProgressRowsCompanion(
      curriculumState: const Value('learning'),
      firstIntroducedAt: Value(nowIso),
      dueAt: Value(nowIso),
      dueDate: Value(LocalDate.fromDateTime(nowUtc.toLocal()).toString()),
      updatedAt: Value(nowIso),
    ));
  }
  await _db.into(_db.studyEvents).insert(StudyEventsCompanion.insert(
    id: eventId,
    sessionId: Value(sessionId),
    wordId: word.wordId,
    eventType: 'introduced',
    createdAt: nowIso,
    payloadJson: Value(jsonEncode({'wordId': word.wordId})),
  ));
  return true;
});
```

`submitLearnAnswer` transaction:

1. If event id exists, return `false`.
2. Insert event.
3. `insertOnConflictUpdate(progressToCompanion(progress))`.
4. Update `study_sessions.queue_json` and `updated_at`; leave cursor unchanged.
5. Return true.

- [ ] **Step 6: Implement status and load-history queries**

`countPendingLearning` SQL:

```sql
SELECT COUNT(*) AS n
FROM deck_words dw
JOIN word_progress p ON p.word_id = dw.word_id AND p.user_id = 'local'
WHERE dw.deck_id = ?
  AND p.fsrs_state = 'newCard'
  AND (
    p.curriculum_state = 'relearning'
    OR (p.curriculum_state = 'learning' AND p.last_reviewed_at IS NULL)
  )
```

`loadLoadHistory` returns:

- `dueCount` from non-new FSRS rows due now or earlier;
- last-7-day non-voided `review_answer.response_ms`;
- per-word first `learn_answer` session totals from the last 7 days (group rows by word, choose the earliest session, sum that session's response times).

- [ ] **Step 7: Run repository tests and checker**

```bash
flutter test test/vocabulary/learning_repository_test.dart test/vocabulary/word_repository_test.dart
flutter analyze
```

---

### Task 4: Controller start, resume, abandon, and Today status

**Files:**
- Modify: `lib/vocabulary/application/vocabulary_controller.dart`
- Test: `test/vocabulary/learning_controller_start_test.dart`

**Interfaces:**
- Consumes: repository and domain.
- Produces controller fields/getters:
  - `LearningSessionPlan? learningSession`
  - `int learningCursor`
  - `LearningFeedback? learningFeedback`
  - `LearningSummary? learningSummary`
  - `bool learningBusy`
  - `String? learningError`
  - `String? learningNotice`
  - `bool hasActiveLearningSession`
  - `int pendingLearningCount`
  - `LearningQueueItem? get currentLearningItem`
  - `LearningWordSnapshot? get currentLearningWord`
- Produces methods:
  - `Future<void> startLearning({bool forceNew = false})`
  - `Future<void> closeLearning()`
  - `Future<void> abandonLearning()`

- [ ] **Step 1: Write failing start/resume tests**

Set settings before `init()`:

```dart
await SettingsRepository(db).save(
  const VocabularySettings.defaults().copyWith(
    dailyNewGoal: 2,
    learnBatchSize: 2,
  ),
);
await controller.init();
```

Use a seed with two words.

Tests:

1. `startLearning()` creates an active session with two words, `currentLearningItem.kind == wordCard`, target 2, and exactly one word introduced (`today.introducedToday == 1`). The DB has one active session and one `introduced` event.
2. `closeLearning()` keeps the DB session active; `refreshToday()` shows `hasActiveLearningSession == true`; starting again returns the same session id and cursor.
3. `abandonLearning()` marks the DB session abandoned. A new session has a different id, and already-introduced words are not counted again (`introducedToday` stays 1).
4. `startLearning(forceNew: true)` abandons the active session and opens a new one.
5. `pendingLearningCount` counts the introduced, unscored learning word.
6. When all candidate words are learned, a start attempt leaves `learningSession == null` and sets a human-readable `learningNotice`.

- [ ] **Step 2: Run and verify failure**

```bash
flutter test test/vocabulary/learning_controller_start_test.dart
```

- [ ] **Step 3: Add controller state and initialization hooks**

Add imports for `dart:convert`, `dart:math`, `package:uuid/uuid.dart`, repository, mapper not needed, and learning domain files.

After the today summary in `init()`, call `_refreshLearningStatus()`. In `refreshToday()`, do the same after loading the summary. Do not let status errors overwrite a previously loaded today summary unless they are real DB errors.

`startLearning` algorithm:

```dart
Future<void> startLearning({bool forceNew = false}) async {
  if (!_initialized || learningBusy) return;
  final deckId = selectedDeckId;
  if (deckId == null) {
    learningNotice = '当前没有可用词书。';
    _notify();
    return;
  }
  learningBusy = true;
  learningError = null;
  learningNotice = null;
  _notify();
  try {
    final repo = LearningRepository(_db);
    if (learningSession != null && !forceNew) return;
    if (learningSession != null && forceNew) {
      await abandonLearning();
    }
    final active = await repo.findActiveLearningSession();
    if (active != null && !forceNew) {
      await _resumeStoredSession(repo, active);
      return;
    }
    if (active != null && forceNew) {
      await repo.abandonLearningSession(active.id, _clock.nowUtc());
    }
    final today = LocalDate.today(_clock);
    final candidates = await repo.loadCandidates(deckId);
    final introduced = await repo.countIntroducedOn(today);
    final history = await repo.loadLoadHistory(nowUtc: _clock.nowUtc());
    final reviewSeconds = DailyLoadEstimator.medianSeconds(
      history.reviewResponseSeconds,
      fallback: DailyLoadEstimator.defaultReviewSeconds,
    );
    final newWordSeconds = DailyLoadEstimator.medianSeconds(
      history.newWordSessionSeconds,
      fallback: DailyLoadEstimator.defaultNewWordSeconds,
    );
    final maxNewByBudget = DailyLoadEstimator.allowedNewWords(
      budgetMinutes: settings.dailyMinuteBudget,
      dueCount: history.dueCount,
      reviewSeconds: reviewSeconds,
      newWordSeconds: newWordSeconds,
      remainingGoal: settings.dailyNewGoal - introduced,
    );
    final selection = LearningPlanner.select(
      continuationPool: candidates.where(_isContinuationCandidate).toList(),
      newWordPool: candidates
          .where((c) => c.progress?.curriculumState == CurriculumState.unseen ||
              c.progress == null)
          .toList(),
      introducedToday: introduced,
      dailyNewGoal: settings.dailyNewGoal,
      batchSize: settings.learnBatchSize,
      maxNewByBudget: maxNewByBudget,
    );
    if (selection.isEmpty) {
      learningNotice = _emptyLearningNotice(
        introduced: introduced,
        history: history,
      );
      _notify();
      return;
    }
    final sessionId = const Uuid().v4();
    final plan = LearningPlanner.buildPlan(
      sessionId: sessionId,
      deckId: deckId,
      startedAt: _clock.nowUtc(),
      batchSize: settings.learnBatchSize,
      selection: selection,
      distractorPool: candidates,
      spellingEnabled: settings.learnSpellingEnabled,
    );
    await repo.insertLearningSession(StudySessionRecord(
      id: sessionId,
      kind: SessionKind.learn,
      status: SessionStatus.active,
      startedAt: _clock.nowUtc(),
      queueJson: plan.toJson(),
      cursor: 0,
      deckId: deckId,
      targetCount: plan.targetCount,
      batchSize: plan.batchSize,
    ));
    learningSession = plan;
    learningCursor = 0;
    learningFeedback = null;
    learningSummary = null;
    await _ensureCurrentWordIntroduced(repo);
    await _refreshLearningStatus(repo: repo);
    await refreshToday();
  } catch (err, stack) {
    learningError = '学习会话启动失败：$err';
    debugPrint('startLearning: $err\n$stack');
  } finally {
    learningBusy = false;
    _notify();
  }
}
```

Important: in the early return while `learningBusy` is true, set it false before returning. Use a local `started` guard or restructure so `finally` always runs. The snippet above uses `return` inside `try`; Dart runs `finally`, so the spinner clears. Fine.

`_resumeStoredSession` parses `active.queueJson`, sets cursor, feedback from the current submitted item if present, clears summary, and calls `_ensureCurrentWordIntroduced`.

`_ensureCurrentWordIntroduced` calls `repo.introduceWord` only for the current snapshot where `isNew == true`. The event id is `'learn:${plan.id}:introduced:${word.wordId}'`.

`closeLearning` clears local session/cursor/feedback, leaves the DB row active, calls `_refreshLearningStatus()` and notifies. `learningSummary` is not cleared by close.

`abandonLearning` marks the stored active session abandoned if present, clears local session, and refreshes status/today. It keeps today's introduced count.

`_refreshLearningStatus` sets `hasActiveLearningSession = active != null` and `pendingLearningCount = await repo.countPendingLearning(deckId)`. If the local session is active, force `hasActive=true`.

- [ ] **Step 4: Run start/resume tests**

```bash
flutter test test/vocabulary/learning_controller_start_test.dart test/vocabulary/vocabulary_controller_test.dart
flutter analyze
```

---

### Task 5: Controller hints, answers, advance and summary

**Files:**
- Modify: `lib/vocabulary/application/vocabulary_controller.dart`
- Test: `test/vocabulary/learning_controller_answer_test.dart`

**Interfaces:**
- Produces:
  - `LearningWordSnapshot? get currentLearningWord`
  - `Future<void> revealLearningHint()`
  - `Future<void> advanceLearning()`
  - `Future<void> answerMeaningChoice(int optionIndex)`
  - `Future<void> answerDelayedRecall(bool remembered)`
  - `Future<void> answerSpelling(String input)`
  - `Future<void> answerFinalTest(bool known)`
  - `void closeLearningSummary()`

- [ ] **Step 1: Write failing answer tests**

Use two words, goal 2, batch 2. Tests:

1. Card A, then `revealLearningHint`, then `advanceLearning`, then answer choice A correctly. Feedback is correct but `counted == false`; progress streak stays 0; the persisted queue has `hintUsed == true` on both the card and choice.
2. Close and resume after the choice submission; the current item remains the submitted choice and has feedback. This verifies cursor does not advance until the learner taps continue.
3. No-hint correct choice increments to 1. Wrong choice resets to 0.
4. Wrong terminal answer resets; correct terminal with no hint increments.
5. `answerSpelling` accepts `' Abandon '` for lemma `abandon`; after a hint, it is correct but not counted.
6. Submission is guarded: calling the same answer method twice does not create two events or increment twice.
7. Complete a two-word session by advancing/answering all items; `learningSummary.entries.length == 2`; each entry has three scored attempts and three correct (if all correct); summary JSON is in `study_sessions`; the session status is `completed`.
8. `answerDelayedRecall(false)` clears streak days.

- [ ] **Step 2: Run and verify failure**

```bash
flutter test test/vocabulary/learning_controller_answer_test.dart
```

- [ ] **Step 3: Implement hint persistence**

`revealLearningHint` only allows `wordCard`, `delayedRecall`, or `spelling`, and only before submission. It:

1. Sets `hintUsed` on the current item.
2. If the current item is a `wordCard`, also sets `hintUsed` on the first future `meaningChoice` for the same word.
3. Rebuilds the plan with the updated queue.
4. Calls `repo.saveLearningSession(id, queueJson, cursor, updatedAt)`.
5. Updates local state and notifies.

Do not reveal the correct choice text on the choice screen. The choice uses the hint only for scoring.

- [ ] **Step 4: Implement the shared answer transaction**

Private method shape:

```dart
Future<void> _answer({
  required bool correct,
  int? selectedOptionIndex,
  String? typedAnswer,
}) async {
  if (learningBusy) return;
  final plan = learningSession;
  final item = currentLearningItem;
  if (plan == null || item == null || !item.kind.isScored ||
      item.submitted || item.skipped) {
    return;
  }
  learningBusy = true;
  learningError = null;
  _notify();
  try {
    final repo = LearningRepository(_db);
    final now = _clock.nowUtc();
    final current = await repo.loadProgressFor({item.wordId});
    final progress = current[item.wordId];
    if (progress == null) {
      throw StateError('找不到单词进度：${item.wordId}');
    }
    final hint = item.hintUsed;
    final updatedProgress = applyRating(
      progress,
      rating: correct ? Rating.good : Rating.again,
      today: LocalDate.today(_clock),
      nowUtc: now,
      hintUsed: hint,
      wasReviewState: false,
    );
    final learned = isBaseLearningComplete(updatedProgress);
    final updatedItems = plan.queue.map((entry) {
      if (entry.id == item.id) {
        return entry.copyWith(
          submitted: true,
          selectedOptionIndex: selectedOptionIndex,
          typedAnswer: typedAnswer,
          wasCorrect: correct,
        );
      }
      if (learned &&
          entry.wordId == item.wordId &&
          entry.id != item.id &&
          !entry.submitted &&
          !entry.skipped) {
        return entry.copyWith(skipped: true, skipReason: 'learned');
      }
      return entry;
    }).toList(growable: false);
    final updatedPlan = plan.copyWith(queue: updatedItems);
    final responseMs = _questionShownAt == null
        ? 0
        : now.difference(_questionShownAt!).inMilliseconds.clamp(0, 600000);
    final event = StudyEventRecord(
      id: 'learn:${plan.id}:${item.id}',
      wordId: item.wordId,
      eventType: 'learn_answer',
      createdAt: now,
      sessionId: plan.id,
      questionType: item.kind.questionType,
      wasCorrect: correct,
      hintUsed: hint,
      responseMs: responseMs,
      payloadJson: jsonEncode({
        'itemId': item.id,
        'phase': item.round,
        'selectedOptionIndex': selectedOptionIndex,
        'typedAnswer': typedAnswer,
        'optionCount': item.options.length,
        'hintUsed': hint,
        'wasCorrect': correct,
      }),
    );
    final inserted = await repo.submitLearnAnswer(
      sessionId: plan.id,
      queueJson: updatedPlan.toJson(),
      event: event,
      progress: updatedProgress,
      updatedAt: now,
    );
    if (!inserted) {
      await _resumeFromDatabase(repo);
      return;
    }
    learningSession = updatedPlan;
    learningFeedback = LearningFeedback(
      itemId: item.id,
      wordId: item.wordId,
      wasCorrect: correct,
      hintUsed: hint,
      counted: correct && !hint,
      consecutiveCorrect: updatedProgress.consecutiveCorrect,
      streakDayCount:
          updatedProgress.streakDays.map((d) => d.toString()).toSet().length,
      baseLearningComplete: learned,
    );
    _questionShownAt = null;
    await _refreshLearningStatus(repo: repo);
    await refreshToday();
  } catch (err, stack) {
    learningError = '保存学习答案失败：$err';
    debugPrint('answerLearning: $err\n$stack');
  } finally {
    learningBusy = false;
    _notify();
  }
}
```

Public methods:

- `answerMeaningChoice` validates 0 <= index < options.length and calls `_answer` with correct = index == correctOptionIndex.
- `answerDelayedRecall(remembered)` calls `_answer(correct: remembered)`.
- `answerSpelling(input)` normalizes trim/lowercase/collapse whitespace and compares to the word's normalized lemma.
- `answerFinalTest(known)` calls `_answer(correct: known)`.
- `advanceLearning`:
  - If the current scored item is unsubmitted, return.
  - Find the next non-skipped index.
  - Persist session queue/cursor before changing local state.
  - If no next index, load progress for all plan words, build and persist the summary, set `learningSummary`, clear the active local session, and refresh status/today.
  - Otherwise set cursor and `_questionShownAt = now`, ensure the next word is introduced, notify.

- [ ] **Step 5: Handle resume feedback**

`_resumeStoredSession` must detect a current submitted scored item and reconstruct `LearningFeedback` from the item plus stored progress. The UI can then display feedback and continue without re-answering. Do not write another event.

- [ ] **Step 6: Run answer tests and existing domain tests**

```bash
flutter test test/vocabulary/learning_controller_start_test.dart test/vocabulary/learning_controller_answer_test.dart test/vocabulary/curriculum_test.dart
flutter analyze
```

---

### Task 6: Today entry and learning session UI

**Files:**
- Modify: `lib/vocabulary/presentation/today_view.dart`
- Modify: `lib/vocabulary/presentation/vocabulary_view.dart`
- Create: `lib/vocabulary/presentation/learning_view.dart`
- Test: `test/vocabulary/vocabulary_view_test.dart`
- Test: `test/vocabulary/learning_view_test.dart`

**Interfaces:**
- Consumes controller fields/methods from Tasks 4-5.
- Produces UI keys:
  - `vocabulary-start-learning`
  - `vocabulary-restart-learning`
  - `learning-continue`
  - `learning-reveal`
  - `learning-option-$index`
  - `learning-recall-remember`
  - `learning-recall-forgot`
  - `learning-final-known`
  - `learning-final-unknown`
  - `learning-spelling-field`
  - `learning-spelling-submit`
  - `learning-exit`

- [ ] **Step 1: Update Today copy and add a failing start-button test**

In `today_view.dart` replace the phase-A sentence with:

```text
按本地词书安排今日新词，学习记录只保存在这台电脑。
```

Add a prominent task panel above the metric cards:

- Left: `今日新词`, `introduced / goal`, a status line:
  - active session: `上次会话可以继续。`
  - pending continuation > 0: `还有 $pendingLearningCount 个待续词。`
  - otherwise: `进入词卡后计入今日新词。`
- Button:
  - active or pending: `继续学习`
  - else if introduced >= goal: `今日新词已完成` disabled
  - else: `开始学习`
- Button key `vocabulary-start-learning`; onPressed `controller.startLearning`.
- If `hasActiveLearningSession`, show a small text button `放弃并重新开始` key `vocabulary-restart-learning`. Confirm with an `AlertDialog` titled `重新开始学习？` and body `上次未完成的词会留在待续池，不计入新的新词。`; confirm calls `controller.startLearning(forceNew: true)`.
- Show `controller.learningNotice` and `controller.learningError` inline below the button with danger color for errors.

Add to `vocabulary_view_test.dart`:

```dart
testWidgets('shows a start-learning action on Today', (tester) async {
  final controller = await _controller();
  addTearDown(controller.dispose);
  await tester.pumpWidget(_app(controller));
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('vocabulary-start-learning')), findsOneWidget);
  expect(find.text('开始学习'), findsOneWidget);
});
```

- [ ] **Step 2: Implement the session view shell**

Create `learning_view.dart`. Required structure:

```dart
class LearningView extends StatefulWidget {
  const LearningView({super.key});
  @override
  State<LearningView> createState() => _LearningViewState();
}
```

The build method:

- Watches `VocabularyController`.
- Gets `currentLearningItem` and `currentLearningWord`.
- If either is null, shows a centered `正在整理学习队列…` fallback.
- Resets the spelling text controller whenever the current item id changes.
- Renders a 56px header with:
  - pill `学习 · 本地词书`;
  - `新词 ${wordNumber}/${session.targetCount} · 本轮 ${item.round}/3`;
  - `退出` text button key `learning-exit` calling `controller.closeLearning`.
- Renders a scrollable centered body `ConstrainedBox(maxWidth: 640)`.
- Shows a red inline error panel when `learningError != null`.
- Shows a small linear progress indicator when `learningBusy`.
- Renders `_QuestionCard` and, after submission, `_FeedbackPanel`.

`_QuestionCard` switch by kind:

**wordCard**

- Lemma at 34px, IPA and POS pill.
- If `hintUsed`, show definition + example + translation and a note `已查看释义，下一题答对不计连续正确。`
- If not, show a muted `先回想词义，再继续。`
- Buttons:
  - `查看释义` key `learning-reveal`, only if not hintUsed, calls `revealLearningHint`.
  - `继续` key `learning-continue`, calls `advanceLearning`.

**meaningChoice**

- Lemma, IPA, instruction `选择正确的中文释义`.
- If `hintUsed`, show `已使用词卡提示：答对不计入连续正确。`
- Options as full-width clickable white cards with a visible number `1`-`4`, option text, key `learning-option-$i`.
- Before submission, tap calls `answerMeaningChoice(i)`. After submission, all options disable and the correct option has a check icon plus `正确选项`; the selected wrong option has a cancel icon plus `已选`.
- Do not show the definition separately before submission.

**delayedRecall**

- Lemma, IPA, example English if present.
- Example translation hidden until `hintUsed || submitted`.
- If no example, show `回想词义。`
- Before submission: `查看释义` key `learning-reveal`; `想起` key `learning-recall-remember`; `没想起` key `learning-recall-forgot`.
- If hintUsed, show the definition and translation plus the hint note.
- After submission, show the full definition and translation.

**spelling**

- Chinese definition as the main prompt; note `看义拼写`.
- Before submission: text field key `learning-spelling-field`, hint button `查看答案` key `learning-reveal`, submit button key `learning-spelling-submit`.
- If hintUsed, show the lemma above the field and the hint note.
- Submit trims input; empty input does not submit.
- Enter in the text field submits.
- After submission, show the correct lemma and example.

**finalTest**

- Show only the lemma (no definition, IPA, example, or options).
- Instruction `无提示终测：只凭记忆判断`.
- Before submission: `认识` key `learning-final-known`; `不认识` key `learning-final-unknown`.
- After submission, show definition, example and translation.

- [ ] **Step 3: Implement feedback and continue**

`_FeedbackPanel`:

- Correct/incorrect icon plus explicit text `答对了` / `答错了`.
- If correct and hint: `使用提示，本次不计入连续正确。`
- If correct and no hint: `连续正确 +1。`
- If wrong: `连续正确已清零。`
- Show current `连续正确 x/4` and, if base learning completes, `已完成基础学习。`
- Continue button key `learning-continue`; label `完成学习` when this is the last non-skipped item, otherwise `继续`.
- Calls `advanceLearning`.

Use `AppColors.greenSoft`/`greenDeep` for correct and `dangerSoft`/`danger` for incorrect; the icon and text carry the same meaning.

- [ ] **Step 4: Add keyboard support and semantics**

Wrap the session body in:

```dart
CallbackShortcuts(
  bindings: {
    const SingleActivator(LogicalKeyboardKey.escape): controller.closeLearning,
    if (item.kind == LearningStepKind.meaningChoice && !item.submitted)
      for (var i = 0; i < item.options.length && i < 4; i++)
        SingleActivator(LogicalKeyboardKey.digit1 + i): () =>
            controller.answerMeaningChoice(i),
    if (item.kind == LearningStepKind.finalTest && !item.submitted) ...{
      const SingleActivator(LogicalKeyboardKey.digit1): () =>
          controller.answerFinalTest(true),
      const SingleActivator(LogicalKeyboardKey.digit2): () =>
          controller.answerFinalTest(false),
    },
    if (!item.submitted && item.kind != LearningStepKind.finalTest &&
        item.kind != LearningStepKind.spelling)
      const SingleActivator(LogicalKeyboardKey.space): () =>
          controller.revealLearningHint(),
    if (item.submitted || item.kind == LearningStepKind.wordCard)
      const SingleActivator(LogicalKeyboardKey.enter): () =>
          controller.advanceLearning(),
  },
  child: Focus(autofocus: true, child: ...),
)
```

Build the map with a helper so duplicate `Enter` bindings do not occur and `SingleActivator(LogicalKeyboardKey.digit1 + i)` uses `LogicalKeyboardKey.digit1.value + i` if Dart does not define integer addition. Do not bind digits or space while the spelling field is focused.

Add `Semantics(button: true, label: '选项 ${i + 1}：${item.options[i]}')` around option cards and visible text on all action buttons.

- [ ] **Step 5: Switch `VocabularyView` to session mode**

At the top of `build`, watch the controller and:

```dart
if (controller.learningSummary != null) return const LearningSummaryView();
if (controller.learningSession != null) return const LearningView();
```

Then keep the existing header/tab Today or Wordbook. While loading/error, retain the Phase A states. If the session starts, the session view replaces the tabs; exit returns to Today because `closeLearning` clears the session.

- [ ] **Step 6: Write the widget flow test**

Create `test/vocabulary/learning_view_test.dart` with a two-word seed and settings `dailyNewGoal: 2`, `learnBatchSize: 2`.

Test 1:

1. Pump `VocabularyView` with an initialized controller.
2. Tap `vocabulary-start-learning`.
3. Expect a word card and `本轮 1/3`.
4. Tap `learning-reveal`; expect the definition and the hint note.
5. Tap `learning-continue`; expect the meaning-choice screen.
6. Read `controller.currentLearningItem!.correctOptionIndex!` and tap `learning-option-$correct`.
7. Expect `答对了` and the not-counted hint text.
8. Tap `learning-continue`; expect the next word card.
9. Tap `learning-exit`; expect `今日任务` again and `继续学习`.

Test 2 (keyboard):

1. Start a fresh controller/session.
2. On the card, send `LogicalKeyboardKey.enter`; expect the choice screen.
3. Send the digit key for the correct option; expect feedback.

If widget keyboard focus proves unreliable on Windows CI, keep the key bindings and cover the same flow via taps; do not remove keyboard support.

- [ ] **Step 7: Run widget tests**

```bash
flutter test test/vocabulary/vocabulary_view_test.dart test/vocabulary/learning_view_test.dart
flutter analyze
```

Expected: pass; existing wordbook/search/detail tests still pass.

---

### Task 7: Learning summary UI and full learning widget test

**Files:**
- Create: `lib/vocabulary/presentation/learning_summary_view.dart`
- Modify: `lib/vocabulary/presentation/vocabulary_view.dart`
- Test: `test/vocabulary/learning_view_test.dart`

**Interfaces:**
- Consumes `learningSummary`, `closeLearningSummary`, `startLearning`.
- Produces keys: `summary-return`, `summary-again`.

- [ ] **Step 1: Add a failing completion-to-summary test**

Use one word, goal 1, batch 1. This session has card, recall, final because there is no distractor pool. Drive it:

1. Start; tap `learning-continue` on the card.
2. Tap `learning-recall-remember`.
3. Expect `答对了`; tap `learning-continue`.
4. On the final test, assert the definition text is absent before answering; tap `learning-final-known`.
5. Expect `答对了`; tap `learning-continue`.
6. Expect `学习小结`, the lemma, `本次 2/2 正确`, `还需 2 次正确`, and `尚未排期`.
7. Tap `summary-return`; expect `今日任务` and `1 / 1`.

- [ ] **Step 2: Implement the summary view**

Top header:

- `学习小结` heading.
- `返回今日` text button key `summary-return`.
- Summary metric line: `本次 ${correct}/${scored} 正确`.
- Optional `已引入 ${introduced} / ${goal}` line.

For each entry, a white row/card with:

- lemma and definition;
- `本次 ${correctCount}/${scoredCount} 正确`;
- `连续 ${consecutiveCorrect}/4`;
- status:
  - `基础学习已完成` when `baseLearningComplete`;
  - else if `needsCrossDay` -> `还需跨天 1 次`;
  - else -> `还需 ${remainingCorrect} 次正确`;
- `下一次到期`: `尚未排期` when dueAt is null; otherwise local date label (`今天 / 明天 / N 天后 / 已逾期 N 天`).
- If `skippedCount > 0`, show `本次跳过 ${skippedCount} 个阶段` (for early completion).

Bottom actions:

- `返回今日` key `summary-return`, calls `controller.closeLearningSummary()`.
- `再来一组` key `summary-again`, calls `controller.startLearning()`.
- Show `learningNotice` if a new session could not start.
- Do not add a review button in Phase B. The Today review area remains Phase C.

- [ ] **Step 3: Run the summary test**

```bash
flutter test test/vocabulary/learning_view_test.dart
flutter analyze
```

---

### Task 8: Full regression, package, deploy and packaged acceptance

**Files:**
- No new source files.
- Verify: `lib/vocabulary/**`, `test/vocabulary/**`, `windows/runner/**`.
- Deploy: `D:\English-learn\BiliSub Studio`.

- [ ] **Step 1: Run all analysis and tests**

```bash
cd /d/English-learn/app
flutter analyze
flutter test
```

Expected: zero analyzer issues; all tests pass. Record the test count.

- [ ] **Step 2: Verify the native asset cache before a release build**

```bash
cd /d/English-learn/app
bash tool/prepare_native_assets.sh
```

The script must report the FSRS and SQLite DLLs present with the recorded hashes. If the cache was cleaned, do not build until the script restores both files.

- [ ] **Step 3: Build Windows release**

```bash
flutter build windows --release
```

Expected: success. Verify these files exist:

```text
build/windows/x64/runner/Release/fsrs_dart.dll
build/windows/x64/runner/Release/sqlite3.dll
build/windows/x64/runner/Release/bilisub_studio.exe
```

- [ ] **Step 4: Back up and deploy the package**

Stop the running packaged app first. Move the current `D:\English-learn\BiliSub Studio` directory to a timestamped backup such as `BiliSub Studio.backup-2026-11-21-B`; do not permanently delete it. Copy the fresh Release bundle to `D:\English-learn\BiliSub Studio`.

Do not touch `D:\BiliSub\config.json` or any listening data.

- [ ] **Step 5: Packaged-app acceptance**

Launch `D:\English-learn\BiliSub Studio\bilisub_studio.exe` and verify:

1. Sidebar -> 单词背诵 -> Today shows `开始学习` and `0 / 10` (or the current local DB count).
2. Start learning. The word card appears. `查看释义` reveals definition; `继续` opens meaning choice.
3. A correct choice shows `答对了` and a visible icon/text. `继续` advances interleaved to the next word card.
4. Exit to Today. It shows `继续学习`, `待续` count, and the introduced count increased by one per entered word card.
5. Resume. The session returns to the same cursor.
6. Complete the full batch. The learning summary lists every word, scored results, streak, remaining correct/cross-day text, and `尚未排期`.
7. Restart the packaged app. The completed session is no longer active; learning progress (`introduced`, `consecutive` via wordbook detail if available) persists.
8. Listening page still opens and plays its existing UI. No listening state was changed.
9. Confirm `%APPDATA%\English-learn\vocabulary.sqlite` has one `study_sessions` row for the completed session and matching `learn_answer`/`introduced` events.

- [ ] **Step 6: Final result**

Report:

- test count and analyzer result;
- release build path and native DLL presence;
- deployed path and backup path;
- packaged acceptance checks completed and any automation limitation.

Do not claim completion for any check that was not actually run.