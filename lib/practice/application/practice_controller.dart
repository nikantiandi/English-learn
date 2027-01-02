import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/database.dart';
import '../data/kaoyan_asset_repository.dart';
import '../data/practice_backup.dart';
import '../data/practice_repository.dart';
import '../domain/attempt_state.dart';
import '../domain/clock.dart';
import '../domain/models.dart';
import '../domain/scoring.dart';
import '../services/pdf_launcher_service.dart';
import '../services/practice_ai_service.dart';

class SessionUnitSlice {
  const SessionUnitSlice({
    required this.summary,
    required this.paper,
    required this.unit,
    this.filterQuestionNumbers,
  });

  final ExamPaperSummary summary;
  final ExamPaper paper;
  final PracticeUnit unit;
  final Set<int>? filterQuestionNumbers;

  List<ObjectiveQuestion> get visibleQuestions {
    final filter = filterQuestionNumbers;
    if (filter == null) return unit.questions;
    return unit.questions
        .where((q) => filter.contains(q.number))
        .toList(growable: false);
  }

  List<SubjectiveItem> get visibleSubjectiveItems {
    final filter = filterQuestionNumbers;
    if (filter == null) return unit.subjectiveItems;
    return unit.subjectiveItems
        .where((s) => filter.contains(s.number))
        .toList(growable: false);
  }
}

class ActivePracticeSession {
  ActivePracticeSession({
    required this.attempt,
    required this.slices,
    required this.answers,
    this.currentSliceIndex = 0,
    this.activeQuestionKey,
    required this.elapsedSeconds,
    this.timerPaused = false,
    this.timeoutDialogPending = false,
    this.timeoutNotified = false,
    required this.lookupEnabled,
  });

  PracticeAttempt attempt;
  final List<SessionUnitSlice> slices;
  final Map<String, AttemptAnswer> answers;
  int currentSliceIndex;
  String? activeQuestionKey;
  int elapsedSeconds;
  bool timerPaused;
  bool timeoutDialogPending;
  bool timeoutNotified;
  bool lookupEnabled;

  SessionUnitSlice get currentSlice => slices[currentSliceIndex];

  bool get isSubmitted => attempt.status == AttemptStatus.submitted;

  int? get remainingSeconds {
    final limit = attempt.timeLimitSeconds;
    if (attempt.timerMode != TimerMode.countdown || limit == null) return null;
    final rem = limit - elapsedSeconds;
    return rem < 0 ? 0 : rem;
  }
}

class PracticeController extends ChangeNotifier {
  PracticeController({
    required PracticeDatabase db,
    PracticeRepository? repository,
    KaoyanAssetRepository? assets,
    required PracticeAiService aiService,
    required PdfLauncherService pdfLauncher,
    this.clock = const SystemPracticeClock(),
    this.onAttemptSubmitted,
  }) : _db = db,
       _repo = repository ?? PracticeRepository(db),
       _assets = assets ?? BundleKaoyanAssetRepository(),
       _ai = aiService,
       _pdf = pdfLauncher;

  final PracticeDatabase _db;
  final PracticeRepository _repo;
  final KaoyanAssetRepository _assets;
  final PracticeAiService _ai;
  final PdfLauncherService _pdf;
  final PracticeClock clock;
  final Future<void> Function(DateTime localTime)? onAttemptSubmitted;

  bool loading = true;
  String? error;

  KaoyanManifest? manifest;
  PracticeSettings settings = const PracticeSettings();
  PracticeAttempt? latestDraft;
  List<PracticeAttempt> attemptHistory = const [];
  Map<String, PaperProgressSummary> paperSummaries = const {};
  List<WrongBookEntry> wrongEntries = const [];
  List<SectionAccuracyStat> sectionStats = const [];

  ActivePracticeSession? activeSession;

  final Set<String> aiLoadingKeys = <String>{};
  final Map<String, String> aiStreamingByKey = {};
  final Map<String, AiExplanationRecord> aiResultsByKey = {};
  final Map<String, ({String message, bool isConfigMissing})> aiErrorsByKey = {};

  final Map<String, Timer> _subjectiveTimers = {};
  final Map<String, ({String unitId, String text})> _pendingSubjective = {};
  final Set<Future<void>> _inFlightSubjectiveWrites = <Future<void>>{};
  final ValueNotifier<int> sessionElapsedSeconds = ValueNotifier<int>(0);
  Timer? _tickTimer;
  Timer? _aiStreamNotifyTimer;
  DateTime? _lastAiStreamNotifyAt;
  bool _aiStreamNotifyPending = false;
  bool _pausedByNavigation = false;

  void _scheduleAiStreamNotify() {
    if (_disposed) return;
    final now = DateTime.now();
    final last = _lastAiStreamNotifyAt;
    if (last == null ||
        now.difference(last) >= const Duration(milliseconds: 50)) {
      _aiStreamNotifyTimer?.cancel();
      _aiStreamNotifyTimer = null;
      _aiStreamNotifyPending = false;
      _lastAiStreamNotifyAt = now;
      _safeNotify();
      return;
    }
    _aiStreamNotifyPending = true;
    _aiStreamNotifyTimer ??= Timer(const Duration(milliseconds: 50), () {
      _aiStreamNotifyTimer = null;
      if (_disposed || !_aiStreamNotifyPending) return;
      _aiStreamNotifyPending = false;
      _lastAiStreamNotifyAt = DateTime.now();
      _safeNotify();
    });
  }

  void _flushAiStreamNotify() {
    _aiStreamNotifyTimer?.cancel();
    _aiStreamNotifyTimer = null;
    if (_aiStreamNotifyPending) {
      _aiStreamNotifyPending = false;
      _lastAiStreamNotifyAt = DateTime.now();
      _safeNotify();
    }
  }

  void _cancelAiStreamNotify() {
    _aiStreamNotifyTimer?.cancel();
    _aiStreamNotifyTimer = null;
    _aiStreamNotifyPending = false;
    _lastAiStreamNotifyAt = null;
  }
  int _sessionGeneration = 0;
  bool _disposed = false;
  Future<void>? _initFuture;
  int? _pendingTabIndex;

  /// 请求题目练习主页切换到指定子页签（0=套卷，1=专项，2=错题本，3=记录）。
  void requestTab(int index) {
    _pendingTabIndex = index;
    _safeNotify();
  }

