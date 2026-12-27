import 'package:english_learn_shared/english_learn_shared.dart';
import 'package:test/test.dart';

void main() {
  group('kDailyQuotes', () {
    test('contains 120 complete quotes with no duplicate english text', () {
      expect(kDailyQuotes, hasLength(120));

      final seen = <String>{};
      for (final quote in kDailyQuotes) {
        expect(quote.english.trim(), isNotEmpty);
        expect(quote.chinese.trim(), isNotEmpty);
        expect(quote.author.trim(), isNotEmpty);
        expect(quote.source.trim(), isNotEmpty);
        final normalized = quote.english.trim().toLowerCase();
        expect(
          seen.add(normalized),
          isTrue,
          reason: 'Duplicate quote found: ${quote.english}',
        );
      }
    });
  });
}
