import 'package:bilisub_studio/reading/presentation/reading_composer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('本地导入拒绝超过 50MB 的文件并允许边界大小', () {
    expect(
      () => validateLocalReadingFileSize(maxLocalReadingFileBytes),
      returnsNormally,
    );
    expect(
      () => validateLocalReadingFileSize(maxLocalReadingFileBytes + 1),
      throwsArgumentError,
    );
  });
}
