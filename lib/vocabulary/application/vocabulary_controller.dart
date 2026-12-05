// ignore_for_file: prefer_initializing_formals

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../data/database.dart';
import '../data/import/wordbook_draft.dart';
import '../data/import/wordbook_importer.dart';
import '../data/repositories/learning_repository.dart';
import '../data/repositories/settings_repository.dart';
import '../data/repositories/word_repository.dart';
import '../data/vocabulary_data_service.dart';
import '../data/vocabulary_enrichment_service.dart';
import '../domain/clock.dart';
import '../domain/curriculum.dart';
import '../domain/learning/daily_load.dart';
import '../domain/learning/learning_engine.dart';
import '../domain/learning/learning_models.dart';
import '../domain/learning/learning_planner.dart';
import '../domain/learning/learning_question_factory.dart';
import '../domain/learning/review_models.dart';
import '../domain/local_date.dart';
import '../domain/models.dart';
import '../domain/read_models.dart';
import '../domain/scheduler/review_scheduler.dart';
import '../services/pronunciation_service.dart';

class _ReviewUndoSnapshot {
  const _ReviewUndoSnapshot({
    required this.previousPlan,
    required this.previousProgress,
    required this.eventId,
    this.addedDueDate,
  });

  final ReviewSessionPlan previousPlan;
  final WordProgress previousProgress;
  final String eventId;
  final LocalDate? addedDueDate;
}

class VocabularyController extends ChangeNotifier {
  VocabularyController({
    required VocabularyDatabase db,
    required Clock clock,
    PronunciationService? pronunciation,
    Future<void> Function(DateTime localTime)? onStudyCompleted,
  }) : _db = db,
       _clock = clock,
       _pronunciation = pronunciation ?? SystemPronunciationService(),
       _onStudyCompleted = onStudyCompleted;

  VocabularyDatabase _db;
  final Clock _clock;
  final PronunciationService _pronunciation;
  final Future<void> Function(DateTime localTime)? _onStudyCompleted;

  bool loading = true;
  String? error;
  TodaySummary? today;
  List<DeckSummary> deckSummaries = const [];
  VocabularySettings settings = const VocabularySettings.defaults();
  String? selectedDeckId;

  /// 词书列表。界面按 id 取名字，统计走 [deckSummaries]。
  List<Deck> get decks =>
      deckSummaries.map((summary) => summary.deck).toList(growable: false);

  DeckSummary? get selectedDeck {
    final id = selectedDeckId;
    if (id == null) return null;
    for (final summary in deckSummaries) {
      if (summary.id == id) return summary;
    }
    return null;
  }

  bool get hasDecks => deckSummaries.isNotEmpty;

  // ---- 学习 ----
  LearningSessionPlan? learningSession;
  LearningFeedback? learningFeedback;
  LearningSummary? learningSummary;
  bool learningBusy = false;
  String? learningError;
  String? learningNotice;
  bool hasActiveLearningSession = false;
  int pendingLearningCount = 0;

  // ---- 复习 ----
  ReviewSessionPlan? reviewSession;
  ReviewFeedback? reviewFeedback;
  ReviewSummary? reviewSummary;
  bool reviewBusy = false;
  String? reviewError;
  String? reviewNotice;
  bool hasActiveReviewSession = false;
  int dueReviewCount = 0;

  /// 复习界面「看词想义 / 看义想词」在评分前主动点「查看答案」，
  /// 或撤回误操作后保持展开释义。
  bool reviewAnswerRevealed = false;

  bool _initialized = false;
  bool _disposed = false;
  bool importing = false;
  bool enriching = false;
  int vocabularyRevision = 0;
  DateTime? _questionShownAt;
  WordProgress? _reviewProgressCache;
  _ReviewUndoSnapshot? _pendingReviewUndo;
  Map<LocalDate, int> _upcomingLoadCache = const {};

  /// 会话期间缓存候选词，用于现场生成下一张卡（选项需要干扰项池）。
  Map<String, LearningCandidate> _candidateById = const {};
  List<LearningCandidate> _candidatePool = const [];

  Clock get clock => _clock;

  bool get canUndoLastReview => _pendingReviewUndo != null;

  bool get canStartExtraLearning {
    final summary = today;
    if (summary == null) return false;
    return summary.introducedToday >= settings.dailyNewGoal &&
        pendingLearningCount == 0 &&
        !hasActiveLearningSession &&
        summary.unseenCount > 0;
  }

  /// 当前连续学习流已无待入队词，但词书仍有未学新词时，允许原地无痛追加新词继续滑入窗口。
  bool get canAppendMoreLearning {
    final session = learningSession;
    if (session == null || session.pendingWordIds.isNotEmpty) return false;
    final inSession = session.words.map((w) => w.wordId).toSet();
    return _candidatePool.any(
      (candidate) =>
          !inSession.contains(candidate.word.id) &&
          (candidate.progress == null ||
              candidate.progress!.curriculumState == CurriculumState.unseen),
    );
  }

  bool get reviewLimitReached {
    final summary = today;
    if (summary == null || settings.dailyReviewLimit <= 0) return false;
    return summary.reviewedToday >= settings.dailyReviewLimit &&
        dueReviewCount > 0 &&
        !hasActiveReviewSession;
  }

  LearningQueueItem? get currentLearningItem {
    final session = learningSession;
    if (session == null || session.queue.isEmpty) return null;
    return session.queue.first;
  }

  LearningWordSnapshot? get currentLearningWord {
    final item = currentLearningItem;
    if (item == null) return null;
    return learningSession?.wordFor(item.wordId);
  }

  int get currentQuestionElapsedMs {
    final startedAt = _questionShownAt;
    if (startedAt == null) return 0;
    return _clock.nowUtc().difference(startedAt).inMilliseconds;
  }

  int get currentLearningWordNumber {
    final session = learningSession;
    final word = currentLearningWord;
    if (session == null || word == null) return 0;
    return session.words.indexWhere((entry) => entry.wordId == word.wordId) + 1;
  }

  ReviewQueueItem? get currentReviewItem {
    final session = reviewSession;
    if (session == null || session.queue.isEmpty) return null;
    return session.queue.first;
  }

  LearningWordSnapshot? get currentReviewWord {
    final item = currentReviewItem;
    if (item == null) return null;
    return reviewSession?.wordFor(item.wordId);
  }

  int get currentReviewWordNumber {
    final session = reviewSession;
    final word = currentReviewWord;
    if (session == null || word == null) return 0;
    return session.words.indexWhere((entry) => entry.wordId == word.wordId) + 1;
  }

  /// 当前复习词在「如果现在选某一档」下的下次 FSRS 间隔（含首答定排期语义）。
  int? previewInterval(Rating rating) {
    final progress = _reviewProgressCache;
    final item = currentReviewItem;
    final session = reviewSession;
    if (progress == null || item == null || session == null) return null;
    if (item.isFiller) return null;
    final effective = session.effectiveGradeFor(item.wordId, rating);
    return ReviewScheduler.previewForProgress(
      progress: progress,
      rating: effective,
      today: LocalDate.today(_clock),
      nowUtc: _clock.nowUtc(),
      desiredRetention: settings.desiredRetention,
    );
  }

  /// 计算单个词条在今天的 FSRS 提取概率（0.0–1.0）。
  double wordRetrievability(WordProgress progress) {
    return ReviewScheduler.retrievability(progress, LocalDate.today(_clock));
  }

  Future<void> speakWord(String text) => _pronunciation.speak(text);

  Future<void> stopPronunciation() => _pronunciation.stop();

  Future<List<WordListItem>> listWords(
    String deckId, {
    String query = '',
    CurriculumState? stateFilter,
    String? partOfSpeech,
    int limit = 200,
    int offset = 0,
  }) {
    return WordRepository(_db).listWords(
      deckId,
      query: query,
      stateFilter: stateFilter,
      partOfSpeech: partOfSpeech,
      limit: limit,
      offset: offset,
    );
  }

  Future<DeckCounts> deckCounts(String deckId) {
    return WordRepository(_db).deckCounts(deckId);
  }

  Future<WordDetail?> wordDetail(String wordId) {
    return WordRepository(_db).getWordDetail(wordId);
  }

  Future<Map<String, WordProgress>> loadProgressForWords(
    Iterable<String> wordIds,
  ) {
    return LearningRepository(_db).loadProgressFor(wordIds.toSet());
  }

  Future<WordDetail?> lookupWordByCandidates(
    List<String> normalizedCandidates,
  ) {
    return WordRepository(_db).lookupByNormalizedLemmas(normalizedCandidates);
  }

  Future<WordDetail> addWordToListeningWordbook({
    required String lemma,
    required String definition,
    String? pronunciation,
    String partOfSpeech = 'other',
    String? example,
    String? exampleTranslation,
  }) async {
    final detail = await WordRepository(_db).saveListeningWord(
      lemma: lemma,
      definition: definition,
      pronunciation: pronunciation,
      partOfSpeech: partOfSpeech,
      example: example,
      exampleTranslation: exampleTranslation,
    );
    await _reloadDecks(preferDeckId: selectedDeckId);
    await refreshToday();
    _notify();
    return detail;
  }

