import 'dart:convert';

import 'package:csv/csv.dart';
import 'package:path/path.dart' as p;

import '../../domain/definition_lines.dart';
import '../../domain/part_of_speech.dart';
import '../../domain/text_normalization.dart';

export '../../domain/part_of_speech.dart';

/// 解析完成、尚未写库的一本词书。
class WordbookDraft {
  const WordbookDraft({
    required this.name,
    required this.words,
    required this.format,
    this.sourceFileName = '',
    this.description,
    this.mergedDuplicates = 0,
    this.skipped = 0,
  });

  final String name;
  final String? description;
  final String format;

  /// 原始文件名，写进导入记录，方便以后回查这本书是从哪来的。
  final String sourceFileName;
  final List<DraftWord> words;

  /// 同一词形出现多次、被合并成一条多义项记录的组数。
  final int mergedDuplicates;

  /// 缺少词形或释义、被丢弃的条目数。
  final int skipped;

  int get wordCount => words.length;
}

class DraftWord {
  const DraftWord({
    required this.lemma,
    required this.normalizedLemma,
    required this.partOfSpeech,
    required this.senses,
    this.pronunciation,
    this.frequencyRank,
    this.family = const [],
  });

  final String lemma;
  final String normalizedLemma;
  final String partOfSpeech;
  final String? pronunciation;
  final int? frequencyRank;
  final List<DraftSense> senses;

  /// 同族词（adapt / adaptation），用于把长得像的词错开，避免一批里全是近形词。
  final List<String> family;

  DraftWord merge(DraftWord other) {
    final merged = <DraftSense>[...senses];
    for (final sense in other.senses) {
      final duplicated = merged.any(
        (item) =>
            item.definition == sense.definition &&
            item.partOfSpeech == sense.partOfSpeech,
      );
      if (!duplicated) merged.add(sense);
    }
    final mergedFamily = <String>[...family];
    for (final lemma in other.family) {
      if (!mergedFamily.contains(lemma)) mergedFamily.add(lemma);
    }
    return DraftWord(
      lemma: lemma,
      normalizedLemma: normalizedLemma,
      partOfSpeech: partOfSpeech,
      pronunciation: pronunciation ?? other.pronunciation,
      frequencyRank: frequencyRank ?? other.frequencyRank,
      senses: List<DraftSense>.unmodifiable(merged),
      family: List<String>.unmodifiable(mergedFamily),
    );
  }
}

class DraftSense {
  const DraftSense({
    required this.definition,
    this.partOfSpeech,
    this.example,
    this.exampleTranslation,
  });

  final String definition;
  final String? partOfSpeech;
  final String? example;
  final String? exampleTranslation;
}

