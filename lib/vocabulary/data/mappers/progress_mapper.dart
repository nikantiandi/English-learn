import 'dart:convert';

import 'package:drift/drift.dart';

import '../../domain/local_date.dart';
import '../../domain/models.dart';
import '../database.dart';

WordProgress progressFromRow(WordProgressRow row) {
  final curriculum = CurriculumState.values.firstWhere(
    (value) => value.name == row.curriculumState,
    orElse: () => CurriculumState.unseen,
  );
  final fsrs = FsrsState.values.firstWhere(
    (value) => value.name == row.fsrsState,
    orElse: () => FsrsState.newCard,
  );
  final streak = <LocalDate>[];
  try {
    for (final raw in jsonDecode(row.streakDayKeys) as List<dynamic>) {
      final day = LocalDate.tryParse(raw as String?);
      if (day != null) streak.add(day);
    }
  } catch (_) {
    // A malformed streak list must not hide the rest of the progress row.
  }

  return WordProgress(
    wordId: row.wordId,
    curriculumState: curriculum,
    consecutiveCorrect: row.consecutiveCorrect,
    streakDays: List<LocalDate>.unmodifiable(streak),
    baseLearningCompleteAt: _date(row.baseLearningCompleteAt),
    firstIntroducedAt: _date(row.firstIntroducedAt),
    lastReviewedAt: _date(row.lastReviewedAt),
    dueAt: _date(row.dueAt),
    dueDate: LocalDate.tryParse(row.dueDate),
    intervalDays: row.intervalDays,
    fsrsStability: row.fsrsStability,
    fsrsDifficulty: row.fsrsDifficulty,
    fsrsState: fsrs,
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

WordProgressRowsCompanion progressToCompanion(WordProgress progress) {
  return WordProgressRowsCompanion.insert(
    userId: const Value('local'),
    wordId: progress.wordId,
    curriculumState: Value(progress.curriculumState.name),
    consecutiveCorrect: Value(progress.consecutiveCorrect),
    streakDayKeys: Value(
      jsonEncode(progress.streakDays.map((day) => day.toString()).toList()),
    ),
    baseLearningCompleteAt: Value(_iso(progress.baseLearningCompleteAt)),
    firstIntroducedAt: Value(_iso(progress.firstIntroducedAt)),
    lastReviewedAt: Value(_iso(progress.lastReviewedAt)),
    dueAt: Value(_iso(progress.dueAt)),
    dueDate: Value(progress.dueDate?.toString()),
    intervalDays: Value(progress.intervalDays),
    fsrsStability: Value(progress.fsrsStability),
    fsrsDifficulty: Value(progress.fsrsDifficulty),
    fsrsState: Value(progress.fsrsState.name),
    fsrsStep: Value(progress.fsrsStep),
    fsrsReps: Value(progress.fsrsReps),
    fsrsLapses: Value(progress.fsrsLapses),
    reviewCount: Value(progress.reviewCount),
    lapseCount: Value(progress.lapseCount),
    lastRating: Value(progress.lastRating?.name),
    elapsedDaysAtReview: Value(progress.elapsedDaysAtReview),
    desiredRetention: Value(progress.desiredRetention),
    masteredAt: Value(_iso(progress.masteredAt)),
    suspendedAt: Value(_iso(progress.suspendedAt)),
    updatedAt: progress.updatedAt.toUtc().toIso8601String(),
  );
}

DateTime? _date(String? raw) {
  if (raw == null || raw.isEmpty) return null;
  return DateTime.tryParse(raw)?.toUtc();
}

String? _iso(DateTime? value) {
  return value?.toUtc().toIso8601String();
}

Rating? _rating(String? raw) {
  for (final rating in Rating.values) {
    if (rating.name == raw) return rating;
  }
  return null;
}