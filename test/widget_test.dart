import 'package:bilisub_studio/utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('formatClock 输出 mm:ss 与 h:mm:ss', () {
    expect(formatClock(const Duration(seconds: 5)), '00:05');
    expect(formatClock(const Duration(minutes: 3, seconds: 9)), '03:09');
    expect(
      formatClock(const Duration(hours: 1, minutes: 2, seconds: 3)),
      '1:02:03',
    );
  });
}