class WordbookParseException implements Exception {
  WordbookParseException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// 把用户选中的文件内容解析成 [WordbookDraft]。
///
/// 支持三种来源：
/// 1. 扁平词表 JSON：`[{"word": "...", "meaning": "..."}]`（红宝书导出格式）；
/// 2. 结构化词书 JSON：`{"name": "...", "words": [{"lemma": ..., "senses": [...]}]}`；
/// 3. CSV / TSV：表头含「单词 / 释义」或 `word / meaning`，缺表头时按前两列取。
WordbookDraft parseWordbook({
  required String content,
  required String fileName,
  String? nameOverride,
}) {
  final text = _stripBom(content).trim();
  if (text.isEmpty) {
    throw WordbookParseException('文件是空的，没有可导入的内容。');
  }
  final baseName = _bookNameFromFile(fileName);
  final override = nameOverride?.trim();
  final fallbackName = override == null || override.isEmpty
      ? baseName
      : override;
  if (text.startsWith('[') || text.startsWith('{')) {
    return _parseJson(text, fallbackName, override, fileName);
  }
  return _parseDelimited(text, fallbackName, fileName);
}

String _stripBom(String value) {
  return value.startsWith('\uFEFF') ? value.substring(1) : value;
}

String _bookNameFromFile(String fileName) {
  var name = p.basenameWithoutExtension(fileName).trim();
  if (name.isEmpty) return '导入词书';
  for (final suffix in const [
    '_原始数据',
    '-原始数据',
    '_raw',
    '-raw',
    '_export',
    '-export',
    '_词表',
    '-词表',
  ]) {
    if (name.toLowerCase().endsWith(suffix.toLowerCase())) {
      name = name.substring(0, name.length - suffix.length);
    }
  }
  name = name.trim();
  return name.isEmpty ? '导入词书' : name;
}

// ---------------------------------------------------------------- JSON

WordbookDraft _parseJson(
  String text,
  String fallbackName,
  String? nameOverride,
  String sourceFileName,
) {
  final Object? decoded;
  try {
    decoded = jsonDecode(text);
  } on FormatException catch (err) {
    throw WordbookParseException('JSON 格式有误：${err.message}');
  }

  Map<String, dynamic>? meta;
  List<dynamic> rawEntries;
  if (decoded is List) {
    rawEntries = decoded;
  } else if (decoded is Map<String, dynamic>) {
    meta = decoded;
    final list = decoded['words'] ?? decoded['entries'] ?? decoded['list'];
    if (list is! List) {
      throw WordbookParseException('没有在 JSON 里找到单词数组（words）。');
    }
    rawEntries = list;
  } else {
    throw WordbookParseException('无法识别的 JSON 结构。');
  }

  final name = (meta?['name'] as String?)?.trim();
  final description = (meta?['description'] as String?)?.trim();
  final draft = _buildDraft(
    rawEntries.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList(),
    name: nameOverride ?? (name == null || name.isEmpty ? fallbackName : name),
    description: description,
    format: 'json',
    sourceFileName: sourceFileName,
  );
  return draft;
}

// ---------------------------------------------------------------- CSV / TSV

WordbookDraft _parseDelimited(
  String text,
  String fallbackName,
  String sourceFileName,
) {
  final normalized = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  final headerLine = normalized.split('\n').first;
  final delimiter = _pickDelimiter(headerLine);

  final List<List<dynamic>> rows;
  try {
    rows = Csv(
      fieldDelimiter: delimiter,
      autoDetect: false,
      skipEmptyLines: true,
      dynamicTyping: false,
    ).decode(normalized);
  } catch (err) {
    throw WordbookParseException('表格解析失败：$err');
  }
  if (rows.isEmpty) {
    throw WordbookParseException('表格是空的。');
  }

  final header = rows.first.map((cell) => '$cell'.trim()).toList();
  final wordIndex = _findColumn(header, _wordHeaders);
  final meaningIndex = _findColumn(header, _meaningHeaders);
  final posIndex = _findColumn(header, _posHeaders);
  final phoneticIndex = _findColumn(header, _phoneticHeaders);
  final frequencyIndex = _findColumn(header, _frequencyHeaders);
  final exampleIndex = _findColumn(header, _exampleHeaders);
  final exampleTranslationIndex = _findColumn(
    header,
    _exampleTranslationHeaders,
  );

  final hasHeader = wordIndex != null && meaningIndex != null;
  final start = hasHeader ? 1 : 0;
  final wordColumn = wordIndex ?? 0;
  final meaningColumn = meaningIndex ?? 1;

  final entries = <Map<String, dynamic>>[];
  for (var i = start; i < rows.length; i++) {
    final row = rows[i];
    if (row.length <= wordColumn || row.length <= meaningColumn) continue;
    final word = '${row[wordColumn]}'.trim();
    final meaning = '${row[meaningColumn]}'.trim();
    if (word.isEmpty && meaning.isEmpty) continue;
    entries.add({
      'word': word,
      'meaning': meaning,
      if (posIndex != null && posIndex < row.length)
        'part_of_speech': '${row[posIndex]}',
      if (phoneticIndex != null && phoneticIndex < row.length)
        'pronunciation': '${row[phoneticIndex]}',
      if (frequencyIndex != null && frequencyIndex < row.length)
        'frequency_rank': '${row[frequencyIndex]}',
      if (exampleIndex != null && exampleIndex < row.length)
        'example': '${row[exampleIndex]}',
      if (exampleTranslationIndex != null &&
          exampleTranslationIndex < row.length)
        'example_translation': '${row[exampleTranslationIndex]}',
    });
  }

  if (entries.isEmpty) {
    throw WordbookParseException('表格里没有读到任何单词，请检查列名是否为「单词 / 释义」。');
  }

  return _buildDraft(
    entries,
    name: fallbackName,
    format: delimiter == '\t' ? 'tsv' : 'csv',
    sourceFileName: sourceFileName,
  );
}

String _pickDelimiter(String headerLine) {
  final tabs = '\t'.allMatches(headerLine).length;
  final commas = ','.allMatches(headerLine).length;
  final semicolons = ';'.allMatches(headerLine).length;
  if (tabs >= commas && tabs >= semicolons && tabs > 0) return '\t';
  if (semicolons > commas) return ';';
  return ',';
}

const _wordHeaders = ['单词', '词形', 'word', 'lemma', 'headword', 'term'];
const _meaningHeaders = [
  '释义',
  '词义',
  '意思',
  '中文',
  'meaning',
  'definition',
  'translation',
];
const _posHeaders = ['词性', 'pos', 'part_of_speech', 'partofspeech'];
const _phoneticHeaders = ['音标', '发音', 'pronunciation', 'phonetic'];
const _frequencyHeaders = [
  '词频',
  'frequency_rank',
  'frequencyrank',
  'rank',
  'freq',
];
const _exampleHeaders = ['例句', 'example', 'sentence'];
const _exampleTranslationHeaders = [
  '例句翻译',
  'example_translation',
  'exampletranslation',
];

int? _findColumn(List<String> header, List<String> candidates) {
  for (var i = 0; i < header.length; i++) {
    final cell = header[i].toLowerCase().replaceAll('_', '');
    for (final candidate in candidates) {
      if (cell == candidate.toLowerCase().replaceAll('_', '')) return i;
    }
  }
  return null;
}

// ---------------------------------------------------------------- 统一构建

WordbookDraft _buildDraft(
  List<Map<String, dynamic>> entries, {
  required String name,
  required String format,
  String sourceFileName = '',
  String? description,
}) {
  var skipped = 0;
  final byLemma = <String, DraftWord>{};
  var mergedDuplicates = 0;

  for (final entry in entries) {
    final lemma = _readString(entry, const [
      'word',
      'lemma',
      'headword',
      'term',
      'spelling',
      '单词',
      '词形',
    ]);
    if (lemma == null) {
      skipped++;
      continue;
    }
    final senses = _expandSenses(_readSenses(entry));
    if (senses.isEmpty) {
      skipped++;
      continue;
    }
    final normalized = normalizeLemma(lemma);
    if (normalized.isEmpty) {
      skipped++;
      continue;
    }
    final pos = _readString(entry, const [
      'part_of_speech',
      'partOfSpeech',
      'pos',
      '词性',
    ]);
    final draftWord = DraftWord(
      lemma: lemma,
      normalizedLemma: normalized,
      partOfSpeech: canonicalPartOfSpeech(
        pos ?? senses.first.partOfSpeech ?? senses.first.definition,
      ),
      pronunciation: _readString(entry, const [
        'pronunciation',
        'phonetic',
        'ipa',
        '音标',
        '发音',
      ]),
      frequencyRank: _readInt(entry, const ['frequency_rank', 'rank', 'freq']),
      senses: senses,
      family: _readFamily(entry),
    );

    final existing = byLemma[normalized];
    if (existing == null) {
      byLemma[normalized] = draftWord;
    } else {
      byLemma[normalized] = existing.merge(draftWord);
      mergedDuplicates++;
    }
  }

  final words = byLemma.values.toList(growable: false);
  if (words.isEmpty) {
    throw WordbookParseException('没有解析出任何有效单词，请检查文件格式。');
  }

  return WordbookDraft(
    name: name,
    description: description,
    format: format,
    sourceFileName: sourceFileName,
    words: words,
    mergedDuplicates: mergedDuplicates,
    skipped: skipped,
  );
}

List<DraftSense> _readSenses(Map<String, dynamic> entry) {
  final rawSenses = entry['senses'] ?? entry['definitions'];
  if (rawSenses is List) {
    final senses = <DraftSense>[];
    for (final raw in rawSenses) {
      if (raw is Map) {
        final definition = _readString(raw.cast<String, dynamic>(), const [
          'definition',
          'meaning',
          'text',
          '释义',
        ]);
        if (definition == null) continue;
        final map = raw.cast<String, dynamic>();
        senses.add(
          DraftSense(
            definition: definition,
            partOfSpeech: _readString(map, const [
              'part_of_speech',
              'partOfSpeech',
              'pos',
              '词性',
            ]),
            example: _readString(map, const ['example', 'sentence', '例句']),
            exampleTranslation: _readString(map, const [
              'example_translation',
              'exampleTranslation',
              '例句翻译',
            ]),
          ),
        );
      } else if (raw is String && raw.trim().isNotEmpty) {
        senses.add(DraftSense(definition: raw.trim()));
      }
    }
    return List<DraftSense>.unmodifiable(senses);
  }

  final meaning = _readString(entry, const [
    'meaning',
    'definition',
    'translation',
    '释义',
    '词义',
    '意思',
    '中文',
  ]);
  if (meaning == null) return const [];
  return List<DraftSense>.unmodifiable([
    DraftSense(
      definition: meaning,
      example: _readString(entry, const ['example', 'sentence', '例句']),
      exampleTranslation: _readString(entry, const [
        'example_translation',
        'exampleTranslation',
        '例句翻译',
      ]),
    ),
  ]);
}

List<DraftSense> _expandSenses(List<DraftSense> senses) {
  final expanded = <DraftSense>[];
  for (final sense in senses) {
    final definition = normalizeImportedText(sense.definition);
    if (definition.isEmpty) continue;
    final explicitPos = sense.partOfSpeech?.trim();
    if (explicitPos != null && explicitPos.isNotEmpty) {
      expanded.add(
        DraftSense(
          definition: definition,
          partOfSpeech: canonicalPartOfSpeech(explicitPos),
          example: _normalizeNullable(sense.example),
          exampleTranslation: _normalizeNullable(sense.exampleTranslation),
        ),
      );
      continue;
    }

    final lines = splitDefinitionByPartOfSpeech(definition);
    for (var index = 0; index < lines.length; index++) {
      final line = lines[index];
      final lineDefinition = normalizeImportedText(line.toString());
      if (lineDefinition.isEmpty) continue;
      expanded.add(
        DraftSense(
          definition: lineDefinition,
          partOfSpeech: line.hasPartOfSpeech
              ? canonicalPartOfSpeech(line.partOfSpeech)
              : null,
          example: index == 0 ? _normalizeNullable(sense.example) : null,
          exampleTranslation: index == 0
              ? _normalizeNullable(sense.exampleTranslation)
              : null,
        ),
      );
    }
  }
  return List<DraftSense>.unmodifiable(expanded);
}

String? _normalizeNullable(String? value) {
  if (value == null) return null;
  final normalized = normalizeImportedText(value);
  return normalized.isEmpty ? null : normalized;
}

List<String> _readFamily(Map<String, dynamic> entry) {
  final raw = entry['family'] ?? entry['word_family'] ?? entry['同族词'];
  if (raw is! List) return const [];
  final result = <String>[];
  for (final item in raw) {
    if (item is! String) continue;
    final normalized = normalizeLemma(item);
    if (normalized.isEmpty || result.contains(normalized)) continue;
    result.add(normalized);
  }
  return List<String>.unmodifiable(result);
}

String? _readString(Map<String, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key];
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
  }
  return null;
}

int? _readInt(Map<String, dynamic> map, List<String> keys) {
  for (final key in keys) {
    final value = map[key];
    if (value is num) return value.toInt();
    if (value is String) {
      final parsed = int.tryParse(value.trim());
      if (parsed != null) return parsed;
    }
  }
  return null;
}

/// 词形归一：小写、压缩空白。用于判重与生成稳定 id。
String normalizeLemma(String value) {
  return value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
}
