import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../models.dart';
import '../reading/application/reading_controller.dart';
import '../reading/domain/models.dart' show ReadingSourceType;
import '../services/app_logger.dart';
import '../services/listening_progress_service.dart';
import '../services/word_lookup_service.dart';
import '../state/app_state.dart';
import '../study_playback.dart';
import '../theme.dart';
import '../utils.dart';
import '../vocabulary/application/vocabulary_controller.dart';
import '../widgets/study_word_popover.dart';

bool shouldShowStudyBackToTop(Iterable<ItemPosition> positions) {
  if (positions.isEmpty) return false;
  for (final pos in positions) {
    if (pos.index == 0) {
      return pos.itemLeadingEdge < -0.05;
    }
  }
  return true;
}

class StudyScreen extends StatefulWidget {
  const StudyScreen({super.key, this.episode, this.wordLookupService});

  final Episode? episode;
  final WordLookupService? wordLookupService;

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  static const _speeds = studySpeeds;

  final ItemScrollController _scroll = ItemScrollController();
  final ItemPositionsListener _itemPositions = ItemPositionsListener.create();
  final ValueNotifier<bool> _showBackToTop = ValueNotifier(false);
  final GlobalKey _listStackKey = GlobalKey();
  final ValueNotifier<Duration> _position = ValueNotifier(Duration.zero);
  final ValueNotifier<int> _positionSeconds = ValueNotifier(0);
  final ValueNotifier<Duration> _duration = ValueNotifier(Duration.zero);
  final ValueNotifier<bool> _playing = ValueNotifier(false);
  final ValueNotifier<bool> _ready = ValueNotifier(false);
  final ValueNotifier<int> _active = ValueNotifier(0);
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  final Map<int, BlindRevealStage> _revealStages = {};
  final Set<int> _starred = {};
  List<int>? _cachedSortedStarred;
  List<int>? _cachedVisibleIndices;

  late final AppState _app;
  late final VocabularyController _vocab;
  late final WordLookupService _wordLookupService;
  late final bool _ownsWordLookupService;
  Player? _player;
  Episode? _episode;
  List<Sentence>? _sentences;
  String? _loadError;
  String? _audioError;
  bool _disposed = false;
  bool _dragging = false;
  bool _progressLoaded = false;
  bool _progressDirty = false;
  bool _switchingAudio = false;
  bool _switchingEpisode = false;
  Widget? _frozenListArea;
  int _loadSeq = 0;

  double _rate = 1.0;
  int? _loopIndex;
  int? _stopAfterIndex;
  int? _holdActiveIndex;
  bool _stopAfterArmed = false;
  bool _preSeekInTailWindow = false;
  DateTime? _stopAfterStartedAt;
  DateTime? _lastLoopSeek;
  DateTime? _lastJumpSeek;
  int? _pendingJumpTarget;
  bool _pausedAtSentenceEnd = false;
  int? _playbackLastIndex;

  StudyMode _mode = StudyMode.en;
  bool _sentenceBySentence = false;
  bool _autoFollow = true;
  bool _onlyStarred = false;

  int _maxReachedIndex = 0;
  bool _completed = false;
  int _savedListenedSeconds = 0;
  int _pendingListenedSeconds = 0;
  Timer? _listenTimer;
  int _ticksSinceSave = 0;
  bool _audioBuffering = false;
  Duration? _lastListenPosition;

  bool _wordLookupEnabled = true;
  int? _lookupLineIndex;
  int? _lookupTokenIndex;
  String? _lookupQuery;
  Offset? _lookupAnchorGlobal;
  bool _lookupPinned = false;
  bool _lookupLoading = false;
  WordLookupResult? _lookupResult;
  String? _lookupError;
  bool _lookupCanRetry = false;
  bool _lookupSaved = false;
  bool _lookupSaving = false;
  int _lookupRequestSeq = 0;
  Timer? _hoverOpenTimer;
  Timer? _hoverCloseTimer;
  bool _pointerOverPopover = false;

  @override
  void initState() {
    super.initState();
    _app = context.read<AppState>();
    _vocab = context.read<VocabularyController>();
    _ownsWordLookupService = widget.wordLookupService == null;
    _wordLookupService =
        widget.wordLookupService ??
        WordLookupService(localLookup: _vocab.lookupWordByCandidates);
    _mode = _app.preferences.mode;
    _rate = _app.preferences.speed;
    _sentenceBySentence = _app.preferences.sentenceBySentence;
    _autoFollow = _app.preferences.autoFollow;
    _beginEpisodeLoad(widget.episode ?? _app.activeEpisode, initial: true);
    _itemPositions.itemPositions.addListener(_onItemPositionsChanged);
    HardwareKeyboard.instance.addHandler(_onHardwareKey);
  }

  @override
  void didUpdateWidget(covariant StudyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextEpisode = widget.episode ?? _app.activeEpisode;
    if (nextEpisode?.dirPath != _episode?.dirPath) {
      _flushProgressDeferred();
      _beginEpisodeLoad(nextEpisode, initial: false);
    }
  }

  void _resetEpisodeState(Episode? nextEpisode) {
    _stopListenTimer();
    _audioBuffering = false;
    _lastListenPosition = null;
    _hoverOpenTimer?.cancel();
    _hoverCloseTimer?.cancel();
    _lookupRequestSeq++;

    _episode = nextEpisode;
    _loadError = null;
    _audioError = null;
    _ready.value = false;
    _playing.value = false;
    _dragging = false;
    _progressLoaded = false;
    _progressDirty = false;

    _loopIndex = null;
    _stopAfterIndex = null;
    _stopAfterArmed = false;
    _stopAfterStartedAt = null;
    _holdActiveIndex = null;
    _preSeekInTailWindow = false;
    _lastLoopSeek = null;
    _lastJumpSeek = null;
    _pendingJumpTarget = null;
    _pausedAtSentenceEnd = false;
    _playbackLastIndex = null;

    _onlyStarred = false;
    _revealStages.clear();
    _starred.clear();
    _invalidateIndexCaches();
    _maxReachedIndex = 0;
    _completed = false;
    _savedListenedSeconds = 0;
    _pendingListenedSeconds = 0;
    _showBackToTop.value = false;

    _lookupLineIndex = null;
    _lookupTokenIndex = null;
    _lookupQuery = null;
    _lookupAnchorGlobal = null;
    _lookupPinned = false;
    _lookupLoading = false;
    _lookupResult = null;
    _lookupError = null;
    _lookupCanRetry = false;
    _lookupSaved = false;
    _lookupSaving = false;
    _pointerOverPopover = false;
  }

