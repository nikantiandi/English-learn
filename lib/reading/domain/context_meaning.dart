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
