import 'package:flutter_test/flutter_test.dart';
import 'package:fsrs_dart/fsrs_dart.dart';

void main() {
  test('fsrs_dart loads and schedules deterministically', () {
    final fsrs = Fsrs(
      desiredRetention: 0.9,
      learningSteps: const [Duration(minutes: 10)],
      relearningSteps: const [Duration(minutes: 10)],
      enableShortTerm: true,
      enableFuzz: false,
    );
    addTearDown(fsrs.close);

    final now = DateTime.utc(2026, 11, 21, 8);
    final card = fsrs.createEmptyCard(now: now);

    final preview = fsrs.repeat(card, now: now);
    expect(
      preview.keys,
      containsAll([FsrsRating.again, FsrsRating.hard, FsrsRating.good]),
    );

    final first = fsrs.next(card, FsrsRating.good, now: now);
    expect(first.card.due.isAfter(now), isTrue);
    expect(first.card.stability, isNotNull);
    expect(first.card.stability, greaterThan(0));

    final second = fsrs.next(card, FsrsRating.good, now: now);
    expect(second.card.due, first.card.due);
    expect(second.card.stability, first.card.stability);
  });
}