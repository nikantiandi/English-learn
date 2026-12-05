import 'clock.dart';

/// 本地日历日，格式固定为 yyyy-MM-dd。
///
/// 学习进度按用户本地日历日结算，不能用 UTC 时间戳加减 24 小时推算。
class LocalDate implements Comparable<LocalDate> {
  const LocalDate(this.year, this.month, this.day)
    : assert(month >= 1 && month <= 12),
      assert(day >= 1 && day <= 31);

  final int year;
  final int month;
  final int day;

  factory LocalDate.fromDateTime(DateTime value) {
    return LocalDate(value.year, value.month, value.day);
  }

  factory LocalDate.today(Clock clock) {
    return LocalDate.fromDateTime(clock.nowLocal());
  }

  static LocalDate? tryParse(String? value) {
    if (value == null) return null;
    final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(value);
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    if (month < 1 || month > 12 || day < 1 || day > 31) return null;
    final normalized = DateTime(year, month, day);
    if (normalized.year != year ||
        normalized.month != month ||
        normalized.day != day) {
      return null;
    }
    return LocalDate(year, month, day);
  }

  DateTime toLocalDateTime() => DateTime(year, month, day);

  LocalDate addDays(int days) {
    return LocalDate.fromDateTime(DateTime(year, month, day + days));
  }

  /// 本日期比 [other] 晚多少个日历日（不受夏令时影响）。
  int daysSince(LocalDate other) {
    return DateTime.utc(year, month, day)
        .difference(DateTime.utc(other.year, other.month, other.day))
        .inDays;
  }

  /// 本本地日历日对应的 UTC ISO-8601 左闭右开区间 `[startUtcIso, endUtcIso)`。
  ///
  /// 数据库时间戳统一以 UTC ISO-8601 存储，按本地日筛选时必须转换成该区间，
  /// 不能直接用 `substr(ts, 1, 10) = localDate`，否则东八区 0:00–8:00 会错归前一天。
  ({String startUtcIso, String endUtcIso}) utcDayBounds() {
    final start = DateTime(year, month, day).toUtc();
    final end = DateTime(year, month, day + 1).toUtc();
    return (
      startUtcIso: start.toIso8601String(),
      endUtcIso: end.toIso8601String(),
    );
  }

  bool isBefore(LocalDate other) => compareTo(other) < 0;
  bool isAfter(LocalDate other) => compareTo(other) > 0;

  @override
  int compareTo(LocalDate other) {
    if (year != other.year) return year.compareTo(other.year);
    if (month != other.month) return month.compareTo(other.month);
    return day.compareTo(other.day);
  }

  @override
  String toString() {
    final m = month.toString().padLeft(2, '0');
    final d = day.toString().padLeft(2, '0');
    return '$year-$m-$d';
  }

  @override
  bool operator ==(Object other) {
    return other is LocalDate &&
        other.year == year &&
        other.month == month &&
        other.day == day;
  }

  @override
  int get hashCode => Object.hash(year, month, day);
}
