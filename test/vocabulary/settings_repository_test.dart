import 'package:bilisub_studio/vocabulary/data/database.dart';
import 'package:bilisub_studio/vocabulary/data/repositories/settings_repository.dart';
import 'package:bilisub_studio/vocabulary/domain/models.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late VocabularyDatabase db;
  late SettingsRepository repo;

  setUp(() {
    db = VocabularyDatabase(NativeDatabase.memory());
    repo = SettingsRepository(db);
  });

  tearDown(() async {
    await db.close();
  });

  test('returns defaults when nothing has been saved', () async {
    final settings = await repo.load();
    expect(settings.dailyNewGoal, 10);
    expect(settings.desiredRetention, 0.90);
    expect(settings.autoMasterSuggestion, isTrue);
    expect(settings.reviewMeaningChoiceEnabled, isTrue);
    expect(settings.reviewSpellingEnabled, isTrue);
    expect(settings.dailyReviewLimit, 0);
    expect(settings.budgetLimitEnabled, isFalse);
    expect(settings.wordOrder, WordOrderMode.sequential);
    expect(settings.autoPlayPronunciation, isFalse);
  });

  test('keeps the review question toggles when they are turned off', () async {
    await repo.save(
      VocabularySettings.defaults().copyWith(
        reviewMeaningChoiceEnabled: false,
        reviewSpellingEnabled: false,
      ),
    );
    final settings = await repo.load();
    expect(settings.reviewMeaningChoiceEnabled, isFalse);
    expect(settings.reviewSpellingEnabled, isFalse);
  });

  test('saves and loads all vocabulary planning settings', () async {
    await repo.save(
      VocabularySettings.defaults().copyWith(
        dailyNewGoal: 15,
        reviewBatchSize: 40,
        desiredRetention: 0.85,
        learnSpellingEnabled: true,
        dailyReviewLimit: 50,
        budgetLimitEnabled: true,
        dailyMinuteBudget: 25,
        wordOrder: WordOrderMode.shuffled,
        autoPlayPronunciation: true,
      ),
    );
    final settings = await repo.load();
    expect(settings.dailyNewGoal, 15);
    expect(settings.reviewBatchSize, 40);
    expect(settings.desiredRetention, 0.85);
    expect(settings.learnSpellingEnabled, isTrue);
    expect(settings.dailyReviewLimit, 50);
    expect(settings.budgetLimitEnabled, isTrue);
    expect(settings.dailyMinuteBudget, 25);
    expect(settings.wordOrder, WordOrderMode.shuffled);
    expect(settings.autoPlayPronunciation, isTrue);
  });

  test('reads and writes arbitrary metadata', () async {
    expect(await repo.read('builtin_seed_version'), isNull);
    await repo.write('builtin_seed_version', '1');
    expect(await repo.read('builtin_seed_version'), '1');
  });
}
