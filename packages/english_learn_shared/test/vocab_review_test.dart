import 'package:english_learn_shared/english_learn_shared.dart';
import 'package:test/test.dart';

void main() {
  group('VocabReviewState', () {
    test('defaults updatedAt to lastReviewedAt when omitted', () {
      final state = VocabReviewState(
        wordId: 'w1',
        nextReviewAt: '2026-12-28T00:00:00.000Z',
        lastReviewedAt: '2026-12-27T00:00:00.000Z',
      );
      expect(state.updatedAt, '2026-12-27T00:00:00.000Z');
      expect(state.repetitions, 0);
      expect(state.intervalDays, 0);
      expect(state.easeFactor, 2.5);
      expect(state.reviewCount, 0);
      expect(state.lapseCount, 0);
    });

    test('isDueAt handles past, exact boundary, future, and invalid dates', () {
      final now = DateTime.utc(2026, 12, 27, 12, 0);
      VocabReviewState stateWithNext(String next) => VocabReviewState(
        wordId: 'w1',
        nextReviewAt: next,
        lastReviewedAt: '2026-12-26T12:00:00.000Z',
      );

      expect(stateWithNext('2026-12-27T11:59:59.000Z').isDueAt(now), isTrue);
      expect(stateWithNext('2026-12-27T12:00:00.000Z').isDueAt(now), isTrue);
      expect(stateWithNext('2026-12-27T12:00:01.000Z').isDueAt(now), isFalse);
      expect(stateWithNext('').isDueAt(now), isTrue);
      expect(stateWithNext('not-a-timestamp').isDueAt(now), isTrue);
    });

    test('fromJson clamps easeFactor and applies fallbacks cleanly', () {
      final low = VocabReviewState.fromJson({
        'easeFactor': 0.5,
        'lastReviewedAt': '2026-12-27T08:00:00.000Z',
        'nextReviewAt': '2026-12-28T08:00:00.000Z',
      }, fallbackWordId: '  fallback-id  ');
      expect(low.wordId, 'fallback-id');
      expect(low.easeFactor, 1.3);
      expect(low.updatedAt, '2026-12-27T08:00:00.000Z');

      final high = VocabReviewState.fromJson({
        'wordId': ' explicit ',
        'easeFactor': 9.9,
        'repetitions': 4,
        'intervalDays': 18,
        'reviewCount': 5,
        'lapseCount': 1,
        'lastReviewedAt': '2026-12-27T08:00:00.000Z',
        'updatedAt': '2026-12-27T09:00:00.000Z',
        'nextReviewAt': '2027-01-14T08:00:00.000Z',
      }, fallbackWordId: 'ignored');
      expect(high.wordId, 'explicit');
      expect(high.easeFactor, 3.0);
      expect(high.repetitions, 4);
      expect(high.intervalDays, 18);
      expect(high.reviewCount, 5);
      expect(high.lapseCount, 1);
      expect(high.updatedAt, '2026-12-27T09:00:00.000Z');
    });

    test('toJson round-trips all fields and falls back empty updatedAt', () {
      final original = VocabReviewState(
        wordId: 'w42',
        repetitions: 3,
        intervalDays: 7,
        easeFactor: 2.7,
        nextReviewAt: '2027-01-03T00:00:00.000Z',
        lastReviewedAt: '2026-12-27T00:00:00.000Z',
        reviewCount: 4,
        lapseCount: 1,
        updatedAt: '',
      );
      final json = original.toJson();
      expect(json['updatedAt'], '2026-12-27T00:00:00.000Z');

      final decoded = VocabReviewState.fromJson(json);
      expect(decoded.wordId, original.wordId);
      expect(decoded.repetitions, original.repetitions);
      expect(decoded.intervalDays, original.intervalDays);
      expect(decoded.easeFactor, original.easeFactor);
      expect(decoded.nextReviewAt, original.nextReviewAt);
      expect(decoded.lastReviewedAt, original.lastReviewedAt);
      expect(decoded.reviewCount, original.reviewCount);
      expect(decoded.lapseCount, original.lapseCount);
      expect(decoded.updatedAt, '2026-12-27T00:00:00.000Z');
    });
  });

  group('computeNextVocabReview', () {
    test('mastered progression follows 1d -> 3d -> 7d -> scaled schedule', () {
      final t0 = DateTime.utc(2026, 12, 27, 10, 0);

      final r1 = computeNextVocabReview(
        null,
        wordId: 'apple',
        mastered: true,
        now: t0,
      );
      expect(r1.repetitions, 1);
      expect(r1.intervalDays, 1);
      expect(r1.easeFactor, closeTo(2.6, 1e-9));
      expect(r1.reviewCount, 1);
      expect(r1.lapseCount, 0);
      expect(r1.nextReviewAt, t0.add(const Duration(days: 1)).toIso8601String());

      final r2 = computeNextVocabReview(
        r1,
        wordId: 'apple',
        mastered: true,
        now: t0,
      );
      expect(r2.repetitions, 2);
      expect(r2.intervalDays, 3);
      expect(r2.easeFactor, closeTo(2.7, 1e-9));

      final r3 = computeNextVocabReview(
        r2,
        wordId: 'apple',
        mastered: true,
        now: t0,
      );
      expect(r3.repetitions, 3);
      expect(r3.intervalDays, 7);
      expect(r3.easeFactor, closeTo(2.8, 1e-9));

      final r4 = computeNextVocabReview(
        r3,
        wordId: 'apple',
        mastered: true,
        now: t0,
      );
      expect(r4.repetitions, 4);
      expect(r4.intervalDays, (7 * 2.9).round());
      expect(r4.easeFactor, closeTo(2.9, 1e-9));
      expect(r4.reviewCount, 4);
      expect(r4.lapseCount, 0);
    });

    test('mastered clamps interval to 180 days and easeFactor to 3.0', () {
      final now = DateTime.utc(2026, 12, 27);
      final mature = VocabReviewState(
        wordId: 'zenith',
        repetitions: 10,
        intervalDays: 120,
        easeFactor: 3.0,
        nextReviewAt: now.toIso8601String(),
        lastReviewedAt: now.toIso8601String(),
        reviewCount: 10,
      );

      final next = computeNextVocabReview(
        mature,
        wordId: 'zenith',
        mastered: true,
        now: now,
      );
      expect(next.easeFactor, 3.0);
      expect(next.intervalDays, 180);
      expect(next.repetitions, 11);
      expect(next.reviewCount, 11);
    });

    test('mastered uses base 7 days when prevReps >= 3 and prevInterval == 0', () {
      final now = DateTime.utc(2026, 12, 27);
      final corrupted = VocabReviewState(
        wordId: 'recover',
        repetitions: 3,
        intervalDays: 0,
        easeFactor: 2.5,
        nextReviewAt: now.toIso8601String(),
        lastReviewedAt: now.toIso8601String(),
      );

      final next = computeNextVocabReview(
        corrupted,
        wordId: 'recover',
        mastered: true,
        now: now,
      );
      expect(next.intervalDays, (7 * 2.6).round());
    });

    test('lapse resets repetitions/interval, clamps easeFactor, and schedules now', () {
      final now = DateTime.utc(2026, 12, 27, 8, 30);
      final prev = VocabReviewState(
        wordId: 'ephemeral',
        repetitions: 5,
        intervalDays: 30,
        easeFactor: 1.4,
        nextReviewAt: '2027-01-26T08:30:00.000Z',
        lastReviewedAt: '2026-12-27T08:30:00.000Z',
        reviewCount: 7,
        lapseCount: 2,
      );

      final lapsed = computeNextVocabReview(
        prev,
        wordId: 'ephemeral',
        mastered: false,
        now: now,
      );
      expect(lapsed.repetitions, 0);
      expect(lapsed.intervalDays, 0);
      expect(lapsed.easeFactor, 1.3);
      expect(lapsed.nextReviewAt, now.toIso8601String());
      expect(lapsed.lastReviewedAt, now.toIso8601String());
      expect(lapsed.reviewCount, 8);
      expect(lapsed.lapseCount, 3);
    });

    test('normalizes local DateTime input to UTC ISO-8601 string', () {
      final local = DateTime(2026, 12, 27, 16, 0);
      final next = computeNextVocabReview(
        null,
        wordId: 'utc',
        mastered: false,
        now: local,
      );
      expect(next.lastReviewedAt.endsWith('Z'), isTrue);
      expect(next.nextReviewAt, local.toUtc().toIso8601String());
    });
  });
}
