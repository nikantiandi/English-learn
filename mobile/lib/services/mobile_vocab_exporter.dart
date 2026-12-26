import '../models/models.dart';

enum MobileVocabExportFormat {
  ankiTsv('anki_vocab.tsv', 'text/tab-separated-values', 'Anki 词表 (.tsv)'),
  csv('vocab_export.csv', 'text/csv', 'CSV 表格 (.csv)'),
  markdown('vocab_notes.md', 'text/markdown', 'Markdown (.md)');

  const MobileVocabExportFormat(this.fileName, this.mimeType, this.label);

  final String fileName;
  final String mimeType;
  final String label;
}

class MobileVocabExporter {
  const MobileVocabExporter._();

  static String _tsvCell(String raw) =>
      raw.replaceAll('\t', ' ').replaceAll(RegExp(r'[\r\n]+'), ' ').trim();

  static String _csvCell(String raw) {
    final cleaned = raw.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    final escaped = cleaned.replaceAll('"', '""');
    return '"$escaped"';
  }

  static String _oneLine(String raw) =>
      raw.replaceAll(RegExp(r'[\r\n]+'), ' ').trim();

  static String _sourceLabel(String src) => switch (src.toLowerCase()) {
        'reading' => '阅读',
        'listening' => '精听',
        'manual' => '词典',
        _ => src,
      };

  static String build(
    MobileVocabExportFormat format,
    List<MobileSavedWord> words, {
    DateTime? exportedAt,
  }) {
    return switch (format) {
      MobileVocabExportFormat.ankiTsv => buildAnkiTsv(words),
      MobileVocabExportFormat.csv => buildCsv(words),
      MobileVocabExportFormat.markdown =>
        buildMarkdown(words, exportedAt: exportedAt),
    };
  }

  /// Generates tab-separated text compatible with Anki / AnkiDroid import.
  static String buildAnkiTsv(List<MobileSavedWord> words) {
    final buf = StringBuffer()
      ..writeln('#separator:tab')
      ..writeln('#html:false')
      ..writeln(
        '#columns:Front\tBack\tPronunciation\tSentence\tTranslation\tContextMeaning\tNote\tSource\tTags',
      );
    for (final w in words) {
      final ctxMeaning = _tsvCell(w.contextMeaning);
      final backParts = <String>[
        _tsvCell(w.definition),
        if (ctxMeaning.isNotEmpty) '语境义：$ctxMeaning',
      ];
      final tags = 'english-learn english-learn::${w.sourceType.toLowerCase()}';
      buf.writeln(
        [
          _tsvCell(w.lemma),
          backParts.join(' | '),
          _tsvCell(w.pronunciation),
          _tsvCell(w.sentence),
          _tsvCell(w.sentenceTranslation),
          ctxMeaning,
          _tsvCell(w.note),
          _tsvCell(w.sourceTitle),
          tags,
        ].join('\t'),
      );
    }
    return buf.toString();
  }

  /// Generates UTF-8 BOM CSV compatible with Excel / WPS / Numbers.
  static String buildCsv(List<MobileSavedWord> words) {
    final buf = StringBuffer('\uFEFF')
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
          '收藏时间',
        ].map(_csvCell).join(','),
      );
    for (final w in words) {
      buf.writeln(
        [
          w.lemma,
          w.pronunciation,
          w.definition,
          w.contextMeaning,
          w.sentence,
          w.sentenceTranslation,
          w.note,
          _sourceLabel(w.sourceType),
          w.sourceTitle,
          w.createdAt,
        ].map(_csvCell).join(','),
      );
    }
    return buf.toString();
  }

  /// Generates clean Markdown study notes.
  static String buildMarkdown(
    List<MobileSavedWord> words, {
    DateTime? exportedAt,
  }) {
    final now = (exportedAt ?? DateTime.now()).toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    final stamp =
        '${now.year}-${two(now.month)}-${two(now.day)} ${two(now.hour)}:${two(now.minute)}';
    final buf = StringBuffer()
      ..writeln('# 生词本导出')
      ..writeln()
      ..writeln('- 导出时间：$stamp')
      ..writeln('- 词条数量：${words.length}')
      ..writeln();
    for (final w in words) {
      final pron = w.pronunciation.trim().isNotEmpty
          ? ' `${_oneLine(w.pronunciation)}`'
          : '';
      buf.writeln('## ${_oneLine(w.lemma)}$pron');
      buf.writeln();
      if (w.contextMeaning.trim().isNotEmpty) {
        buf.writeln('- **语境义**：${_oneLine(w.contextMeaning)}');
      }
      if (w.definition.trim().isNotEmpty) {
        buf.writeln('- **释义**：${_oneLine(w.definition)}');
      }
      if (w.sentence.trim().isNotEmpty) {
        buf.writeln('- **例句**：*${_oneLine(w.sentence)}*');
      }
      if (w.sentenceTranslation.trim().isNotEmpty) {
        buf.writeln('- **译文**：${_oneLine(w.sentenceTranslation)}');
      }
      if (w.note.trim().isNotEmpty) {
        buf.writeln('- **笔记**：${_oneLine(w.note)}');
      }
      final sourceParts = [
        _sourceLabel(w.sourceType),
        if (w.sourceTitle.trim().isNotEmpty) _oneLine(w.sourceTitle),
      ].join(' · ');
      if (sourceParts.isNotEmpty) {
        buf.writeln('- **来源**：$sourceParts');
      }
      buf.writeln();
    }
    return buf.toString();
  }
}
