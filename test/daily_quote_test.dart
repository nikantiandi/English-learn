import 'package:english_learn_shared/daily_quotes.dart';
import 'package:bilisub_studio/services/daily_quote_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('内置 120 条完整且不重复的金句', () {
    expect(kDailyQuotes.length, 120);
    expect(
      kDailyQuotes.map((quote) => quote.english).toSet().length,
      kDailyQuotes.length,
    );

    for (final quote in kDailyQuotes) {
      expect(quote.english.trim(), isNotEmpty);
      expect(quote.chinese.trim(), isNotEmpty);
      expect(quote.author.trim(), isNotEmpty);
      expect(quote.source.trim(), isNotEmpty);
    }
  });

  test('同一天内始终返回同一条金句', () {
    final morning = DateTime(2026, 11, 20, 7, 30);
    final evening = DateTime(2026, 11, 20, 23, 59);

    expect(
      DailyQuoteService.forDate(morning).english,
      DailyQuoteService.forDate(evening).english,
    );
  });

  test('连续 120 天不重复，之后开始新一轮', () {
    final start = DateTime.utc(2026, 1, 1);
    final seen = <String>{};

    for (var i = 0; i < kDailyQuotes.length; i++) {
      final quote = DailyQuoteService.forDate(start.add(Duration(days: i)));
      expect(seen.add(quote.english), isTrue);
    }

    expect(
      DailyQuoteService.forDate(start.add(Duration(days: kDailyQuotes.length)))
          .english,
      DailyQuoteService.forDate(start).english,
    );
  });

  test('闰日也能稳定取句', () {
    final leapDay = DateTime.utc(2024, 2, 29);

    expect(
      DailyQuoteService.forDate(leapDay).english,
      DailyQuoteService.forDate(DateTime.utc(2024, 2, 29, 23, 59)).english,
    );
  });
}
