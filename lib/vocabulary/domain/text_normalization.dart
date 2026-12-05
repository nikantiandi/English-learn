import 'cjk_radical_map.dart';

/// 清理从 PDF/OCR 词书里常见的异常字符，同时保留中文标点与原有排版。
String normalizeImportedText(String value) {
  if (value.isEmpty) return value;
  final buffer = StringBuffer();
  for (final rune in value.runes) {
    final mapped = cjkRadicalToHanzi[rune];
    if (mapped == null) {
      buffer.writeCharCode(rune);
    } else {
      buffer.writeCharCode(mapped);
    }
  }
  return buffer.toString().replaceAll('\u00A0', ' ').trim();
}
