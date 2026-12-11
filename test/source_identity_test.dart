import 'package:bilisub_studio/source_identity.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('URL 匹配忽略追踪参数、参数顺序和 B 站默认 p=1', () {
    expect(
      normalizeSourceUrl(
        'https://www.bilibili.com/video/BV1xx411c7mD?utm_source=share&p=1',
      ),
      normalizeSourceUrl('https://www.bilibili.com/video/BV1xx411c7mD'),
    );
    expect(
      normalizeSourceUrl('https://example.com/a?b=2&a=1#fragment'),
      normalizeSourceUrl('https://example.com/a?a=1&b=2'),
    );
  });

  test('GUID 为 URL 时使用相同归一化规则', () {
    expect(
      normalizeSourceGuid('https://example.com/ep?utm_source=feed#x'),
      normalizeSourceUrl('https://example.com/ep'),
    );
  });

  test('B 站 URL 传入 page 参数时正确区分分 P', () {
    expect(
      normalizeSourceUrl('https://www.bilibili.com/video/BV1xx411c7mD', page: 2),
      normalizeSourceUrl('https://www.bilibili.com/video/BV1xx411c7mD?p=2'),
    );
    expect(
      normalizeSourceUrl('https://www.bilibili.com/video/BV1xx411c7mD?p=3', page: 1),
      normalizeSourceUrl('https://www.bilibili.com/video/BV1xx411c7mD'),
    );
    expect(
      normalizeSourceUrl('https://www.bilibili.com/video/BV1xx411c7mD', page: 2),
      isNot(normalizeSourceUrl('https://www.bilibili.com/video/BV1xx411c7mD')),
    );
  });
}
