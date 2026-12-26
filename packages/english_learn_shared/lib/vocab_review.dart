/// 生词间隔重复（SM-2 简化曲线）复习状态，桌面端与移动端共用同一份定义与调度算法。
class VocabReviewState {
  const VocabReviewState({
    required this.wordId,
    this.repetitions = 0,
    this.intervalDays = 0,
    this.easeFactor = 2.5,
    required this.nextReviewAt,
    required this.lastReviewedAt,
    this.reviewCount = 0,
    this.lapseCount = 0,
    String? updatedAt,
  }) : updatedAt = updatedAt ?? lastReviewedAt;

  final String wordId;
  final int repetitions;
  final int intervalDays;
  final double easeFactor;
  final String nextReviewAt;
  final String lastReviewedAt;
  final int reviewCount;
  final int lapseCount;
  final String updatedAt;

  bool isDueAt(DateTime nowUtc) {
    final parsed = DateTime.tryParse(nextReviewAt)?.toUtc();
    if (parsed == null) return true;
    return !parsed.isAfter(nowUtc);
  }

  factory VocabReviewState.fromJson(
    Map<String, dynamic> json, {
    String fallbackWordId = '',
  }) {
    final lastReviewed = (json['lastReviewedAt'] as String?) ?? '';
    final updatedRaw = (json['updatedAt'] as String?)?.trim();
    final jsonWordId = (json['wordId'] as String?)?.trim() ?? '';
    return VocabReviewState(
      wordId: jsonWordId.isNotEmpty ? jsonWordId : fallbackWordId.trim(),
      repetitions: (json['repetitions'] as num?)?.toInt() ?? 0,
      intervalDays: (json['intervalDays'] as num?)?.toInt() ?? 0,
      easeFactor: ((json['easeFactor'] as num?)?.toDouble() ?? 2.5).clamp(
        1.3,
        3.0,
      ),
      nextReviewAt: (json['nextReviewAt'] as String?) ?? '',
      lastReviewedAt: lastReviewed,
      reviewCount: (json['reviewCount'] as num?)?.toInt() ?? 0,
      lapseCount: (json['lapseCount'] as num?)?.toInt() ?? 0,
      updatedAt: (updatedRaw != null && updatedRaw.isNotEmpty)
          ? updatedRaw
          : lastReviewed,
    );
  }

  Map<String, dynamic> toJson() => {
    'wordId': wordId,
    'repetitions': repetitions,
    'intervalDays': intervalDays,
    'easeFactor': easeFactor,
    'nextReviewAt': nextReviewAt,
    'lastReviewedAt': lastReviewedAt,
    'reviewCount': reviewCount,
    'lapseCount': lapseCount,
    'updatedAt': updatedAt.isNotEmpty ? updatedAt : lastReviewedAt,
  };
}

VocabReviewState computeNextVocabReview(
  VocabReviewState? prev, {
  required String wordId,
  required bool mastered,
  DateTime? now,
}) {
  final ts = (now ?? DateTime.now()).toUtc();
  final prevReps = prev?.repetitions ?? 0;
  final prevInterval = prev?.intervalDays ?? 0;
  final prevEase = prev?.easeFactor ?? 2.5;
  final prevReviews = prev?.reviewCount ?? 0;
  final prevLapses = prev?.lapseCount ?? 0;

  if (mastered) {
    final nextReps = prevReps + 1;
    final nextEase = (prevEase + 0.1).clamp(1.3, 3.0);
    final int nextInterval;
    if (nextReps == 1) {
      nextInterval = 1;
    } else if (nextReps == 2) {
      nextInterval = 3;
    } else if (nextReps == 3) {
      nextInterval = 7;
    } else {
      final base = prevInterval > 0 ? prevInterval : 7;
      nextInterval = (base * nextEase).round().clamp(7, 180);
    }
    return VocabReviewState(
      wordId: wordId,
      repetitions: nextReps,
      intervalDays: nextInterval,
      easeFactor: nextEase,
      nextReviewAt: ts.add(Duration(days: nextInterval)).toIso8601String(),
      lastReviewedAt: ts.toIso8601String(),
      reviewCount: prevReviews + 1,
      lapseCount: prevLapses,
    );
  }

  return VocabReviewState(
    wordId: wordId,
    repetitions: 0,
    intervalDays: 0,
    easeFactor: (prevEase - 0.2).clamp(1.3, 3.0),
    nextReviewAt: ts.toIso8601String(),
    lastReviewedAt: ts.toIso8601String(),
    reviewCount: prevReviews + 1,
    lapseCount: prevLapses + 1,
  );
}
