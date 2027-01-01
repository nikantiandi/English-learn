import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('installer/english-learn.iss starts with UTF-8 BOM', () {
    final file = File('installer/english-learn.iss');
    expect(file.existsSync(), isTrue);
    final bytes = file.readAsBytesSync();
    expect(
      bytes.take(3).toList(),
      [0xEF, 0xBB, 0xBF],
      reason:
          'Inno Setup 6 requires UTF-8 BOM so Chinese wizard strings do not garble on ANSI locales.',
    );
  });

  test('installer/english-learn.iss excludes linker artifacts from Release bundle', () {
    final file = File('installer/english-learn.iss');
    final content = utf8.decode(file.readAsBytesSync().skip(3).toList());
    expect(
      content,
      contains('Excludes: "*.exp,*.lib,*.pdb"'),
      reason: 'Release installer should not bundle linker .exp/.lib/.pdb files.',
    );
  });
}
