import 'dart:convert';

import 'package:flutter/foundation.dart';

/// 语境义解析中的单个核心词/短语条目。
@immutable
class ContextMeaningItem {
  const ContextMeaningItem({
    required this.term,
    required this.meaning,
    required this.note,
    this.detail,
  });

  final String term;
  final String meaning;
  final String note;
  final String? detail;

  bool get hasDetail => detail != null && detail!.isNotEmpty;

  Map<String, dynamic> toJson() => {
    'term': term,
    'meaning': meaning,
    'note': note,
    'detail': detail,
  };

  static ContextMeaningItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final term = stripContextMeaningMarkdown(_readString(raw['term']));
    final meaning = stripContextMeaningMarkdown(_readString(raw['meaning']));
    final note = stripContextMeaningMarkdown(_readString(raw['note']));
    final rawDetail = stripContextMeaningMarkdown(_readString(raw['detail']));
    final detail =
        rawDetail.isEmpty || rawDetail.toLowerCase() == 'null'
            ? null
            : rawDetail;
    if (term.isEmpty && meaning.isEmpty && note.isEmpty) {
      return null;
    }
    return ContextMeaningItem(
      term: term,
      meaning: meaning,
      note: note,
      detail: detail,
    );
  }

  static String _readString(Object? value) {
    if (value == null) return '';
    return value is String ? value : value.toString();
  }
}

/// 语境义解析结果：优先承载结构化条目，兼容非 JSON 的旧纯文本。
@immutable
class ContextMeaningResult {
  const ContextMeaningResult({
    required this.items,
    this.fallbackText,
  });

  final List<ContextMeaningItem> items;
  final String? fallbackText;

  bool get hasItems => items.isNotEmpty;

  bool get isEmpty =>
      items.isEmpty && (fallbackText == null || fallbackText!.isEmpty);

  Map<String, dynamic> toJson() => {
    'items': [for (final item in items) item.toJson()],
  };

  String toCanonicalJson() => jsonEncode(toJson());

  String toPlainText({String itemSeparator = '；'}) {
    if (items.isEmpty) return fallbackText ?? '';
    if (items.length == 1) {
      final item = items.first;
      if (item.meaning.isNotEmpty && item.note.isNotEmpty) {
        return '${item.meaning}：${item.note}';
      }
      return _firstNonEmpty([item.meaning, item.note, item.term]);
    }
    final parts = <String>[];
    for (final item in items) {
      final hasTerm = item.term.isNotEmpty;
      final hasMeaning = item.meaning.isNotEmpty;
      final hasNote = item.note.isNotEmpty;
      if (hasTerm && hasMeaning && hasNote) {
        parts.add('${item.term}（${item.meaning}）：${item.note}');
      } else if (hasTerm && hasMeaning) {
        parts.add('${item.term}（${item.meaning}）');
      } else if (hasTerm && hasNote) {
        parts.add('${item.term}：${item.note}');
      } else if (hasMeaning && hasNote) {
        parts.add('${item.meaning}：${item.note}');
      } else {
        final single = _firstNonEmpty([item.term, item.meaning, item.note]);
        if (single.isNotEmpty) parts.add(single);
      }
    }
    return parts.join(itemSeparator);
  }

  static String _firstNonEmpty(List<String> values) {
    for (final value in values) {
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  static ContextMeaningResult parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return const ContextMeaningResult(items: []);
    }

    final candidates = <String>[trimmed];
    final fenced = RegExp(r'```(?:json)?\s*([\s\S]*?)```').firstMatch(trimmed);
    if (fenced != null) {
      candidates.add(fenced.group(1)!.trim());
    }
    final objStart = trimmed.indexOf('{');
    final objEnd = trimmed.lastIndexOf('}');
    if (objStart >= 0 && objEnd > objStart) {
      candidates.add(trimmed.substring(objStart, objEnd + 1));
    }
    final arrStart = trimmed.indexOf('[');
    final arrEnd = trimmed.lastIndexOf(']');
    if (arrStart >= 0 && arrEnd > arrStart) {
      candidates.add(trimmed.substring(arrStart, arrEnd + 1));
    }

    for (final candidate in candidates) {
      if (candidate.isEmpty) continue;
      final decoded = _tryDecode(candidate);
      if (decoded == null) continue;
      final parsedItems = _extractItems(decoded);
      if (parsedItems.isNotEmpty) {
        return ContextMeaningResult(items: List.unmodifiable(parsedItems));
      }
    }

    return ContextMeaningResult(
      items: const [],
      fallbackText: stripContextMeaningMarkdown(trimmed),
    );
  }

