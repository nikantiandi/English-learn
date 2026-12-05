import 'dart:io';

import 'package:bilisub_studio/utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('把混合分隔符统一为 Windows 反斜杠', () {
    expect(
      toWindowsPath(r'D:/BiliSub/output/Episode 1'),
      r'D:\BiliSub\output\Episode 1',
    );
    expect(toWindowsPath(r'D:\BiliSub\output'), r'D:\BiliSub\output');
  }, skip: !Platform.isWindows);
}