  /// 消费待切换的子页签索引（一次性）。
  int? takePendingTabIndex() {
    final next = _pendingTabIndex;
    _pendingTabIndex = null;
    return next;
  }

  List<ExamPaperSummary> get papers => manifest?.papers ?? const [];

  ExamPaperSummary? paperSummaryById(String paperId) {
    for (final p in papers) {
      if (p.paperId == paperId) return p;
    }
    return null;
  }

  Future<void> init() {
    final existing = _initFuture;
    if (existing != null) return existing;
    final future = _runInit();
    _initFuture = future;
    return future;
  }

  Future<void> _runInit() async {
    loading = true;
    error = null;
    _safeNotify();
    try {
      manifest = await _assets.loadManifest();
      await _reloadOverviewData();
    } catch (e) {
      error = '真题题库加载失败：$e';
      _initFuture = null;
    } finally {
      loading = false;
      _safeNotify();
    }
  }

  Future<void> _reloadOverviewData() async {
    final results = await Future.wait<dynamic>([
      _repo.loadSettings(),
      _repo.loadLatestInProgressAttempt(),
      _repo.loadAllAttempts(),
      _repo.loadPaperProgressSummaries(),
      _repo.loadWrongBookEntries(),
      _repo.loadSectionAccuracyStats(),
    ]);
    settings = results[0] as PracticeSettings;
    latestDraft = results[1] as PracticeAttempt?;
    attemptHistory = results[2] as List<PracticeAttempt>;
    paperSummaries = results[3] as Map<String, PaperProgressSummary>;
    wrongEntries = results[4] as List<WrongBookEntry>;
    sectionStats = results[5] as List<SectionAccuracyStat>;
  }

  Future<void> startFullPaper(String paperId, {TimerMode? timerMode}) async {
    await flushPendingSaves();
    final summary = paperSummaryById(paperId);
    if (summary == null) return;
    final paper = await _assets.loadPaper(summary.paperAssetPath);
    final chosenTimer = timerMode ?? settings.defaultTimerMode;
    final limit = chosenTimer == TimerMode.countdown ? 180 * 60 : null;
    final attempt = await _repo.createAttempt(
      mode: AttemptMode.fullPaper,
      paperId: paperId,
      timerMode: chosenTimer,
      timeLimitSeconds: limit,
      objectiveMaxScore: summary.objectiveMaxScore,
      subjectiveMaxScore: summary.subjectiveMaxScore,
      totalObjectiveCount: summary.objectiveCount,
      nowUtc: clock.nowUtc(),
    );
    final slices = paper.units
        .map((u) => SessionUnitSlice(summary: summary, paper: paper, unit: u))
        .toList(growable: false);
    _activateSession(
      ActivePracticeSession(
        attempt: attempt,
        slices: slices,
        answers: <String, AttemptAnswer>{},
        activeQuestionKey: _firstQuestionKeyOf(slices),
        elapsedSeconds: 0,
        lookupEnabled: false,
      ),
    );
  }

  Future<void> startSingleUnit(
    String paperId,
    String unitId, {
    TimerMode? timerMode,
  }) async {
    await flushPendingSaves();
    final summary = paperSummaryById(paperId);
    if (summary == null) return;
    final paper = await _assets.loadPaper(summary.paperAssetPath);
    final unit = paper.unitById(unitId);
    if (unit == null) return;

    final chosenTimer = timerMode ?? TimerMode.stopwatch;
    final objMax =
        unit.questions.fold<double>(0.0, (sum, q) => sum + q.points);
    final subjMax =
        unit.subjectiveItems.fold<double>(0.0, (sum, s) => sum + s.maxScore);
    final attempt = await _repo.createAttempt(
      mode: AttemptMode.singleUnit,
      paperId: paperId,
      unitId: unitId,
      timerMode: chosenTimer,
      timeLimitSeconds: null,
      objectiveMaxScore: objMax,
      subjectiveMaxScore: subjMax,
      totalObjectiveCount: unit.questions.length,
      nowUtc: clock.nowUtc(),
    );
    final slices = [SessionUnitSlice(summary: summary, paper: paper, unit: unit)];
    _activateSession(
      ActivePracticeSession(
        attempt: attempt,
        slices: slices,
        answers: <String, AttemptAnswer>{},
        activeQuestionKey: _firstQuestionKeyOf(slices),
        elapsedSeconds: 0,
        lookupEnabled: settings.lookupInUnitMode,
      ),
    );
  }

  Future<void> startWrongRetry(List<WrongBookEntry> entries) async {
    if (entries.isEmpty) return;
    await flushPendingSaves();
    final grouped = <(String, String), List<WrongBookEntry>>{};
    for (final entry in entries) {
      grouped.putIfAbsent((entry.paperId, entry.unitId), () => []).add(entry);
    }

    final slices = <SessionUnitSlice>[];
    var objMax = 0.0;
    var objCount = 0;
    final preSeed = <({String key, String unitId})>[];

    for (final group in grouped.entries) {
      final paperId = group.key.$1;
      final unitId = group.key.$2;
      final summary = paperSummaryById(paperId);
      if (summary == null) continue;
      final paper = await _assets.loadPaper(summary.paperAssetPath);
      final unit = paper.unitById(unitId);
      if (unit == null) continue;
      final qNums = group.value.map((e) => e.questionNumber).toSet();
      final slice = SessionUnitSlice(
        summary: summary,
        paper: paper,
        unit: unit,
        filterQuestionNumbers: qNums,
      );
      slices.add(slice);
      for (final q in slice.visibleQuestions) {
        objMax += q.points;
        objCount += 1;
        preSeed.add((key: buildQuestionKey(paperId, q.number), unitId: unitId));
      }
    }
    if (slices.isEmpty) return;

    final now = clock.nowUtc();
    final attempt = await _repo.createAttempt(
      mode: AttemptMode.wrongRetry,
      paperId: 'wrong_retry',
      timerMode: TimerMode.stopwatch,
      timeLimitSeconds: null,
      objectiveMaxScore: objMax,
      subjectiveMaxScore: 0.0,
      totalObjectiveCount: objCount,
      nowUtc: now,
    );

    final initialAnswers = <String, AttemptAnswer>{};
    for (final seed in preSeed) {
      await _repo.upsertAnswer(
        attemptId: attempt.id,
        questionKey: seed.key,
        unitId: seed.unitId,
        answerText: '',
        isFlagged: false,
        nowUtc: now,
      );
      initialAnswers[seed.key] = AttemptAnswer(
        attemptId: attempt.id,
        questionKey: seed.key,
        unitId: seed.unitId,
        answerText: '',
        isFlagged: false,
        updatedAtUtc: now,
      );
    }

    _activateSession(
      ActivePracticeSession(
        attempt: attempt,
        slices: slices,
        answers: initialAnswers,
        activeQuestionKey: _firstQuestionKeyOf(slices),
        elapsedSeconds: 0,
        lookupEnabled: settings.lookupInUnitMode,
      ),
    );
  }