  Future<WordDetail> addWordToReadingWordbook({
    required String lemma,
    required String definition,
    String? pronunciation,
    String partOfSpeech = 'other',
    String? example,
    String? exampleTranslation,
  }) async {
    final detail = await WordRepository(_db).saveReadingWord(
      lemma: lemma,
      definition: definition,
      pronunciation: pronunciation,
      partOfSpeech: partOfSpeech,
      example: example,
      exampleTranslation: exampleTranslation,
    );
    await _reloadDecks(preferDeckId: selectedDeckId);
    await refreshToday();
    _notify();
    return detail;
  }

  /// 在词库详情中主动修改词条状态（标熟、暂停复习、恢复学习/重置）。
  Future<void> setWordStatus(String wordId, CurriculumState targetState) async {
    final repo = LearningRepository(_db);
    final now = _clock.nowUtc();
    final existing = (await repo.loadProgressFor({wordId}))[wordId];
    final base = existing ?? WordProgress(wordId: wordId, updatedAt: now);

    final WordProgress next;
    switch (targetState) {
      case CurriculumState.known:
        next = markWordKnown(base, nowUtc: now);
      case CurriculumState.suspended:
        next = suspendWord(base, nowUtc: now);
      case CurriculumState.unseen:
        next = resetWordProgress(
          wordId,
          nowUtc: now,
          desiredRetention: settings.desiredRetention,
        );
      case CurriculumState.learned:
        final today = LocalDate.today(_clock);
        next = base.copyWith(
          curriculumState: CurriculumState.learned,
          clearSuspendedAt: true,
          dueDate: base.dueDate ?? today,
          dueAt: base.dueAt ?? now,
          updatedAt: now,
        );
      default:
        next = base.copyWith(curriculumState: targetState, updatedAt: now);
    }

    await repo.upsertWordProgress(
      next,
      event: StudyEventRecord(
        id: 'status:$wordId:${now.microsecondsSinceEpoch}',
        wordId: wordId,
        eventType: 'status_change',
        createdAt: now,
        payloadJson: jsonEncode({'state': targetState.name}),
      ),
    );
    await _refreshSessionStatus(repository: repo);
    await refreshToday();
    _notify();
  }

  Future<void> init() async {
    loading = true;
    error = null;
    _notify();
    try {
      final settingsRepo = SettingsRepository(_db);
      settings = await settingsRepo.load();

      final wordRepo = WordRepository(_db);
      deckSummaries = await wordRepo.listDeckSummaries(LocalDate.today(_clock));
      final saved = await settingsRepo.read('selected_deck_id');
      selectedDeckId = deckSummaries.any((summary) => summary.id == saved)
          ? saved
          : (deckSummaries.isEmpty ? null : deckSummaries.first.id);
      _initialized = true;
      await refreshToday();
      await _refreshSessionStatus();
    } catch (err, stack) {
      error = '单词数据加载失败：$err';
      debugPrint('VocabularyController.init: $err\n$stack');
    } finally {
      loading = false;
      _notify();
    }
  }

  /// 切换当前词书。学习/复习进行中不允许切换。
  Future<void> selectDeck(String id) async {
    if (selectedDeckId == id) return;
    if (learningSession != null || reviewSession != null) return;
    if (!deckSummaries.any((summary) => summary.id == id)) return;
    selectedDeckId = id;
    learningNotice = null;
    reviewNotice = null;
    learningError = null;
    reviewError = null;
    _notify();
    try {
      await SettingsRepository(_db).write('selected_deck_id', id);
      await refreshToday();
      await _refreshSessionStatus();
    } catch (err, stack) {
      error = '切换词书失败：$err';
      debugPrint('selectDeck: $err\n$stack');
    }
    _notify();
  }

  Future<ImportOutcome> importWordbook({
    required String fileName,
    required String content,
    String? name,
  }) async {
    if (importing) {
      throw StateError('上一本词书还在导入中。');
    }
    importing = true;
    error = null;
    _notify();
    try {
      final draft = parseWordbook(
        content: content,
        fileName: fileName,
        nameOverride: name,
      );
      final outcome = await WordbookImporter(_db).importDraft(draft);
      await _reloadDecks(preferDeckId: outcome.deckId);
      vocabularyRevision++;
      await SettingsRepository(_db).write('selected_deck_id', outcome.deckId);
      _initialized = true;
      await refreshToday();
      await _refreshSessionStatus();
      return outcome;
    } finally {
      importing = false;
      _notify();
    }
  }

  String? get vocabularyDatabasePath => _db.filePath;

  Future<void> backupVocabulary(String destinationPath) {
    return VocabularyDataService(_db).backupTo(destinationPath);
  }

  Future<void> validateVocabularyBackup(String backupPath) {
    return VocabularyDataService(_db).validateDatabaseFile(backupPath);
  }

  Future<void> restoreVocabulary(String backupPath) async {
    if (learningSession != null || reviewSession != null) {
      throw StateError('请先退出当前学习或复习会话，再恢复词库。');
    }
    final currentPath = _db.filePath;
    if (currentPath == null) {
      throw StateError('当前词库不是文件数据库，无法恢复。');
    }
    if (File(backupPath).absolute.path == File(currentPath).absolute.path) {
      throw ArgumentError('备份文件不能是当前词库文件。');
    }
    await VocabularyDataService(_db).validateDatabaseFile(backupPath);

    final directory = File(currentPath).parent.path;
    await _db.close();
    try {
      await File(backupPath).copy(currentPath);
      _db = VocabularyDatabase.open(directory: directory);
      _initialized = false;
      learningSession = null;
      learningFeedback = null;
      learningSummary = null;
      reviewSession = null;
      reviewFeedback = null;
      reviewSummary = null;
      _pendingReviewUndo = null;
      _reviewProgressCache = null;
      _candidateById = const {};
      _candidatePool = const [];
      await init();
      vocabularyRevision++;
    } catch (_) {
      _db = VocabularyDatabase.open(directory: directory);
      rethrow;
    }
  }

  Future<String> exportDeckCsv(String deckId) {
    return VocabularyDataService(_db).exportDeckCsv(deckId);
  }

  Future<String> exportDeckJson(String deckId, String deckName) {
    return VocabularyDataService(_db).exportDeckJson(deckId, deckName);
  }

  Future<VocabularyEnrichmentSummary> enrichVocabulary({
    int? limit,
    required void Function(VocabularyEnrichmentProgress) onProgress,
    required bool Function() isCancelled,
  }) async {
    if (enriching) {
      throw StateError('上一批补全还在进行中。');
    }
    enriching = true;
    error = null;
    _notify();
    try {
      final service = VocabularyEnrichmentService(_db);
      try {
        final summary = await service.enrich(
          limit: limit,
          onProgress: onProgress,
          isCancelled: isCancelled,
        );
        if (summary.updated > 0) {
          vocabularyRevision++;
          await _reloadDecks(preferDeckId: selectedDeckId);
          await refreshToday();
        }
        return summary;
      } finally {
        service.dispose();
      }
    } finally {
      enriching = false;
      _notify();
    }
  }

  Future<void> deleteDeck(String deckId) async {
    if (learningSession?.deckId == deckId) {
      learningSession = null;
      learningFeedback = null;
      learningSummary = null;
    }
    if (reviewSession?.deckId == deckId) {
      reviewSession = null;
      reviewFeedback = null;
      reviewSummary = null;
      _pendingReviewUndo = null;
      reviewAnswerRevealed = false;
    }
    await WordRepository(_db).deleteDeck(deckId);
    if (selectedDeckId == deckId) selectedDeckId = null;
    await _reloadDecks();
    vocabularyRevision++;
    final next = selectedDeckId;
    if (next != null) {
      await SettingsRepository(_db).write('selected_deck_id', next);
    }
    await refreshToday();
    await _refreshSessionStatus();
    _notify();
  }

  Future<void> _reloadDecks({String? preferDeckId}) async {
    deckSummaries = await WordRepository(_db)
        .listDeckSummaries(LocalDate.today(_clock));
    final target = preferDeckId ?? selectedDeckId;
    if (target != null &&
        deckSummaries.any((summary) => summary.id == target)) {
      selectedDeckId = target;
    } else {
      selectedDeckId = deckSummaries.isEmpty ? null : deckSummaries.first.id;
    }
  }

  Future<void> updateSettings(VocabularySettings next) async {
    final previous = settings;
    settings = next;
    _notify();
    try {
      await SettingsRepository(_db).save(next);
      await refreshToday();
    } catch (err, stack) {
      settings = previous;
      error = '设置保存失败：$err';
      debugPrint('updateSettings: $err\n$stack');
      _notify();
    }
  }

  Future<void> refreshToday() async {
    if (!_initialized) return;
    try {
      final todayDate = LocalDate.today(_clock);
      final deckId = selectedDeckId;
      today = await WordRepository(_db).todaySummary(
        today: todayDate,
        dailyNewGoal: settings.dailyNewGoal,
        nowUtc: _clock.nowUtc(),
        deckId: deckId,
        dailyReviewLimit: settings.dailyReviewLimit,
      );
      dueReviewCount = await LearningRepository(_db)
          .countDue(todayDate, deckId: deckId);
      deckSummaries = await WordRepository(_db).listDeckSummaries(todayDate);
      _notify();
    } catch (err) {
      error = '今日进度刷新失败：$err';
      _notify();
    }
  }

