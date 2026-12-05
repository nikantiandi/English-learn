import '../../domain/models.dart';
import '../database.dart';

class SettingsRepository {
  SettingsRepository(this._db);

  final VocabularyDatabase _db;

  Future<String?> read(String key) async {
    final row = await (_db.select(_db.settings)
          ..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  Future<void> write(String key, String value) async {
    await _db.into(_db.settings).insertOnConflictUpdate(
      SettingsCompanion.insert(
        key: key,
        value: value,
        updatedAt: DateTime.now().toUtc().toIso8601String(),
      ),
    );
  }

  Future<VocabularySettings> load() async {
    final rows = await _db.select(_db.settings).get();
    final values = {for (final row in rows) row.key: row.value};
    return VocabularySettings.defaults().copyWith(
      dailyNewGoal: _int(values['daily_new_goal'], 10),
      learnBatchSize: _int(values['learn_batch_size'], 10),
      reviewBatchSize: _int(values['review_batch_size'], 20),
      desiredRetention: _double(values['desired_retention'], 0.90),
      dailyMinuteBudget: _int(values['daily_minute_budget'], 15),
      learnSpellingEnabled: _bool(values['learn_spelling_enabled'], false),
      reviewSpellingEnabled: _bool(values['review_spelling_enabled'], true),
      reviewMeaningChoiceEnabled: _bool(
        values['review_meaning_choice_enabled'],
        true,
      ),
      autoMasterSuggestion: _bool(values['auto_master_suggestion'], true),
      dailyReviewLimit: _int(values['daily_review_limit'], 0),
      budgetLimitEnabled: _bool(values['budget_limit_enabled'], false),
      wordOrder: _wordOrder(values['word_order']),
      autoPlayPronunciation: _bool(values['auto_play_pronunciation'], false),
    );
  }

  Future<void> save(VocabularySettings settings) async {
    final values = <String, String>{
      'daily_new_goal': '${settings.dailyNewGoal}',
      'learn_batch_size': '${settings.learnBatchSize}',
      'review_batch_size': '${settings.reviewBatchSize}',
      'desired_retention': '${settings.desiredRetention}',
      'daily_minute_budget': '${settings.dailyMinuteBudget}',
      'learn_spelling_enabled': '${settings.learnSpellingEnabled}',
      'review_spelling_enabled': '${settings.reviewSpellingEnabled}',
      'review_meaning_choice_enabled':
          '${settings.reviewMeaningChoiceEnabled}',
      'auto_master_suggestion': '${settings.autoMasterSuggestion}',
      'daily_review_limit': '${settings.dailyReviewLimit}',
      'budget_limit_enabled': '${settings.budgetLimitEnabled}',
      'word_order': settings.wordOrder.name,
      'auto_play_pronunciation': '${settings.autoPlayPronunciation}',
    };
    final now = DateTime.now().toUtc().toIso8601String();
    await _db.transaction(() async {
      for (final entry in values.entries) {
        await _db.into(_db.settings).insertOnConflictUpdate(
          SettingsCompanion.insert(
            key: entry.key,
            value: entry.value,
            updatedAt: now,
          ),
        );
      }
    });
  }

  int _int(String? raw, int fallback) {
    final value = int.tryParse(raw ?? '');
    return value ?? fallback;
  }

  double _double(String? raw, double fallback) {
    final value = double.tryParse(raw ?? '');
    return value ?? fallback;
  }

  bool _bool(String? raw, bool fallback) {
    if (raw == 'true') return true;
    if (raw == 'false') return false;
    return fallback;
  }

  WordOrderMode _wordOrder(String? raw) {
    for (final mode in WordOrderMode.values) {
      if (mode.name == raw) return mode;
    }
    return WordOrderMode.sequential;
  }
}