  Future<void> resumeAttempt(int attemptId) async {
    await _openAttempt(attemptId, forReview: false);
  }

  Future<void> openReview(int attemptId) async {
    await _openAttempt(attemptId, forReview: true);
  }

  Future<void> _openAttempt(int attemptId, {required bool forReview}) async {
    await flushPendingSaves();
    final loaded = await _repo.loadAttemptWithAnswers(attemptId);
    if (loaded == null) return;
    final attempt = loaded.attempt;
    final slices = await _rebuildSlices(attempt, loaded.answers);
    if (slices.isEmpty) return;

    final isSubmitted = attempt.status == AttemptStatus.submitted;
    final lookup = isSubmitted || forReview
        ? settings.lookupInReviewMode
        : attempt.mode == AttemptMode.fullPaper
        ? false
        : settings.lookupInUnitMode;

    _activateSession(
      ActivePracticeSession(
        attempt: attempt,
        slices: slices,
        answers: Map<String, AttemptAnswer>.from(loaded.answers),
        activeQuestionKey: _firstQuestionKeyOf(slices),
        elapsedSeconds: attempt.elapsedSeconds,
        timerPaused: isSubmitted,
        lookupEnabled: lookup,
      ),
    );

    if (isSubmitted) {
      await _preloadCachedAiForSession(slices, loaded.answers);
    }
  }

  Future<List<SessionUnitSlice>> _rebuildSlices(
    PracticeAttempt attempt,
    Map<String, AttemptAnswer> answers,
  ) async {
    if (attempt.mode == AttemptMode.fullPaper) {
      final summary = paperSummaryById(attempt.paperId);
      if (summary == null) return const [];
      final paper = await _assets.loadPaper(summary.paperAssetPath);
      return paper.units
          .map((u) => SessionUnitSlice(summary: summary, paper: paper, unit: u))
          .toList(growable: false);
    }
    if (attempt.mode == AttemptMode.singleUnit) {
      final summary = paperSummaryById(attempt.paperId);
      if (summary == null) return const [];
      final paper = await _assets.loadPaper(summary.paperAssetPath);
      final unit = paper.unitById(attempt.unitId ?? '');
      if (unit == null) return const [];
      return [SessionUnitSlice(summary: summary, paper: paper, unit: unit)];
    }

    // wrongRetry: rebuild grouped slices from pre-seeded answer keys
    final grouped = <(String, String), Set<int>>{};
    for (final ans in answers.values) {
      final parsed = parseQuestionKey(ans.questionKey);
      grouped
          .putIfAbsent((parsed.paperId, ans.unitId), () => <int>{})
          .add(parsed.questionNumber);
    }
    final slices = <SessionUnitSlice>[];
    for (final entry in grouped.entries) {
      final summary = paperSummaryById(entry.key.$1);
      if (summary == null) continue;
      final paper = await _assets.loadPaper(summary.paperAssetPath);
      final unit = paper.unitById(entry.key.$2);
      if (unit == null) continue;
      slices.add(
        SessionUnitSlice(
          summary: summary,
          paper: paper,
          unit: unit,
          filterQuestionNumbers: entry.value,
        ),
      );
    }
    return slices;
  }

  static String _objectiveExplainCacheKey(
    String questionKey,
    String modelName,
    String userOption,
  ) {
    final normalized = userOption.trim().toUpperCase();
    return 'explain:$questionKey:$modelName:${normalized.isEmpty ? '_' : normalized}';
  }

  /// 从统一积累本的来源标识（`paperId:unitId`）直接打开对应的真题单元或已有复盘/草稿。
  Future<bool> openPracticeUnitFromSourceId(String sourceId) async {
    final parts = sourceId.trim().split(':');
    if (parts.length < 2) return false;
    final paperId = parts.first.trim();
    final unitId = parts.sublist(1).join(':').trim();
    if (paperId.isEmpty || unitId.isEmpty) return false;
    if (manifest == null) {
      await init();
    }
    if (paperSummaryById(paperId) == null) return false;

    void focusUnitSlice(String targetPaperId, String targetUnitId) {
      final session = activeSession;
      if (session == null) return;
      final sliceIndex = session.slices.indexWhere(
        (s) =>
            s.paper.paperId == targetPaperId &&
            s.unit.unitId == targetUnitId,
      );
      if (sliceIndex >= 0 && session.currentSliceIndex != sliceIndex) {
        selectSlice(sliceIndex);
      }
    }

    final currentSession = activeSession;
    if (currentSession != null) {
      final existingIndex = currentSession.slices.indexWhere(
        (s) => s.paper.paperId == paperId && s.unit.unitId == unitId,
      );
      if (existingIndex >= 0) {
        selectSlice(existingIndex);
        return true;
      }
    }

    final matchingDraft =
        attemptHistory
            .where(
              (a) =>
                  a.paperId == paperId &&
                  a.unitId == unitId &&
                  a.status == AttemptStatus.inProgress,
            )
            .firstOrNull ??
        attemptHistory
            .where(
              (a) =>
                  a.paperId == paperId &&
                  a.mode == AttemptMode.fullPaper &&
                  a.status == AttemptStatus.inProgress,
            )
            .firstOrNull;
    if (matchingDraft != null) {
      await resumeAttempt(matchingDraft.id);
      focusUnitSlice(paperId, unitId);
      return true;
    }

    final matchingReview =
        attemptHistory
            .where(
              (a) =>
                  a.paperId == paperId &&
                  a.unitId == unitId &&
                  a.status == AttemptStatus.submitted,
            )
            .firstOrNull ??
        attemptHistory
            .where(
              (a) =>
                  a.paperId == paperId &&
                  a.mode == AttemptMode.fullPaper &&
                  a.status == AttemptStatus.submitted,
            )
            .firstOrNull;
    if (matchingReview != null) {
      await openReview(matchingReview.id);
      focusUnitSlice(paperId, unitId);
      return true;
    }

    await startSingleUnit(paperId, unitId);
    return activeSession != null;
  }