  // =========================================================== 学习

  Future<void> startLearning({
    bool forceNew = false,
    bool extraBatch = false,
  }) async {
    if (!_initialized || learningBusy) return;
    final deckId = selectedDeckId;
    if (deckId == null) {
      learningNotice = '当前没有可用词书。';
      _notify();
      return;
    }
    if (learningSession != null && !forceNew) return;

    learningBusy = true;
    learningError = null;
    learningNotice = null;
    _notify();
    try {
      final repo = LearningRepository(_db);
      if (forceNew) {
        final active = await repo.findActiveLearningSession(deckId: deckId);
        final ids = <String>{
          if (learningSession != null) learningSession!.id,
          if (active != null) active.id,
        };
        for (final id in ids) {
          await repo.abandonLearningSession(id, _clock.nowUtc());
        }
        learningSession = null;
        learningFeedback = null;
        _questionShownAt = null;
      } else {
        final active = await repo.findActiveLearningSession(deckId: deckId);
        if (active != null && await _resumeStoredLearning(repo, active)) {
          return;
        }
      }

      final today = LocalDate.today(_clock);
      final candidates = await repo.loadCandidates(deckId);
      _candidatePool = candidates;
      _candidateById = {for (final c in candidates) c.word.id: c};
      _upcomingLoadCache = await repo.loadUpcomingDueLoad(
        today,
        deckId: deckId,
      );

      final introduced = await repo.countIntroducedOn(today, deckId: deckId);
      final history = await repo.loadLoadHistory(
        today: today,
        nowUtc: _clock.nowUtc(),
        deckId: deckId,
      );
      final continuationPool = candidates
          .where(_isContinuationCandidate)
          .toList(growable: false);
      final newWordPool = candidates
          .where(
            (candidate) =>
                candidate.progress == null ||
                candidate.progress!.curriculumState == CurriculumState.unseen,
          )
          .toList(growable: false);

      // 常规学习取消「10 词硬分组」：直接把所有待续词 + 今日剩余全部目标词纳入连续滑动流；
      // 今日目标完成后主动点「加学」时，再按 settings.learnBatchSize 追加一批新词。
      final remainingDailyGoal = math.max(
        0,
        settings.dailyNewGoal - introduced,
      );
      final streamBatchSize = extraBatch
          ? settings.learnBatchSize
          : math.max(1, continuationPool.length + remainingDailyGoal);
      var maxNewByBudget = extraBatch
          ? settings.learnBatchSize
          : remainingDailyGoal;
      if (settings.budgetLimitEnabled && !extraBatch) {
        final reviewSeconds = DailyLoadEstimator.medianSeconds(
          history.reviewResponseSeconds,
          fallback: DailyLoadEstimator.defaultReviewSeconds,
        );
        final newWordSeconds = DailyLoadEstimator.medianSeconds(
          history.newWordSessionSeconds,
          fallback: DailyLoadEstimator.defaultNewWordSeconds,
        );
        maxNewByBudget = DailyLoadEstimator.allowedNewWords(
          budgetMinutes: settings.dailyMinuteBudget,
          dueCount: history.dueCount,
          reviewSeconds: reviewSeconds,
          newWordSeconds: newWordSeconds,
          remainingGoal: remainingDailyGoal,
        );
      }

      final selection = LearningPlanner.select(
        continuationPool: continuationPool,
        newWordPool: newWordPool,
        introducedToday: introduced,
        dailyNewGoal: settings.dailyNewGoal,
        batchSize: streamBatchSize,
        maxNewByBudget: maxNewByBudget,
        wordOrder: settings.wordOrder,
        shuffleSeed: _clock.nowUtc().millisecondsSinceEpoch ^ introduced,
        ignoreDailyGoal: extraBatch,
      );
      if (selection.isEmpty) {
        learningNotice = _emptyLearningNotice(
          introduced: introduced,
          dueCount: history.dueCount,
          maxNewByBudget: maxNewByBudget,
          extraBatch: extraBatch,
          hasUnseen: candidates.any(
            (c) =>
                c.progress == null ||
                c.progress!.curriculumState == CurriculumState.unseen,
          ),
        );
        await _refreshSessionStatus(repository: repo);
        return;
      }

      final sessionId = const Uuid().v4();
      final plan = LearningEngine.buildPlan(
        sessionId: sessionId,
        deckId: deckId,
        startedAt: _clock.nowUtc(),
        batchSize: settings.learnBatchSize,
        selection: selection,
        questionBuilder: (candidate) {
          final progress = candidate.progress;
          // 续学词保留已有连对层级，不重置回第 1 关。
          final level =
              (progress != null &&
                  progress.curriculumState == CurriculumState.learning)
              ? progress.consecutiveCorrect.clamp(
                  0,
                  kRequiredConsecutiveCorrect - 1,
                )
              : 0;
          final answers = progress?.consecutiveCorrect ?? 0;
          return [_learningItem(candidate.word.id, level, answers, sessionId)];
        },
      );
      await repo.insertLearningSession(
        StudySessionRecord(
          id: sessionId,
          kind: SessionKind.learn,
          status: SessionStatus.active,
          startedAt: _clock.nowUtc(),
          queueJson: plan.toJson(),
          cursor: 0,
          deckId: deckId,
          targetCount: plan.targetCount,
          batchSize: plan.batchSize,
        ),
      );
      learningSession = plan;
      learningFeedback = null;
      learningSummary = null;
      _questionShownAt = _clock.nowUtc();
      await _ensureLearningWordIntroduced(repo);
      await _refreshSessionStatus(repository: repo);
      await refreshToday();
      _maybeAutoSpeakLearning();
    } catch (err, stack) {
      learningError = '学习会话启动失败：$err';
      debugPrint('startLearning: $err\n$stack');
    } finally {
      learningBusy = false;
      _notify();
    }
  }

  Future<void> closeLearning() async {
    if (learningBusy) return;
    await _pronunciation.stop();
    learningSession = null;
    learningFeedback = null;
    _questionShownAt = null;
    await _refreshSessionStatus();
    await refreshToday();
    _notify();
  }

  /// 在连续学习流中随时提前结算并查看小结（已学完词保留 FSRS 排期，未触碰的待入队词保持未学）。
  Future<void> finishLearningEarly() async {
    if (learningBusy) return;
    final plan = learningSession;
    if (plan == null || plan.finishedCount == 0) return;

    await _pronunciation.stop();
    learningBusy = true;
    learningError = null;
    _notify();
    try {
      final repo = LearningRepository(_db);
      await _finishLearningSession(repo, plan, onlyTouched: true);
    } catch (err, stack) {
      learningError = '结算学习小结失败：$err';
      debugPrint('finishLearningEarly: $err\n$stack');
    } finally {
      learningBusy = false;
      _notify();
    }
  }

  /// 在学习流尾声直接追加一批新词进入待入队池，无需先强迫清空当前组再重开。
  Future<void> appendMoreLearningWords() async {
    if (learningBusy) return;
    final plan = learningSession;
    final deckId = plan?.deckId ?? selectedDeckId;
    if (plan == null || deckId == null) return;

    learningBusy = true;
    learningError = null;
    _notify();
    try {
      final repo = LearningRepository(_db);
      final candidates = await repo.loadCandidates(deckId);
      _candidatePool = candidates;
      _candidateById = {for (final c in candidates) c.word.id: c};

      final existingIds = plan.words.map((w) => w.wordId).toSet();
      final unseen = candidates
          .where(
            (candidate) =>
                !existingIds.contains(candidate.word.id) &&
                (candidate.progress == null ||
                    candidate.progress!.curriculumState ==
                        CurriculumState.unseen),
          )
          .toList(growable: false);
      if (unseen.isEmpty) return;

      final extraCount = math.max(1, settings.learnBatchSize);
      final selection = LearningPlanner.select(
        continuationPool: const [],
        newWordPool: unseen,
        introducedToday: 0,
        dailyNewGoal: extraCount,
        batchSize: extraCount,
        maxNewByBudget: extraCount,
        wordOrder: settings.wordOrder,
        shuffleSeed: _clock.nowUtc().millisecondsSinceEpoch ^ plan.targetCount,
        ignoreDailyGoal: true,
      );
      if (selection.newWords.isEmpty) return;

      final additions = [
        for (final candidate in selection.newWords)
          LearningWordSnapshot(
            wordId: candidate.word.id,
            lemma: candidate.word.lemma,
            pronunciation: candidate.word.pronunciation,
            partOfSpeech: candidate.word.partOfSpeech,
            definition: candidate.sense.definition,
            example: candidate.sense.example,
            exampleTranslation: candidate.sense.exampleTranslation,
            isNew: true,
          ),
      ];
      final updated = LearningEngine.appendWords(
        plan,
        additions: additions,
        itemBuilder: (wordId, level, answers) =>
            _learningItem(wordId, level, answers, plan.id),
      );
      await repo.saveLearningSession(
        id: plan.id,
        queueJson: updated.toJson(),
        cursor: 0,
        updatedAt: _clock.nowUtc(),
      );
      learningSession = updated;
    } catch (err, stack) {
      learningError = '追加新词失败：$err';
      debugPrint('appendMoreLearningWords: $err\n$stack');
    } finally {
      learningBusy = false;
      _notify();
    }
  }

