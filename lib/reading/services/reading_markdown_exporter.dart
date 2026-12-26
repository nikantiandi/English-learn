import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';

import '../domain/context_meaning.dart';
import '../domain/models.dart';

enum VocabularyExportFormat {
  markdown('Markdown (.md)', 'md', 'Markdown 文件'),
  ankiTsv('Anki 制表符 (.tsv)', 'tsv', 'Anki TSV 词表'),
  csv('表格 CSV (.csv)', 'csv', 'CSV 表格文件');

  const VocabularyExportFormat(this.label, this.extension, this.fileTypeLabel);

  final String label;
  final String extension;
  final String fileTypeLabel;
}

class ReadingMarkdownExporter {
  const ReadingMarkdownExporter();

  Future<bool> save({
    required List<SavedWordEntry> words,
    required List<SavedAnnotationEntry> annotations,
    String? articleId,
    String? articleTitle,
    SavedWordSourceType? sourceFilter,
  }) => saveFormat(
    format: VocabularyExportFormat.markdown,
    words: words,
    annotations: annotations,
    articleId: articleId,
    articleTitle: articleTitle,
    sourceFilter: sourceFilter,
  );

  Future<bool> saveFormat({
    required VocabularyExportFormat format,
    required List<SavedWordEntry> words,
    required List<SavedAnnotationEntry> annotations,
    String? articleId,
    String? articleTitle,
    SavedWordSourceType? sourceFilter,
  }) async {
    final defaultBase = format == VocabularyExportFormat.markdown
        ? '学习积累本'
        : '生词本';
    final location = await getSaveLocation(
      suggestedName:
          '${_safeFileName(articleTitle ?? defaultBase)}.${format.extension}',
      acceptedTypeGroups: [
        XTypeGroup(label: format.fileTypeLabel, extensions: [format.extension]),
      ],
    );
    if (location == null) return false;
    final now = DateTime.now();
    final content = switch (format) {
      VocabularyExportFormat.markdown => buildMarkdown(
        words: words,
        annotations: annotations,
        articleId: articleId,
        articleTitle: articleTitle,
        sourceFilter: sourceFilter,
        exportedAt: now,
      ),
      VocabularyExportFormat.ankiTsv => buildAnkiTsv(
        words: words,
        articleId: articleId,
        sourceFilter: sourceFilter,
      ),
      VocabularyExportFormat.csv => buildCsv(
        words: words,
        articleId: articleId,
        sourceFilter: sourceFilter,
      ),
    };
    await File(
      location.path,
    ).writeAsString(content, encoding: utf8, flush: true);
    return true;
  }

  static List<SavedWordEntry> _filterWords({
    required List<SavedWordEntry> words,
    String? articleId,
    SavedWordSourceType? sourceFilter,
  }) {
    return words
        .where((entry) {
          if (sourceFilter != null && entry.sourceType != sourceFilter) {
            return false;
          }
          if (articleId != null) {
            return entry.article?.article.id == articleId;
          }
          return true;
        })
        .toList(growable: false);
  }

  static String _wordLocation(SavedWordEntry entry) {
    final word = entry.word;
    return switch (entry.sourceType) {
      SavedWordSourceType.reading =>
        '${_oneLine(entry.sourceTitle)} · 第 ${word.paragraphIndex + 1} 段',
      SavedWordSourceType.listening =>
        '${_oneLine(entry.sourceTitle)} · 第 ${word.paragraphIndex + 1} 句',
      SavedWordSourceType.practice => _oneLine(entry.sourceTitle),
    };
  }

  /// 生成可直接导入 Anki（桌面端 / AnkiDroid）的制表符分隔文件。
  static String buildAnkiTsv({
    required List<SavedWordEntry> words,
    String? articleId,
    SavedWordSourceType? sourceFilter,
  }) {
    final filtered = _filterWords(
      words: words,
      articleId: articleId,
      sourceFilter: sourceFilter,
    );
    final buffer = StringBuffer()
      ..writeln('#separator:tab')
      ..writeln('#html:false')
      ..writeln(
        '#columns:Front\tBack\tPronunciation\tSentence\tTranslation\tContextMeaning\tNote\tSource\tTags',
      );
    for (final entry in filtered) {
      final word = entry.word;
      final contextMeaning = word.contextMeaning?.trim().isNotEmpty == true
          ? _tsvCell(formatContextMeaningPlainText(word.contextMeaning!))
          : '';
      final backParts = <String>[
        _tsvCell(word.definition),
        if (contextMeaning.isNotEmpty) '语境义：$contextMeaning',
      ];
      final tags = 'english-learn english-learn::${entry.sourceType.code}';
      buffer.writeln(
        [
          _tsvCell(word.lemma),
          backParts.join(' | '),
          _tsvCell(word.pronunciation ?? ''),
          _tsvCell(word.sentence),
          _tsvCell(word.sentenceTranslation ?? ''),
          contextMeaning,
          _tsvCell(word.note ?? ''),
          _tsvCell(_wordLocation(entry)),
          tags,
        ].join('\t'),
      );
    }
    return buffer.toString();
  }

  /// 生成带 UTF-8 BOM、可直接被 Excel/WPS/Numbers 无乱码打开的 CSV 词表。
  static String buildCsv({
    required List<SavedWordEntry> words,
    String? articleId,
    SavedWordSourceType? sourceFilter,
  }) {
    final filtered = _filterWords(
      words: words,
      articleId: articleId,
      sourceFilter: sourceFilter,
    );
    final buffer = StringBuffer('\uFEFF')
      ..writeln(
        [
          '单词',
          '音标',
          '释义',
          '语境义',
          '例句',
          '例句译文',
          '笔记',
          '来源',
          '出处',
          '累计出现',
          '收藏时间',
        ].map(_csvCell).join(','),
      );
    for (final entry in filtered) {
      final word = entry.word;
      final contextMeaning = word.contextMeaning?.trim().isNotEmpty == true
          ? formatContextMeaningPlainText(word.contextMeaning!)
          : '';
      buffer.writeln(
        [
          word.lemma,
          word.pronunciation ?? '',
          word.definition,
          contextMeaning,
          word.sentence,
          word.sentenceTranslation ?? '',
          word.note ?? '',
          entry.sourceType.label,
          _wordLocation(entry),
          '${entry.occurrenceCount}',
          word.createdAt.toIso8601String(),
        ].map(_csvCell).join(','),
      );
    }
    return buffer.toString();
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

  static String _tsvCell(String value) =>
      value.replaceAll(RegExp(r'[\t\r\n]+'), ' ').trim();

  static String _csvCell(String raw) {
    final normalized = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final trimmedStart = normalized.trimLeft();
    final safe =
        trimmedStart.isNotEmpty &&
            const {'=', '+', '-', '@', '\t'}.contains(trimmedStart[0])
        ? "'$normalized"
        : normalized;
    final needsQuote =
        safe.contains(',') ||
        safe.contains('"') ||
        safe.contains('\n') ||
        safe.startsWith(' ') ||
        safe.endsWith(' ');
    if (!needsQuote) return safe;
    return '"${safe.replaceAll('"', '""')}"';
  }

  static String _safeFileName(String value) => value
      .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_')
      .replaceAll(RegExp(r'\s+'), '_')
      .replaceAll(RegExp(r'^\.+|\.+$'), '');
}
