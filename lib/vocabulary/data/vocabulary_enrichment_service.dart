import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;

import '../../services/word_lookup_service.dart';
import '../domain/text_normalization.dart';
import 'database.dart';

class EnrichmentCandidate {
  const EnrichmentCandidate({
    required this.id,
    required this.lemma,
    required this.missingPronunciation,
    required this.missingExample,
  });

  final String id;
  final String lemma;
  final bool missingPronunciation;
  final bool missingExample;
}

class VocabularyEnrichmentProgress {
  const VocabularyEnrichmentProgress({
    required this.processed,
    required this.total,
    required this.updated,
    required this.noData,
    required this.failed,
    this.currentWord,
  });

  final int processed;
  final int total;
  final int updated;
  final int noData;
  final int failed;
  final String? currentWord;
}

class VocabularyEnrichmentSummary {
  const VocabularyEnrichmentSummary({
    required this.total,
    required this.updated,
    required this.noData,
    required this.failed,
    required this.cancelled,
    this.stopReason,
  });

  final int total;
  final int updated;
  final int noData;
  final int failed;
  final bool cancelled;
  final String? stopReason;
}

class VocabularyEnrichmentService {
  VocabularyEnrichmentService(
    this._db, {
    WordLookupService? lookupService,
    File? cacheFile,
    this.requestDelay = const Duration(milliseconds: 350),
    this.maxConsecutiveNetworkErrors = 5,
  }) : _lookup = lookupService ?? WordLookupService(),
       _ownsLookup = lookupService == null,
       _cacheFile =
           cacheFile ??
           File(
             p.join(
               _db.filePath == null
                   ? Directory.systemTemp.path
                   : File(_db.filePath!).parent.path,
               'vocabulary_enrichment_cache.json',
             ),
           );

  final VocabularyDatabase _db;
  final WordLookupService _lookup;
  final bool _ownsLookup;
  final File _cacheFile;
  final Duration requestDelay;
  final int maxConsecutiveNetworkErrors;

  Map<String, Map<String, dynamic>> _cache = {};
  bool _loadedCache = false;

  Future<List<EnrichmentCandidate>> loadCandidates({int? limit}) async {
    final rows = await _db
        .customSelect(
          '''
      SELECT w.id, w.lemma,
             CASE WHEN w.pronunciation IS NULL OR trim(w.pronunciation) = ''
                  THEN 1 ELSE 0 END AS missing_pronunciation,
             EXISTS(
               SELECT 1 FROM senses s
               WHERE s.word_id = w.id
                 AND (s.example IS NULL OR trim(s.example) = '')
             ) AS missing_example
      FROM words w
      WHERE w.pronunciation IS NULL OR trim(w.pronunciation) = ''
         OR EXISTS(
           SELECT 1 FROM senses s
           WHERE s.word_id = w.id
             AND (s.example IS NULL OR trim(s.example) = '')
         )
      ORDER BY w.created_at, w.id
      ${limit == null ? '' : 'LIMIT ?'}
      ''',
          variables: [if (limit != null) Variable.withInt(limit)],
          readsFrom: {_db.words, _db.senses},
        )
        .get();
    return rows
        .map(
          (row) => EnrichmentCandidate(
            id: row.read<String>('id'),
            lemma: row.read<String>('lemma'),
            missingPronunciation: row.read<int>('missing_pronunciation') == 1,
            missingExample: row.read<int>('missing_example') == 1,
          ),
        )
        .toList(growable: false);
  }

