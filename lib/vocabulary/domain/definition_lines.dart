/// 把一条释义按词性拆成多行。
///
/// 词书导出常见一条 `meaning` 里塞着好几个词性：
/// `adj. 鲜为人知的；难以理解的 vt. 掩盖，使模糊，使隐晦`
/// 直接整段渲染会挤成一行，读起来很累。这里按词性标记切开，
/// 让每个词性独占一行（`vt. vi.` 这类连写视为同一组）。
library;

/// 一条按词性拆开的释义。
class DefinitionLine {
  const DefinitionLine({required this.partOfSpeech, required this.text});

  /// 原文里的词性标记，例如 `adj.`、`vt. vi.`；没有标记时为空串。
  final String partOfSpeech;

  /// 去掉词性标记后的中文释义。
  final String text;

  bool get hasPartOfSpeech => partOfSpeech.isNotEmpty;

  @override
  String toString() =>
      hasPartOfSpeech ? '$partOfSpeech $text' : text;

  @override
  bool operator ==(Object other) =>
      other is DefinitionLine &&
      other.partOfSpeech == partOfSpeech &&
      other.text == text;

  @override
  int get hashCode => Object.hash(partOfSpeech, text);
}

/// 释义里可能出现的词性缩写。长词必须排在短词前面，
/// 否则 `vi.` 会被 `v.` 抢先匹配掉。
const _posTokens = <String>[
  'vlink',
  'interj',
  'modal',
  'suff',
  'pref',
  'abbr',
  'prep',
  'pron',
  'conj',
  'adj',
  'adv',
  'aux',
  'art',
  'det',
  'num',
  'ord',
  'phr',
  'vt',
  'vi',
  'pl',
  'n',
  'v',
  'int',
];

final _posPattern = RegExp(
  r'\b(' + _posTokens.join('|') + r')\.',
  caseSensitive: false,
);

/// 按词性拆分释义；没有任何词性标记时返回单行。
///
/// 只把「前面是空白或标点、后面是空白或中文」的标记当成词性，
/// 避免把 `U.S.`、`etc.` 这类缩写误切开。
List<DefinitionLine> splitDefinitionByPartOfSpeech(String definition) {
  final text = definition.trim();
  if (text.isEmpty) return const [];
  final marks = _findMarks(text);
  if (marks.isEmpty) {
    return [DefinitionLine(partOfSpeech: '', text: text)];
  }

  final lines = <DefinitionLine>[];
  var index = 0;
  while (index < marks.length) {
    final labels = <String>[marks[index].label];
    var end = marks[index].end;
    var next = index + 1;
    // `vt. vi.` 中间只有空白 → 属于同一组词性。
    while (next < marks.length &&
        _isBlank(text.substring(end, marks[next].start))) {
      labels.add(marks[next].label);
      end = marks[next].end;
      next++;
    }
    final bodyEnd = next < marks.length ? marks[next].start : text.length;
    final body = _trimSeparators(text.substring(end, bodyEnd));
    if (body.isNotEmpty) {
      lines.add(DefinitionLine(partOfSpeech: labels.join(' '), text: body));
    }
    index = next;
  }

  // 第一个词性标记之前如果还有正文，单独成一行且不带词性。
  final head = _trimSeparators(text.substring(0, marks.first.start));
  if (head.isNotEmpty) {
    lines.insert(0, DefinitionLine(partOfSpeech: '', text: head));
  }
  if (lines.isEmpty) {
    return [DefinitionLine(partOfSpeech: '', text: text)];
  }
  return lines;
}

class _PosMark {
  const _PosMark({required this.start, required this.end, required this.label});

  final int start;
  final int end;
  final String label;
}

List<_PosMark> _findMarks(String text) {
  final marks = <_PosMark>[];
  for (final match in _posPattern.allMatches(text)) {
    if (match.start > 0 && !_isBoundary(text.codeUnitAt(match.start - 1))) {
      continue;
    }
    if (match.end < text.length) {
      final unit = text.codeUnitAt(match.end);
      if (!_isSpace(unit) && !_isCjk(unit)) continue;
    }
    marks.add(
      _PosMark(
        start: match.start,
        end: match.end,
        label: match.group(0)!,
      ),
    );
  }
  return marks;
}

bool _isBlank(String value) => value.trim().isEmpty;

bool _isSpace(int unit) =>
    unit == 0x20 || unit == 0x09 || unit == 0x0A || unit == 0x0D ||
    unit == 0x3000 || unit == 0xA0;

bool _isCjk(int unit) =>
    (unit >= 0x4E00 && unit <= 0x9FFF) ||
    (unit >= 0x3400 && unit <= 0x4DBF) ||
    (unit >= 0xF900 && unit <= 0xFAFF);

/// 词性标记前面允许出现的字符：空白或中文标点。
bool _isBoundary(int unit) =>
    _isSpace(unit) ||
    unit == 0xFF1B || // ；
    unit == 0x003B || // ;
    unit == 0xFF0C || // ，
    unit == 0x002C || // ,
    unit == 0x3001 || // 、
    unit == 0x002F; // /

/// 去掉释义首尾的分隔标点，例如 `；`、`，`。
String _trimSeparators(String value) {
  const separators = ' \t\n\r；;，,、';
  var start = 0;
  var end = value.length;
  while (start < end && separators.contains(value[start])) {
    start++;
  }
  while (end > start && separators.contains(value[end - 1])) {
    end--;
  }
  return value.substring(start, end);
}
