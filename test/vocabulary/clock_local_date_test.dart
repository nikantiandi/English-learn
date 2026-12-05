import 'package:bilisub_studio/vocabulary/domain/clock.dart';
import 'package:bilisub_studio/vocabulary/domain/local_date.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LocalDate', () {
    test('extracts calendar date from a late-night DateTime', () {
      final date = LocalDate.fromDateTime(DateTime(2026, 11, 21, 23, 59, 59));
      expect(date, const LocalDate(2026, 11, 21));
      expect(date.toString(), '2026-11-21');
    });

    test('parses and rejects invalid values', () {
      expect(LocalDate.tryParse('2026-11-21'), const LocalDate(2026, 11, 21));
      expect(LocalDate.tryParse('2026-13-01'), isNull);
      expect(LocalDate.tryParse('not-a-date'), isNull);
    });

    test('adds days across month and year boundaries', () {
      expect(
        const LocalDate(2026, 12, 31).addDays(1),
        const LocalDate(2027, 1, 1),
      );
      expect(
        const LocalDate(2026, 3, 1).addDays(-1),
        const LocalDate(2026, 2, 28),
      );
    });

    test('daysSince computes exact calendar day difference', () {
      const earlier = LocalDate(2026, 11, 18);
      const later = LocalDate(2026, 11, 21);
      expect(later.daysSince(earlier), 3);
      expect(earlier.daysSince(later), -3);
      expect(later.daysSince(later), 0);
    });

    test('utcDayBounds spans exact local 24-hour window in UTC', () {
      const date = LocalDate(2026, 11, 21);
      final bounds = date.utcDayBounds();
      final start = DateTime.parse(bounds.startUtcIso);
      final end = DateTime.parse(bounds.endUtcIso);
      expect(start, DateTime(2026, 11, 21).toUtc());
      expect(end, DateTime(2026, 11, 22).toUtc());
      expect(end.difference(start), const Duration(hours: 24));
    });

    test('compares and hashes by value', () {
      const a = LocalDate(2026, 11, 21);
      const b = LocalDate(2026, 11, 22);
      expect(a.isBefore(b), isTrue);
      expect(b.isAfter(a), isTrue);
      expect(a, const LocalDate(2026, 11, 21));
      expect(a.hashCode, const LocalDate(2026, 11, 21).hashCode);
    });
  });

  group('FixedClock', () {
    test('exposes the injected instant for UTC and local time', () {
      final clock = FixedClock(DateTime(2026, 11, 21, 9, 30));
      expect(clock.nowLocal(), DateTime(2026, 11, 21, 9, 30));
      expect(clock.nowUtc().isUtc, isTrue);
      expect(
        clock.nowUtc(),
        DateTime(2026, 11, 21, 9, 30).toUtc(),
      );
    });

    test('advances deterministically', () {
      final clock = FixedClock(DateTime(2026, 11, 21, 9));
      clock.advance(const Duration(days: 1));
      expect(clock.nowLocal(), DateTime(2026, 11, 22, 9));
    });
  });
}