  Future<void> abandonLearning() async {
    if (learningBusy) return;
    await _pronunciation.stop();
    learningBusy = true;
    learningError = null;
    _notify();
    try {
      final repo = LearningRepository(_db);
      final active = await repo.findActiveLearningSession(
        deckId: selectedDeckId,
      );
      final ids = <String>{
        if (learningSession != null) learningSession!.id,
        if (active != null) active.id,
      };
      for (final id in ids) {
        await repo.abandonLearningSession(id, _clock.nowUtc());
      }
      learningSession = null;
      learningFeedback = null;
      learningSummary = null;
      _questionShownAt = null;
      await _refreshSessionStatus(repository: repo);
      await refreshToday();
    } catch (err, stack) {
      learningError = '放弃学习会话失败：$err';
      debugPrint('abandonLearning: $err\n$stack');
    } finally {
      learningBusy = false;
      _notify();
    }
  }

  Future<void> revealLearningHint() async {
    if (learningBusy || learningSession == null) return;
    final item = currentLearningItem;
    if (item == null || item.submitted) return;

    learningBusy = true;
    learningError = null;
    _notify();
    try {
      final plan = learningSession!;
      final updatedItems = plan.queue
          .map((entry) {
            if (entry.id == item.id) {
              return entry.copyWith(hintUsed: true);
            }
            return entry;
          })
          .toList(growable: false);
      final updatedPlan = plan.copyWith(queue: updatedItems);
      await LearningRepository(_db).saveLearningSession(
        id: plan.id,
        queueJson: updatedPlan.toJson(),
        cursor: 0,
        updatedAt: _clock.nowUtc(),
      );
      learningSession = updatedPlan;
      if (settings.autoPlayPronunciation &&
          (item.kind == LearningStepKind.lemmaRecall ||
              item.kind == LearningStepKind.spelling)) {
        final word = currentLearningWord;
        if (word != null) {
          _pronunciation.speak(word.lemma).ignore();
        }
      }
    } catch (err, stack) {
      learningError = '保存学习提示失败：$err';
      debugPrint('revealLearningHint: $err\n$stack');
    } finally {
      learningBusy = false;
      _notify();
    }
  }

  Future<void> advanceLearning() async {
    if (learningBusy) return;
    final plan = learningSession;
    final item = currentLearningItem;
    if (plan == null || item == null) return;
    if (!item.submitted) return;

    learningBusy = true;
    learningError = null;
    _notify();
    try {
      final repo = LearningRepository(_db);
      var next = LearningEngine.advance(plan);
      if (next.queue.isEmpty && next.pendingWordIds.isNotEmpty) {
        next = LearningEngine.refillPending(
          next,
          itemBuilder: (wordId, level, answers) =>
              _learningItem(wordId, level, answers, plan.id),
        );
      }
      if (next.isFinished) {
        await _finishLearningSession(repo, next);
        return;
      }
      await repo.saveLearningSession(
        id: plan.id,
        queueJson: next.toJson(),
        cursor: 0,
        updatedAt: _clock.nowUtc(),
      );
      learningSession = next;
      learningFeedback = null;
      _questionShownAt = _clock.nowUtc();
      await _ensureLearningWordIntroduced(repo);
      _maybeAutoSpeakLearning();
    } catch (err, stack) {
      learningError = '保存学习进度失败：$err';
      debugPrint('advanceLearning: $err\n$stack');
    } finally {
      learningBusy = false;
      _notify();
    }
  }

  /// 将当前学习中的词标熟（斩词），立即退出本组队列与后续复习。
  Future<void> markCurrentLearningWordKnown() async {
    if (learningBusy) return;
    final plan = learningSession;
    final item = currentLearningItem;
    if (plan == null || item == null || item.submitted || item.isFiller) return;

    learningBusy = true;
    learningError = null;
    _notify();
    try {
      final repo = LearningRepository(_db);
      final now = _clock.nowUtc();
      final existing = (await repo.loadProgressFor({item.wordId}))[item.wordId];
      final base =
          existing ??
          WordProgress(
            wordId: item.wordId,
            firstIntroducedAt: now,
            updatedAt: now,
          );
      final nextProgress = markWordKnown(base, nowUtc: now);
      final nextPlan = LearningEngine.markKnown(
        plan,
        item.wordId,
        itemBuilder: (wordId, level, answers) =>
            _learningItem(wordId, level, answers, plan.id),
      );

      await repo.upsertWordProgress(
        nextProgress,
        sessionId: plan.id,
        queueJson: nextPlan.toJson(),
        event: StudyEventRecord(
          id: 'learn:${plan.id}:known:${item.wordId}:${now.microsecondsSinceEpoch}',
          wordId: item.wordId,
          eventType: 'mark_known',
          createdAt: now,
          sessionId: plan.id,
        ),
      );
      learningFeedback = null;
      if (nextPlan.isFinished) {
        await _finishLearningSession(repo, nextPlan);
        return;
      }
      learningSession = nextPlan;
      _questionShownAt = now;
      await _ensureLearningWordIntroduced(repo);
      await _refreshSessionStatus(repository: repo);
      await refreshToday();
      _maybeAutoSpeakLearning();
    } catch (err, stack) {
      learningError = '标熟失败：$err';
      debugPrint('markCurrentLearningWordKnown: $err\n$stack');
    } finally {
      learningBusy = false;
      _notify();
    }
  }

  Future<void> answerMeaningChoice(int optionIndex) async {
    final item = currentLearningItem;
    if (item == null || item.kind != LearningStepKind.meaningChoice) return;
    if (optionIndex < 0 || optionIndex >= item.options.length) return;
    await _answerLearning(
      correct: optionIndex == item.correctOptionIndex,
      selectedOptionIndex: optionIndex,
    );
  }

  Future<void> answerMeaningUnknown() async {
    final item = currentLearningItem;
    if (item == null || item.kind != LearningStepKind.meaningChoice) return;
    await _answerLearning(correct: false);
  }

  Future<void> answerLearningCard(bool known) =>
      _answerLearning(correct: known);

  Future<void> answerLemmaRecall(bool remembered) async {
    final item = currentLearningItem;
    if (item == null || item.kind != LearningStepKind.lemmaRecall) return;
    await _answerLearning(correct: remembered);
  }

  Future<void> answerDelayedRecall(bool remembered) async {
    final item = currentLearningItem;
    if (item == null || item.kind != LearningStepKind.delayedRecall) return;
    await _answerLearning(correct: remembered);
  }

  Future<void> answerSpelling(String input) async {
    final item = currentLearningItem;
    final word = currentLearningWord;
    if (item == null ||
        word == null ||
        item.kind != LearningStepKind.spelling) {
      return;
    }
    final answer = input.trim();
    if (answer.isEmpty) return;
    await _answerLearning(
      correct: _normalizeAnswer(answer) == _normalizeAnswer(word.lemma),
      typedAnswer: answer,
    );
  }

  Future<void> answerFinalTest(bool known) async {
    final item = currentLearningItem;
    if (item == null || item.kind != LearningStepKind.finalTest) return;
    await _answerLearning(correct: known);
  }

  void closeLearningSummary() {
    if (learningSummary == null) return;
    learningSummary = null;
    _notify();
  }

