import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'context_meaning.dart';

/// 段落中挑选出的典型长难句语法精拆。
@immutable
class DifficultSentenceBreakdown {
  const DifficultSentenceBreakdown({
    required this.sentence,
    this.clauseTags = const [],
    required this.backbone,
    this.modifiers = const [],
    required this.translation,
    required this.examPoint,
  });

  final String sentence;
  final List<String> clauseTags;
  final String backbone;
  final List<String> modifiers;
  final String translation;
  final String examPoint;

  factory DifficultSentenceBreakdown.fromJson(Map<String, dynamic> json) {
    final sentence = _cleanText(json['sentence']);
    final clauseTags = _cleanStringList(
      json['clause_tags'] ?? json['clauseTags'],
    );
    final backbone = _cleanText(json['backbone']);
    final modifiers = _cleanStringList(json['modifiers'], splitNewlines: true);
    final translation = _cleanText(json['translation']);
    final examPoint = _cleanText(json['exam_point'] ?? json['examPoint']);
    return DifficultSentenceBreakdown(
      sentence: sentence,
      clauseTags: clauseTags,
      backbone: backbone,
      modifiers: modifiers,
      translation: translation,
      examPoint: examPoint,
    );
  }

  Map<String, dynamic> toJson() => {
    'sentence': sentence,
    'clause_tags': clauseTags,
    'backbone': backbone,
    'modifiers': modifiers,
    'translation': translation,
    'exam_point': examPoint,
  };
}

/// 段落中的高频考点词块、熟词僻义或逻辑信号词。
@immutable
class ParagraphKeyExpression {
  const ParagraphKeyExpression({
    required this.phrase,
    required this.meaning,
    this.usageNote = '',
    this.tag,
  });

  final String phrase;
  final String meaning;
  final String usageNote;
  final String? tag;

  factory ParagraphKeyExpression.fromJson(Map<String, dynamic> json) {
    final rawTag = _cleanText(json['tag']);
    return ParagraphKeyExpression(
      phrase: _cleanText(json['phrase']),
      meaning: _cleanText(json['meaning']),
      usageNote: _cleanText(json['usage_note'] ?? json['usageNote']),
      tag: rawTag.isEmpty ? null : rawTag,
    );
  }

  Map<String, dynamic> toJson() => {
    'phrase': phrase,
    'meaning': meaning,
    if (usageNote.isNotEmpty) 'usage_note': usageNote,
    if (tag != null && tag!.isNotEmpty) 'tag': tag,
  };
}

/// 面向备考（考研/雅思/托福）的段落级精读报告。
@immutable
class ParagraphStudyReport {
  const ParagraphStudyReport({
    required this.logicSummary,
    this.discourseRole,
    this.difficultSentences = const [],
    this.keyExpressions = const [],
  });

  final String logicSummary;
  final String? discourseRole;
  final List<DifficultSentenceBreakdown> difficultSentences;
  final List<ParagraphKeyExpression> keyExpressions;

  bool get isEmpty =>
      logicSummary.isEmpty &&
      (discourseRole == null || discourseRole!.isEmpty) &&
      difficultSentences.isEmpty &&
      keyExpressions.isEmpty;

  factory ParagraphStudyReport.fromJson(Map<String, dynamic> json) {
    final rawRole = _cleanText(json['discourse_role'] ?? json['discourseRole']);
    final logicSummary = _cleanText(
      json['logic_summary'] ?? json['logicSummary'],
    );
    final rawSentences =
        json['difficult_sentences'] ?? json['difficultSentences'];
    final difficultSentences = rawSentences is List
        ? rawSentences
              .whereType<Map>()
              .map(
                (item) => DifficultSentenceBreakdown.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .where(
                (item) =>
                    item.sentence.isNotEmpty &&
                    (item.backbone.isNotEmpty ||
                        item.modifiers.isNotEmpty ||
                        item.translation.isNotEmpty ||
                        item.examPoint.isNotEmpty),
              )
              .toList(growable: false)
        : const <DifficultSentenceBreakdown>[];

    final rawExpressions = json['key_expressions'] ?? json['keyExpressions'];
    final keyExpressions = rawExpressions is List
        ? rawExpressions
              .whereType<Map>()
              .map(
                (item) => ParagraphKeyExpression.fromJson(
                  Map<String, dynamic>.from(item),
                ),
              )
              .where(
                (item) => item.phrase.isNotEmpty && item.meaning.isNotEmpty,
              )
              .toList(growable: false)
        : const <ParagraphKeyExpression>[];

    return ParagraphStudyReport(
      logicSummary: logicSummary,
      discourseRole: rawRole.isEmpty ? null : rawRole,
      difficultSentences: List<DifficultSentenceBreakdown>.unmodifiable(
        difficultSentences,
      ),
      keyExpressions: List<ParagraphKeyExpression>.unmodifiable(keyExpressions),
    );
  }

  Map<String, dynamic> toJson() => {
    'logic_summary': logicSummary,
    if (discourseRole != null && discourseRole!.isNotEmpty)
      'discourse_role': discourseRole,
    'difficult_sentences': [
      for (final item in difficultSentences) item.toJson(),
    ],
    'key_expressions': [for (final item in keyExpressions) item.toJson()],
  };

  /// 兼容裸 JSON、Markdown 代码块包裹 JSON 以及前后夹带说明文字的 AI 输出。
  static ParagraphStudyReport? tryParse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final candidates = <String>[trimmed];
    final fenced = RegExp(
      r'```(?:json)?\s*([\s\S]*?)```',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (fenced != null) {
      candidates.add(fenced.group(1)!.trim());
    }
    final start = trimmed.indexOf('{');
    final end = trimmed.lastIndexOf('}');
    if (start >= 0 && end > start) {
      candidates.add(trimmed.substring(start, end + 1));
    }
    for (final candidate in candidates) {
      if (candidate.isEmpty) continue;
      try {
        final decoded = jsonDecode(candidate);
        if (decoded is Map) {
          final report = ParagraphStudyReport.fromJson(
            Map<String, dynamic>.from(decoded),
          );
          if (!report.isEmpty) return report;
        }
      } on FormatException {
        continue;
      }
    }
    return null;
  }
}

String _cleanText(Object? value) {
  if (value == null) return '';
  final text = value is String ? value : value.toString();
  return stripContextMeaningMarkdown(text).trim();
}

List<String> _cleanStringList(Object? value, {bool splitNewlines = false}) {
  if (value == null) return const [];
  final rawItems = <String>[];
  if (value is List) {
    for (final item in value) {
      final cleaned = _cleanText(item);
      if (cleaned.isNotEmpty) rawItems.add(cleaned);
    }
  } else if (splitNewlines && value is String) {
    for (final line in value.replaceAll('\r\n', '\n').split('\n')) {
      final stripped = line.trim().replaceFirst(RegExp(r'^[-*+•]\s+'), '');
      final cleaned = _cleanText(stripped);
      if (cleaned.isNotEmpty) rawItems.add(cleaned);
    }
  } else if (value is String) {
    final cleaned = _cleanText(value);
    if (cleaned.isNotEmpty) rawItems.add(cleaned);
  }
  return List<String>.unmodifiable(rawItems);
}