  void _beginEpisodeLoad(Episode? episode, {required bool initial}) {
    final seq = ++_loadSeq;
    _stopListenTimer();
    _hoverOpenTimer?.cancel();
    _hoverCloseTimer?.cancel();
    _lookupRequestSeq++;

    if (episode == null) {
      _resetEpisodeState(null);
      _switchingEpisode = false;
      _sentences = null;
      _loadError = '没有选中的精听内容';
      if (_player != null) {
        _switchingAudio = true;
        unawaited(_stopPlayerSafely(seq));
      }
      return;
    }

    if (!initial && _player != null) {
      _switchingAudio = true;
      unawaited(_player!.pause().catchError((_) {}));
    }

    if (initial) {
      _resetEpisodeState(episode);
      _switchingEpisode = false;
      final cached = episode.cachedSentences;
      if (cached != null) {
        final restore = _applyLoadedSentences(episode, cached);
        _scheduleScrollRestore(restore.index, seq, forceJump: false);
        _scheduleAudioOpen(episode, seq, restore.ms);
        return;
      }
      _sentences = null;
      unawaited(_loadSentencesAsync(episode, seq, forceJump: false));
      return;
    }

    // 侧栏切换分集时，首帧仅更新侧栏选中态、点击水波纹与精听页标题，
    // 下一帧再切换句子列表与音频，避免点击反馈掉帧卡顿。
    _episode = episode;
    _loadError = null;
    if (episode.audioPath != null) {
      _audioError = null;
    }
    _ready.value = false;
    _playing.value = false;
    _dragging = false;
    _progressLoaded = false;
    _progressDirty = false;
    _switchingEpisode = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed || !mounted || _loadSeq != seq) return;
      final cached = episode.cachedSentences;
      if (cached != null) {
        late final ({int index, int ms}) restore;
        setState(() {
          _resetEpisodeState(episode);
          _switchingEpisode = false;
          restore = _applyLoadedSentences(episode, cached);
        });
        _scheduleScrollRestore(restore.index, seq, forceJump: true);
        _scheduleAudioOpen(episode, seq, restore.ms);
        return;
      }
      unawaited(_loadSentencesAsync(episode, seq, forceJump: true));
    });
  }

  Future<void> _loadSentencesAsync(
    Episode episode,
    int seq, {
    required bool forceJump,
  }) async {
    List<Sentence> sentences;
    try {
      sentences = await episode.loadSentences();
    } catch (error) {
      if (_disposed || !mounted || _loadSeq != seq) return;
      setState(() {
        _switchingEpisode = false;
        _loadError = '读取句子失败：$error';
      });
      return;
    }
    if (_disposed || !mounted || _loadSeq != seq) return;

    late final ({int index, int ms}) restore;
    setState(() {
      if (_switchingEpisode) {
        _resetEpisodeState(episode);
        _switchingEpisode = false;
      }
      restore = _applyLoadedSentences(episode, sentences);
    });
    _scheduleScrollRestore(restore.index, seq, forceJump: forceJump);
    _scheduleAudioOpen(episode, seq, restore.ms);
  }

  ({int index, int ms}) _applyLoadedSentences(
    Episode episode,
    List<Sentence> sentences,
  ) {
    final fallbackDuration = sentences.isNotEmpty
        ? sentences.last.endTime
        : Duration.zero;
    final saved = _app.progressForEpisode(episode.dirPath);
    final validStars = <int>{
      for (final index in saved?.starredIndices ?? const <int>{})
        if (index >= 0 && index < sentences.length) index,
    };
    final maxAllowedIndex = sentences.isEmpty ? 0 : sentences.length - 1;
    final maxReached = (saved?.maxReachedIndex ?? 0).clamp(0, maxAllowedIndex);
    final wasCompleted = saved?.completed ?? false;
    final totalMs = fallbackDuration.inMilliseconds;

    var restoreMs = saved?.positionMs ?? 0;
    if (totalMs > 0) {
      restoreMs = restoreMs.clamp(0, totalMs);
    }
    var restoreIndex = sentences.isEmpty
        ? 0
        : (restoreMs > 0
              ? sentenceIndexFor(Duration(milliseconds: restoreMs), sentences)
              : (saved?.activeSentenceIndex ?? 0).clamp(0, maxAllowedIndex));

    // 已听完且进度停在片尾 2 秒内时，下次从第 1 句开始重听，保留已听完与收藏记录。
    if (wasCompleted && totalMs > 0 && restoreMs >= totalMs - 2000) {
      restoreMs = 0;
      restoreIndex = 0;
    }

    _sentences = sentences;
    _starred
      ..clear()
      ..addAll(validStars);
    _invalidateIndexCaches();
    _maxReachedIndex = maxReached;
    _completed = wasCompleted;
    _savedListenedSeconds = saved?.listenedSeconds ?? 0;
    _progressLoaded = true;
    _progressDirty = false;
    _duration.value = fallbackDuration;
    _setPosition(Duration(milliseconds: restoreMs), force: true);
    _active.value = restoreIndex;
    _holdActiveIndex = restoreIndex > 0 ? restoreIndex : null;
    return (index: restoreIndex, ms: restoreMs);
  }

  bool _isAlreadyAtTop() {
    final positions = _itemPositions.itemPositions.value;
    if (positions.isEmpty) return true;
    for (final pos in positions) {
      if (pos.index == 0) {
        return pos.itemLeadingEdge >= -0.01;
      }
    }
    return false;
  }

  void _scheduleScrollRestore(
    int restoreIndex,
    int seq, {
    required bool forceJump,
  }) {
    if (restoreIndex <= 0 && (!forceJump || _isAlreadyAtTop())) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed || !mounted || _loadSeq != seq) return;
      if (restoreIndex <= 0 && _isAlreadyAtTop()) return;
      _scrollToRaw(
        restoreIndex,
        jump: true,
        alignment: restoreIndex > 0 ? 0.28 : 0.0,
      );
    });
  }

  void _scheduleAudioOpen(Episode episode, int seq, int restoreMs) {
    final audioPath = episode.audioPath;
    if (audioPath == null) {
      _audioError = '这一集没有找到音频文件（audio.*），只能阅读文本。';
      if (_player != null) {
        _switchingAudio = true;
        unawaited(_stopPlayerSafely(seq));
      }
      return;
    }
    // 等侧栏点击反馈与文本首帧完成绘制后再初始化/切换底层音频，避免阻塞点击动画。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed || !mounted || _loadSeq != seq) return;
      unawaited(_openAudio(audioPath, seq, restoreMs));
    });
  }

  Future<void> _stopPlayerSafely(int seq) async {
    final player = _player;
    if (player == null) return;
    try {
      await player.stop();
    } catch (_) {
      // 忽略切集停止时的非致命异常。
    } finally {
      if (_loadSeq == seq) {
        _switchingAudio = false;
      }
    }
  }

  Player? _ensurePlayer() {
    final existing = _player;
    if (existing != null) return existing;
    Player player;
    try {
      player = Player();
    } catch (error, stack) {
      AppLogger.write('StudyScreen.player', error, stack);
      if (mounted) {
        setState(() => _audioError = '无法初始化音频播放器：$error');
      }
      return null;
    }
    if (_disposed) {
      player.dispose().ignore();
      return null;
    }
    _player = player;
    _subscriptions.add(player.stream.position.listen(_onPosition));
    _subscriptions.add(
      player.stream.duration.listen((value) {
        if (_disposed || _switchingAudio) return;
        if (value > Duration.zero) _duration.value = value;
      }),
    );
    _subscriptions.add(
      player.stream.playing.listen((value) {
        if (_disposed || !_ready.value) return;
        _playing.value = value;
        if (value) {
          _startListenTimer();
        } else {
          _stopListenTimer();
          unawaited(_flushProgress());
        }
      }),
    );
    _subscriptions.add(
      player.stream.buffering.listen((value) {
        if (_disposed || !_ready.value) return;
        _audioBuffering = value;
        if (value) {
          _stopListenTimer();
        } else if (_playing.value) {
          _startListenTimer();
        }
      }),
    );
    _subscriptions.add(
      player.stream.completed.listen((completed) {
        if (_disposed || !_ready.value || !completed) return;
        _onPlaybackCompleted();
      }),
    );
    _subscriptions.add(
      player.stream.error.listen((message) {
        AppLogger.write('StudyScreen.audio', message);
        if (!_disposed && mounted) {
          _audioBuffering = false;
          _playing.value = false;
          _ready.value = false;
          _stopListenTimer();
          setState(() => _audioError = '播放出错：$message');
        }
      }),
    );
    return player;
  }

  Future<void> _openAudio(String audioPath, int seq, int restoreMs) async {
    final player = _ensurePlayer();
    if (player == null || _disposed || !mounted || _loadSeq != seq) return;

    _switchingAudio = true;
    _audioBuffering = false;
    try {
      await player.open(Media(audioPath), play: false);
      if (_disposed || _loadSeq != seq) return;
      _switchingAudio = false;
      await player.setRate(_rate);
      if (_disposed || _loadSeq != seq) return;
      final duration = player.state.duration;
      if (duration > Duration.zero) _duration.value = duration;
      if (restoreMs > 0) {
        final clampedRestore = duration > Duration.zero
            ? restoreMs.clamp(0, duration.inMilliseconds)
            : restoreMs;
        await player.seek(Duration(milliseconds: clampedRestore));
        if (_disposed || _loadSeq != seq) return;
        _setPosition(Duration(milliseconds: clampedRestore), force: true);
      }
      if (!_disposed && mounted && _loadSeq == seq) {
        _ready.value = true;
      }
    } catch (error, stack) {
      if (_loadSeq == seq) {
        _switchingAudio = false;
      }
      AppLogger.write('StudyScreen.loadAudio', error, stack);
      if (!_disposed && mounted && _loadSeq == seq) {
        setState(() => _audioError = '无法加载音频：$error');
      }
    }
  }

  Future<void> _retryAudio() async {
    final audioPath = _episode?.audioPath;
    if (audioPath == null) return;
    final seq = _loadSeq;
    setState(() {
      _audioError = null;
      _audioBuffering = false;
      _ready.value = false;
    });
    await _openAudio(audioPath, seq, _position.value.inMilliseconds);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onHardwareKey);
    _itemPositions.itemPositions.removeListener(_onItemPositionsChanged);
    _disposed = true;
    _listenTimer?.cancel();
    _hoverOpenTimer?.cancel();
    _hoverCloseTimer?.cancel();
    if (_ownsWordLookupService) {
      _wordLookupService.dispose();
    }
    _flushProgressDeferred();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_player?.dispose());
    _position.dispose();
    _positionSeconds.dispose();
    _duration.dispose();
    _playing.dispose();
    _ready.dispose();
    _active.dispose();
    _showBackToTop.dispose();
    super.dispose();
  }

  void _invalidateIndexCaches() {
    _cachedSortedStarred = null;
    _cachedVisibleIndices = null;
  }

  void _setPosition(Duration value, {bool force = false}) {
    if (force || (value - _position.value).inMilliseconds.abs() >= 80) {
      _position.value = value;
    }
    final seconds = value.inSeconds;
    if (_positionSeconds.value != seconds) {
      _positionSeconds.value = seconds;
    }
  }

  void _onItemPositionsChanged() {
    if (_disposed) return;
    final next = shouldShowStudyBackToTop(_itemPositions.itemPositions.value);
    if (_showBackToTop.value != next) {
      _showBackToTop.value = next;
    }
  }

  void _startListenTimer() {
    if (_listenTimer != null) return;
    _lastListenPosition = _position.value;
    _listenTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      final current = _position.value;
      final counted = shouldCountListeningTick(
        playing: _playing.value,
        dragging: _dragging,
        buffering: _audioBuffering,
        position: current,
        previousPosition: _lastListenPosition,
      );
      _lastListenPosition = current;
      if (_disposed || !counted) return;
      _pendingListenedSeconds += 1;
      _progressDirty = true;
      _ticksSinceSave += 1;
      if (_ticksSinceSave >= 5) {
        _ticksSinceSave = 0;
        unawaited(_flushProgress());
      }
    });
  }

  void _stopListenTimer() {
    _listenTimer?.cancel();
    _listenTimer = null;
    _lastListenPosition = null;
    _ticksSinceSave = 0;
  }

  ({String dirPath, EpisodeProgress progress, int deltaSeconds})?
  _takeProgressSnapshot({bool force = false}) {
    final episode = _episode;
    final sentences = _sentences;
    if (episode == null || sentences == null || !_progressLoaded) return null;
    if (!force && !_progressDirty && _pendingListenedSeconds == 0) {
      return null;
    }
    if (!force &&
        _pendingListenedSeconds == 0 &&
        _position.value == Duration.zero &&
        _active.value == 0 &&
        _maxReachedIndex == 0 &&
        !_completed &&
        _starred.isEmpty) {
      return null;
    }

    final deltaSeconds = _pendingListenedSeconds;
    _pendingListenedSeconds = 0;
    _progressDirty = false;
    _savedListenedSeconds += deltaSeconds;

    final next = EpisodeProgress(
      positionMs: _position.value.inMilliseconds,
      durationMs: _duration.value.inMilliseconds,
      activeSentenceIndex: _active.value.clamp(
        0,
        sentences.isEmpty ? 0 : sentences.length - 1,
      ),
      totalSentences: sentences.length,
      maxReachedIndex: _maxReachedIndex,
      starredIndices: Set<int>.unmodifiable(_starred),
      listenedSeconds: _savedListenedSeconds,
      completed: _completed,
      lastStudiedAt: DateTime.now(),
    );
    return (
      dirPath: episode.dirPath,
      progress: next,
      deltaSeconds: deltaSeconds,
    );
  }

  void _flushProgressDeferred() {
    final snapshot = _takeProgressSnapshot();
    if (snapshot == null) return;
    // dispose / didUpdateWidget 期间组件树处于锁定状态，延后到微任务再通知与落盘。
    Future<void>.microtask(() {
      unawaited(
        _app.saveEpisodeProgress(
          snapshot.dirPath,
          snapshot.progress,
          addListenedSeconds: snapshot.deltaSeconds,
        ),
      );
    });
  }

  Future<void> _flushProgress({bool force = false}) async {
    final snapshot = _takeProgressSnapshot(force: force);
    if (snapshot == null) return;
    await _app.saveEpisodeProgress(
      snapshot.dirPath,
      snapshot.progress,
      addListenedSeconds: snapshot.deltaSeconds,
    );
  }

  void _recordReached(int index) {
    final sentences = _sentences;
    if (sentences == null || sentences.isEmpty) return;
    final clamped = index.clamp(0, sentences.length - 1);
    if (clamped > _maxReachedIndex) {
      _maxReachedIndex = clamped;
      _progressDirty = true;
    }
    if (clamped == sentences.length - 1 && _playing.value) {
      if (!_completed) {
        _completed = true;
        _progressDirty = true;
      }
    }
  }

  void _onPlaybackCompleted() {
    final sentences = _sentences;
    _stopListenTimer();
    _holdActiveIndex = sentences != null && sentences.isNotEmpty
        ? sentences.length - 1
        : 0;
    _stopAfterIndex = null;
    _stopAfterArmed = false;
    _pausedAtSentenceEnd = true;
    _playbackLastIndex = _holdActiveIndex;
    if (sentences != null && sentences.isNotEmpty) {
      _maxReachedIndex = sentences.length - 1;
      _active.value = sentences.length - 1;
    }
    _completed = true;
    _progressDirty = true;
    if (_duration.value > Duration.zero) {
      _setPosition(_duration.value, force: true);
    }
    unawaited(_flushProgress(force: true));
    if (mounted) setState(() {});
  }

  List<int>? get _restrictedStarredIndices {
    if (!_onlyStarred || _starred.isEmpty) return null;
    return _cachedSortedStarred ??= List<int>.unmodifiable(
      _starred.toList()..sort(),
    );
  }

  List<int> _visibleIndices(List<Sentence> sentences) {
    final cached = _cachedVisibleIndices;
    if (cached != null) return cached;
    final built = !_onlyStarred
        ? List<int>.generate(sentences.length, (i) => i, growable: false)
        : List<int>.unmodifiable([
            for (var i = 0; i < sentences.length; i++)
              if (_starred.contains(i)) i,
          ]);
    _cachedVisibleIndices = built;
    return built;
  }

  void _onPosition(Duration position) {
    if (_disposed || !_ready.value) return;

    final sentences = _sentences;
    // 暂停并锁定当前句时，忽略尾帧微小的越界回调，防止高亮和时钟抖动。
    if (!_dragging && !(!_playing.value && _holdActiveIndex != null)) {
      _setPosition(position);
    }
    if (sentences == null || sentences.isEmpty) return;

    final stopAfter = _stopAfterIndex;
    if (stopAfter != null &&
        stopAfter >= 0 &&
        stopAfter < sentences.length &&
        !_stopAfterArmed) {
      final target = sentences[stopAfter];
      final start = target.startTime;
      final end = target.endTime;
      // 正常进入目标句内立即武装；若极短句首次采样已到句尾且非点击前旧位置，也及时武装。
      if (position >= start - const Duration(milliseconds: 150) &&
          position < end) {
        _stopAfterArmed = true;
      } else if (position >= end &&
          position <= end + const Duration(milliseconds: 600)) {
        final startedAt = _stopAfterStartedAt;
        final elapsedMs = startedAt == null
            ? 0
            : DateTime.now().difference(startedAt).inMilliseconds;
        if (!_preSeekInTailWindow || elapsedMs >= 220) {
          _stopAfterArmed = true;
        }
      }
    }

    final decision = decidePlayback(
      position: position,
      sentences: sentences,
      loopIndex: _loopIndex,
      stopAfterIndex: _stopAfterIndex,
      holdIndex: _holdActiveIndex,
      stopAfterArmed: _stopAfterArmed,
      sentenceBySentence: _sentenceBySentence,
      lastActiveIndex: _playbackLastIndex ?? _active.value,
      restrictedIndices: _restrictedStarredIndices,
    );

    if (decision.activeIndex != _active.value) {
      _active.value = decision.activeIndex;
      if (_playing.value) {
        _playbackLastIndex = decision.activeIndex;
        _recordReached(decision.activeIndex);
        if (_autoFollow && !_dragging) {
          _scrollToRaw(decision.activeIndex);
        }
      }
    } else if (_playing.value && _holdActiveIndex == null) {
      _playbackLastIndex = decision.activeIndex;
      _recordReached(decision.activeIndex);
    }

    final loopTarget = decision.loopSeekTo;
    if (loopTarget != null) {
      final now = DateTime.now();
      if (_lastLoopSeek == null ||
          now.difference(_lastLoopSeek!) > const Duration(milliseconds: 400)) {
        _lastLoopSeek = now;
        _player?.seek(loopTarget);
        _setPosition(loopTarget, force: true);
      }
    }

    final jumpTarget = decision.jumpToIndex;
    if (jumpTarget != null && jumpTarget < sentences.length) {
      final now = DateTime.now();
      if (_pendingJumpTarget != jumpTarget ||
          _lastJumpSeek == null ||
          now.difference(_lastJumpSeek!) > const Duration(milliseconds: 450)) {
        _pendingJumpTarget = jumpTarget;
        _lastJumpSeek = now;
        final targetStart = sentences[jumpTarget].startTime;
        _playbackLastIndex = jumpTarget;
        _active.value = jumpTarget;
        _setPosition(targetStart, force: true);
        _player?.seek(targetStart);
        if (_autoFollow && !_dragging) {
          _scrollToRaw(jumpTarget);
        }
      }
    }

    if (decision.pause) {
      _holdActiveIndex = decision.activeIndex;
      _pausedAtSentenceEnd = decision.pausedAtSentenceEnd;
      _playbackLastIndex = decision.activeIndex;
      _stopAfterIndex = null;
      _stopAfterArmed = false;
      _stopAfterStartedAt = null;
      _player?.pause();
      _setPosition(decision.pauseAt ?? position, force: true);
      _active.value = decision.activeIndex;
    }
  }

  void _scrollToRaw(
    int rawIndex, {
    bool jump = false,
    double alignment = 0.28,
  }) {
    final sentences = _sentences;
    if (sentences == null || sentences.isEmpty || !_scroll.isAttached) return;
    final visible = _visibleIndices(sentences);
    if (visible.isEmpty) return;

    var visualIndex = visible.indexOf(rawIndex);
    if (visualIndex < 0) {
      visualIndex = 0;
      for (var i = 0; i < visible.length; i++) {
        if (visible[i] <= rawIndex) {
          visualIndex = i;
        } else {
          break;
        }
      }
    }

    try {
      if (jump) {
        _scroll.jumpTo(index: visualIndex, alignment: alignment);
      } else {
        _scroll.scrollTo(
          index: visualIndex,
          alignment: alignment,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    } catch (_) {
      // 列表尚未完成布局时忽略。
    }
  }

  void _scrollToTop() {
    final sentences = _sentences;
    if (sentences == null || sentences.isEmpty || !_scroll.isAttached) return;
    if (_visibleIndices(sentences).isEmpty) return;
    try {
      _scroll.scrollTo(
        index: 0,
        alignment: 0.0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    } catch (_) {
      // 列表尚未完成布局时忽略。
    }
  }

  void _togglePlay() {
    if (_switchingEpisode ||
        _episode?.audioPath == null ||
        _audioError != null) {
      return;
    }
    final player = _player;
    if (player == null || !_ready.value) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('音频还在加载，请稍候…'),
          duration: Duration(seconds: 1),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (_playing.value) {
      _pausedAtSentenceEnd = false;
      _holdActiveIndex = _active.value;
      player.pause();
      return;
    }

    final sentences = _sentences;
    _holdActiveIndex = null;
    _pendingJumpTarget = null;

    if (sentences != null && sentences.isNotEmpty) {
      final totalDuration = _duration.value;
      final atTrackEnd =
          totalDuration > Duration.zero &&
          _position.value >= totalDuration - const Duration(milliseconds: 250);

      // 逐句停顿在句尾暂停后，按空格顺滑进入下一句；已在末句则重播或回开头。
      if (_sentenceBySentence && _pausedAtSentenceEnd) {
        _pausedAtSentenceEnd = false;
        final visible = _visibleIndices(sentences);
        final next = adjacentSentenceIndex(
          currentIndex: _active.value,
          delta: 1,
          totalSentences: sentences.length,
          visibleIndices: _onlyStarred ? visible : null,
        );
        if (next != null) {
          _startContinuousAtSentence(next);
          return;
        }
        if (atTrackEnd) {
          _startContinuousAtSentence(visible.isNotEmpty ? visible.first : 0);
          return;
        }
        _startContinuousAtSentence(_active.value);
        return;
      }

      if (atTrackEnd) {
        final visible = _visibleIndices(sentences);
        _pausedAtSentenceEnd = false;
        _startContinuousAtSentence(visible.isNotEmpty ? visible.first : 0);
        return;
      }

      // 开启「仅听难句」且当前不在任意难句内时，从当前位置附近的第一句难句开播。
      final restricted = _restrictedStarredIndices;
      if (restricted != null && restricted.isNotEmpty) {
        final current = _active.value;
        final curSentence = sentences[current];
        final insideStarred =
            restricted.contains(current) &&
            _position.value >= curSentence.startTime &&
            _position.value < curSentence.endTime;
        if (!insideStarred) {
          final nextStarred = restricted.firstWhere(
            (i) => sentences[i].endTime > _position.value,
            orElse: () => restricted.first,
          );
          _startContinuousAtSentence(nextStarred);
          return;
        }
      }

      _playbackLastIndex = _active.value;
      _recordReached(_active.value);
    }

    _pausedAtSentenceEnd = false;
    player.play();
  }

  void _startContinuousAtSentence(int index) {
    final sentences = _sentences;
    if (sentences == null || index < 0 || index >= sentences.length) return;
    if (_loopIndex != null) {
      setState(() => _loopIndex = null);
    }
    _stopAfterIndex = null;
    _stopAfterArmed = false;
    _stopAfterStartedAt = null;
    _holdActiveIndex = null;
    _pausedAtSentenceEnd = false;
    _pendingJumpTarget = null;
    _playbackLastIndex = index;
    _active.value = index;
    final start = sentences[index].startTime;
    _setPosition(start, force: true);
    _progressDirty = true;
    _recordReached(index);
    if (_autoFollow) _scrollToRaw(index);
    final player = _player;
    if (player == null || !_ready.value) return;
    player.seek(start);
    player.play();
  }

  void _seekTo(Duration target, {bool keepPauseState = true}) {
    if (_loopIndex != null) {
      setState(() => _loopIndex = null);
    }
    _stopAfterIndex = null;
    _stopAfterArmed = false;
    _stopAfterStartedAt = null;
    _holdActiveIndex = null;
    _pausedAtSentenceEnd = false;
    _pendingJumpTarget = null;

    final duration = _duration.value;
    var ms = target.inMilliseconds;
    if (ms < 0) ms = 0;
    if (duration.inMilliseconds > 0 && ms > duration.inMilliseconds) {
      ms = duration.inMilliseconds;
    }
    final resolved = Duration(milliseconds: ms);
    _setPosition(resolved, force: true);
    _progressDirty = true;

    final sentences = _sentences;
    if (sentences != null && sentences.isNotEmpty) {
      final idx = sentenceIndexFor(resolved, sentences);
      _active.value = idx;
      _playbackLastIndex = idx;
      if (!keepPauseState || _playing.value) {
        _recordReached(idx);
      }
      if (_autoFollow) _scrollToRaw(idx);
    }

    _player?.seek(resolved);
    unawaited(_flushProgress());
  }

  void _nudge(int seconds) {
    _seekTo(_position.value + Duration(seconds: seconds));
  }

  void _playLine(int index) {
    if (_switchingEpisode) return;
    final sentences = _sentences;
    if (sentences == null || index < 0 || index >= sentences.length) return;
    final keepLoop = _loopIndex == index;
    if (!keepLoop && _loopIndex != null) {
      setState(() => _loopIndex = null);
    }
    final sentence = sentences[index];
    final prevPos = _position.value;
    _holdActiveIndex = null;
    _pausedAtSentenceEnd = false;
    _pendingJumpTarget = null;
    _playbackLastIndex = index;
    _active.value = index;
    _setPosition(sentence.startTime, force: true);
    _progressDirty = true;
    _recordReached(index);
    if (_autoFollow) _scrollToRaw(index);
    unawaited(_flushProgress());

    final player = _player;
    if (player == null || !_ready.value) return;
    if (keepLoop) {
      _stopAfterIndex = null;
      _stopAfterArmed = false;
      _stopAfterStartedAt = null;
      _lastLoopSeek = null;
    } else {
      _preSeekInTailWindow =
          prevPos >= sentence.endTime &&
          prevPos <= sentence.endTime + const Duration(milliseconds: 600);
      _stopAfterIndex = index;
      _stopAfterArmed = false;
      _stopAfterStartedAt = DateTime.now();
    }
    player.seek(sentence.startTime);
    player.play();
  }

  void _stepSentence(int delta) {
    final sentences = _sentences;
    if (sentences == null || sentences.isEmpty) return;
    final target = adjacentSentenceIndex(
      currentIndex: _active.value,
      delta: delta,
      totalSentences: sentences.length,
      visibleIndices: _onlyStarred ? _visibleIndices(sentences) : null,
    );
    if (target == null) return;
    _playLine(target);
  }

  void _toggleLoop(int index) {
    if (_switchingEpisode) return;
    final sentences = _sentences;
    if (sentences == null || index < 0 || index >= sentences.length) return;
    _stopAfterIndex = null;
    _stopAfterArmed = false;
    _stopAfterStartedAt = null;
    _holdActiveIndex = null;
    _pausedAtSentenceEnd = false;
    setState(() {
      _loopIndex = _loopIndex == index ? null : index;
    });
    final player = _player;
    if (_loopIndex == index && _ready.value && player != null) {
      final sentence = sentences[index];
      _lastLoopSeek = null;
      _playbackLastIndex = index;
      _active.value = index;
      _setPosition(sentence.startTime, force: true);
      _recordReached(index);
      if (_autoFollow) _scrollToRaw(index);
      player.seek(sentence.startTime);
      player.play();
    }
  }

  Future<void> _changeRate(double value) async {
    if (_rate == value) return;
    setState(() => _rate = value);
    final player = _player;
    if (player == null) return;
    try {
      await player.setRate(value);
    } catch (error, stack) {
      AppLogger.write('StudyScreen.setRate', error, stack);
    }
  }

  void _cycleReveal(int index) {
    if (_switchingEpisode) return;
    final sentences = _sentences;
    if (sentences == null || index < 0 || index >= sentences.length) return;
    if (_mode == StudyMode.bilingual) return;
    final hasChinese = sentences[index].zh.isNotEmpty;
    final current = _revealStages[index] ?? BlindRevealStage.hidden;
    final next = nextRevealStage(
      mode: _mode,
      current: current,
      hasChinese: hasChinese,
    );
    setState(() {
      if (next == BlindRevealStage.hidden) {
        _revealStages.remove(index);
      } else {
        _revealStages[index] = next;
      }
    });
  }

  void _resetAllReveals() {
    if (_revealStages.isEmpty) return;
    setState(() => _revealStages.clear());
  }

  void _toggleStar(int index) {
    if (_switchingEpisode) return;
    final sentences = _sentences;
    if (sentences == null || index < 0 || index >= sentences.length) return;
    setState(() {
      if (!_starred.add(index)) {
        _starred.remove(index);
      }
      _invalidateIndexCaches();
    });
    _progressDirty = true;
    unawaited(_flushProgress(force: true));
  }

  void _toggleSentenceBySentence() {
    setState(() => _sentenceBySentence = !_sentenceBySentence);
  }

  void _toggleAutoFollow() {
    final next = !_autoFollow;
    setState(() => _autoFollow = next);
    if (next) _scrollToRaw(_active.value);
  }

  void _toggleWordLookup() {
    final next = !_wordLookupEnabled;
    if (!next) {
      _dismissWordLookup();
    }
    setState(() => _wordLookupEnabled = next);
  }

  void _dismissWordLookup() {
    _hoverOpenTimer?.cancel();
    _hoverCloseTimer?.cancel();
    _lookupRequestSeq++;
    if (_lookupQuery == null &&
        _lookupLineIndex == null &&
        _lookupTokenIndex == null &&
        !_lookupPinned &&
        !_lookupLoading &&
        _lookupResult == null &&
        _lookupError == null) {
      _pointerOverPopover = false;
      return;
    }
    setState(() {
      _lookupLineIndex = null;
      _lookupTokenIndex = null;
      _lookupQuery = null;
      _lookupAnchorGlobal = null;
      _lookupPinned = false;
      _lookupLoading = false;
      _lookupResult = null;
      _lookupError = null;
      _lookupCanRetry = false;
      _lookupSaved = false;
      _lookupSaving = false;
      _pointerOverPopover = false;
    });
  }

  void _onWordHoverEnter(
    int lineIndex,
    int tokenIndex,
    String word,
    Offset globalPosition,
  ) {
    if (!_wordLookupEnabled) return;
    _hoverCloseTimer?.cancel();
    if (_lookupPinned) return;
    if (_lookupLineIndex == lineIndex && _lookupTokenIndex == tokenIndex) {
      return;
    }
    _hoverOpenTimer?.cancel();
    _hoverOpenTimer = Timer(const Duration(milliseconds: 280), () {
      if (_disposed || !mounted || !_wordLookupEnabled || _lookupPinned) {
        return;
      }
      unawaited(
        _openWordLookup(
          lineIndex: lineIndex,
          tokenIndex: tokenIndex,
          word: word,
          globalPosition: globalPosition,
          pinned: false,
        ),
      );
    });
  }

  void _onWordHoverExit(int lineIndex, int tokenIndex) {
    _hoverOpenTimer?.cancel();
    if (_lookupPinned || _pointerOverPopover) return;
    _scheduleHoverDismiss();
  }

  void _scheduleHoverDismiss() {
    _hoverCloseTimer?.cancel();
    _hoverCloseTimer = Timer(const Duration(milliseconds: 220), () {
      if (_disposed || !mounted || _lookupPinned || _pointerOverPopover) {
        return;
      }
      _dismissWordLookup();
    });
  }

  void _onWordTap(
    int lineIndex,
    int tokenIndex,
    String word,
    Offset globalPosition,
  ) {
    if (!_wordLookupEnabled) return;
    _hoverOpenTimer?.cancel();
    _hoverCloseTimer?.cancel();
    if (_lookupPinned &&
        _lookupLineIndex == lineIndex &&
        _lookupTokenIndex == tokenIndex) {
      _dismissWordLookup();
      return;
    }
    unawaited(
      _openWordLookup(
        lineIndex: lineIndex,
        tokenIndex: tokenIndex,
        word: word,
        globalPosition: globalPosition,
        pinned: true,
      ),
    );
  }

  Future<void> _openWordLookup({
    required int lineIndex,
    required int tokenIndex,
    required String word,
    required Offset globalPosition,
    required bool pinned,
  }) async {
    final seq = ++_lookupRequestSeq;
    setState(() {
      _lookupLineIndex = lineIndex;
      _lookupTokenIndex = tokenIndex;
      _lookupQuery = word;
      _lookupAnchorGlobal = globalPosition;
      _lookupPinned = pinned;
      _lookupLoading = true;
      _lookupResult = null;
      _lookupError = null;
      _lookupCanRetry = false;
      _lookupSaved = false;
      _lookupSaving = false;
    });

    try {
      final result = await _wordLookupService.lookup(word);
      if (_disposed || !mounted || seq != _lookupRequestSeq) return;
      if (result == null) {
        setState(() {
          _lookupLoading = false;
          _lookupError = '暂未查到 “$word” 的释义';
          _lookupCanRetry = false;
        });
        return;
      }
      setState(() {
        _lookupLoading = false;
        _lookupResult = result;
        _lookupError = null;
        _lookupCanRetry = false;
        _lookupSaved = result.source == WordLookupSource.localWordbook;
      });
    } on WordLookupNetworkException catch (error) {
      if (_disposed || !mounted || seq != _lookupRequestSeq) return;
      setState(() {
        _lookupLoading = false;
        _lookupError = error.message;
        _lookupCanRetry = true;
      });
    } catch (error) {
      if (_disposed || !mounted || seq != _lookupRequestSeq) return;
      setState(() {
        _lookupLoading = false;
        _lookupError = '查词失败：$error';
        _lookupCanRetry = true;
      });
    }
  }

  Future<void> _saveLookedUpWord() async {
    final result = _lookupResult;
    if (result == null || _lookupSaving || _lookupSaved) return;
    final sentences = _sentences;
    final lineIdx = _lookupLineIndex;
    final sentence =
        sentences != null &&
            lineIdx != null &&
            lineIdx >= 0 &&
            lineIdx < sentences.length
        ? sentences[lineIdx]
        : null;
    final example = sentence?.text ?? result.example;
    final exampleTranslation = sentence != null
        ? (sentence.zh.trim().isNotEmpty ? sentence.zh : null)
        : result.exampleTranslation;

    setState(() => _lookupSaving = true);
    try {
      final detail = await _vocab.addWordToListeningWordbook(
        lemma: result.lemma,
        definition: result.definition,
        pronunciation: result.pronunciation,
        partOfSpeech: result.partOfSpeech,
        example: example,
        exampleTranslation: exampleTranslation,
      );
      final updated = result.copyWith(
        source: WordLookupSource.localWordbook,
        localWordId: detail.word.id,
        localState: detail.progress?.curriculumState,
        example: example,
        exampleTranslation: exampleTranslation,
      );
      _wordLookupService.putCache(updated);
      if (_disposed || !mounted) return;
      setState(() {
        _lookupSaving = false;
        if (_lookupResult == result) {
          _lookupResult = updated;
          _lookupSaved = true;
        }
      });
    } catch (error) {
      if (_disposed || !mounted) return;
      setState(() => _lookupSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('加入生词本失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _toggleStarFilter() {
    _dismissWordLookup();
    final next = !_onlyStarred;
    setState(() {
      _onlyStarred = next;
      _invalidateIndexCaches();
      if (next && _loopIndex != null && !_starred.contains(_loopIndex)) {
        _loopIndex = null;
      }
    });
    final sentences = _sentences;
    if (sentences != null && sentences.isNotEmpty) {
      final visible = _visibleIndices(sentences);
      if (visible.isNotEmpty) {
        if (!visible.contains(_active.value)) {
          final target = visible.firstWhere(
            (i) => sentences[i].endTime > _position.value,
            orElse: () => visible.first,
          );
          final targetStart = sentences[target].startTime;
          _stopAfterIndex = null;
          _stopAfterArmed = false;
          _stopAfterStartedAt = null;
          _pendingJumpTarget = null;
          _pausedAtSentenceEnd = false;
          _active.value = target;
          _playbackLastIndex = target;
          _setPosition(targetStart, force: true);
          if (_playing.value) {
            _holdActiveIndex = null;
            _recordReached(target);
          } else {
            _holdActiveIndex = target;
          }
          if (_ready.value) {
            _player?.seek(targetStart);
          }
        }
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_disposed && mounted) _scrollToRaw(_active.value, jump: true);
        });
      } else {
        _showBackToTop.value = false;
      }
    }
  }

  Future<void> _importToReading() async {
    final episode = _episode;
    final sentences = _sentences;
    if (episode == null || sentences == null || sentences.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('当前分集还没有可导入的英文文本'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    _dismissWordLookup();
    await _player?.pause();
    await _flushProgress();
    if (!mounted) return;
    try {
      final reading = context.read<ReadingController>();
      await reading.importOrOpenText(
        sourceKey: 'transcript:${episode.dirPath}',
        title: episode.folder,
        content: sentences.map((sentence) => sentence.text).join('\n\n'),
        sourceType: ReadingSourceType.transcript,
        siteName: episode.series,
        folder: '精听转入',
        tags: ['精听', episode.series],
      );
      if (!mounted) return;
      _app.openReading();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('转入文本阅读失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _restartFromBeginning() async {
    _dismissWordLookup();
    final episode = _episode;
    final sentences = _sentences;
    if (episode == null || sentences == null) return;
    final startIdx = _onlyStarred && _starred.isNotEmpty
        ? (_starred.toList()..sort()).first
        : 0;
    final startPos = (startIdx > 0 && startIdx < sentences.length)
        ? sentences[startIdx].startTime
        : Duration.zero;
    if (_pendingListenedSeconds > 0) {
      await _flushProgress();
      if (_disposed || !mounted) return;
    }
    _loopIndex = null;
    _stopAfterIndex = null;
    _stopAfterArmed = false;
    _stopAfterStartedAt = null;
    _holdActiveIndex = null;
    _pausedAtSentenceEnd = false;
    _pendingJumpTarget = null;
    await _player?.pause();
    await _player?.seek(startPos);
    if (_disposed || !mounted) return;
    setState(() {
      _revealStages.clear();
      _maxReachedIndex = 0;
      _completed = false;
      _setPosition(startPos, force: true);
      _active.value = startIdx;
      _playbackLastIndex = startIdx;
      _holdActiveIndex = startIdx > 0 ? startIdx : null;
    });
    _scrollToRaw(startIdx, jump: true);
    await _app.resetEpisodeProgress(episode.dirPath);
  }

  bool get _hasEditableFocus {
    final focus = FocusManager.instance.primaryFocus;
    final focusContext = focus?.context;
    if (focusContext == null) return false;
    if (focusContext.widget is EditableText) return true;
    return focusContext.findAncestorWidgetOfExactType<EditableText>() != null;
  }

  bool _onHardwareKey(KeyEvent event) {
    if (_disposed || !mounted || event is! KeyDownEvent) return false;
    if (_app.view != AppView.study) return false;
    if (ModalRoute.of(context)?.isCurrent != true) return false;
    if (_hasEditableFocus) return false;
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed ||
        HardwareKeyboard.instance.isAltPressed) {
      return false;
    }

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space) {
      _togglePlay();
      return true;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _stepSentence(-1);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowDown) {
      _stepSentence(1);
      return true;
    }
    if (key == LogicalKeyboardKey.keyR) {
      _playLine(_active.value);
      return true;
    }
    if (key == LogicalKeyboardKey.keyL) {
      _toggleLoop(_active.value);
      return true;
    }
    if (key == LogicalKeyboardKey.keyV) {
      _cycleReveal(_active.value);
      return true;
    }
    if (key == LogicalKeyboardKey.keyS) {
      _toggleStar(_active.value);
      return true;
    }
    if (key == LogicalKeyboardKey.keyP) {
      _toggleSentenceBySentence();
      return true;
    }
    if (key == LogicalKeyboardKey.keyF) {
      _toggleAutoFollow();
      return true;
    }
    if (key == LogicalKeyboardKey.keyD) {
      _toggleWordLookup();
      return true;
    }
    if (key == LogicalKeyboardKey.bracketLeft) {
      unawaited(_changeRate(stepPlaybackSpeed(_rate, -1)));
      return true;
    }
    if (key == LogicalKeyboardKey.bracketRight) {
      unawaited(_changeRate(stepPlaybackSpeed(_rate, 1)));
      return true;
    }
    if (key == LogicalKeyboardKey.digit1) {
      setState(() => _mode = StudyMode.en);
      return true;
    }
    if (key == LogicalKeyboardKey.digit2) {
      setState(() => _mode = StudyMode.bilingual);
      return true;
    }
    if (key == LogicalKeyboardKey.digit3) {
      _dismissWordLookup();
      setState(() => _mode = StudyMode.blind);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      _nudge(-5);
      return true;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      _nudge(5);
      return true;
    }
    if (key == LogicalKeyboardKey.home) {
      _scrollToTop();
      return true;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_lookupQuery != null) {
        _dismissWordLookup();
      } else {
        _app.leaveStudy();
      }
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final episode = _episode;
    if (episode == null) {
      return const Center(
        child: Text(
          '没有选中的精听内容',
          style: TextStyle(fontSize: 13, color: AppColors.muted),
        ),
      );
    }

    final listArea = _switchingEpisode && _frozenListArea != null
        ? _frozenListArea!
        : (_frozenListArea = _listArea());
    return Column(
      children: [
        _header(episode),
        const Divider(height: 1, color: AppColors.cardBorder),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Column(
                children: [
                  if (_audioError != null) _audioBanner(),
                  _studyToolbar(),
                  if (_mode == StudyMode.blind) _blindHint(),
                  Expanded(child: RepaintBoundary(child: listArea)),
                  RepaintBoundary(child: _playerDock()),
                  _hints(),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _header(Episode episode) {
    final sentences = _switchingEpisode
        ? const <Sentence>[]
        : (_sentences ?? const <Sentence>[]);
    return AnimatedBuilder(
      animation: Listenable.merge([_active, _duration]),
      builder: (context, _) {
        final duration = _switchingEpisode
            ? Duration.zero
            : (_duration.value > Duration.zero
                  ? _duration.value
                  : (sentences.isNotEmpty
                        ? sentences.last.endTime
                        : Duration.zero));
        final progressRatio = _switchingEpisode
            ? 0.0
            : _completed
            ? 1.0
            : sentences.isNotEmpty &&
                  (_maxReachedIndex > 0 || _position.value > Duration.zero)
            ? ((_maxReachedIndex + 1) / sentences.length).clamp(0.0, 1.0)
            : 0.0;
        final progressPercent = (progressRatio * 100).round();
        final hasProgress =
            !_switchingEpisode &&
            (_completed ||
                _maxReachedIndex > 0 ||
                _position.value > const Duration(seconds: 2));

        final metaParts = _switchingEpisode
            ? <String>[episode.series]
            : <String>[
                episode.series,
                '${sentences.length} 句',
                formatClock(duration),
                if (_completed)
                  '已听完'
                else if (progressPercent > 0)
                  '已听 $progressPercent%',
                if (_starred.isNotEmpty) '★ ${_starred.length} 难句',
              ];

        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 16, 8),
          child: Row(
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(7),
                hoverColor: AppColors.hover,
                onTap: _app.leaveStudy,
                child: const Padding(
                  padding: EdgeInsets.all(7),
                  child: Icon(
                    Icons.arrow_back,
                    size: 17,
                    color: AppColors.inkSoft,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      episode.folder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      metaParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (_starred.isNotEmpty || _onlyStarred) ...[
                _HeaderTogglePill(
                  key: const ValueKey('study-star-filter'),
                  icon: _onlyStarred
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  label: _onlyStarred
                      ? '仅听难句 (${_starred.length})'
                      : '难句 (${_starred.length})',
                  active: _onlyStarred,
                  tooltip: _onlyStarred ? '切换回显示全部句子' : '只看并连播收藏的难句',
                  onTap: _toggleStarFilter,
                ),
                const SizedBox(width: 6),
              ],
              if (hasProgress) ...[
                Tooltip(
                  message: '从头重新精听（保留难句收藏）',
                  child: TextButton.icon(
                    key: const ValueKey('study-restart'),
                    onPressed: _restartFromBeginning,
                    icon: const Icon(Icons.replay, size: 14),
                    label: const Text('从头'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.inkSoft,
                      minimumSize: const Size(0, 30),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      textStyle: const TextStyle(fontSize: 11.5),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
              ],
              IconButton(
                key: const ValueKey('study-import-reading'),
                tooltip: '转入文本阅读精读',
                onPressed: _importToReading,
                icon: const Icon(
                  Icons.menu_book_outlined,
                  size: 18,
                  color: AppColors.greenDeep,
                ),
              ),
              Tooltip(
                message: episode.audioPath == null
                    ? '打开该集的文件夹'
                    : '在资源管理器中显示当前音频',
                child: TextButton.icon(
                  onPressed: () {
                    final audioPath = episode.audioPath;
                    if (audioPath != null) {
                      revealInExplorer(audioPath);
                    } else {
                      openInExplorer(episode.dirPath);
                    }
                  },
                  icon: const Icon(Icons.folder_open, size: 14),
                  label: const Text('文件'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.inkSoft,
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: const TextStyle(fontSize: 11.5),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _audioBanner() {
    return Container(
      margin: const EdgeInsets.fromLTRB(8, 4, 8, 2),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, size: 14, color: AppColors.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _audioError!,
              style: const TextStyle(fontSize: 11.5, color: AppColors.danger),
            ),
          ),
          if (_episode?.audioPath != null)
            TextButton.icon(
              key: const ValueKey('study-audio-retry'),
              onPressed: _retryAudio,
              icon: const Icon(Icons.refresh, size: 14),
              label: const Text('重试'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.danger,
                minimumSize: const Size(0, 28),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                textStyle: const TextStyle(fontSize: 11),
              ),
            ),
        ],
      ),
    );
  }

  Widget _studyToolbar() {
    return Container(
      key: const ValueKey('study-toolbar'),
      margin: const EdgeInsets.fromLTRB(8, 8, 8, 4),
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: BoxDecoration(
        color: AppColors.panelTint,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Row(
        children: [
          _modeSwitch(),
          const SizedBox(width: 8),
          _speedChip(),
          const Spacer(),
          _ToolbarToggleChip(
            key: const ValueKey('study-word-lookup'),
            icon: Icons.translate_rounded,
            label: '实时查词',
            active: _wordLookupEnabled,
            tooltip: '悬停或点击英文单词实时查看释义 (D)',
            onTap: _toggleWordLookup,
          ),
          const SizedBox(width: 6),
          _ToolbarToggleChip(
            key: const ValueKey('study-sentence-pause'),
            icon: Icons.pause_circle_outline,
            label: '逐句停顿',
            active: _sentenceBySentence,
            tooltip: '每播完一句自动暂停，按空格接下一句 (P)',
            onTap: _toggleSentenceBySentence,
          ),
          const SizedBox(width: 6),
          _ToolbarToggleChip(
            key: const ValueKey('study-auto-follow'),
            icon: _autoFollow ? Icons.my_location : Icons.location_disabled,
            label: '自动跟随',
            active: _autoFollow,
            tooltip: '播放或切句时自动滚动居中当前句 (F)',
            onTap: _toggleAutoFollow,
          ),
        ],
      ),
    );
  }

  Widget _playerDock() {
    final sentences = _sentences ?? const <Sentence>[];
    final total = sentences.length;
    return Container(
      key: const ValueKey('study-player-dock'),
      margin: const EdgeInsets.fromLTRB(8, 6, 8, 2),
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: AppColors.panelTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 8,
            offset: Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          _playPauseButton(),
          const SizedBox(width: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44),
            child: ValueListenableBuilder<int>(
              valueListenable: _positionSeconds,
              builder: (context, seconds, _) => Text(
                formatClock(Duration(seconds: seconds)),
                textAlign: TextAlign.right,
                maxLines: 1,
                softWrap: false,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.inkSoft,
                  fontFamily: 'Consolas',
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(child: _progressSlider()),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44),
            child: ValueListenableBuilder<Duration>(
              valueListenable: _duration,
              builder: (context, duration, _) => Text(
                formatClock(duration),
                maxLines: 1,
                softWrap: false,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.muted,
                  fontFamily: 'Consolas',
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Container(width: 1, height: 18, color: AppColors.cardBorder),
          const SizedBox(width: 10),
          _CompactStepButton(
            key: const ValueKey('study-prev-line'),
            icon: Icons.skip_previous_rounded,
            tooltip: '上一句 (↑)',
            enabled: total > 0,
            onTap: () => _stepSentence(-1),
          ),
          const SizedBox(width: 4),
          _CompactStepButton(
            key: const ValueKey('study-replay-line'),
            icon: Icons.replay_rounded,
            tooltip: '重听本句 (R)',
            enabled: total > 0,
            onTap: () => _playLine(_active.value),
          ),
          const SizedBox(width: 4),
          _CompactStepButton(
            key: const ValueKey('study-next-line'),
            icon: Icons.skip_next_rounded,
            tooltip: '下一句 (↓)',
            enabled: total > 0,
            onTap: () => _stepSentence(1),
          ),
          const SizedBox(width: 6),
          _sentenceCounter(total),
        ],
      ),
    );
  }

  Widget _playPauseButton() {
    final hasAudio = _episode?.audioPath != null && _audioError == null;
    return ValueListenableBuilder<bool>(
      valueListenable: _playing,
      builder: (context, playing, _) {
        return Tooltip(
          message: playing ? '暂停 (空格)' : '播放 (空格)',
          child: Material(
            color: !hasAudio ? const Color(0xFFC9CCBE) : AppColors.accent,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: _togglePlay,
              child: SizedBox(
                width: 38,
                height: 38,
                child: Icon(
                  playing ? Icons.pause : Icons.play_arrow,
                  size: 20,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _progressSlider() {
    return SizedBox(
      height: 32,
      child: ValueListenableBuilder<bool>(
        valueListenable: _ready,
        builder: (context, ready, _) {
          return ValueListenableBuilder<Duration>(
            valueListenable: _position,
            builder: (context, position, _) {
              return ValueListenableBuilder<Duration>(
                valueListenable: _duration,
                builder: (_, duration, _) {
                  final maxMs = duration.inMilliseconds > 0
                      ? duration.inMilliseconds.toDouble()
                      : 1.0;
                  final value = position.inMilliseconds
                      .clamp(0, maxMs.round())
                      .toDouble();
                  return Slider(
                    min: 0,
                    max: maxMs,
                    value: value,
                    onChangeStart: ready ? (_) => _dragging = true : null,
                    onChanged: ready
                        ? (v) => _setPosition(
                            Duration(milliseconds: v.round()),
                            force: true,
                          )
                        : null,
                    onChangeEnd: ready
                        ? (v) {
                            _dragging = false;
                            _seekTo(Duration(milliseconds: v.round()));
                          }
                        : null,
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _sentenceCounter(int total) {
    return ValueListenableBuilder<int>(
      valueListenable: _active,
      builder: (context, active, _) {
        final label = total == 0 ? '0 / 0 句' : '第 ${active + 1} / $total 句';
        return Tooltip(
          message: '点击定位到当前句',
          child: InkWell(
            borderRadius: BorderRadius.circular(6),
            hoverColor: AppColors.hover,
            onTap: total > 0 ? () => _scrollToRaw(active) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              child: Text(
                label,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.inkSoft,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _speedChip() {
    return PopupMenuButton<double>(
      tooltip: '播放速度 ([ / ] 调速)',
      position: PopupMenuPosition.under,
      onSelected: _changeRate,
      itemBuilder: (context) => [
        for (final speed in _speeds)
          PopupMenuItem<double>(
            value: speed,
            height: 34,
            child: Row(
              children: [
                if (speed == _rate)
                  const Icon(Icons.check, size: 13, color: AppColors.greenDeep)
                else
                  const SizedBox(width: 13),
                const SizedBox(width: 6),
                Text(_speedLabel(speed), style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Text(
              _speedLabel(_rate),
              style: const TextStyle(fontSize: 11, color: AppColors.inkSoft),
            ),
            const SizedBox(width: 2),
            const Icon(Icons.expand_more, size: 12, color: AppColors.muted),
          ],
        ),
      ),
    );
  }

  String _speedLabel(double speed) {
    if (speed == 1.0) return '1.0×';
    final text = speed.toStringAsFixed(2);
    return '${text.endsWith('0') ? text.substring(0, text.length - 1) : text}×';
  }

  Widget _modeSwitch() {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _modeButton('英文', StudyMode.en),
          _modeButton('中英', StudyMode.bilingual),
          _modeButton('盲听', StudyMode.blind),
        ],
      ),
    );
  }

  Widget _modeButton(String label, StudyMode mode) {
    final selected = _mode == mode;
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: () {
        if (mode == StudyMode.blind) {
          _dismissWordLookup();
        }
        setState(() => _mode = mode);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? AppColors.accent : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: selected ? Colors.white : AppColors.inkSoft,
          ),
        ),
      ),
    );
  }

  Widget _blindHint() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 4),
      child: Row(
        children: [
          const Icon(
            Icons.visibility_off_outlined,
            size: 12,
            color: AppColors.muted,
          ),
          const SizedBox(width: 6),
          const Expanded(
            child: Text(
              '盲听模式：第一下先看英文「英」，第二下再看中文「中」（快捷键 V）',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: AppColors.muted),
            ),
          ),
          if (_revealStages.isNotEmpty)
            TextButton(
              key: const ValueKey('study-reset-reveals'),
              onPressed: _resetAllReveals,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.greenDeep,
                minimumSize: const Size(0, 24),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                textStyle: const TextStyle(fontSize: 10.5),
              ),
              child: const Text('全部重藏'),
            ),
        ],
      ),
    );
  }

  Widget _listArea() {
    if (_loadError != null) {
      return Center(
        child: Text(
          _loadError!,
          style: const TextStyle(fontSize: 12.5, color: AppColors.danger),
        ),
      );
    }
    final sentences = _sentences;
    if (sentences == null) {
      return const Center(
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.green,
          ),
        ),
      );
    }
    if (sentences.isEmpty) {
      return const Center(
        child: Text(
          '这集还没有句子数据',
          style: TextStyle(fontSize: 12.5, color: AppColors.muted),
        ),
      );
    }

    final visibleIndices = _visibleIndices(sentences);
    if (visibleIndices.isEmpty && _onlyStarred) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.star_border_rounded,
              size: 28,
              color: AppColors.muted,
            ),
            const SizedBox(height: 8),
            const Text(
              '还没有收藏难句，点击句子右侧 ★ 可加入本集难句清单',
              style: TextStyle(fontSize: 12.5, color: AppColors.muted),
            ),
            const SizedBox(height: 10),
            TextButton(
              onPressed: _toggleStarFilter,
              child: const Text('显示全部句子'),
            ),
          ],
        ),
      );
    }

    final activeVisual = visibleIndices.indexOf(_active.value);
    return LayoutBuilder(
      builder: (context, constraints) {
        double? popoverLeft;
        double? popoverTop;
        double? popoverBottom;
        final query = _lookupQuery;
        final anchorGlobal = _lookupAnchorGlobal;
        if (query != null && anchorGlobal != null) {
          final box =
              _listStackKey.currentContext?.findRenderObject() as RenderBox?;
          final local = box != null
              ? box.globalToLocal(anchorGlobal)
              : Offset(constraints.maxWidth / 2, constraints.maxHeight / 2);
          final maxLeft = math.max(12.0, constraints.maxWidth - 332.0);
          popoverLeft = (local.dx - 40).clamp(12.0, maxLeft).toDouble();
          final belowTop = local.dy + 16;
          if (belowTop + 220 <= constraints.maxHeight - 8) {
            popoverTop = belowTop.clamp(12.0, constraints.maxHeight - 120.0);
          } else {
            final maxBottom = math.max(12.0, constraints.maxHeight - 120.0);
            popoverBottom = (constraints.maxHeight - local.dy + 14)
                .clamp(12.0, maxBottom)
                .toDouble();
          }
        }

        return Stack(
          key: _listStackKey,
          children: [
            NotificationListener<UserScrollNotification>(
              onNotification: (notification) {
                if (notification.direction != ScrollDirection.idle &&
                    _lookupQuery != null) {
                  _dismissWordLookup();
                }
                return false;
              },
              child: ScrollablePositionedList.builder(
                itemScrollController: _scroll,
                itemPositionsListener: _itemPositions,
                initialScrollIndex: activeVisual >= 0 ? activeVisual : 0,
                initialAlignment: activeVisual > 0 ? 0.28 : 0.0,
                padding: const EdgeInsets.fromLTRB(8, 2, 8, 56),
                itemCount: visibleIndices.length,
                itemBuilder: (context, visualIndex) {
                  final rawIndex = visibleIndices[visualIndex];
                  return _buildLine(sentences, rawIndex);
                },
              ),
            ),
            Positioned(
              right: 16,
              bottom: 14,
              child: ValueListenableBuilder<bool>(
                valueListenable: _showBackToTop,
                builder: (context, visible, _) {
                  return AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(
                        scale: Tween<double>(
                          begin: 0.92,
                          end: 1.0,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: visible
                        ? _BackToTopButton(
                            key: const ValueKey('study-scroll-to-top'),
                            onTap: _scrollToTop,
                          )
                        : const SizedBox.shrink(),
                  );
                },
              ),
            ),
            if (query != null && popoverLeft != null)
              Positioned(
                left: popoverLeft,
                top: popoverTop,
                bottom: popoverBottom,
                child: StudyWordPopover(
                  key: const ValueKey('study-word-popover'),
                  query: query,
                  loading: _lookupLoading,
                  result: _lookupResult,
                  error: _lookupError,
                  saved: _lookupSaved,
                  saving: _lookupSaving,
                  onSpeak: () {
                    final target = (_lookupResult?.lemma ?? query).trim();
                    if (target.isNotEmpty) {
                      unawaited(_vocab.speakWord(target));
                    }
                  },
                  onSave: () => unawaited(_saveLookedUpWord()),
                  onRetry:
                      _lookupCanRetry &&
                          _lookupLineIndex != null &&
                          _lookupTokenIndex != null &&
                          _lookupAnchorGlobal != null
                      ? () => unawaited(
                          _openWordLookup(
                            lineIndex: _lookupLineIndex!,
                            tokenIndex: _lookupTokenIndex!,
                            word: query,
                            globalPosition: _lookupAnchorGlobal!,
                            pinned: _lookupPinned,
                          ),
                        )
                      : null,
                  onClose: _dismissWordLookup,
                  onPointerEnter: () {
                    _pointerOverPopover = true;
                    _hoverCloseTimer?.cancel();
                  },
                  onPointerExit: () {
                    _pointerOverPopover = false;
                    if (!_lookupPinned) {
                      _scheduleHoverDismiss();
                    }
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildLine(List<Sentence> sentences, int index) {
    final sentence = sentences[index];
    final stage = _revealStages[index] ?? BlindRevealStage.hidden;
    final visibility = resolveLineVisibility(
      mode: _mode,
      stage: stage,
      hasChinese: sentence.zh.isNotEmpty,
    );
    return _ActiveLineScope(
      key: ValueKey('study-line-scope-$index'),
      activeListenable: _active,
      index: index,
      builder: (context, active) {
        return _LineTile(
          key: ValueKey('study-line-$index'),
          index: index,
          sentence: sentence,
          active: active,
          hidden: !visibility.showEnglish,
          showChinese: visibility.showChinese,
          looping: _loopIndex == index,
          starred: _starred.contains(index),
          showReveal: visibility.showRevealButton,
          revealLabel: visibility.revealLabel,
          revealTooltip: visibility.revealTooltip,
          revealActive: visibility.revealActive,
          wordLookupEnabled: _wordLookupEnabled && visibility.showEnglish,
          activeLookupTokenIndex: _lookupLineIndex == index
              ? _lookupTokenIndex
              : null,
          onWordHoverEnter: (tokenIndex, word, globalPosition) =>
              _onWordHoverEnter(index, tokenIndex, word, globalPosition),
          onWordHoverExit: (tokenIndex) => _onWordHoverExit(index, tokenIndex),
          onWordTap: (tokenIndex, word, globalPosition) =>
              _onWordTap(index, tokenIndex, word, globalPosition),
          onTap: () {
            _dismissWordLookup();
            _playLine(index);
          },
          onStar: () => _toggleStar(index),
          onLoop: () => _toggleLoop(index),
          onReveal: () => _cycleReveal(index),
        );
      },
    );
  }

  Widget _hints() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Center(
        child: Wrap(
          spacing: 12,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: const [
            _HintItem(keys: ['空格'], label: '播 / 停'),
            _HintItem(keys: ['↑', '↓'], label: '上 / 下一句'),
            _HintItem(keys: ['←', '→'], label: '快退进 5 秒'),
            _HintItem(keys: ['R'], label: '重播'),
            _HintItem(keys: ['L'], label: '循环'),
            _HintItem(keys: ['P'], label: '逐句'),
            _HintItem(keys: ['F'], label: '跟随'),
            _HintItem(keys: ['V'], label: '显隐'),
            _HintItem(keys: ['S'], label: '难句'),
            _HintItem(keys: ['[', ']'], label: '倍速'),
            _HintItem(keys: ['1/2/3'], label: '模式'),
          ],
        ),
      ),
    );
  }
}

class _HeaderTogglePill extends StatelessWidget {
  const _HeaderTogglePill({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? AppColors.greenSoft : Colors.white,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          hoverColor: AppColors.hover,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: active ? const Color(0xFFB7C68F) : AppColors.border,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 14,
                  color: active ? AppColors.greenDeep : AppColors.inkSoft,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    color: active ? AppColors.greenDeep : AppColors.inkSoft,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CompactStepButton extends StatelessWidget {
  const _CompactStepButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          hoverColor: AppColors.hover,
          onTap: enabled ? onTap : null,
          child: Container(
            width: 28,
            height: 26,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: AppColors.border),
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              size: 16,
              color: enabled ? AppColors.inkSoft : AppColors.muted,
            ),
          ),
        ),
      ),
    );
  }
}

class _ToolbarToggleChip extends StatelessWidget {
  const _ToolbarToggleChip({
    super.key,
    required this.icon,
    required this.label,
    required this.active,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool active;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active ? AppColors.greenSoft : Colors.white,
        borderRadius: BorderRadius.circular(7),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          hoverColor: AppColors.hover,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: active ? const Color(0xFFB7C68F) : AppColors.border,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 13,
                  color: active ? AppColors.greenDeep : AppColors.muted,
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    color: active ? AppColors.greenDeep : AppColors.inkSoft,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LineTile extends StatelessWidget {
  const _LineTile({
    super.key,
    required this.index,
    required this.sentence,
    required this.active,
    required this.hidden,
    required this.showChinese,
    required this.looping,
    required this.starred,
    required this.showReveal,
    required this.revealLabel,
    required this.revealTooltip,
    required this.revealActive,
    required this.wordLookupEnabled,
    required this.activeLookupTokenIndex,
    required this.onWordHoverEnter,
    required this.onWordHoverExit,
    required this.onWordTap,
    required this.onTap,
    required this.onStar,
    required this.onLoop,
    required this.onReveal,
  });

  final int index;
  final Sentence sentence;
  final bool active;
  final bool hidden;
  final bool showChinese;
  final bool looping;
  final bool starred;
  final bool showReveal;
  final String revealLabel;
  final String revealTooltip;
  final bool revealActive;
  final bool wordLookupEnabled;
  final int? activeLookupTokenIndex;
  final void Function(int tokenIndex, String word, Offset globalPosition)
  onWordHoverEnter;
  final void Function(int tokenIndex) onWordHoverExit;
  final void Function(int tokenIndex, String word, Offset globalPosition)
  onWordTap;
  final VoidCallback onTap;
  final VoidCallback onStar;
  final VoidCallback onLoop;
  final VoidCallback onReveal;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 2),
      decoration: BoxDecoration(
        color: active ? AppColors.highlight : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          hoverColor: const Color(0x08000000),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 42,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${sentence.index}',
                        style: const TextStyle(
                          fontSize: 10,
                          color: Color(0xFFB3ACA2),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatClock(sentence.startTime),
                        style: const TextStyle(
                          fontSize: 9.5,
                          color: Color(0xFFB3ACA2),
                          fontFamily: 'Consolas',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (hidden)
                        _placeholder()
                      else
                        InteractiveSentenceText(
                          text: sentence.text,
                          style: const TextStyle(
                            fontSize: 15.5,
                            height: 1.55,
                            color: AppColors.ink,
                          ),
                          enabled: wordLookupEnabled,
                          activeTokenIndex: activeLookupTokenIndex,
                          onWordHoverEnter: onWordHoverEnter,
                          onWordHoverExit: onWordHoverExit,
                          onWordTap: onWordTap,
                        ),
                      if (showChinese)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            sentence.zh,
                            style: const TextStyle(
                              fontSize: 13.5,
                              height: 1.65,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _LineAction(
                      key: ValueKey('study-star-$index'),
                      icon: starred
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      active: starred,
                      activeColor: const Color(0xFFC58B1E),
                      tooltip: starred ? '取消难句收藏 (S)' : '收藏为难句 (S)',
                      onTap: onStar,
                    ),
                    _LineAction(
                      key: ValueKey('study-loop-$index'),
                      icon: Icons.repeat,
                      active: looping,
                      tooltip: '单句循环 (L)',
                      onTap: onLoop,
                    ),
                    if (showReveal)
                      _LineAction(
                        key: ValueKey('study-reveal-$index'),
                        text: revealLabel,
                        active: revealActive,
                        tooltip: revealTooltip,
                        onTap: onReveal,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _placeholder() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 9,
          decoration: BoxDecoration(
            color: const Color(0xFFEAE7D5),
            borderRadius: BorderRadius.circular(5),
          ),
        ),
        const SizedBox(height: 6),
        FractionallySizedBox(
          alignment: Alignment.centerLeft,
          widthFactor: 0.55,
          child: Container(
            height: 9,
            decoration: BoxDecoration(
              color: const Color(0xFFEAE7D5),
              borderRadius: BorderRadius.circular(5),
            ),
          ),
        ),
      ],
    );
  }
}

class _LineAction extends StatefulWidget {
  const _LineAction({
    super.key,
    this.icon,
    this.text,
    required this.active,
    this.activeColor,
    required this.tooltip,
    required this.onTap,
  });

  final IconData? icon;
  final String? text;
  final bool active;
  final Color? activeColor;
  final String tooltip;
  final VoidCallback onTap;

  @override
  State<_LineAction> createState() => _LineActionState();
}

class _LineActionState extends State<_LineAction> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final background = widget.active
        ? (widget.activeColor ?? AppColors.accent)
        : (_hovered ? AppColors.hover : Colors.transparent);
    final button = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      child: Container(
        width: 27,
        height: 27,
        margin: const EdgeInsets.only(left: 2),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(6),
        ),
        alignment: Alignment.center,
        child: widget.icon != null
            ? Icon(
                widget.icon,
                size: 14,
                color: widget.active ? Colors.white : AppColors.muted,
              )
            : Text(
                widget.text ?? '',
                style: TextStyle(
                  fontSize: 11.5,
                  color: widget.active ? Colors.white : AppColors.muted,
                ),
              ),
      ),
    );
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: _hovered
          ? Tooltip(message: widget.tooltip, child: button)
          : button,
    );
  }
}

class _HintItem extends StatelessWidget {
  const _HintItem({required this.keys, required this.label});

  final List<String> keys;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < keys.length; i++) ...[
          if (i > 0) const SizedBox(width: 2),
          _HintKey(keys[i]),
        ],
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
        ),
      ],
    );
  }
}

class _HintKey extends StatelessWidget {
  const _HintKey(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.panelTint,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 9.5, color: AppColors.inkSoft),
      ),
    );
  }
}

class _BackToTopButton extends StatelessWidget {
  const _BackToTopButton({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '返回顶部 (Home)',
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14000000),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Material(
          color: AppColors.panel,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            hoverColor: AppColors.hover,
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.vertical_align_top_rounded,
                    size: 14,
                    color: AppColors.inkSoft,
                  ),
                  SizedBox(width: 4),
                  Text(
                    '顶部',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: AppColors.inkSoft,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 仅在当前句的激活状态（true/false）真正翻转时才触发重建，避免切句时重绘全部可见行。
class _ActiveLineScope extends StatefulWidget {
  const _ActiveLineScope({
    super.key,
    required this.activeListenable,
    required this.index,
    required this.builder,
  });

  final ValueNotifier<int> activeListenable;
  final int index;
  final Widget Function(BuildContext context, bool active) builder;

  @override
  State<_ActiveLineScope> createState() => _ActiveLineScopeState();
}

class _ActiveLineScopeState extends State<_ActiveLineScope> {
  late bool _active;

  @override
  void initState() {
    super.initState();
    _active = widget.activeListenable.value == widget.index;
    widget.activeListenable.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant _ActiveLineScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeListenable != widget.activeListenable) {
      oldWidget.activeListenable.removeListener(_onChanged);
      widget.activeListenable.addListener(_onChanged);
    }
    _active = widget.activeListenable.value == widget.index;
  }

  @override
  void dispose() {
    widget.activeListenable.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    final next = widget.activeListenable.value == widget.index;
    if (next != _active && mounted) {
      setState(() => _active = next);
    }
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _active);
}
