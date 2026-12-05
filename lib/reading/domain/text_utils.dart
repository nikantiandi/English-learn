import 'models.dart';

final RegExp _englishWordPattern = RegExp(r"[A-Za-z]+(?:['’][A-Za-z]+)*");

String normalizeReadingText(String value) {
  return value
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .replaceAll('\u0000', '')
      .trim();
}

String normalizeReadingLemma(String value) {
  var normalized = value.trim().toLowerCase().replaceAll('’', "'");
  normalized = normalized.replaceAll(RegExp(r"^['\-‘’“”]+|['\-‘’“”]+$"), '');
  if (normalized.endsWith("'s") && normalized.length > 3) {
    normalized = normalized.substring(0, normalized.length - 2);
  }
  return normalized.trim();
}

List<String> splitReadingParagraphs(String content) {
  final normalized = normalizeReadingText(content);
  if (normalized.isEmpty) return const [];
  final paragraphs = normalized
      .split(RegExp(r'\n\s*\n'))
      .map((paragraph) => paragraph.trim())
      .where((paragraph) => paragraph.isNotEmpty)
      .toList(growable: false);
  return paragraphs;
}

const _nonBreakingAbbreviations = <String>{
  'mr.',
  'mrs.',
  'ms.',
  'dr.',
  'prof.',
  'sr.',
  'jr.',
  'st.',
  'vs.',
  'etc.',
  'e.g.',
  'i.e.',
  'u.s.',
  'u.k.',
  'ph.d.',
};

List<String> splitReadingSentences(String text) {
  final normalized = normalizeReadingText(text);
  if (normalized.isEmpty) return const [];
  final sentences = <String>[];
  var start = 0;
  for (var i = 0; i < normalized.length; i++) {
    final code = normalized.codeUnitAt(i);
    if (code != 46 && code != 33 && code != 63) continue;
    if (code == 46 && _isNonBreakingPeriod(normalized, i)) continue;
    var end = i + 1;
    while (end < normalized.length &&
        const [
          34,
          39,
          0x2019,
          0x201D,
          41,
          93,
        ].contains(normalized.codeUnitAt(end))) {
      end++;
    }
    if (end == normalized.length || RegExp(r'\s').hasMatch(normalized[end])) {
      final sentence = normalized.substring(start, end).trim();
      if (sentence.isNotEmpty) sentences.add(sentence);
      start = end;
      i = end - 1;
    }
  }
  final tail = normalized.substring(start).trim();
  if (tail.isNotEmpty) sentences.add(tail);
  return List<String>.unmodifiable(sentences);
}

bool _isNonBreakingPeriod(String text, int index) {
  final beforeIsDigit = index > 0 && _isAsciiDigit(text.codeUnitAt(index - 1));
  final afterIsDigit =
      index + 1 < text.length && _isAsciiDigit(text.codeUnitAt(index + 1));
  if (beforeIsDigit && afterIsDigit) return true;

  var tokenStart = index;
  while (tokenStart > 0) {
    final code = text.codeUnitAt(tokenStart - 1);
    if (!_isAsciiLetter(code) && code != 46) break;
    tokenStart--;
  }
  final token = text.substring(tokenStart, index + 1).toLowerCase();
  if (!_nonBreakingAbbreviations.contains(token)) return false;

  // 句末的 etc. / e.g. 等仍可结束句子；称谓后通常紧跟人名，不在此断句。
  if (const {
    'mr.',
    'mrs.',
    'ms.',
    'dr.',
    'prof.',
    'sr.',
    'jr.',
    'st.',
  }.contains(token)) {
    return true;
  }
  final nextToken = RegExp(r'^\s+([A-Za-z0-9])')
      .firstMatch(text.substring(index + 1));
  return nextToken == null ||
      nextToken.group(1) == nextToken.group(1)!.toLowerCase();
}

bool _isAsciiLetter(int code) =>
    (code >= 65 && code <= 90) || (code >= 97 && code <= 122);

bool _isAsciiDigit(int code) => code >= 48 && code <= 57;

int countEnglishWords(String content) {
  return _englishWordPattern.allMatches(content).length;
}

int estimateReadingMinutes(String content) {
  return estimateReadingMinutesForWords(countEnglishWords(content));
}

int estimateReadingMinutesForWords(int words) {
  if (words <= 0) return 1;
  return (words / 180).ceil().clamp(1, 600);
}

String inferArticleTitle({required String content, String? explicitTitle}) {
  final title = explicitTitle?.trim() ?? '';
  if (title.isNotEmpty) return title;
  final firstLine = normalizeReadingText(content).split('\n').first.trim();
  if (firstLine.isEmpty) return '未命名文章';
  if (firstLine.length <= 80) return firstLine;
  return '${firstLine.substring(0, 77)}…';
}

ReadingSourceType sourceTypeForFileName(String fileName) {
  final lower = fileName.toLowerCase();
  if (lower.endsWith('.md') || lower.endsWith('.markdown')) {
    return ReadingSourceType.markdown;
  }
  if (lower.endsWith('.epub')) {
    return ReadingSourceType.epub;
  }
  if (lower.endsWith('.pdf')) {
    return ReadingSourceType.pdf;
  }
  return ReadingSourceType.txt;
}

String? firstSentenceContaining(String paragraph, String word) {
  final query = word.trim();
  if (query.isEmpty) return paragraph;
  final pattern = RegExp(
    r'\b' + RegExp.escape(query) + r'\b',
    caseSensitive: false,
  );
  if (!pattern.hasMatch(paragraph)) return paragraph;
  for (final sentence in splitReadingSentences(paragraph)) {
    if (pattern.hasMatch(sentence)) return sentence;
  }
  return paragraph;
}