  Future<void> _answerLearning({
    required bool correct,
    int? selectedOptionIndex,
    String? typedAnswer,
  }) async {
    if (learningBusy) return;
    final plan = learningSession;
    final item = currentLearningItem;
    if (plan == null || item == null || item.submitted) return;

    learningBusy = true;
    learningError = null;
    _notify();
    try {
      final repo = LearningRepository(_db);
      final now = _clock.nowUtc();
      final today = LocalDate.today(_clock);
      final progress = (await repo.loadProgressFor({item.wordId}))[item.wordId];
      if (progress == null) {
        throw StateError('找不到单词进度：${item.wordId}');
      }
      final elapsedMs = currentQuestionElapsedMs.clamp(0, 600000).toInt();
      final result = LearningEngine.apply(
        plan: plan,
        progress: progress,
        wasCorrect: correct,
        hintUsed: item.hintUsed,
        elapsedMs: elapsedMs,
        nowUtc: now,
        today: today,
        spelling: settings.learnSpellingEnabled,
        desiredRetention: settings.desiredRetention,
        dailyLoadCounts: _upcomingLoadCache,
        itemBuilder: (wordId, level, answers) =>
            _learningItem(wordId, level, answers, plan.id),
        selectedOptionIndex: selectedOptionIndex,
        typedAnswer: typedAnswer,
      );

      final event = StudyEventRecord(
        id: 'learn:${plan.id}:${item.id}',
        wordId: item.wordId,
        eventType: result.isFiller ? 'learn_filler' : 'learn_answer',
        createdAt: now,
        sessionId: plan.id,
        questionType: item.kind.questionType,
        wasCorrect: result.isFiller ? null : correct,
        hintUsed: item.hintUsed,
        responseMs: elapsedMs,
        payloadJson: jsonEncode({
          'itemId': item.id,
          'level': item.round,
          'selectedOptionIndex': selectedOptionIndex,
          'typedAnswer': typedAnswer,
          'optionCount': item.options.length,
          'hintUsed': item.hintUsed,
          'wasCorrect': correct,
          'completed': result.completed,
          'isFiller': result.isFiller,
        }),
      );
      final inserted = await repo.submitAnswer(
        sessionId: plan.id,
        queueJson: result.plan.toJson(),
        event: event,
        progress: result.progress,
        updatedAt: now,
      );
      if (!inserted) {
        final active = await repo.findActiveLearningSession(
          deckId: plan.deckId,
        );
        if (active != null) {
          await _resumeStoredLearning(repo, active);
        }
        return;
      }

      if (result.completed && result.progress.dueDate != null) {
        final d = result.progress.dueDate!;
        _upcomingLoadCache = {
          ..._upcomingLoadCache,
          d: (_upcomingLoadCache[d] ?? 0) + 1,
        };
      }

      learningSession = result.plan;
      learningFeedback = LearningFeedback(
        itemId: item.id,
        wordId: item.wordId,
        wasCorrect: correct,
        hintUsed: item.hintUsed,
        counted: !result.isFiller && correct && !item.hintUsed,
        consecutiveCorrect: result.consecutiveCorrect,
        baseLearningComplete: result.completed,
        nextDueLabel: result.nextDueLabel,
        nextGapCards: result.nextGapCards,
        isFiller: result.isFiller,
      );
      _questionShownAt = null;
      await _refreshSessionStatus(repository: repo);
      await refreshToday();
      if (settings.autoPlayPronunciation &&
          !result.isFiller &&
          (item.kind == LearningStepKind.lemmaRecall ||
              item.kind == LearningStepKind.spelling) &&
          !item.hintUsed) {
        final word = plan.wordFor(item.wordId);
        if (word != null) _pronunciation.speak(word.lemma).ignore();
      }
    } catch (err, stack) {
      learningError = '保存学习答案失败：$err';
      debugPrint('answerLearning: $err\n$stack');
    } finally {
      learningBusy = false;
      _notify();
    }
  }

  Future<void> _finishLearningSession(
    LearningRepository repo,
    LearningSessionPlan plan, {
    bool onlyTouched = false,
  }) async {
    final wordIds = plan.words.map((word) => word.wordId).toSet();
    final progress = await repo.loadProgressFor(wordIds);
    final now = _clock.nowUtc();
    final summary = buildLearningSummary(
      plan: plan,
      progressByWordId: progress,
      finishedAt: now,
      onlyTouched: onlyTouched,
    );
    await repo.finishLearningSession(
      id: plan.id,
      queueJson: plan.toJson(),
      cursor: 0,
      summaryJson: summary.toJson(),
      finishedAt: now,
    );
    learningSummary = summary;
    learningSession = null;
    learningFeedback = null;
    _questionShownAt = null;
    await _refreshSessionStatus(repository: repo);
    await refreshToday();
    if (summary.entries.isNotEmpty) {
      await _notifyStudyCompleted();
    }
  }

  Future<void> _notifyStudyCompleted() async {
    final callback = _onStudyCompleted;
    if (callback == null) return;
    try {
      await callback(_clock.nowLocal());
    } catch (err, stack) {
      debugPrint('onStudyCompleted: $err\n$stack');
    }
  }

  LearningQueueItem _learningItem(
    String wordId,
    int level,
    int answers,
    String sessionId,
  ) {
    final candidate = _candidateById[wordId];
    final hasExample =
        candidate != null &&
        candidate.sense.example != null &&
        candidate.sense.example!.trim().isNotEmpty;
    final kind = LearningStepKindX.forLevel(
      level,
      spelling: settings.learnSpellingEnabled,
      hasExample: hasExample,
    );
    final id = LearningEngine.itemId(wordId, level, answers);
    if (kind == LearningStepKind.meaningChoice) {
      if (candidate != null) {
        final choice = LearningQuestionFactory.meaningChoice(
          sessionId: sessionId,
          itemId: id,
          word: candidate,
          distractorPool: _candidatePool,
          round: level + 1,
        );
        if (choice != null) return choice;
      }
      // 干扰项不足时退化成词卡，避免出现只有两个选项的怪题。
      return LearningQueueItem(
        id: id,
        wordId: wordId,
        kind: LearningStepKind.wordCard,
        round: level + 1,
      );
    }
    return LearningQueueItem(
      id: id,
      wordId: wordId,
      kind: kind,
      round: level + 1,
    );
  }

  Future<bool> _resumeStoredLearning(
    LearningRepository repo,
    StudySessionRecord record,
  ) async {
    final migratedFromV2 = LearningSessionPlan.isLegacyVersion2Json(
      record.queueJson,
    );
    final parsed = LearningSessionPlan.tryParse(record.queueJson);
    if (parsed == null || parsed.isFinished) {
      await repo.abandonLearningSession(record.id, _clock.nowUtc());
      return false;
    }
    final deckId = record.deckId ?? selectedDeckId;
    if (deckId != null) {
      final candidates = await repo.loadCandidates(deckId);
      _candidatePool = candidates;
      _candidateById = {for (final c in candidates) c.word.id: c};
      _upcomingLoadCache = await repo.loadUpcomingDueLoad(
        LocalDate.today(_clock),
        deckId: deckId,
      );
    }
    var plan = _withBackfilledLemmas(parsed);
    var planChanged = migratedFromV2 || !identical(plan, parsed);
    // 过滤掉在词库里已被标熟/暂停/学完的词（含待入队池），避免恢复旧会话时重新弹出。
    if (_candidateById.isNotEmpty) {
      final validQueue = plan.queue
          .where((item) {
            if (item.isFiller) return _candidateById.containsKey(item.wordId);
            final state =
                _candidateById[item.wordId]?.progress?.curriculumState;
            return state == null ||
                state == CurriculumState.unseen ||
                state == CurriculumState.learning;
          })
          .toList(growable: false);
      final validPending = plan.pendingWordIds
          .where((wordId) {
            final state = _candidateById[wordId]?.progress?.curriculumState;
            return state == null ||
                state == CurriculumState.unseen ||
                state == CurriculumState.learning;
          })
          .toList(growable: false);
      if (validQueue.length != plan.queue.length ||
          validPending.length != plan.pendingWordIds.length) {
        plan = plan.copyWith(queue: validQueue, pendingWordIds: validPending);
        planChanged = true;
      }
      if (plan.pendingWordIds.isNotEmpty) {
        final refilled = LearningEngine.refillPending(
          plan,
          itemBuilder: (wordId, level, answers) =>
              _learningItem(wordId, level, answers, plan.id),
        );
        if (!identical(refilled, plan)) {
          plan = refilled;
          planChanged = true;
        }
      }
      if (plan.queue.isEmpty) {
        await repo.abandonLearningSession(record.id, _clock.nowUtc());
        return false;
      }
    }
    if (planChanged) {
      await repo.saveLearningSession(
        id: plan.id,
        queueJson: plan.toJson(),
        cursor: 0,
        updatedAt: _clock.nowUtc(),
      );
    }
    learningSession = plan;
    learningFeedback = null;
    learningSummary = null;
    learningNotice = null;
    _questionShownAt = _clock.nowUtc();
    await _ensureLearningWordIntroduced(repo);
    final head = plan.queue.first;
    if (head.submitted) {
      learningFeedback = await _recoverLearningFeedback(repo, plan, head);
    }
    await _refreshSessionStatus(repository: repo);
    await refreshToday();
    _maybeAutoSpeakLearning();
    return true;
  }

  Future<LearningFeedback?> _recoverLearningFeedback(
    LearningRepository repo,
    LearningSessionPlan plan,
    LearningQueueItem item,
  ) async {
    final progress = (await repo.loadProgressFor({item.wordId}))[item.wordId];
    if (progress == null) return null;
    if (item.isFiller) {
      return LearningFeedback(
        itemId: item.id,
        wordId: item.wordId,
        wasCorrect: item.wasCorrect ?? true,
        hintUsed: item.hintUsed,
        counted: false,
        consecutiveCorrect: progress.consecutiveCorrect,
        baseLearningComplete: false,
        isFiller: true,
      );
    }
    final complete = isBaseLearningComplete(progress);
    int? nextGapCards;
    if (!complete) {
      final upcoming = plan.queue.skip(1).toList(growable: false);
      final pos = upcoming.indexWhere(
        (entry) => !entry.isFiller && entry.wordId == item.wordId,
      );
      if (pos > 0) {
        final nextEntry = upcoming[pos];
        nextGapCards = plan.pendingWordIds.isEmpty
            ? pos
            : math.max(pos, nextEntry.dueTurn - plan.turn);
      }
    }
    return LearningFeedback(
      itemId: item.id,
      wordId: item.wordId,
      wasCorrect: item.wasCorrect ?? true,
      hintUsed: item.hintUsed,
      counted: (item.wasCorrect ?? false) && !item.hintUsed,
      consecutiveCorrect: progress.consecutiveCorrect,
      baseLearningComplete: complete,
      nextDueLabel: complete
          ? dueLabel(progress.dueAt, LocalDate.today(_clock))
          : null,
      nextGapCards: nextGapCards,
    );
  }

