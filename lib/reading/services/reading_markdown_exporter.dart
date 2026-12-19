import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';

import '../domain/context_meaning.dart';
import '../domain/models.dart';

class ReadingMarkdownExporter {
  const ReadingMarkdownExporter();

  Future<bool> save({
    required List<SavedWordEntry> words,
    required List<SavedAnnotationEntry> annotations,
    String? articleId,
    String? articleTitle,
    SavedWordSourceType? sourceFilter,
  }) async {
    final location = await getSaveLocation(
      suggestedName: '${_safeFileName(articleTitle ?? '学习积累本')}.md',
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Markdown 文件', extensions: ['md']),
      ],
    );
    if (location == null) return false;
    await File(location.path).writeAsString(
      buildMarkdown(
        words: words,
        annotations: annotations,
        articleId: articleId,
        articleTitle: articleTitle,
        sourceFilter: sourceFilter,
        exportedAt: DateTime.now(),
      ),
      encoding: utf8,
      flush: true,
    );
    return true;
  }

  static String buildMarkdown({
    required List<SavedWordEntry> words,
    required List<SavedAnnotationEntry> annotations,
    String? articleId,
    String? articleTitle,
    SavedWordSourceType? sourceFilter,
    required DateTime exportedAt,
  }) {
    final scopeLabel = articleTitle ??
        (sourceFilter == null ? '全部来源' : sourceFilter.label);
    final buffer = StringBuffer()
      ..writeln('# 学习积累本')
      ..writeln()
      ..writeln('- 导出时间：${exportedAt.toIso8601String()}')
      ..writeln('- 范围：$scopeLabel');
    final filteredWords = words.where((entry) {
      if (sourceFilter != null && entry.sourceType != sourceFilter) {
        return false;
      }
      if (articleId != null) {
        return entry.article?.article.id == articleId;
      }
      return true;
    }).toList();
    final filteredAnnotations = articleId == null
        ? (sourceFilter == null || sourceFilter == SavedWordSourceType.reading
            ? annotations
            : const <SavedAnnotationEntry>[])
        : annotations
              .where((entry) => entry.article.article.id == articleId)
              .toList();

    buffer
      ..writeln()
      ..writeln('## 生词')
      ..writeln();
    if (filteredWords.isEmpty) {
      buffer.writeln('_暂无生词_');
    } else {
      for (final entry in filteredWords) {
        final word = entry.word;
        final location = switch (entry.sourceType) {
          SavedWordSourceType.reading =>
            '${_oneLine(entry.sourceTitle)} · 第 ${word.paragraphIndex + 1} 段',
          SavedWordSourceType.listening =>
            '${_oneLine(entry.sourceTitle)} · 第 ${word.paragraphIndex + 1} 句',
          SavedWordSourceType.practice => _oneLine(entry.sourceTitle),
        };
        buffer
          ..writeln('### ${word.lemma}')
          ..writeln()
          ..writeln('- 来源：${entry.sourceType.label}')
          ..writeln('- 音标：${word.pronunciation ?? '—'}')
          ..writeln('- 释义：${_oneLine(word.definition)}');
        if (word.contextMeaning?.trim().isNotEmpty == true) {
          buffer.writeln(
            '- 语境义：${_oneLine(formatContextMeaningPlainText(word.contextMeaning!))}',
          );
        }
        if (word.note?.trim().isNotEmpty == true) {
          buffer.writeln('- 笔记：${_oneLine(word.note!)}');
        }
        buffer
          ..writeln('- 出处：$location')
          ..writeln('- 累计出现：${entry.occurrenceCount} 次');
        if (word.sentence.trim().isNotEmpty) {
          buffer
            ..writeln()
            ..writeln('> ${_oneLine(word.sentence)}');
          if (word.sentenceTranslation?.trim().isNotEmpty == true) {
            buffer.writeln('> ${_oneLine(word.sentenceTranslation!)}');
          }
        }
        buffer.writeln();
      }
    }

    final phrases = filteredAnnotations
        .where((entry) => entry.annotation.kind == ReadingAnnotationKind.phrase)
        .toList();
    buffer
      ..writeln()
      ..writeln('## 短语与好句')
      ..writeln();
    if (phrases.isEmpty) {
      buffer.writeln('_暂无短语与好句_');
    } else {
      for (final entry in phrases) {
        final annotation = entry.annotation;
        buffer
          ..writeln('### ${_oneLine(annotation.selectedText ?? '未命名句子')}')
          ..writeln();
        if (annotation.meaning?.trim().isNotEmpty == true) {
          buffer.writeln('- 释义：${_oneLine(annotation.meaning!)}');
        }
        if (annotation.note?.trim().isNotEmpty == true) {
          buffer.writeln('- 备注：${_oneLine(annotation.note!)}');
        }
        buffer
          ..writeln(
            '- 出处：${_oneLine(entry.article.article.title)} · 第 ${annotation.paragraphIndex + 1} 段',
          )
          ..writeln();
      }
    }

    final notes = filteredAnnotations
        .where((entry) => entry.annotation.kind == ReadingAnnotationKind.note)
        .toList();
    buffer
      ..writeln()
      ..writeln('## 段落笔记')
      ..writeln();
    if (notes.isEmpty) {
      buffer.writeln('_暂无段落笔记_');
    } else {
      for (final entry in notes) {
        final annotation = entry.annotation;
        buffer
          ..writeln(
            '### ${_oneLine(entry.article.article.title)} · 第 ${annotation.paragraphIndex + 1} 段',
          )
          ..writeln()
          ..writeln(annotation.note ?? '')
          ..writeln();
        if (annotation.selectedText?.trim().isNotEmpty == true) {
          buffer
            ..writeln('> ${_oneLine(annotation.selectedText!)}')
            ..writeln();
        }
      }
    }
    return buffer.toString();
  }

  static String _oneLine(String value) =>
      value.replaceAll(RegExp(r'\s+'), ' ').trim();

  static String _safeFileName(String value) => value
      .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
      .replaceAll(RegExp(r'\s+'), '_')
      .replaceAll(RegExp(r'^\.+|\.+$'), '');
}
