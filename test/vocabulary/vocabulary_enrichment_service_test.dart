import 'dart:io';

import 'package:bilisub_studio/services/word_lookup_service.dart';
import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:bilisub_studio/vocabulary/data/vocabulary_enrichment_service.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

class _FakeLookupService extends WordLookupService {
  _FakeLookupService(this.responses) : super(disableNetwork: true);

  final Map<String, Object?> responses;
  int calls = 0;

  @override
  Future<WordLookupResult?> lookup(String rawWord) async {
    calls++;
    final value = responses[rawWord];
    if (value is Exception) throw value;
    return value as WordLookupResult?;
  }

  @override
  void dispose() {}
}

WordLookupResult _result(
  String word, {
  String? pronunciation,
  String? example,
  String? exampleTranslation,
}) {
  return WordLookupResult(
    query: word,
    lemma: word,
    definition: 'test',
    source: WordLookupSource.onlineYoudao,
    pronunciation: pronunciation,
    example: example,
    exampleTranslation: exampleTranslation,
  );
}

void main() {
  late Directory dir;
  late VocabularyDatabase db;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('vocabulary-enrichment-');
    db = VocabularyDatabase(NativeDatabase.memory());
    await db.batch((batch) {
      batch.insertAll(db.words, [
        WordsCompanion.insert(
          id: 'w:alpha',
          lemma: 'alpha',
          normalizedLemma: 'alpha',
          partOfSpeech: 'n.',
          sourceId: 'test',
          contentLicense: 'original',
          createdAt: '2026-12-03T00:00:00.000Z',
        ),
        WordsCompanion.insert(
          id: 'w:beta',
          lemma: 'beta',
          normalizedLemma: 'beta',
          pronunciation: const Value('/ˈbeɪtə/'),
          partOfSpeech: 'n.',
          sourceId: 'test',
          contentLicense: 'original',
          createdAt: '2026-12-03T00:00:01.000Z',
        ),
        WordsCompanion.insert(
          id: 'w:gamma',
          lemma: 'gamma',
          normalizedLemma: 'gamma',
          partOfSpeech: 'n.',
          sourceId: 'test',
          contentLicense: 'original',
          createdAt: '2026-12-03T00:00:02.000Z',
        ),
        WordsCompanion.insert(
          id: 'w:delta',
          lemma: 'delta',
          normalizedLemma: 'delta',
          pronunciation: const Value('/ˈdeltə/'),
          partOfSpeech: 'n.',
          sourceId: 'test',
          contentLicense: 'original',
          createdAt: '2026-12-03T00:00:03.000Z',
        ),
      ]);
      batch.insertAll(db.senses, [
        SensesCompanion.insert(
          id: 's:alpha',
          wordId: 'w:alpha',
          definition: '阿尔法',
          senseRank: const Value(1),
        ),
        SensesCompanion.insert(
          id: 's:beta',
          wordId: 'w:beta',
          definition: '贝塔',
          example: const Value('Existing beta example.'),
          senseRank: const Value(1),
        ),
        SensesCompanion.insert(
          id: 's:gamma',
          wordId: 'w:gamma',
          definition: '伽马',
          example: const Value('Existing gamma example.'),
          senseRank: const Value(1),
        ),
        SensesCompanion.insert(
          id: 's:delta',
          wordId: 'w:delta',
          definition: '德尔塔',
          senseRank: const Value(1),
        ),
      ]);
    });
  });

  tearDown(() async {
    await db.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  VocabularyEnrichmentService service(
    WordLookupService lookup, {
    int maxConsecutiveNetworkErrors = 5,
  }) {
    return VocabularyEnrichmentService(
      db,
      lookupService: lookup,
      cacheFile: File(p.join(dir.path, 'cache.json')),
      requestDelay: Duration.zero,
      maxConsecutiveNetworkErrors: maxConsecutiveNetworkErrors,
    );
  }

  test('only fills missing pronunciation and example fields', () async {
    final lookup = _FakeLookupService({
      'alpha': _result(
        'alpha',
        pronunciation: '/ˈælfə/',
        example: 'Alpha example.',
        exampleTranslation: '阿尔法例句。',
      ),
      'gamma': _result('gamma', pronunciation: '/ˈɡæmə/'),
      'delta': _result('delta', example: 'Delta example.'),
    });
    final enrichment = service(lookup);
    final summary = await enrichment.enrich(
      onProgress: (_) {},
      isCancelled: () => false,
    );

    expect(summary.total, 3);
    expect(summary.updated, 3);
    expect(summary.noData, 0);
    expect(summary.failed, 0);

    final words = await db.select(db.words).get();
    final senses = await db.select(db.senses).get();
    expect(words.firstWhere((w) => w.id == 'w:alpha').pronunciation, '/ˈælfə/');
    expect(words.firstWhere((w) => w.id == 'w:beta').pronunciation, '/ˈbeɪtə/');
    expect(words.firstWhere((w) => w.id == 'w:gamma').pronunciation, '/ˈɡæmə/');
    expect(
      words.firstWhere((w) => w.id == 'w:delta').pronunciation,
      '/ˈdeltə/',
    );
    expect(
      senses.firstWhere((s) => s.id == 's:alpha').example,
      'Alpha example.',
    );
    expect(
      senses.firstWhere((s) => s.id == 's:alpha').exampleTranslation,
      '阿尔法例句。',
    );
    expect(
      senses.firstWhere((s) => s.id == 's:beta').example,
      'Existing beta example.',
    );
    expect(
      senses.firstWhere((s) => s.id == 's:gamma').example,
      'Existing gamma example.',
    );
    expect(
      senses.firstWhere((s) => s.id == 's:delta').example,
      'Delta example.',
    );
  });

  test('persistent cache avoids querying the same word again', () async {
    final lookup = _FakeLookupService({
      'alpha': _result(
        'alpha',
        pronunciation: '/ˈælfə/',
        example: 'Alpha example.',
      ),
    });
    final first = service(lookup);
    await first.enrich(limit: 1, onProgress: (_) {}, isCancelled: () => false);
    expect(lookup.calls, 1);

    await (db.update(db.words)..where((t) => t.id.equals('w:alpha'))).write(
      const WordsCompanion(pronunciation: Value(null)),
    );
    await (db.update(db.senses)..where((t) => t.id.equals('s:alpha'))).write(
      const SensesCompanion(example: Value(null)),
    );

    final second = service(lookup);
    await second.enrich(limit: 1, onProgress: (_) {}, isCancelled: () => false);
    expect(lookup.calls, 1);
  });

  test('cancellation stops before processing the next word', () async {
    final lookup = _FakeLookupService({
      'alpha': _result('alpha', pronunciation: '/ˈælfə/'),
      'gamma': _result('gamma', pronunciation: '/ˈɡæmə/'),
      'delta': _result('delta', example: 'Delta example.'),
    });
    final enrichment = service(lookup);
    var processed = 0;
    final summary = await enrichment.enrich(
      onProgress: (progress) => processed = progress.processed,
      isCancelled: () => processed >= 1,
    );
    expect(summary.cancelled, isTrue);
    expect(summary.updated, 1);
    expect(lookup.calls, 1);
  });

  test('stops after consecutive network failures', () async {
    final lookup = _FakeLookupService({
      'alpha': const WordLookupNetworkException('offline'),
      'gamma': const WordLookupNetworkException('offline'),
      'delta': const WordLookupNetworkException('offline'),
    });
    final enrichment = service(lookup, maxConsecutiveNetworkErrors: 2);
    final summary = await enrichment.enrich(
      onProgress: (_) {},
      isCancelled: () => false,
    );
    expect(summary.failed, 2);
    expect(summary.stopReason, contains('连续 2 个单词'));
    expect(lookup.calls, 2);
  });
}