  Future<void> _ensureLearningWordIntroduced(LearningRepository repo) async {
    final plan = learningSession;
    final word = currentLearningWord;
    if (plan == null || word == null || !word.isNew) return;
    await repo.introduceWord(
      sessionId: plan.id,
      word: word,
      eventId: 'learn:${plan.id}:introduced:${word.wordId}',
      nowUtc: _clock.nowUtc(),
    );
  }

  void _maybeAutoSpeakLearning() {
    if (!settings.autoPlayPronunciation) return;
    final item = currentLearningItem;
    final word = currentLearningWord;
    if (item == null || word == null || item.submitted) return;
    if (item.kind == LearningStepKind.spelling ||
        item.kind == LearningStepKind.lemmaRecall) {
      return;
    }
    _pronunciation.speak(word.lemma).ignore();
  }

  bool _isContinuationCandidate(LearningCandidate candidate) {
    final progress = candidate.progress;
    if (progress == null) return false;
    return progress.curriculumState == CurriculumState.learning;
  }

  String _emptyLearningNotice({
    required int introduced,
    required int dueCount,
    required int maxNewByBudget,
    required bool extraBatch,
    required bool hasUnseen,
  }) {
    if (!hasUnseen) {
      return '当前词书没有可学习的新词。';
    }
    if (!extraBatch && introduced >= settings.dailyNewGoal) {
      return '今日新词目标已完成，可点击「加学一组」继续学习。';
    }
    if (settings.budgetLimitEnabled && maxNewByBudget <= 0 && dueCount > 0) {
      return '今日时间预算已分配给到期复习，可先完成复习或调整预算。';
    }
    return '当前没有可开始的新词。';
  }

  // =========================================================== 复习

  Future<void> startReview({
    bool forceNew = false,
    bool extraBatch = false,
  }) async {
    if (!_initialized || reviewBusy) return;
    final deckId = selectedDeckId;
    if (deckId == null) {
      reviewNotice = '当前没有可用词书。';
      _notify();
      return;
    }
    if (reviewSession != null && !forceNew) return;

    reviewBusy = true;
    reviewError = null;
    reviewNotice = null;
    _notify();
    try {
      final repo = LearningRepository(_db);
      if (forceNew) {
        final active = await repo.findActiveReviewSession(deckId: deckId);
        final ids = <String>{
          if (reviewSession != null) reviewSession!.id,
          if (active != null) active.id,
        };
        for (final id in ids) {
          await repo.abandonLearningSession(id, _clock.nowUtc());
        }
        reviewSession = null;
        reviewFeedback = null;
        _pendingReviewUndo = null;
        reviewAnswerRevealed = false;
        _questionShownAt = null;
      } else {
        final active = await repo.findActiveReviewSession(deckId: deckId);
        if (active != null && await _resumeStoredReview(repo, active)) {
          return;
        }
      }

      final today = LocalDate.today(_clock);
      final candidates = await repo.loadCandidates(deckId);
      _candidatePool = candidates;
      _candidateById = {for (final c in candidates) c.word.id: c};
      _upcomingLoadCache = await repo.loadUpcomingDueLoad(
        today,
        deckId: deckId,
      );

      final due =
          candidates
              .where((candidate) {
                final progress = candidate.progress;
                if (progress == null) return false;
                if (!isReviewable(progress)) return false;
                return isDue(progress, today);
              })
              .toList(growable: false)
            ..sort((a, b) {
              // 优先照顾重学中词，再按 FSRS 提取概率从低到高排，最容易遗忘的先复习。
              final aRelearn =
                  a.progress!.curriculumState == CurriculumState.relearning
                  ? 0
                  : 1;
              final bRelearn =
                  b.progress!.curriculumState == CurriculumState.relearning
                  ? 0
                  : 1;
              if (aRelearn != bRelearn) return aRelearn.compareTo(bRelearn);
              final aRetr = ReviewScheduler.retrievability(a.progress!, today);
              final bRetr = ReviewScheduler.retrievability(b.progress!, today);
              final byRetr = aRetr.compareTo(bRetr);
              if (byRetr != 0) return byRetr;
              final aDue = a.progress!.dueDate;
              final bDue = b.progress!.dueDate;
              if (aDue != null && bDue != null) {
                final byDue = aDue.compareTo(bDue);
                if (byDue != 0) return byDue;
              }
              return a.deckPosition.compareTo(b.deckPosition);
            });

      if (due.isEmpty) {
        reviewNotice = '今天没有到期的复习。';
        await _refreshSessionStatus(repository: repo);
        return;
      }

      var batchLimit = settings.reviewBatchSize;
      if (settings.dailyReviewLimit > 0 && !extraBatch) {
        final reviewedToday = await repo.countReviewedOn(today, deckId: deckId);
        final remaining = math.max(
          0,
          settings.dailyReviewLimit - reviewedToday,
        );
        if (remaining <= 0) {
          reviewNotice =
              '今日复习上限已达（$reviewedToday / ${settings.dailyReviewLimit}），'
              '可点击「加练一组」继续或调整每日复习上限。';
          await _refreshSessionStatus(repository: repo);
          return;
        }
        batchLimit = math.min(batchLimit, remaining);
      }

      final batch = due.take(batchLimit).toList(growable: false);
      final sessionId = const Uuid().v4();
      final plan = ReviewEngine.buildPlan(
        id: sessionId,
        deckId: deckId,
        startedAt: _clock.nowUtc(),
        candidates: batch,
        meaningChoiceEnabled: settings.reviewMeaningChoiceEnabled,
        spellingEnabled: settings.reviewSpellingEnabled,
        itemBuilder: (candidate, itemId, kind) =>
            _reviewItem(candidate.word.id, kind, itemId, 0, sessionId),
      );
      await repo.insertLearningSession(
        StudySessionRecord(
          id: sessionId,
          kind: SessionKind.review,
          status: SessionStatus.active,
          startedAt: _clock.nowUtc(),
          queueJson: plan.toJson(),
          cursor: 0,
          deckId: deckId,
          targetCount: plan.targetCount,
          batchSize: settings.reviewBatchSize,
        ),
      );
      reviewSession = plan;
      reviewFeedback = null;
      reviewSummary = null;
      _pendingReviewUndo = null;
      reviewAnswerRevealed = false;
      _questionShownAt = _clock.nowUtc();
      await _loadReviewProgressCache(repo);
      await _refreshSessionStatus(repository: repo);
      await refreshToday();
      _maybeAutoSpeakReview();
    } catch (err, stack) {
      reviewError = '复习会话启动失败：$err';
      debugPrint('startReview: $err\n$stack');
    } finally {
      reviewBusy = false;
      _notify();
    }
  }

  Future<void> closeReview() async {
    if (reviewBusy) return;
    await _pronunciation.stop();
    reviewSession = null;
    reviewFeedback = null;
    _pendingReviewUndo = null;
    reviewAnswerRevealed = false;
    _questionShownAt = null;
    await _refreshSessionStatus();
    await refreshToday();
    _notify();
  }

  Future<void> abandonReview() async {
    if (reviewBusy) return;
    await _pronunciation.stop();
    reviewBusy = true;
    reviewError = null;
    _notify();
    try {
      final repo = LearningRepository(_db);
      final active = await repo.findActiveReviewSession(deckId: selectedDeckId);
      final ids = <String>{
        if (reviewSession != null) reviewSession!.id,
        if (active != null) active.id,
      };
      for (final id in ids) {
        await repo.abandonLearningSession(id, _clock.nowUtc());
      }
      reviewSession = null;
      reviewFeedback = null;
      reviewSummary = null;
      _pendingReviewUndo = null;
      reviewAnswerRevealed = false;
      _questionShownAt = null;
      await _refreshSessionStatus(repository: repo);
      await refreshToday();
    } catch (err, stack) {
      reviewError = '放弃复习会话失败：$err';
      debugPrint('abandonReview: $err\n$stack');
    } finally {
      reviewBusy = false;
      _notify();
    }
  }

  /// 在评分前主动翻看释义/词形核对，不自动判定对错，避免误点「认识」。
  void revealReviewAnswer() {
    final item = currentReviewItem;
    if (reviewBusy || item == null || item.submitted || reviewAnswerRevealed) {
      return;
    }
    reviewAnswerRevealed = true;
    if (settings.autoPlayPronunciation && item.kind.isMeaningToWord) {
      final word = currentReviewWord;
      if (word != null) _pronunciation.speak(word.lemma).ignore();
    }
    _notify();
  }

  /// 撤回刚刚提交的复习评级（在点「继续」前可用）。
  Future<void> undoLastReview() async {
    if (reviewBusy) return;
    final undo = _pendingReviewUndo;
    if (undo == null) return;

    reviewBusy = true;
    reviewError = null;
    _notify();
    try {
      final repo = LearningRepository(_db);
      await repo.undoAnswer(
        sessionId: undo.previousPlan.id,
        queueJson: undo.previousPlan.toJson(),
        eventId: undo.eventId,
        previousProgress: undo.previousProgress,
        nowUtc: _clock.nowUtc(),
      );
      if (undo.addedDueDate != null) {
        final d = undo.addedDueDate!;
        final current = _upcomingLoadCache[d] ?? 0;
        if (current > 0) {
          _upcomingLoadCache = {..._upcomingLoadCache, d: current - 1};
        }
      }
      reviewSession = undo.previousPlan;
      _reviewProgressCache = undo.previousProgress;
      reviewFeedback = null;
      _pendingReviewUndo = null;
      reviewAnswerRevealed = true;
      _questionShownAt = _clock.nowUtc();
      await _refreshSessionStatus(repository: repo);
      await refreshToday();
    } catch (err, stack) {
      reviewError = '撤回失败：$err';
      debugPrint('undoLastReview: $err\n$stack');
    } finally {
      reviewBusy = false;
      _notify();
    }
  }

