import 'package:bilisub_studio/generation_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('生成时间支持秒数与 mm:ss 格式', () {
    expect(parseGenerationTime('90'), 90);
    expect(parseGenerationTime('01:30'), 90);
    expect(parseGenerationTime('1:02:03'), 3723);
    expect(parseGenerationTime(''), isNull);
    expect(parseGenerationTime('abc'), isNull);
    expect(parseGenerationTime('-1'), isNull);
  });

  test('生成时间显示为 mm:ss，超过一小时显示 h:mm:ss', () {
    expect(formatGenerationClock(0), '00:00');
    expect(formatGenerationClock(90), '01:30');
    expect(formatGenerationClock(3723), '1:02:03');
  });
}