  Future<VocabularyEnrichmentSummary> enrich({
    int? limit,
    required void Function(VocabularyEnrichmentProgress) onProgress,
    bool Function()? isCancelled,
  }) async {
    await _ensureCacheLoaded();
    final candidates = await loadCandidates(limit: limit);
    var updated = 0;
    var noData = 0;
    var failed = 0;
    var consecutiveNetworkErrors = 0;
    var cancelled = false;
    String? stopReason;

    for (var index = 0; index < candidates.length; index++) {
      if (isCancelled?.call() ?? false) {
        cancelled = true;
        break;
      }
      final candidate = candidates[index];
      onProgress(
        VocabularyEnrichmentProgress(
          processed: index,
          total: candidates.length,
          updated: updated,
          noData: noData,
          failed: failed,
          currentWord: candidate.lemma,
        ),
      );

      final key = candidate.lemma.trim().toLowerCase();
      var data = _cache[key];
      if (!_isCacheFresh(data)) {
        if (index > 0 && requestDelay > Duration.zero) {
          await Future<void>.delayed(requestDelay);
        }
        try {
          final result = await _lookup.lookup(candidate.lemma);
          data = result == null
              ? {
                  'notFound': true,
                  'fetchedAt': DateTime.now().toUtc().toIso8601String(),
                }
              : {
                  'pronunciation': _clean(result.pronunciation),
                  'example': _clean(result.example),
                  'exampleTranslation': _clean(result.exampleTranslation),
                  'fetchedAt': DateTime.now().toUtc().toIso8601String(),
                };
          _cache[key] = data;
          if ((index + 1) % 10 == 0) await _saveCache();
          consecutiveNetworkErrors = 0;
        } on WordLookupNetworkException {
          failed++;
          consecutiveNetworkErrors++;
          if (consecutiveNetworkErrors >= maxConsecutiveNetworkErrors) {
            stopReason = '连续 $consecutiveNetworkErrors 个单词网络请求失败，已停止。';
            break;
          }
          continue;
        }
      }

      if (data?['notFound'] == true) {
        noData++;
      } else {
        final changed = await _applyResult(candidate, data!);
        if (changed) {
          updated++;
        } else {
          noData++;
        }
      }
      onProgress(
        VocabularyEnrichmentProgress(
          processed: index + 1,
          total: candidates.length,
          updated: updated,
          noData: noData,
          failed: failed,
        ),
      );
    }

    await _saveCache();
    return VocabularyEnrichmentSummary(
      total: candidates.length,
      updated: updated,
      noData: noData,
      failed: failed,
      cancelled: cancelled,
      stopReason: stopReason,
    );
  }

  Future<bool> _applyResult(
    EnrichmentCandidate candidate,
    Map<String, dynamic> data,
  ) async {
    var changed = false;
    final pronunciation = _clean(data['pronunciation'] as String?);
    if (candidate.missingPronunciation && pronunciation != null) {
      await (_db.update(_db.words)
            ..where((table) => table.id.equals(candidate.id)))
          .write(WordsCompanion(pronunciation: Value(pronunciation)));
      changed = true;
    }

    final example = _clean(data['example'] as String?);
    if (candidate.missingExample && example != null) {
      final senses =
          await (_db.select(_db.senses)
                ..where((table) => table.wordId.equals(candidate.id))
                ..orderBy([(table) => OrderingTerm.asc(table.senseRank)]))
              .get();
      for (final sense in senses) {
        final existing = sense.example?.trim();
        if (existing != null && existing.isNotEmpty) continue;
        final translation = _clean(data['exampleTranslation'] as String?);
        await (_db.update(
          _db.senses,
        )..where((table) => table.id.equals(sense.id))).write(
          SensesCompanion(
            example: Value(example),
            exampleTranslation: translation == null
                ? const Value.absent()
                : Value(translation),
          ),
        );
        changed = true;
        break;
      }
    }
    return changed;
  }

  bool _isCacheFresh(Map<String, dynamic>? data) {
    if (data == null) return false;
    final raw = data['fetchedAt'];
    final fetchedAt = raw is String ? DateTime.tryParse(raw) : null;
    if (fetchedAt == null) return false;
    final age = DateTime.now().toUtc().difference(fetchedAt);
    final ttl = data['notFound'] == true
        ? const Duration(days: 30)
        : const Duration(days: 7);
    return age < ttl;
  }

  Future<void> _ensureCacheLoaded() async {
    if (_loadedCache) return;
    _loadedCache = true;
    if (!await _cacheFile.exists()) return;
    try {
      final decoded = jsonDecode(await _cacheFile.readAsString(encoding: utf8));
      if (decoded is Map) {
        _cache = decoded.map(
          (key, value) => MapEntry(
            '$key',
            value is Map
                ? Map<String, dynamic>.from(value)
                : <String, dynamic>{},
          ),
        );
      }
    } catch (_) {
      _cache = {};
    }
  }

  Future<void> _saveCache() async {
    await _cacheFile.parent.create(recursive: true);
    await _cacheFile.writeAsString(
      jsonEncode(_cache),
      encoding: utf8,
      flush: true,
    );
  }

  String? _clean(String? value) {
    if (value == null) return null;
    final cleaned = normalizeImportedText(value);
    return cleaned.isEmpty ? null : cleaned;
  }

  void dispose() {
    if (_ownsLookup) _lookup.dispose();
  }
}