  /// 面向流式生成的增量容错解析器：
  /// 在 JSON 尚未闭合时尽可能提取已生成的词条字段，同时绝不把半截 JSON 原文暴露为纯文本。
  static ContextMeaningResult parsePartial(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) {
      return const ContextMeaningResult(items: []);
    }

    // 已经完整闭合的 JSON 直接走完整解析
    if (trimmed.endsWith('}') || trimmed.endsWith(']') || trimmed.endsWith('```')) {
      final full = parse(trimmed);
      if (full.hasItems) return full;
    }

    final cleaned = _stripLeadingFence(trimmed);
    if (cleaned.isEmpty) {
      return const ContextMeaningResult(items: []);
    }

    final items = _parsePartialJsonItems(cleaned);
    if (items.isNotEmpty) {
      return ContextMeaningResult(items: List.unmodifiable(items));
    }
    return const ContextMeaningResult(items: []);
  }

  static String _stripLeadingFence(String raw) {
    var text = raw.trimLeft();
    final fenceMatch = RegExp(
      r'^```(?:json)?\s*',
      caseSensitive: false,
    ).firstMatch(text);
    if (fenceMatch != null) {
      text = text.substring(fenceMatch.end).trimLeft();
    } else {
      final embeddedFence = RegExp(
        r'```(?:json)?\s*',
        caseSensitive: false,
      ).firstMatch(text);
      if (embeddedFence != null) {
        text = text.substring(embeddedFence.end).trimLeft();
      }
    }
    if (text.endsWith('```')) {
      text = text.substring(0, text.length - 3).trimRight();
    }
    return text;
  }

  static List<ContextMeaningItem> _parsePartialJsonItems(String text) {
    final itemsKeyMatch = RegExp(r'"items"\s*:\s*\[').firstMatch(text);
    int cursor;
    bool isArrayMode;
    if (itemsKeyMatch != null) {
      cursor = itemsKeyMatch.end;
      isArrayMode = true;
    } else if (text.startsWith('[')) {
      cursor = 1;
      isArrayMode = true;
    } else {
      final objStart = text.indexOf('{');
      if (objStart < 0) return const [];
      // 如果只是 `{"items"` 前缀、尚未进入数组，不误当作单条目解析
      final afterBrace = text.substring(objStart + 1).trimLeft();
      if (afterBrace.isEmpty ||
          '"items"'.startsWith(afterBrace) ||
          afterBrace.startsWith('"items"')) {
        return const [];
      }
      cursor = objStart;
      isArrayMode = false;
    }

    final scanner = _PartialJsonScanner(text, cursor);
    final results = <ContextMeaningItem>[];

    while (!scanner.isAtEnd) {
      scanner.skipWhitespaceAndCommas();
      if (scanner.isAtEnd) break;
      if (scanner.peek() == ']') break;
      if (scanner.peek() != '{') {
        scanner.advance();
        continue;
      }
      final item = scanner.readItemObject();
      if (item != null) {
        results.add(item);
      }
      if (!isArrayMode) break;
    }
    return results;
  }

  static Object? _tryDecode(String candidate) {
    try {
      return jsonDecode(candidate);
    } on FormatException {
      return null;
    }
  }

  static List<ContextMeaningItem> _extractItems(Object decoded) {
    final parsed = <ContextMeaningItem>[];
    if (decoded is Map) {
      final rawItems = decoded['items'];
      if (rawItems is List) {
        for (final entry in rawItems) {
          final item = ContextMeaningItem.fromJson(entry);
          if (item != null) parsed.add(item);
        }
        return parsed;
      }
      if (rawItems == null) {
        final single = ContextMeaningItem.fromJson(decoded);
        if (single != null) parsed.add(single);
      }
      return parsed;
    }
    if (decoded is List) {
      for (final entry in decoded) {
        final item = ContextMeaningItem.fromJson(entry);
        if (item != null) parsed.add(item);
      }
    }
    return parsed;
  }
}

