import 'package:english_learn_shared/daily_quotes.dart';

/// 按本地日历日稳定地选择一条每日金句。
///
/// 同一天内无论重启多少次、打开多少次，返回的都是同一条；
/// 每过一天往后轮换一条，120 天为一轮。
abstract final class DailyQuoteService {
  static final DateTime _epoch = DateTime.utc(2024, 1, 1);

  static DailyQuote forDate(DateTime date) {
    final day = DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).difference(_epoch).inDays;
    final index =
        ((day % kDailyQuotes.length) + kDailyQuotes.length) %
        kDailyQuotes.length;
    return kDailyQuotes[index];
  }
}
