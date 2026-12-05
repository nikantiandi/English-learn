import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';

import '../domain/models.dart';

class ReadingMarkdownExporter {
  const ReadingMarkdownExporter();

  Future<void> save({
    required List<SavedWordEntry> words,
    required List<SavedAnnotationEntry> annotations,
    String? articleId,
    String? articleTitle,
  }) async {
    final location = await getSaveLocation(
      suggestedName: '${_safeFileName(articleTitle ?? '阅读积累本')}.md',
      acceptedTypeGroups: const [
        XTypeGroup(label: 'Markdown 文件', extensions: ['md']),
      ],
    );
    if (location == null) return;
    await File(location.path).writeAsString(
      buildMarkdown(
        words: words,
        annotations: annotations,
        articleId: articleId,
        articleTitle: articleTitle,
        exportedAt: DateTime.now(),
      ),
      encoding: utf8,
      flush: true,
    );
  }

  static String buildMarkdown({
    required List<SavedWordEntry> words,
    required List<SavedAnnotationEntry> annotations,
    String? articleId,
    String? articleTitle,
    required DateTime exportedAt,
  }) {
    final buffer = StringBuffer()
      ..writeln('# 阅读积累本')
      ..writeln()
      ..writeln('- 导出时间：${exportedAt.toIso8601String()}')
      ..writeln('- 范围：${articleTitle ?? '全部文章'}');
    final filteredWords = articleId == null
        ? words
        : words
              .where((entry) => entry.article.article.id == articleId)
              .toList();
    final filteredAnnotations = articleId == null
        ? annotations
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
        buffer
          ..writeln('### ${word.lemma}')
          ..writeln()
          ..writeln('- 音标：${word.pronunciation ?? '—'}')
          ..writeln('- 释义：${_oneLine(word.definition)}');
        if (word.contextMeaning?.trim().isNotEmpty == true) {
          buffer.writeln('- 语境义：${_oneLine(word.contextMeaning!)}');
        }
        if (word.note?.trim().isNotEmpty == true) {
          buffer.writeln('- 笔记：${_oneLine(word.note!)}');
        }
        buffer
          ..writeln(
            '- 出处：${_oneLine(entry.article.article.title)} · 第 ${word.paragraphIndex + 1} 段',
          )
          ..writeln('- 跨文章出现：${entry.occurrenceCount} 篇')
          ..writeln()
          ..writeln('> ${_oneLine(word.sentence)}')
          ..writeln();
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