/// 清理 AI 文本或旧格式中残留的 Markdown 标记（如 `**`、`*`、`#`、代码块）。
String stripContextMeaningMarkdown(String raw) {
  if (raw.isEmpty) return '';
  var text = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  text = text.replaceAll(RegExp(r'```[a-zA-Z0-9_-]*\n?'), '');
  text = text.replaceAll('```', '');
  text = text.replaceAll(RegExp(r'^\s*#{1,6}\s+', multiLine: true), '');
  text = text.replaceAll(RegExp(r'^\s*>\s?', multiLine: true), '');
  text = text.replaceAllMapped(
    RegExp(r'^(\s*)\*\s+', multiLine: true),
    (match) => '${match.group(1)}• ',
  );
  // 展开常见行内 Markdown 强调/代码标记
  String previous;
  do {
    previous = text;
    text = text.replaceAllMapped(
      RegExp(r'\*\*([\s\S]+?)\*\*'),
      (match) => match.group(1)!,
    );
    text = text.replaceAllMapped(
      RegExp(r'__([\s\S]+?)__'),
      (match) => match.group(1)!,
    );
    text = text.replaceAllMapped(
      RegExp(r'\*([^*\n]+?)\*'),
      (match) => match.group(1)!,
    );
    text = text.replaceAllMapped(
      RegExp(r'`([^`\n]+?)`'),
      (match) => match.group(1)!,
    );
  } while (text != previous);
  text = text.replaceAll('*', '');
  text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return text.trim();
}

/// 规范化存储格式：有效结构化 JSON 统一存为精简 JSON，非 JSON 则存为清理后的纯文本。
String normalizeContextMeaningStorage(String raw) {
  final parsed = ContextMeaningResult.parse(raw);
  if (parsed.hasItems) return parsed.toCanonicalJson();
  return parsed.fallbackText ?? '';
}

/// 将语境义（结构化 JSON 或旧纯文本）格式化为无 Markdown 的单行/多行可读纯文本。
String formatContextMeaningPlainText(
  String raw, {
  String itemSeparator = '；',
}) => ContextMeaningResult.parse(raw).toPlainText(itemSeparator: itemSeparator);

class _PartialJsonScanner {
  _PartialJsonScanner(this.source, this.index);

  final String source;
  int index;

  bool get isAtEnd => index >= source.length;

  String peek() => source[index];

  void advance() {
    if (index < source.length) index++;
  }

  void skipWhitespace() {
    while (!isAtEnd) {
      final ch = source.codeUnitAt(index);
      if (ch == 0x20 || ch == 0x09 || ch == 0x0A || ch == 0x0D) {
        index++;
      } else {
        break;
      }
    }
  }

  void skipWhitespaceAndCommas() {
    while (!isAtEnd) {
      final ch = source.codeUnitAt(index);
      if (ch == 0x20 || ch == 0x09 || ch == 0x0A || ch == 0x0D || ch == 0x2C) {
        index++;
      } else {
        break;
      }
    }
  }