  /// 将当前复习词标熟（斩词），移出本轮队列与后续所有复习。
  Future<void> markCurrentReviewWordKnown() async {
    if (reviewBusy) return;
    final plan = reviewSession;
    final item = currentReviewItem;
    if (plan == null || item == null || item.submitted || item.isFiller) return;

    reviewBusy = true;
    reviewError = null;
    _notify();
    try {
      final repo = LearningRepository(_db);
      final now = _clock.nowUtc();
      final today = LocalDate.today(_clock);
      final progress = (await repo.loadProgressFor({item.wordId}))[item.wordId];
      if (progress == null) {
        throw StateError('找不到单词进度：${item.wordId}');
      }
      final nextProgress = markWordKnown(progress, nowUtc: now);
      final nextPlan = ReviewEngine.markKnown(plan, item.wordId, today);
      await repo.upsertWordProgress(
        nextProgress,
        sessionId: plan.id,
        queueJson: nextPlan.toJson(),
        event: StudyEventRecord(
          id: 'review:${plan.id}:known:${item.wordId}:${now.microsecondsSinceEpoch}',
          wordId: item.wordId,
          eventType: 'mark_known',
          createdAt: now,
          sessionId: plan.id,
        ),
      );
      reviewFeedback = null;
      _pendingReviewUndo = null;
      reviewAnswerRevealed = false;
      if (nextPlan.queue.isEmpty) {
        await _finishReviewSession(repo, nextPlan);
        return;
      }
      reviewSession = nextPlan;
      _questionShownAt = now;
      await _loadReviewProgressCache(repo);
      await _refreshSessionStatus(repository: repo);
      await refreshToday();
      _maybeAutoSpeakReview();
    } catch (err, stack) {
      reviewError = '标熟失败：$err';
      debugPrint('markCurrentReviewWordKnown: $err\n$stack');
    } finally {
      reviewBusy = false;
      _notify();
    }
  }

  /// 三档自评：认识 / 模糊 / 忘记了。
  Future<void> answerReview(Rating grade) async {
    final item = currentReviewItem;
    if (item == null) return;
    if (item.kind == QuestionType.meaningChoice ||
        item.kind == QuestionType.spelling) {
      return;
    }
    await _answerReview(grade: grade);
  }

  Future<void> answerReviewChoice(int optionIndex) async {
    final item = currentReviewItem;
    if (item == null ||
        item.kind != QuestionType.meaningChoice ||
        optionIndex < 0 ||
        optionIndex >= item.options.length) {
      return;
    }
    await _answerReview(
      grade: optionIndex == item.correctOptionIndex
          ? Rating.good
          : Rating.again,
      selectedOptionIndex: optionIndex,
    );
  }

  Future<void> answerReviewSpelling(String input) async {
    final item = currentReviewItem;
    final word = currentReviewWord;
    if (item == null || word == null || item.kind != QuestionType.spelling) {
      return;
    }
    final answer = input.trim();
    if (answer.isEmpty) return;
    await _answerReview(
      grade: _normalizeAnswer(answer) == _normalizeAnswer(word.lemma)
          ? Rating.good
          : Rating.again,
      typedAnswer: answer,
    );
  }

  /// 复习拼写题想不起来时直接查看答案并记为「忘记了」。
  Future<void> giveUpReviewSpelling() async {
    final item = currentReviewItem;
    if (item == null || item.kind != QuestionType.spelling) return;
    await _answerReview(grade: Rating.again);
  }

  Future<void> advanceReview() async {
    if (reviewBusy) return;
    final plan = reviewSession;
    final item = currentReviewItem;
    if (plan == null || item == null || !item.submitted) return;

    reviewBusy = true;
    reviewError = null;
    _notify();
    try {
      final repo = LearningRepository(_db);
      final next = ReviewEngine.advance(plan);
      if (next.queue.isEmpty) {
        await _finishReviewSession(repo, next);
        return;
      }
      await repo.saveLearningSession(
        id: plan.id,
        queueJson: next.toJson(),
        cursor: 0,
        updatedAt: _clock.nowUtc(),
      );
      reviewSession = next;
      reviewFeedback = null;
      _pendingReviewUndo = null;
      reviewAnswerRevealed = false;
      _questionShownAt = _clock.nowUtc();
      await _loadReviewProgressCache(repo);
      _maybeAutoSpeakReview();
    } catch (err, stack) {
      reviewError = '保存复习进度失败：$err';
      debugPrint('advanceReview: $err\n$stack');
    } finally {
      reviewBusy = false;
      _notify();
    }
  }

  void closeReviewSummary() {
    if (reviewSummary == null) return;
    reviewSummary = null;
    _notify();
  }

  Future<void> _answerReview({
    required Rating grade,
    int? selectedOptionIndex,
    String? typedAnswer,
  }) async {
    if (reviewBusy) return;
    final plan = reviewSession;
    final item = currentReviewItem;
    if (plan == null || item == null || item.submitted) return;

    reviewBusy = true;
    reviewError = null;
    _notify();
    try {
      final repo = LearningRepository(_db);
      final now = _clock.nowUtc();
      final today = LocalDate.today(_clock);
      final progress = (await repo.loadProgressFor({item.wordId}))[item.wordId];
      if (progress == null) {
        throw StateError('找不到单词进度：${item.wordId}');
      }
      final elapsedMs = currentQuestionElapsedMs.clamp(0, 600000).toInt();
      final result = ReviewEngine.apply(
        plan: plan,
        progress: progress,
        grade: grade,
        nowUtc: now,
        today: today,
        desiredRetention: settings.desiredRetention,
        dailyLoadCounts: _upcomingLoadCache,
        itemBuilder: (wordId, kind, exposures) => _reviewItem(
          wordId,
          kind,
          ReviewEngine.itemId(wordId, kind, exposures),
          exposures,
          plan.id,
        ),
        selectedOptionIndex: selectedOptionIndex,
        typedAnswer: typedAnswer,
      );

      final eventId = 'review:${plan.id}:${item.id}';
      final event = StudyEventRecord(
        id: eventId,
        wordId: item.wordId,
        eventType: result.isFiller ? 'review_filler' : 'review_answer',
        createdAt: now,
        sessionId: plan.id,
        questionType: item.kind,
        wasCorrect: result.isFiller
            ? null
            : result.effectiveGrade == Rating.good,
        rating: result.isFiller ? null : result.effectiveGrade,
        responseMs: elapsedMs,
        payloadJson: jsonEncode({
          'itemId': item.id,
          'grade': grade.name,
          'effectiveGrade': result.effectiveGrade.name,
          'selectedOptionIndex': selectedOptionIndex,
          'typedAnswer': typedAnswer,
          'passed': result.passed,
          'exposures': result.exposures,
          'intervalDays': result.intervalDays,
          'isFiller': result.isFiller,
        }),
      );
      final inserted = await repo.submitAnswer(
        sessionId: plan.id,
        queueJson: result.plan.toJson(),
        event: event,
        progress: result.progress,
        updatedAt: now,
      );
      if (!inserted) {
        final active = await repo.findActiveReviewSession(deckId: plan.deckId);
        if (active != null) {
          await _resumeStoredReview(repo, active);
        }
        return;
      }

      LocalDate? addedDueDate;
      if (!result.isFiller &&
          result.passed &&
          result.dueDate != null &&
          !result.mastered) {
        addedDueDate = result.dueDate;
        _upcomingLoadCache = {
          ..._upcomingLoadCache,
          addedDueDate!: (_upcomingLoadCache[addedDueDate] ?? 0) + 1,
        };
      }

      _pendingReviewUndo = result.isFiller
          ? null
          : _ReviewUndoSnapshot(
              previousPlan: plan,
              previousProgress: progress,
              eventId: eventId,
              addedDueDate: addedDueDate,
            );
      reviewSession = result.plan;
      reviewFeedback = ReviewFeedback(
        itemId: item.id,
        wordId: item.wordId,
        passed: result.passed,
        grade: grade,
        effectiveGrade: result.effectiveGrade,
        intervalDays: result.intervalDays,
        dueLabel: result.dueLabel,
        exposures: result.exposures,
        isFiller: result.isFiller,
        canUndo: !result.isFiller,
      );
      _reviewProgressCache = result.progress;
      _questionShownAt = null;
      await _refreshSessionStatus(repository: repo);
      await refreshToday();
      if (settings.autoPlayPronunciation &&
          !result.isFiller &&
          item.kind.isMeaningToWord) {
        final word = plan.wordFor(item.wordId);
        if (word != null) _pronunciation.speak(word.lemma).ignore();
      }
    } catch (err, stack) {
      reviewError = '保存复习答案失败：$err';
      debugPrint('answerReview: $err\n$stack');
    } finally {
      reviewBusy = false;
      _notify();
    }
  }

