import 'package:bilisub_studio/vocabulary/domain/text_normalization.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('maps PDF radical characters to standard Hanzi', () {
    expect(normalizeImportedText('⽬标；对象'), '目标；对象');
    expect(normalizeImportedText('旅⾏；⻛景'), '旅行；风景');
  });

  test('preserves Chinese punctuation and ellipsis', () {
    const input = 'vt. 提出…作为反对的理由；n. 目标，对象';
    expect(normalizeImportedText(input), input);
  });
}