  ContextMeaningItem? readItemObject() {
    if (isAtEnd || peek() != '{') return null;
    index++; // skip '{'

    String term = '';
    bool termClosed = false;
    String meaning = '';
    String note = '';
    String? detail;
    var objectClosed = false;

    while (!isAtEnd) {
      skipWhitespaceAndCommas();
      if (isAtEnd) break;
      if (peek() == '}') {
        index++;
        objectClosed = true;
        break;
      }
      if (peek() != '"') {
        // 遇到非预期字符，结束当前对象扫描以避免死循环
        break;
      }
      final keyToken = _readPartialString();
      if (!keyToken.closed) break;
      final key = keyToken.value;

      skipWhitespace();
      if (isAtEnd || peek() != ':') break;
      index++; // skip ':'
      skipWhitespace();
      if (isAtEnd) break;

      final valueStart = peek();
      if (valueStart == '"') {
        final valToken = _readPartialString();
        final cleaned = stripContextMeaningMarkdown(valToken.value);
        switch (key) {
          case 'term':
            term = cleaned;
            termClosed = valToken.closed;
          case 'meaning':
            meaning = cleaned;
          case 'note':
            note = cleaned;
          case 'detail':
            detail = cleaned.isEmpty || cleaned.toLowerCase() == 'null'
                ? null
                : cleaned;
        }
        if (!valToken.closed) break;
      } else if (valueStart == '{' || valueStart == '[') {
        _skipNestedContainer();
      } else {
        // null / bool / number
        _skipPrimitive();
      }
    }

    if (objectClosed) {
      if (term.isEmpty && meaning.isEmpty && note.isEmpty) return null;
      return ContextMeaningItem(
        term: term,
        meaning: meaning,
        note: note,
        detail: detail,
      );
    }

    // 未闭合的流式对象：至少已有释义或说明，避免仅吐出半个 term 时过早闪烁
    final readyForStreamDisplay =
        meaning.isNotEmpty || note.isNotEmpty || (termClosed && detail != null);
    if (!readyForStreamDisplay) return null;
    return ContextMeaningItem(
      term: term,
      meaning: meaning,
      note: note,
      detail: detail,
    );
  }

  ({String value, bool closed}) _readPartialString() {
    index++; // skip opening '"'
    final buffer = StringBuffer();
    while (!isAtEnd) {
      final ch = source[index++];
      if (ch == '"') {
        return (value: buffer.toString(), closed: true);
      }
      if (ch == r'\') {
        if (isAtEnd) {
          return (value: buffer.toString(), closed: false);
        }
        final esc = source[index++];
        switch (esc) {
          case '"':
            buffer.write('"');
          case r'\':
            buffer.write(r'\');
          case '/':
            buffer.write('/');
          case 'b':
            buffer.write('\b');
          case 'f':
            buffer.write('\f');
          case 'n':
            buffer.write('\n');
          case 'r':
            buffer.write('\r');
          case 't':
            buffer.write('\t');
          case 'u':
            if (index + 4 > source.length) {
              // 末尾不完整的 \uXXXX 转义，直接截断到当前位置
              index = source.length;
              return (value: buffer.toString(), closed: false);
            }
            final hex = source.substring(index, index + 4);
            final code = int.tryParse(hex, radix: 16);
            if (code != null) {
              buffer.writeCharCode(code);
              index += 4;
            }
          default:
            buffer.write(esc);
        }
      } else {
        buffer.write(ch);
      }
    }
    return (value: buffer.toString(), closed: false);
  }

  void _skipPrimitive() {
    while (!isAtEnd) {
      final ch = peek();
      if (ch == ',' || ch == '}' || ch == ']') break;
      index++;
    }
  }

  void _skipNestedContainer() {
    var depth = 0;
    var inString = false;
    var escaped = false;
    while (!isAtEnd) {
      final ch = source[index++];
      if (inString) {
        if (escaped) {
          escaped = false;
        } else if (ch == r'\') {
          escaped = true;
        } else if (ch == '"') {
          inString = false;
        }
        continue;
      }
      if (ch == '"') {
        inString = true;
      } else if (ch == '{' || ch == '[') {
        depth++;
      } else if (ch == '}' || ch == ']') {
        depth--;
        if (depth <= 0) break;
      }
    }
  }
}