  Future<void> _preloadCachedAiForSession(
    List<SessionUnitSlice> slices,
    Map<String, AttemptAnswer> answers,
  ) async {
    final gen = _sessionGeneration;
    String modelName;
    try {
      modelName = await _ai.activeModelName();
    } catch (_) {
      return;
    }
    if (_disposed || gen != _sessionGeneration) return;
    final cacheKeyToQuestionKey = <String, String>{};
    for (final slice in slices) {
      final pid = slice.paper.paperId;
      for (final q in slice.visibleQuestions) {
        final key = buildQuestionKey(pid, q.number);
        final userOption = answers[key]?.answerText ?? '';
        final cacheKey = _objectiveExplainCacheKey(key, modelName, userOption);
        cacheKeyToQuestionKey[cacheKey] = key;
      }
      for (final s in slice.visibleSubjectiveItems) {
        final key = buildQuestionKey(pid, s.number);
        final ans = answers[key]?.answerText ?? '';
        if (ans.trim().isEmpty) continue;
        final cacheKey = 'grade:$key:${sha256Hex(ans.trim())}:$modelName';
        cacheKeyToQuestionKey[cacheKey] = key;
      }
    }
    if (cacheKeyToQuestionKey.isEmpty) return;
    final batch = await _repo.loadAiExplanationsBatch(
      cacheKeyToQuestionKey.keys,
    );
    if (_disposed || gen != _sessionGeneration) return;
    for (final entry in batch.entries) {
      final qKey = cacheKeyToQuestionKey[entry.key];
      if (qKey != null) {
        aiResultsByKey[qKey] = entry.value;
      }
    }
    _safeNotify();
  }

  String? _firstQuestionKeyOf(List<SessionUnitSlice> slices) {
    if (slices.isEmpty) return null;
    final first = slices.first;
    final pid = first.paper.paperId;
    if (first.visibleQuestions.isNotEmpty) {
      return buildQuestionKey(pid, first.visibleQuestions.first.number);
    }
    if (first.visibleSubjectiveItems.isNotEmpty) {
      return buildQuestionKey(pid, first.visibleSubjectiveItems.first.number);
    }
    return null;
  }

  void _activateSession(ActivePracticeSession session) {
    _sessionGeneration++;
    _stopTickTimer();
    _cancelSubjectiveTimers();
    _pausedByNavigation = false;
    aiLoadingKeys.clear();
    aiStreamingByKey.clear();
    aiResultsByKey.clear();
    aiErrorsByKey.clear();
    activeSession = session;
    sessionElapsedSeconds.value = session.elapsedSeconds;
    if (!session.isSubmitted &&
        session.attempt.timerMode != TimerMode.none &&
        !session.timerPaused) {
      _startTickTimer();
    }
    _safeNotify();
  }

