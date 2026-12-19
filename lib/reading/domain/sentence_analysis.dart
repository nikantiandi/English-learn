import 'package:flutter/foundation.dart';

import 'context_meaning.dart';

/// 长难句分析结果中的单个分块（如“主干”“从句与修饰”“译文”“核心考点提示”）。
@immutable
class SentenceAnalysisSection {
  const SentenceAnalysisSection({
    this.index,
    required this.title,
    required this.body,
  });

  final String? index;
  final String title;
  final String body;
}

final _headingLinePattern = RegExp(r'^\s*#{1,6}\s+(.*)$');
final _numberedLinePattern = RegExp(
  r'^\s*(?:[-*+]\s+)?(?:\*\*)?(\d{1,2})\s*[.、)）]\s*(.*)$',
);
final _bulletPrefixPattern = RegExp(r'^\s*[-*+]\s+(.*)$');
final _leadingBoldLabelPattern = RegExp(
  r'^\s*\*\*([^*]+?)\*\*\s*[:：]?\s*(.*)$',
);
final _plainLabelPattern = RegExp(
  r'^\s*([^:：\n。！？；，,]{1,14}?)\s*[:：]\s*(.*)$',
);
final _trailingColonPattern = RegExp(r'[:：]\s*$');
final _leadingNumberInBoldPattern = RegExp(
  r'^(\d{1,2})\s*[.、)）]\s*(.*)$',
);

/// 解析 AI 长难句分析输出为结构化分块，兼容带编号、加粗标题、Markdown 标题等常见格式。
///
/// 不修改任何生成规则或缓存内容；若文本无法识别为分块结构，则返回空列表由 UI 走纯文本兜底。
List<SentenceAnalysisSection> parseSentenceAnalysis(String raw) {
  final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n').trim();
  if (normalized.isEmpty) return const [];

  final lines = normalized.split('\n');
  final sections = <_MutableSection>[];
  final leadingLines = <String>[];

  for (final line in lines) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) {
      if (sections.isNotEmpty) {
        sections.last.addBlankLine();
      } else if (leadingLines.isNotEmpty && leadingLines.last.isNotEmpty) {
        leadingLines.add('');
      }
      continue;
    }

    final header = _matchSectionHeader(trimmed);
    if (header != null) {
      if (sections.isEmpty && leadingLines.any((l) => l.isNotEmpty)) {
        // 保留首个标题前的引导文本，避免丢失信息。
        sections.add(
          _MutableSection(
            index: null,
            title: '',
            bodyLines: List<String>.from(leadingLines),
          ),
        );
        leadingLines.clear();
      }
      sections.add(
        _MutableSection(
          index: header.index,
          title: header.title,
          bodyLines: header.body.isEmpty ? <String>[] : <String>[header.body],
        ),
      );
      continue;
    }

    if (sections.isNotEmpty) {
      sections.last.addContentLine(trimmed);
    } else {
      leadingLines.add(trimmed);
    }
  }

  if (sections.isEmpty) return const [];

  final result = <SentenceAnalysisSection>[];
  for (final section in sections) {
    final title = stripContextMeaningMarkdown(section.title)
        .replaceAll(_trailingColonPattern, '')
        .trim();
    final body = stripContextMeaningMarkdown(section.bodyLines.join('\n'));
    if (title.isEmpty && body.isEmpty) continue;
    result.add(
      SentenceAnalysisSection(
        index: section.index,
        title: title,
        body: body,
      ),
    );
  }
  return List.unmodifiable(result);
}

({String? index, String title, String body})? _matchSectionHeader(String line) {
  // 1) Markdown 标题行：### 1. 主干 或 ### 译文
  final headingMatch = _headingLinePattern.firstMatch(line);
  if (headingMatch != null) {
    var rest = headingMatch.group(1)!.trim();
    String? index;
    final numMatch = _numberedLinePattern.firstMatch(rest);
    if (numMatch != null) {
      index = numMatch.group(1);
      rest = numMatch.group(2)!.trim();
    }
    final boldMatch = _leadingBoldLabelPattern.firstMatch(rest);
    if (boldMatch != null) {
      return (
        index: index,
        title: boldMatch.group(1)!.trim(),
        body: boldMatch.group(2)!.trim(),
      );
    }
    final plainMatch = _plainLabelPattern.firstMatch(rest);
    if (plainMatch != null) {
      return (
        index: index,
        title: plainMatch.group(1)!.trim(),
        body: plainMatch.group(2)!.trim(),
      );
    }
    if (rest.isNotEmpty && rest.length <= 20) {
      return (index: index, title: rest, body: '');
    }
  }

  // 2) 编号开头：1. **主干**: 内容  /  1. 主干：内容  /  **1. 主干**：内容
  final numMatch = _numberedLinePattern.firstMatch(line);
  if (numMatch != null) {
    final index = numMatch.group(1);
    final rest = numMatch.group(2)!.trim();
    final boldMatch = _leadingBoldLabelPattern.firstMatch(rest);
    if (boldMatch != null) {
      return (
        index: index,
        title: boldMatch.group(1)!.trim(),
        body: boldMatch.group(2)!.trim(),
      );
    }
    final plainMatch = _plainLabelPattern.firstMatch(rest);
    if (plainMatch != null) {
      return (
        index: index,
        title: plainMatch.group(1)!.trim(),
        body: plainMatch.group(2)!.trim(),
      );
    }
    // 只有编号和短标题、无冒号（如 "1. 句子主干" 后换行写正文）
    final cleanRest = stripContextMeaningMarkdown(rest);
    if (cleanRest.isNotEmpty &&
        cleanRest.length <= 14 &&
        !RegExp(r'[。！？；]').hasMatch(cleanRest)) {
      return (index: index, title: rest, body: '');
    }
    return null;
  }

  // 3) 整行以加粗标签开头：- **主干**：内容 或 **1. 主干：** 内容
  final bulletStripped = _bulletPrefixPattern.firstMatch(line)?.group(1)?.trim();
  final candidate = bulletStripped ?? line;
  final boldMatch = _leadingBoldLabelPattern.firstMatch(candidate);
  if (boldMatch != null) {
    var title = boldMatch.group(1)!.trim();
    final body = boldMatch.group(2)!.trim();
    String? index;
    final numInside = _leadingNumberInBoldPattern.firstMatch(title);
    if (numInside != null) {
      index = numInside.group(1);
      title = numInside.group(2)!.trim();
    }
    final cleanTitle = stripContextMeaningMarkdown(title)
        .replaceAll(_trailingColonPattern, '')
        .trim();
    if (cleanTitle.isNotEmpty && cleanTitle.length <= 20) {
      return (index: index, title: cleanTitle, body: body);
    }
  }

  return null;
}

class _MutableSection {
  _MutableSection({
    required this.index,
    required this.title,
    required this.bodyLines,
  });

  final String? index;
  final String title;
  final List<String> bodyLines;

  void addBlankLine() {
    if (bodyLines.isNotEmpty && bodyLines.last.isNotEmpty) {
      bodyLines.add('');
    }
  }

  void addContentLine(String line) {
    bodyLines.add(line);
  }
}