  Future<void> _finishReviewSession(
    LearningRepository repo,
    ReviewSessionPlan plan,
  ) async {
    final now = _clock.nowUtc();
    final summary = buildReviewSummary(plan: plan, finishedAt: now);
    await repo.finishLearningSession(
      id: plan.id,
      queueJson: plan.toJson(),
      cursor: 0,
      summaryJson: jsonEncode({
        'version': 1,
        'sessionId': summary.sessionId,
        'finishedAt': summary.finishedAt.toIso8601String(),
        'entries': [
          for (final entry in summary.entries)
            {
              'wordId': entry.wordId,
              'grade': entry.grade.name,
              'intervalDays': entry.intervalDays,
              'mastered': entry.mastered,
              'markedKnown': entry.markedKnown,
            },
        ],
      }),
      finishedAt: now,
    );
    reviewSummary = summary;
    reviewSession = null;
    reviewFeedback = null;
    _pendingReviewUndo = null;
    reviewAnswerRevealed = false;
    _reviewProgressCache = null;
    _questionShownAt = null;
    await _refreshSessionStatus(repository: repo);
    await refreshToday();
    if (summary.entries.isNotEmpty) {
      await _notifyStudyCompleted();
    }
  }

  ReviewQueueItem _reviewItem(
    String wordId,
    QuestionType kind,
    String itemId,
    int exposures,
    String sessionId,
  ) {
    if (kind == QuestionType.meaningChoice) {
      final candidate = _candidateById[wordId];
      if (candidate != null) {
        final choice = LearningQuestionFactory.choiceOptions(
          seed: '$sessionId:$itemId',
          word: candidate,
          pool: _candidatePool,
        );
        if (choice != null) {
          return ReviewQueueItem(
            id: itemId,
            wordId: wordId,
            kind: QuestionType.meaningChoice,
            options: choice.options,
            optionLemmas: choice.lemmas,
            correctOptionIndex: choice.correctIndex,
          );
        }
      }
      // 干扰项不足：退化成看词想义。
      return ReviewQueueItem(
        id: itemId,
        wordId: wordId,
        kind: QuestionType.wordToMeaning,
      );
    }
    return ReviewQueueItem(id: itemId, wordId: wordId, kind: kind);
  }

  Future<bool> _resumeStoredReview(
    LearningRepository repo,
    StudySessionRecord record,
  ) async {
    final parsed = ReviewSessionPlan.tryParse(record.queueJson);
    if (parsed == null || parsed.queue.isEmpty) {
      await repo.abandonLearningSession(record.id, _clock.nowUtc());
      return false;
    }
    final deckId = record.deckId ?? selectedDeckId;
    if (deckId != null) {
      final candidates = await repo.loadCandidates(deckId);
      _candidatePool = candidates;
      _candidateById = {for (final c in candidates) c.word.id: c};
      _upcomingLoadCache = await repo.loadUpcomingDueLoad(
        LocalDate.today(_clock),
        deckId: deckId,
      );
    }
    var plan = _withBackfilledReviewLemmas(parsed);
    // 过滤掉在词库里已被标熟/暂停/重置的词，防止恢复旧复习会话后继续考它。
    if (_candidateById.isNotEmpty) {
      final validQueue = plan.queue
          .where((item) {
            if (item.isFiller) return _candidateById.containsKey(item.wordId);
            final progress = _candidateById[item.wordId]?.progress;
            return progress != null && isReviewable(progress);
          })
          .toList(growable: false);
      if (validQueue.isEmpty) {
        await repo.abandonLearningSession(record.id, _clock.nowUtc());
        return false;
      }
      if (validQueue.length != plan.queue.length) {
        plan = plan.copyWith(queue: validQueue);
      }
    }
    reviewSession = plan;
    reviewFeedback = null;
    reviewSummary = null;
    reviewNotice = null;
    _pendingReviewUndo = null;
    reviewAnswerRevealed = false;
    _questionShownAt = _clock.nowUtc();
    await _loadReviewProgressCache(repo);
    final head = plan.queue.first;
    if (head.submitted) {
      reviewFeedback = _recoverReviewFeedback(plan, head);
    }
    await _refreshSessionStatus(repository: repo);
    await refreshToday();
    _maybeAutoSpeakReview();
    return true;
  }

  ReviewFeedback? _recoverReviewFeedback(
    ReviewSessionPlan plan,
    ReviewQueueItem item,
  ) {
    final grade = item.grade;
    if (grade == null) return null;
    if (item.isFiller) {
      return ReviewFeedback(
        itemId: item.id,
        wordId: item.wordId,
        passed: true,
        grade: grade,
        isFiller: true,
      );
    }
    ReviewDoneEntry? done;
    for (final entry in plan.done) {
      if (entry.wordId == item.wordId) done = entry;
    }
    return ReviewFeedback(
      itemId: item.id,
      wordId: item.wordId,
      passed: done != null,
      grade: grade,
      effectiveGrade: done?.grade ?? grade,
      intervalDays: done?.intervalDays,
      dueLabel: done == null
          ? null
          : done.mastered
          ? '已掌握'
          : done.intervalDays == 1
          ? '明天'
          : '${done.intervalDays} 天后',
      exposures: plan.stateFor(item.wordId).exposures,
      canUndo: false,
    );
  }

  Future<void> _loadReviewProgressCache(LearningRepository repo) async {
    final wordId = currentReviewItem?.wordId;
    if (wordId == null) {
      _reviewProgressCache = null;
      return;
    }
    _reviewProgressCache = (await repo.loadProgressFor({wordId}))[wordId];
  }

  void _maybeAutoSpeakReview() {
    if (!settings.autoPlayPronunciation) return;
    final item = currentReviewItem;
    final word = currentReviewWord;
    if (item == null || word == null || item.submitted) return;
    if (item.kind.isMeaningToWord) return;
    _pronunciation.speak(word.lemma).ignore();
  }

  // =========================================================== 公共

  String _normalizeAnswer(String value) {
    return value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  Map<String, String>? _lemmaByDefinition() {
    if (_candidatePool.isEmpty) return null;
    final map = <String, String>{};
    for (final candidate in _candidatePool) {
      final definition = candidate.sense.definition.trim();
      if (definition.isEmpty) continue;
      map.putIfAbsent(_normalizeAnswer(definition), () => candidate.word.lemma);
    }
    return map;
  }

  List<String> _lemmasFor(List<String> options, Map<String, String> map) {
    return [for (final option in options) map[_normalizeAnswer(option)] ?? ''];
  }

  bool _needsLemmaBackfill(List<String> options, List<String> lemmas) {
    return options.isNotEmpty && lemmas.length != options.length;
  }

  LearningSessionPlan _withBackfilledLemmas(LearningSessionPlan plan) {
    final needs = plan.queue.any(
      (item) => _needsLemmaBackfill(item.options, item.optionLemmas),
    );
    if (!needs) return plan;
    final map = _lemmaByDefinition();
    if (map == null) return plan;
    return plan.copyWith(
      queue: [
        for (final item in plan.queue)
          if (_needsLemmaBackfill(item.options, item.optionLemmas))
            item.copyWith(optionLemmas: _lemmasFor(item.options, map))
          else
            item,
      ],
    );
  }

  ReviewSessionPlan _withBackfilledReviewLemmas(ReviewSessionPlan plan) {
    final needs = plan.queue.any(
      (item) => _needsLemmaBackfill(item.options, item.optionLemmas),
    );
    if (!needs) return plan;
    final map = _lemmaByDefinition();
    if (map == null) return plan;
    return plan.copyWith(
      queue: [
        for (final item in plan.queue)
          if (_needsLemmaBackfill(item.options, item.optionLemmas))
            item.copyWith(optionLemmas: _lemmasFor(item.options, map))
          else
            item,
      ],
    );
  }

  Future<void> _refreshSessionStatus({LearningRepository? repository}) async {
    final deckId = selectedDeckId;
    if (deckId == null) {
      hasActiveLearningSession = learningSession != null;
      hasActiveReviewSession = reviewSession != null;
      pendingLearningCount = 0;
      dueReviewCount = 0;
      return;
    }
    try {
      final repo = repository ?? LearningRepository(_db);
      final activeLearn = await repo.findActiveLearningSession(deckId: deckId);
      final activeReview = await repo.findActiveReviewSession(deckId: deckId);
      pendingLearningCount = await repo.countPendingLearning(deckId);
      dueReviewCount = await repo.countDue(
        LocalDate.today(_clock),
        deckId: deckId,
      );
      hasActiveLearningSession = activeLearn != null || learningSession != null;
      hasActiveReviewSession = activeReview != null || reviewSession != null;
    } catch (err, stack) {
      hasActiveLearningSession = learningSession != null;
      hasActiveReviewSession = reviewSession != null;
      debugPrint('VocabularyController._refreshSessionStatus: $err\n$stack');
    }
  }

  void _notify() {
    if (_disposed) return;
    notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _pronunciation.dispose();
    _db.close();
    super.dispose();
  }
}