  void _startTickTimer() {
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final session = activeSession;
      if (session == null ||
          session.isSubmitted ||
          session.timerPaused ||
          session.attempt.timerMode == TimerMode.none) {
        return;
      }
      session.elapsedSeconds += 1;
      sessionElapsedSeconds.value = session.elapsedSeconds;
      var shouldNotify = false;
      if (session.attempt.timerMode == TimerMode.countdown &&
          session.remainingSeconds == 0 &&
          !session.timeoutNotified) {
        session.timeoutNotified = true;
        session.timeoutDialogPending = true;
        session.timerPaused = true;
        shouldNotify = true;
      }
      if (session.elapsedSeconds % 10 == 0) {
        unawaited(
          _repo.updateElapsedSeconds(
            session.attempt.id,
            session.elapsedSeconds,
            clock.nowUtc(),
          ),
        );
      }
      if (shouldNotify) {
        _safeNotify();
      }
    });
  }

  void _stopTickTimer() {
    _tickTimer?.cancel();
    _tickTimer = null;
  }

  void _cancelSubjectiveTimers() {
    for (final timer in _subjectiveTimers.values) {
      timer.cancel();
    }
    _subjectiveTimers.clear();
    _pendingSubjective.clear();
  }

  Future<void> exitActiveView() async {
    final session = activeSession;
    if (session == null) return;
    _sessionGeneration++;
    _stopTickTimer();
    _pausedByNavigation = false;
    await flushPendingSaves();
    if (!session.isSubmitted) {
      await _repo.updateElapsedSeconds(
        session.attempt.id,
        session.elapsedSeconds,
        clock.nowUtc(),
      );
    }
    activeSession = null;
    sessionElapsedSeconds.value = 0;
    aiLoadingKeys.clear();
    aiStreamingByKey.clear();
    aiResultsByKey.clear();
    aiErrorsByKey.clear();
    await _reloadOverviewData();
    _safeNotify();
  }

  void selectSlice(int index) {
    final session = activeSession;
    if (session == null || index < 0 || index >= session.slices.length) return;
    session.currentSliceIndex = index;
    final slice = session.currentSlice;
    final pid = slice.paper.paperId;
    if (slice.visibleQuestions.isNotEmpty) {
      session.activeQuestionKey =
          buildQuestionKey(pid, slice.visibleQuestions.first.number);
    } else if (slice.visibleSubjectiveItems.isNotEmpty) {
      session.activeQuestionKey =
          buildQuestionKey(pid, slice.visibleSubjectiveItems.first.number);
    }
    _safeNotify();
  }

  void focusQuestion(String questionKey) {
    final session = activeSession;
    if (session == null) return;
    session.activeQuestionKey = questionKey;
    // Also jump slice if the question belongs to another slice
    final parsed = parseQuestionKey(questionKey);
    for (var i = 0; i < session.slices.length; i++) {
      final slice = session.slices[i];
      if (slice.paper.paperId != parsed.paperId) continue;
      final hasObj =
          slice.visibleQuestions.any((q) => q.number == parsed.questionNumber);
      final hasSubj = slice.visibleSubjectiveItems
          .any((s) => s.number == parsed.questionNumber);
      if (hasObj || hasSubj) {
        session.currentSliceIndex = i;
        break;
      }
    }
    _safeNotify();
  }

  void toggleSessionLookup() {
    final session = activeSession;
    if (session == null) return;
    session.lookupEnabled = !session.lookupEnabled;
    _safeNotify();
  }

  /// 依据当前回看会话的模式重新发起同类型练习（含单单元、整卷与错题重刷）。
  Future<void> retrySession(ActivePracticeSession session) async {
    final mode = session.attempt.mode;
    final currentSlice = session.currentSlice;
    final slicesSnapshot = List<SessionUnitSlice>.from(session.slices);
    await exitActiveView();
    switch (mode) {
      case AttemptMode.singleUnit:
        await startSingleUnit(
          currentSlice.paper.paperId,
          currentSlice.unit.unitId,
        );
      case AttemptMode.fullPaper:
        await startFullPaper(currentSlice.paper.paperId);
      case AttemptMode.wrongRetry:
        final wrongByKey = {for (final w in wrongEntries) w.questionKey: w};
        final now = clock.nowUtc();
        final retryEntries = <WrongBookEntry>[];
        for (final slice in slicesSnapshot) {
          final pid = slice.paper.paperId;
          for (final q in slice.visibleQuestions) {
            final key = buildQuestionKey(pid, q.number);
            final existing = wrongByKey[key];
            if (existing != null) {
              retryEntries.add(existing);
            } else {
              retryEntries.add(
                WrongBookEntry(
                  questionKey: key,
                  paperId: pid,
                  unitId: slice.unit.unitId,
                  examType: slice.paper.examType,
                  year: slice.paper.year,
                  sectionKind: slice.unit.sectionKind,
                  questionNumber: q.number,
                  wrongCount: 1,
                  lastWrongAnswer: '',
                  lastWrongAtUtc: now,
                  status: WrongEntryStatus.active,
                  userNote: '',
                ),
              );
            }
          }
        }
        if (retryEntries.isNotEmpty) {
          await startWrongRetry(retryEntries);
        }
    }
  }

  void toggleTimerPause() {
    final session = activeSession;
    if (session == null ||
        session.isSubmitted ||
        session.attempt.timerMode == TimerMode.none) {
      return;
    }
    _pausedByNavigation = false;
    session.timerPaused = !session.timerPaused;
    if (session.timerPaused) {
      _stopTickTimer();
      unawaited(
        _repo.updateElapsedSeconds(
          session.attempt.id,
          session.elapsedSeconds,
          clock.nowUtc(),
        ),
      );
    } else {
      _startTickTimer();
    }
    _safeNotify();
  }

  /// 离开练习模块（切换侧栏）时暂停计时并落盘进度。
  void pauseForNavigation() {
    final session = activeSession;
    if (session == null || session.isSubmitted) return;
    unawaited(flushPendingSaves());
    if (session.attempt.timerMode == TimerMode.none || session.timerPaused) {
      return;
    }
    _pausedByNavigation = true;
    session.timerPaused = true;
    _stopTickTimer();
    unawaited(
      _repo.updateElapsedSeconds(
        session.attempt.id,
        session.elapsedSeconds,
        clock.nowUtc(),
      ),
    );
    _safeNotify();
  }

  /// 切回练习模块时恢复因切页而自动暂停的计时器。
  void resumeFromNavigation() {
    if (!_pausedByNavigation) return;
    _pausedByNavigation = false;
    final session = activeSession;
    if (session == null ||
        session.isSubmitted ||
        session.attempt.timerMode == TimerMode.none ||
        !session.timerPaused) {
      return;
    }
    session.timerPaused = false;
    _startTickTimer();
    _safeNotify();
  }

  Future<void> continueAfterTimeout() async {
    final session = activeSession;
    if (session == null || session.isSubmitted) return;
    session.timeoutDialogPending = false;
    session.timerPaused = false;
    final now = clock.nowUtc();
    session.attempt = PracticeAttempt(
      id: session.attempt.id,
      mode: session.attempt.mode,
      paperId: session.attempt.paperId,
      unitId: session.attempt.unitId,
      status: session.attempt.status,
      timerMode: TimerMode.stopwatch,
      timeLimitSeconds: null,
      elapsedSeconds: session.elapsedSeconds,
      objectiveScore: session.attempt.objectiveScore,
      objectiveMaxScore: session.attempt.objectiveMaxScore,
      subjectiveScore: session.attempt.subjectiveScore,
      subjectiveMaxScore: session.attempt.subjectiveMaxScore,
      totalObjectiveCount: session.attempt.totalObjectiveCount,
      correctObjectiveCount: session.attempt.correctObjectiveCount,
      startedAtUtc: session.attempt.startedAtUtc,
      updatedAtUtc: now,
      submittedAtUtc: session.attempt.submittedAtUtc,
    );
    await _repo.updateAttemptTimer(
      session.attempt.id,
      TimerMode.stopwatch,
      null,
      now,
    );
    _startTickTimer();
    _safeNotify();
  }

  Future<void> selectObjectiveOption(
    String questionKey,
    String unitId,
    String option,
  ) async {
    final session = activeSession;
    if (session == null || session.isSubmitted) return;
    final now = clock.nowUtc();
    final prev = session.answers[questionKey];
    final nextText = normalizeAnswerOption(option);

    // 新题型（除正误判断外）选项池中的字母在同一单元内互斥，改选时清空原题占位。
    final clearedOthers = <AttemptAnswer>[];
    if (nextText.isNotEmpty) {
      SessionUnitSlice? targetSlice;
      for (final slice in session.slices) {
        if (slice.unit.unitId != unitId) continue;
        final matchesQuestion = slice.unit.questions.any(
          (q) => buildQuestionKey(slice.paper.paperId, q.number) == questionKey,
        );
        if (matchesQuestion) {
          targetSlice = slice;
          break;
        }
      }
      if (targetSlice != null &&
          targetSlice.unit.sectionKind == SectionKind.partB &&
          targetSlice.unit.partBSubtype != PartBSubtype.trueFalse) {
        final paperId = targetSlice.paper.paperId;
        for (final q in targetSlice.unit.questions) {
          final otherKey = buildQuestionKey(paperId, q.number);
          if (otherKey == questionKey) continue;
          final otherAnswer = session.answers[otherKey];
          if (otherAnswer != null &&
              normalizeAnswerOption(otherAnswer.answerText) == nextText) {
            final cleared = AttemptAnswer(
              attemptId: session.attempt.id,
              questionKey: otherKey,
              unitId: unitId,
              answerText: '',
              isFlagged: otherAnswer.isFlagged,
              updatedAtUtc: now,
            );
            session.answers[otherKey] = cleared;
            clearedOthers.add(cleared);
          }
        }
      }
    }

    final updated = AttemptAnswer(
      attemptId: session.attempt.id,
      questionKey: questionKey,
      unitId: unitId,
      answerText: nextText,
      isFlagged: prev?.isFlagged ?? false,
      updatedAtUtc: now,
    );
    session.answers[questionKey] = updated;
    session.activeQuestionKey = questionKey;
    _safeNotify();
    for (final cleared in clearedOthers) {
      await _repo.upsertAnswer(
        attemptId: session.attempt.id,
        questionKey: cleared.questionKey,
        unitId: cleared.unitId,
        answerText: '',
        isFlagged: cleared.isFlagged,
        nowUtc: now,
      );
    }
    await _repo.upsertAnswer(
      attemptId: session.attempt.id,
      questionKey: questionKey,
      unitId: unitId,
      answerText: nextText,
      isFlagged: updated.isFlagged,
      nowUtc: now,
    );
  }

  Future<void> toggleFlag(String questionKey, String unitId) async {
    final session = activeSession;
    if (session == null) return;
    final now = clock.nowUtc();
    final prev = session.answers[questionKey];
    final nextFlag = !(prev?.isFlagged ?? false);
    session.answers[questionKey] = AttemptAnswer(
      attemptId: session.attempt.id,
      questionKey: questionKey,
      unitId: unitId,
      answerText: prev?.answerText ?? '',
      isFlagged: nextFlag,
      isCorrect: prev?.isCorrect,
      awardedScore: prev?.awardedScore,
      scoreSource: prev?.scoreSource,
      updatedAtUtc: now,
    );
    _safeNotify();
    await _repo.upsertAnswer(
      attemptId: session.attempt.id,
      questionKey: questionKey,
      unitId: unitId,
      answerText: prev?.answerText ?? '',
      isFlagged: nextFlag,
      nowUtc: now,
    );
  }

  void updateSubjectiveAnswer(String questionKey, String unitId, String text) {
    final session = activeSession;
    if (session == null || session.isSubmitted) return;
    final now = clock.nowUtc();
    final prev = session.answers[questionKey];
    session.answers[questionKey] = AttemptAnswer(
      attemptId: session.attempt.id,
      questionKey: questionKey,
      unitId: unitId,
      answerText: text,
      isFlagged: prev?.isFlagged ?? false,
      updatedAtUtc: now,
    );
    _pendingSubjective[questionKey] = (unitId: unitId, text: text);
    _subjectiveTimers[questionKey]?.cancel();
    _subjectiveTimers[questionKey] = Timer(
      const Duration(milliseconds: 800),
      () => unawaited(_flushSingleSubjective(questionKey)),
    );
  }

  Future<void> _flushSingleSubjective(String questionKey) async {
    _subjectiveTimers.remove(questionKey)?.cancel();
    final pending = _pendingSubjective.remove(questionKey);
    final session = activeSession;
    if (pending == null || session == null) return;
    final isFlagged = session.answers[questionKey]?.isFlagged ?? false;
    final writeFuture = _repo.upsertAnswer(
      attemptId: session.attempt.id,
      questionKey: questionKey,
      unitId: pending.unitId,
      answerText: pending.text,
      isFlagged: isFlagged,
      nowUtc: clock.nowUtc(),
    );
    _inFlightSubjectiveWrites.add(writeFuture);
    try {
      await writeFuture;
    } finally {
      _inFlightSubjectiveWrites.remove(writeFuture);
    }
  }

  Future<void> flushPendingSaves() async {
    final keys = _pendingSubjective.keys.toList(growable: false);
    for (final key in keys) {
      await _flushSingleSubjective(key);
    }
    while (_inFlightSubjectiveWrites.isNotEmpty) {
      await Future.wait(List<Future<void>>.from(_inFlightSubjectiveWrites));
    }
    await _scoreSaveChain.catchError((_) {});
  }

  Future<void> submitActiveAttempt() async {
    final session = activeSession;
    if (session == null || session.isSubmitted) return;
    _stopTickTimer();
    _pausedByNavigation = false;
    session.timeoutDialogPending = false;
    await flushPendingSaves();

    final now = clock.nowUtc();
    var earnedObj = 0.0;
    var correctCount = 0;
    final gradedAnswers = <AttemptAnswer>[];
    final wrongInputs = <WrongBookOutcomeInput>[];

    for (final slice in session.slices) {
      final pid = slice.paper.paperId;
      final result = gradeObjectiveQuestions(
        paperId: pid,
        questions: slice.visibleQuestions
            .map((q) => (unitId: slice.unit.unitId, question: q))
            .toList(growable: false),
        answersByQuestionKey: {
          for (final entry in session.answers.entries)
            entry.key: entry.value.answerText,
        },
      );
      earnedObj += result.earnedScore;
      correctCount += result.correctCount;

      for (final o in result.outcomes) {
        final prev = session.answers[o.questionKey];
        final isWrongRetrySkipped =
            session.attempt.mode == AttemptMode.wrongRetry &&
            o.selectedOption.trim().isEmpty;
        final graded = AttemptAnswer(
          attemptId: session.attempt.id,
          questionKey: o.questionKey,
          unitId: o.unitId,
          answerText: o.selectedOption,
          isFlagged: prev?.isFlagged ?? false,
          isCorrect: isWrongRetrySkipped ? null : o.isCorrect,
          awardedScore: isWrongRetrySkipped ? null : o.earnedPoints,
          scoreSource: isWrongRetrySkipped ? null : ScoreSource.auto,
          updatedAtUtc: now,
        );
        session.answers[o.questionKey] = graded;
        gradedAnswers.add(graded);

        wrongInputs.add((
          questionKey: o.questionKey,
          paperId: pid,
          unitId: o.unitId,
          examType: slice.paper.examType,
          year: slice.paper.year,
          sectionKind: slice.unit.sectionKind,
          questionNumber: o.questionNumber,
          selectedOption: o.selectedOption,
          isCorrect: o.isCorrect,
        ));
      }

      for (final subj in slice.visibleSubjectiveItems) {
        final key = buildQuestionKey(pid, subj.number);
        final prev = session.answers[key];
        if (prev != null) {
          gradedAnswers.add(prev);
        }
      }
    }

    final existingWrongMap = {
      for (final w in wrongEntries) w.questionKey: w,
    };
    final deltas = computeWrongBookDeltas(
      mode: session.attempt.mode,
      outcomes: wrongInputs,
      existing: existingWrongMap,
      nowUtc: now,
    );

    await _repo.submitAttempt(
      attemptId: session.attempt.id,
      elapsedSeconds: session.elapsedSeconds,
      objectiveScore: earnedObj,
      subjectiveScore: session.attempt.subjectiveMaxScore > 0 ? 0.0 : null,
      correctObjectiveCount: correctCount,
      gradedAnswers: gradedAnswers,
      nowUtc: now,
    );
    await _repo.upsertWrongBookEntries(
      deltas.map((d) => d.entry).toList(growable: false),
    );

    session.attempt = PracticeAttempt(
      id: session.attempt.id,
      mode: session.attempt.mode,
      paperId: session.attempt.paperId,
      unitId: session.attempt.unitId,
      status: AttemptStatus.submitted,
      timerMode: session.attempt.timerMode,
      timeLimitSeconds: session.attempt.timeLimitSeconds,
      elapsedSeconds: session.elapsedSeconds,
      objectiveScore: earnedObj,
      objectiveMaxScore: session.attempt.objectiveMaxScore,
      subjectiveScore: session.attempt.subjectiveMaxScore > 0 ? 0.0 : null,
      subjectiveMaxScore: session.attempt.subjectiveMaxScore,
      totalObjectiveCount: session.attempt.totalObjectiveCount,
      correctObjectiveCount: correctCount,
      startedAtUtc: session.attempt.startedAtUtc,
      updatedAtUtc: now,
      submittedAtUtc: now,
    );
    session.lookupEnabled = settings.lookupInReviewMode;

    await _reloadOverviewData();
    await _notifyAttemptSubmitted(now);
    _safeNotify();
    unawaited(_preloadCachedAiForSession(session.slices, session.answers));
  }

  Future<void> _notifyAttemptSubmitted(DateTime nowUtc) async {
    final callback = onAttemptSubmitted;
    if (callback == null) return;
    try {
      await callback(nowUtc.toLocal());
    } catch (err, stack) {
      debugPrint('onAttemptSubmitted: $err\n$stack');
    }
  }

  Future<void> setManualSubjectiveScore(
    String questionKey,
    String unitId,
    double score,
    double maxScore,
  ) async {
    await _saveSubjectiveScore(
      questionKey: questionKey,
      unitId: unitId,
      score: score,
      maxScore: maxScore,
      source: ScoreSource.self,
    );
  }

  Future<void> adoptAiSuggestedScore(
    String questionKey,
    String unitId,
    double score,
    double maxScore,
  ) async {
    await _saveSubjectiveScore(
      questionKey: questionKey,
      unitId: unitId,
      score: score,
      maxScore: maxScore,
      source: ScoreSource.ai,
    );
  }

  Future<void> _scoreSaveChain = Future<void>.value();

  Future<void> _saveSubjectiveScore({
    required String questionKey,
    required String unitId,
    required double score,
    required double maxScore,
    required ScoreSource source,
  }) {
    final session = activeSession;
    if (session == null) return Future<void>.value();
    final attemptId = session.attempt.id;
    final clamped = clampSubjectiveScore(score, maxScore);
    final now = clock.nowUtc();
    final prev = session.answers[questionKey];
    session.answers[questionKey] = AttemptAnswer(
      attemptId: attemptId,
      questionKey: questionKey,
      unitId: unitId,
      answerText: prev?.answerText ?? '',
      isFlagged: prev?.isFlagged ?? false,
      isCorrect: prev?.isCorrect,
      awardedScore: clamped,
      scoreSource: source,
      updatedAtUtc: now,
    );
    _safeNotify();

    final writeFuture = _scoreSaveChain.catchError((_) {}).then((_) async {
      final updatedAttempt = await _repo.updateSubjectiveScore(
        attemptId: attemptId,
        questionKey: questionKey,
        unitId: unitId,
        score: clamped,
        source: source,
        nowUtc: now,
      );
      if (updatedAttempt != null && activeSession?.attempt.id == attemptId) {
        activeSession!.attempt = updatedAttempt;
      }
      await _reloadOverviewData();
      _safeNotify();
    });
    _scoreSaveChain = writeFuture;
    return writeFuture;
  }

  Future<void> toggleWrongBookStatus(String questionKey) async {
    WrongBookEntry? target;
    for (final e in wrongEntries) {
      if (e.questionKey == questionKey) {
        target = e;
        break;
      }
    }
    if (target == null) return;
    final nextStatus = target.status == WrongEntryStatus.active
        ? WrongEntryStatus.mastered
        : WrongEntryStatus.active;
    await _repo.setWrongBookStatus(questionKey, nextStatus, clock.nowUtc());
    await _reloadOverviewData();
    _safeNotify();
  }

  Future<void> updateWrongBookNote(String questionKey, String note) async {
    await _repo.updateWrongBookNote(questionKey, note);
    await _reloadOverviewData();
    _safeNotify();
  }

  Future<void> requestObjectiveAiExplanation(
    ObjectiveExplainRequest request, {
    bool forceRefresh = false,
  }) async {
    final qKey = request.questionKey;
    if (aiLoadingKeys.contains(qKey)) return;
    final gen = _sessionGeneration;
    aiLoadingKeys.add(qKey);
    aiStreamingByKey.remove(qKey);
    aiErrorsByKey.remove(qKey);
    _safeNotify();

    try {
      final modelName = await _ai.activeModelName();
      final cacheKey = _objectiveExplainCacheKey(
        qKey,
        modelName,
        request.userOption,
      );
      if (!forceRefresh) {
        final cached = await _repo.loadAiExplanation(cacheKey);
        if (cached != null) {
          if (gen == _sessionGeneration) {
            aiResultsByKey[qKey] = cached;
          }
          return;
        }
      }
      final res = await _ai.explainObjective(
        request,
        onPartial: (partial) {
          if (_disposed || gen != _sessionGeneration) return;
          aiStreamingByKey[qKey] = partial;
          _scheduleAiStreamNotify();
        },
      );
      if (gen == _sessionGeneration) {
        _flushAiStreamNotify();
      }
      final rec = AiExplanationRecord(
        cacheKey: _objectiveExplainCacheKey(
          qKey,
          res.modelName,
          request.userOption,
        ),
        kind: 'objectiveExplain',
        questionKey: qKey,
        modelName: res.modelName,
        contentMarkdown: res.contentMarkdown,
        createdAtUtc: clock.nowUtc(),
      );
      await _repo.saveAiExplanation(rec);
      if (gen == _sessionGeneration) {
        aiResultsByKey[qKey] = rec;
      }
    } on PracticeAiException catch (e) {
      if (gen == _sessionGeneration) {
        aiErrorsByKey[qKey] = (
          message: e.message,
          isConfigMissing: e.isConfigMissing,
        );
      }
    } catch (e) {
      if (gen == _sessionGeneration) {
        aiErrorsByKey[qKey] = (message: 'AI 讲题失败：$e', isConfigMissing: false);
      }
    } finally {
      _cancelAiStreamNotify();
      if (gen == _sessionGeneration) {
        aiLoadingKeys.remove(qKey);
        aiStreamingByKey.remove(qKey);
        _safeNotify();
      }
    }
  }

  Future<void> requestSubjectiveAiGrading(
    SubjectiveGradeRequest request, {
    bool forceRefresh = false,
  }) async {
    final qKey = request.questionKey;
    if (aiLoadingKeys.contains(qKey)) return;
    if (request.userAnswer.trim().isEmpty) {
      aiErrorsByKey[qKey] = (
        message: '请先输入作答内容后再进行 AI 批改。',
        isConfigMissing: false,
      );
      _safeNotify();
      return;
    }

    final gen = _sessionGeneration;
    aiLoadingKeys.add(qKey);
    aiErrorsByKey.remove(qKey);
    _safeNotify();

    try {
      final modelName = await _ai.activeModelName();
      final hash = sha256Hex(request.userAnswer.trim());
      final cacheKey = 'grade:$qKey:$hash:$modelName';
      if (!forceRefresh) {
        final cached = await _repo.loadAiExplanation(cacheKey);
        if (cached != null) {
          if (gen == _sessionGeneration) {
            aiResultsByKey[qKey] = cached;
          }
          return;
        }
      }
      final res = await _ai.gradeSubjective(request);
      final rec = AiExplanationRecord(
        cacheKey: 'grade:$qKey:$hash:${res.modelName}',
        kind: 'subjectiveGrade',
        questionKey: qKey,
        modelName: res.modelName,
        contentMarkdown: res.contentMarkdown,
        suggestedScore: res.suggestedScore,
        createdAtUtc: clock.nowUtc(),
      );
      await _repo.saveAiExplanation(rec);
      if (gen == _sessionGeneration) {
        aiResultsByKey[qKey] = rec;
      }
    } on PracticeAiException catch (e) {
      if (gen == _sessionGeneration) {
        aiErrorsByKey[qKey] = (
          message: e.message,
          isConfigMissing: e.isConfigMissing,
        );
      }
    } catch (e) {
      if (gen == _sessionGeneration) {
        aiErrorsByKey[qKey] = (message: 'AI 批改失败：$e', isConfigMissing: false);
      }
    } finally {
      if (gen == _sessionGeneration) {
        aiLoadingKeys.remove(qKey);
        _safeNotify();
      }
    }
  }

  bool existsPaperPdf(String relativePath) {
    return _pdf.existsPdf(
      sourceRootDir: settings.sourcePdfDir,
      relativePath: relativePath,
    );
  }

  Future<PdfLaunchResult> openPaperPdf(String relativePath) {
    return _pdf.openPdf(
      sourceRootDir: settings.sourcePdfDir,
      relativePath: relativePath,
    );
  }

  Future<void> deleteAttempt(int attemptId) async {
    await _repo.deleteAttempt(attemptId);
    await _reloadOverviewData();
    _safeNotify();
  }

  Future<void> updateSettings(PracticeSettings next) async {
    settings = next;
    await _repo.saveSettings(next);
    _safeNotify();
  }

  Future<void> clearAiCache() async {
    await _repo.clearAiCache();
    aiStreamingByKey.clear();
    aiResultsByKey.clear();
    _safeNotify();
  }

  Future<String> exportAllData() => _repo.exportAllData();

  Future<void> importAllData(String raw) async {
    // 先校验备份格式，无效时保持当前会话和内存状态不受破坏。
    PracticeBackupDocument.fromRaw(raw);
    await flushPendingSaves();
    await _repo.importAllData(raw);
    _sessionGeneration++;
    _stopTickTimer();
    _cancelSubjectiveTimers();
    activeSession = null;
    aiStreamingByKey.clear();
    aiResultsByKey.clear();
    aiErrorsByKey.clear();
    settings = await _repo.loadSettings();
    await _reloadOverviewData();
    _safeNotify();
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> _flushBeforeClose() async {
    final session = activeSession;
    try {
      await flushPendingSaves();
      if (session != null && !session.isSubmitted) {
        await _repo.updateElapsedSeconds(
          session.attempt.id,
          session.elapsedSeconds,
          clock.nowUtc(),
        );
      }
    } catch (_) {
      // 应用关闭阶段尽最大努力落盘，忽略数据库已关闭等异常。
    } finally {
      await _db.close();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _stopTickTimer();
    _cancelAiStreamNotify();
    sessionElapsedSeconds.dispose();
    _ai.dispose();
    unawaited(_flushBeforeClose());
    super.dispose();
  }
}
