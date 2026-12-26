import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../models/models.dart';

typedef ProgressPersistCallback = Future<void> Function(
  MobileEpisodeProgress progress,
);

int resolveActiveSubtitleIndex(
  List<MobileSubtitleItem> subtitles,
  double currentSeconds,
) {
  if (subtitles.isEmpty) return 0;
  for (var i = 0; i < subtitles.length; i++) {
    final s = subtitles[i];
    if (currentSeconds >= s.start && currentSeconds < s.end) {
      return i;
    }
    if (currentSeconds < s.start) {
      return i > 0 ? i - 1 : 0;
    }
  }
  return subtitles.length - 1;
}

bool shouldRewindForSingleLoop(
  List<MobileSubtitleItem> subtitles, {
  required int activeIndex,
  required double currentSeconds,
}) {
  if (subtitles.isEmpty || activeIndex < 0 || activeIndex >= subtitles.length) {
    return false;
  }
  final cur = subtitles[activeIndex];
  return currentSeconds >= cur.end;
}

bool shouldPauseAfterSentence(
  List<MobileSubtitleItem> subtitles, {
  required int activeIndex,
  required double currentSeconds,
  required bool pauseAfterEachSentence,
}) {
  if (!pauseAfterEachSentence ||
      subtitles.isEmpty ||
      activeIndex < 0 ||
      activeIndex >= subtitles.length) {
    return false;
  }
  return currentSeconds >= subtitles[activeIndex].end;
}

bool shouldRewindForAbLoop(
  List<MobileSubtitleItem> subtitles, {
  required int? startIndex,
  required int? endIndex,
  required double currentSeconds,
}) {
  if (subtitles.isEmpty || startIndex == null || endIndex == null) {
    return false;
  }
  if (startIndex < 0 ||
      endIndex < startIndex ||
      endIndex >= subtitles.length) {
    return false;
  }
  return currentSeconds >= subtitles[endIndex].end;
}

bool isEffectivelyPlaying(PlayerState state) {
  return state.playing && state.processingState != ProcessingState.completed;
}

bool shouldRestartOnPlay({
  required ProcessingState processingState,
  required Duration position,
  required Duration duration,
}) {
  if (processingState == ProcessingState.completed) return true;
  if (duration > Duration.zero && position >= duration) return true;
  return false;
}

bool shouldStopForSleepAtEndOnSingleLoop(
  List<MobileSubtitleItem> subtitles, {
  required int activeIndex,
  required double currentSeconds,
  required bool singleSentenceLoop,
  required bool sleepAtEpisodeEnd,
}) {
  if (!singleSentenceLoop || !sleepAtEpisodeEnd || subtitles.isEmpty) {
    return false;
  }
  if (activeIndex < subtitles.length - 1) return false;
  return shouldRewindForSingleLoop(
    subtitles,
    activeIndex: activeIndex,
    currentSeconds: currentSeconds,
  );
}

int? findNextStarredIndex(Set<int> starredIndices, int currentIndex) {
  int? best;
  for (final idx in starredIndices) {
    if (idx > currentIndex && (best == null || idx < best)) {
      best = idx;
    }
  }
  return best;
}

int? findPreviousStarredIndex(Set<int> starredIndices, int currentIndex) {
  int? best;
  for (final idx in starredIndices) {
    if (idx < currentIndex && (best == null || idx > best)) {
      best = idx;
    }
  }
  return best;
}

enum StarredBoundaryAction { none, jumpToNextStarred, pauseAtEnd }

({StarredBoundaryAction action, int? targetIndex}) resolveStarredPlaybackStep(
  List<MobileSubtitleItem> subtitles, {
  required int activeIndex,
  required double currentSeconds,
  required Set<int> starredIndices,
  required bool onlyStarredPlayback,
}) {
  if (!onlyStarredPlayback || subtitles.isEmpty || starredIndices.isEmpty) {
    return (action: StarredBoundaryAction.none, targetIndex: null);
  }
  final safeIndex = activeIndex.clamp(0, subtitles.length - 1);
  if (starredIndices.contains(safeIndex)) {
    final cur = subtitles[safeIndex];
    if (currentSeconds < cur.end) {
      return (action: StarredBoundaryAction.none, targetIndex: null);
    }
    final next = findNextStarredIndex(starredIndices, safeIndex);
    if (next == null) {
      return (action: StarredBoundaryAction.pauseAtEnd, targetIndex: null);
    }
    if (next > safeIndex + 1 && next < subtitles.length) {
      return (
        action: StarredBoundaryAction.jumpToNextStarred,
        targetIndex: next,
      );
    }
    return (action: StarredBoundaryAction.none, targetIndex: null);
  }

  final next = findNextStarredIndex(starredIndices, safeIndex);
  if (next != null && next < subtitles.length) {
    return (
      action: StarredBoundaryAction.jumpToNextStarred,
      targetIndex: next,
    );
  }
  return (action: StarredBoundaryAction.pauseAtEnd, targetIndex: null);
}

abstract class ListeningPlaybackController extends ChangeNotifier {
  MobileListeningEpisode? get currentEpisode;
  List<MobileSubtitleItem> get subtitles;
  bool get isPlaying;
  Duration get position;
  Duration get duration;
  int get activeSentenceIndex;
  double get speed;
  bool get singleSentenceLoop;
  bool get pauseAfterEachSentence;
  int? get abLoopStartIndex;
  int? get abLoopEndIndex;
  bool get onlyStarredPlayback;
  Set<int> get starredIndices;
  Duration? get sleepTimerRemaining;
  ValueListenable<Duration?> get sleepTimerListenable;
  bool get sleepAtEpisodeEnd;

  Future<void> loadEpisode({
    required MobileListeningEpisode episode,
    required File localAudioFile,
    required List<MobileSubtitleItem> subtitles,
    MobileEpisodeProgress? initialProgress,
    ProgressPersistCallback? onPersistProgress,
    Uri? artUri,
  });

  Future<void> togglePlayPause();
  Future<void> pausePlayback();
  Future<void> seek(Duration position);
  Future<void> seekRelative(Duration delta);
  Future<void> replayCurrentSentence();
  Future<void> jumpToSentence(int index, {bool autoPlay = true});
  Future<void> nextSentence();
  Future<void> previousSentence();
  Future<void> setSpeed(double speed);
  void toggleSingleLoop();
  void togglePauseAfterEachSentence();
  void cycleAbLoop();
  void clearAbLoop();
  void setOnlyStarredPlayback(bool enabled);
  void setSleepTimer(Duration? duration, {bool stopAtEpisodeEnd = false});
  Future<void> toggleStar(int sentenceIndex);
  Future<void> stopAndClear();
}

class ListeningAudioHandler extends BaseAudioHandler
    with SeekHandler, ChangeNotifier
    implements ListeningPlaybackController {
  ListeningAudioHandler() {
    _initSessionAndListeners();
  }

  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;
  StreamSubscription<void>? _noisySub;
  StreamSubscription<PlaybackEvent>? _eventSub;
  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration?>? _durSub;
  StreamSubscription<PlayerState>? _stateSub;
  Timer? _persistTimer;
  Timer? _sleepTimer;
  bool _disposed = false;
  DateTime? _lastPositionNotifyAt;
  Duration _lastNotifiedPosition = Duration.zero;

  MobileListeningEpisode? _currentEpisode;
  List<MobileSubtitleItem> _subtitles = const [];
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  int _activeSentenceIndex = 0;
  int _maxReachedIndex = 0;
  double _speed = 1.0;
  bool _singleSentenceLoop = false;
  bool _pauseAfterEachSentence = false;
  int? _shadowPausedSentenceIndex;
  int? _abLoopStartIndex;
  int? _abLoopEndIndex;
  bool _onlyStarredPlayback = false;
  bool _rewindingSingleLoop = false;
  bool _wasPlayingBeforeInterruption = false;
  DateTime? _sleepDeadline;
  final ValueNotifier<Duration?> _sleepRemainingNotifier =
      ValueNotifier<Duration?>(null);
  bool _sleepAtEpisodeEnd = false;
  Set<int> _starredIndices = <int>{};
  Map<int, MobileStarredChange> _starredChanges = <int, MobileStarredChange>{};
  int _listenedSeconds = 0;
  bool _completed = false;
  DateTime? _lastListenTick;
  ProgressPersistCallback? _onPersistProgress;

  @override
  MobileListeningEpisode? get currentEpisode => _currentEpisode;
  @override
  List<MobileSubtitleItem> get subtitles => _subtitles;
  @override
  bool get isPlaying => _isPlaying;
  @override
  Duration get position => _position;
  @override
  Duration get duration => _duration;
  @override
  int get activeSentenceIndex => _activeSentenceIndex;
  @override
  double get speed => _speed;
  @override
  bool get singleSentenceLoop => _singleSentenceLoop;
  @override
  bool get pauseAfterEachSentence => _pauseAfterEachSentence;
  @override
  int? get abLoopStartIndex => _abLoopStartIndex;
  @override
  int? get abLoopEndIndex => _abLoopEndIndex;
  @override
  bool get onlyStarredPlayback => _onlyStarredPlayback;
  @override
  Set<int> get starredIndices => Set<int>.unmodifiable(_starredIndices);
  @override
  Duration? get sleepTimerRemaining {
    final deadline = _sleepDeadline;
    if (deadline == null) return null;
    final rem = deadline.difference(DateTime.now());
    return rem.isNegative ? Duration.zero : rem;
  }

  @override
  ValueListenable<Duration?> get sleepTimerListenable =>
      _sleepRemainingNotifier;

  @override
  bool get sleepAtEpisodeEnd => _sleepAtEpisodeEnd;

  Future<void> _initSessionAndListeners() async {
    try {
      final session = await AudioSession.instance;
      if (_disposed) return;
      await session.configure(const AudioSessionConfiguration.speech());
      if (_disposed) return;
      _interruptionSub = session.interruptionEventStream.listen((event) {
        if (event.begin) {
          if (_player.playing) {
            _wasPlayingBeforeInterruption = true;
            pause();
          }
        } else {
          if (_wasPlayingBeforeInterruption &&
              (event.type == AudioInterruptionType.pause ||
                  event.type == AudioInterruptionType.duck)) {
            _wasPlayingBeforeInterruption = false;
            play();
          } else {
            _wasPlayingBeforeInterruption = false;
          }
        }
      });
      _noisySub = session.becomingNoisyEventStream.listen((_) {
        _wasPlayingBeforeInterruption = false;
        if (_player.playing) {
          pause();
        }
      });
    } catch (_) {
      // Ignore in non-platform test environments
    }
    if (_disposed) return;

    _eventSub = _player.playbackEventStream.listen(_broadcastState);
    _durSub = _player.durationStream.listen((dur) {
      if (dur != null) {
        _duration = dur;
        final item = mediaItem.value;
        if (item != null && item.duration != dur) {
          mediaItem.add(item.copyWith(duration: dur));
        }
        notifyListeners();
      }
    });
    _stateSub = _player.playerStateStream.listen((state) {
      final playingNow = isEffectivelyPlaying(state);
      if (playingNow != _isPlaying) {
        _isPlaying = playingNow;
        _lastListenTick = playingNow ? DateTime.now() : null;
        if (!playingNow) {
          _persistNow();
        }
        notifyListeners();
      }
      if (state.processingState == ProcessingState.completed) {
        _completed = true;
        _isPlaying = false;
        _lastListenTick = null;
        if (_sleepAtEpisodeEnd) {
          _sleepAtEpisodeEnd = false;
        }
        if (_subtitles.isNotEmpty) {
          _maxReachedIndex = _subtitles.length - 1;
        }
        if (_player.playing) {
          _player.pause().catchError((_) {});
        }
        _persistNow();
        notifyListeners();
      }
    });
    _posSub = _player.positionStream.listen(_handlePositionUpdate);
  }

  Future<void> _rewindSingleLoopTo(Duration target) async {
    if (_rewindingSingleLoop) return;
    _rewindingSingleLoop = true;
    try {
      await _player.seek(target);
      _position = target;
    } finally {
      _rewindingSingleLoop = false;
    }
    notifyListeners();
  }

  Future<void> _jumpStarredDuringPlayback(int targetIndex) async {
    if (_rewindingSingleLoop ||
        targetIndex < 0 ||
        targetIndex >= _subtitles.length) {
      return;
    }
    _rewindingSingleLoop = true;
    try {
      _activeSentenceIndex = targetIndex;
      if (targetIndex > _maxReachedIndex) {
        _maxReachedIndex = targetIndex;
      }
      final targetPos = Duration(
        milliseconds: (_subtitles[targetIndex].start * 1000).round(),
      );
      await _player.seek(targetPos);
      _position = targetPos;
      _schedulePersist();
    } finally {
      _rewindingSingleLoop = false;
    }
    notifyListeners();
  }

  Future<void> _pauseForBoundary({bool markCompleted = false}) async {
    if (_rewindingSingleLoop) return;
    _rewindingSingleLoop = true;
    try {
      if (markCompleted) {
        _completed = true;
      }
      if (_sleepAtEpisodeEnd) {
        _sleepAtEpisodeEnd = false;
      }
      await _player.pause();
      _isPlaying = false;
      _lastListenTick = null;
      await _persistNow();
    } finally {
      _rewindingSingleLoop = false;
    }
    notifyListeners();
  }

  void _handlePositionUpdate(Duration pos) {
    _position = pos;
    if (_isPlaying) {
      final now = DateTime.now();
      if (_lastListenTick != null) {
        final delta = now.difference(_lastListenTick!).inSeconds;
        if (delta >= 1) {
          _listenedSeconds += delta.clamp(1, 5);
          _lastListenTick = now;
        }
      } else {
        _lastListenTick = now;
      }
    }

    final sec = pos.inMilliseconds / 1000.0;
    if (!_rewindingSingleLoop &&
        shouldStopForSleepAtEndOnSingleLoop(
          _subtitles,
          activeIndex: _activeSentenceIndex,
          currentSeconds: sec,
          singleSentenceLoop: _singleSentenceLoop,
          sleepAtEpisodeEnd: _sleepAtEpisodeEnd,
        )) {
      _pauseForBoundary(markCompleted: true);
      return;
    }

    if (_singleSentenceLoop &&
        !_rewindingSingleLoop &&
        shouldRewindForSingleLoop(
          _subtitles,
          activeIndex: _activeSentenceIndex,
          currentSeconds: sec,
        )) {
      final target = _subtitles[_activeSentenceIndex];
      _rewindSingleLoopTo(
        Duration(milliseconds: (target.start * 1000).round()),
      );
      return;
    }

    if (!_singleSentenceLoop &&
        !_rewindingSingleLoop &&
        shouldRewindForAbLoop(
          _subtitles,
          startIndex: _abLoopStartIndex,
          endIndex: _abLoopEndIndex,
          currentSeconds: sec,
        )) {
      final target = _subtitles[_abLoopStartIndex!];
      _activeSentenceIndex = _abLoopStartIndex!;
      _rewindSingleLoopTo(
        Duration(milliseconds: (target.start * 1000).round()),
      );
      return;
    }

    if (!_singleSentenceLoop &&
        _isPlaying &&
        !_rewindingSingleLoop &&
        shouldPauseAfterSentence(
          _subtitles,
          activeIndex: _activeSentenceIndex,
          currentSeconds: sec,
          pauseAfterEachSentence: _pauseAfterEachSentence,
        )) {
      _shadowPausedSentenceIndex = _activeSentenceIndex;
      _pauseForBoundary();
      return;
    }

    if (!_singleSentenceLoop &&
        _onlyStarredPlayback &&
        _isPlaying &&
        !_rewindingSingleLoop &&
        _starredIndices.isNotEmpty) {
      final step = resolveStarredPlaybackStep(
        _subtitles,
        activeIndex: _activeSentenceIndex,
        currentSeconds: sec,
        starredIndices: _starredIndices,
        onlyStarredPlayback: true,
      );
      if (step.action == StarredBoundaryAction.jumpToNextStarred &&
          step.targetIndex != null) {
        _jumpStarredDuringPlayback(step.targetIndex!);
        return;
      }
      if (step.action == StarredBoundaryAction.pauseAtEnd) {
        _pauseForBoundary();
        return;
      }
    }

    var sentenceChanged = false;
    if (_subtitles.isNotEmpty) {
      final idx = resolveActiveSubtitleIndex(_subtitles, sec);
      if (idx != _activeSentenceIndex) {
        _activeSentenceIndex = idx;
        sentenceChanged = true;
        if (idx > _maxReachedIndex) {
          _maxReachedIndex = idx;
        }
        if (idx >= _subtitles.length - 1) {
          _completed = true;
        }
        _schedulePersist();
      }
    }
    final now = DateTime.now();
    final posDeltaMs = (pos - _lastNotifiedPosition).inMilliseconds.abs();
    final elapsedMs = _lastPositionNotifyAt == null
        ? 9999
        : now.difference(_lastPositionNotifyAt!).inMilliseconds;
    final secondChanged = pos.inSeconds != _lastNotifiedPosition.inSeconds;
    if (sentenceChanged ||
        secondChanged ||
        (posDeltaMs >= 250 && elapsedMs >= 250)) {
      _lastPositionNotifyAt = now;
      _lastNotifiedPosition = pos;
      notifyListeners();
    }
  }

  void _broadcastState(PlaybackEvent event) {
    final playing = isEffectivelyPlaying(_player.playerState);
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.skipToPrevious,
          playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
          MediaAction.skipToNext,
          MediaAction.skipToPrevious,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: const {
          ProcessingState.idle: AudioProcessingState.idle,
          ProcessingState.loading: AudioProcessingState.loading,
          ProcessingState.buffering: AudioProcessingState.buffering,
          ProcessingState.ready: AudioProcessingState.ready,
          ProcessingState.completed: AudioProcessingState.completed,
        }[_player.processingState]!,
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
      ),
    );
  }

  @override
  Future<void> loadEpisode({
    required MobileListeningEpisode episode,
    required File localAudioFile,
    required List<MobileSubtitleItem> subtitles,
    MobileEpisodeProgress? initialProgress,
    ProgressPersistCallback? onPersistProgress,
    Uri? artUri,
  }) async {
    _onPersistProgress = onPersistProgress;
    _currentEpisode = episode;
    _subtitles = List<MobileSubtitleItem>.unmodifiable(subtitles);
    _activeSentenceIndex = (initialProgress?.activeSentenceIndex ?? 0)
        .clamp(0, subtitles.isEmpty ? 0 : subtitles.length - 1);
    _maxReachedIndex = initialProgress?.maxReachedIndex ?? _activeSentenceIndex;
    _starredIndices = {...?initialProgress?.starredIndices};
    _starredChanges = Map<int, MobileStarredChange>.of(
      initialProgress?.starredChanges ?? const {},
    );
    _listenedSeconds = initialProgress?.listenedSeconds ?? 0;
    _completed = initialProgress?.completed ?? false;
    _duration = Duration(milliseconds: (episode.duration * 1000).round());
    _onlyStarredPlayback = false;
    _pauseAfterEachSentence = false;
    _shadowPausedSentenceIndex = null;
    _abLoopStartIndex = null;
    _abLoopEndIndex = null;
    _rewindingSingleLoop = false;
    _lastPositionNotifyAt = null;
    _lastNotifiedPosition = Duration.zero;

    mediaItem.add(
      MediaItem(
        id: episode.id,
        album: episode.series,
        title: episode.title,
        artist: episode.isDemo ? 'English Learn · 公共示例' : episode.series,
        duration: _duration,
        artUri: artUri,
      ),
    );

    final loadedDur = await _player.setFilePath(localAudioFile.path);
    if (loadedDur != null) {
      _duration = loadedDur;
      mediaItem.add(mediaItem.value!.copyWith(duration: loadedDur));
    }
    await _player.setSpeed(_speed);

    final initialMs = initialProgress?.positionMs ?? 0;
    if (initialMs > 0 && initialMs < _duration.inMilliseconds) {
      await _player.seek(Duration(milliseconds: initialMs));
      _position = Duration(milliseconds: initialMs);
      if (_subtitles.isNotEmpty) {
        _activeSentenceIndex = resolveActiveSubtitleIndex(
          _subtitles,
          initialMs / 1000.0,
        );
      }
    } else {
      _position = Duration.zero;
    }
    notifyListeners();
  }

  @override
  Future<void> play() async {
    if (_shadowPausedSentenceIndex != null && _subtitles.isNotEmpty) {
      final finished = _shadowPausedSentenceIndex!;
      _shadowPausedSentenceIndex = null;
      final nextIdx = _onlyStarredPlayback && _starredIndices.isNotEmpty
          ? findNextStarredIndex(_starredIndices, finished)
          : (finished + 1 < _subtitles.length ? finished + 1 : null);
      if (nextIdx != null) {
        await jumpToSentence(nextIdx, autoPlay: false);
      } else {
        await seek(Duration.zero);
      }
    }
    if (_onlyStarredPlayback &&
        _starredIndices.isNotEmpty &&
        _subtitles.isNotEmpty) {
      final step = resolveStarredPlaybackStep(
        _subtitles,
        activeIndex: _activeSentenceIndex,
        currentSeconds: _position.inMilliseconds / 1000.0,
        starredIndices: _starredIndices,
        onlyStarredPlayback: true,
      );
      if (step.action == StarredBoundaryAction.pauseAtEnd) {
        final sorted = _starredIndices.toList()..sort();
        await jumpToSentence(sorted.first, autoPlay: false);
      } else if (step.action == StarredBoundaryAction.jumpToNextStarred &&
          step.targetIndex != null) {
        await jumpToSentence(step.targetIndex!, autoPlay: false);
      }
    } else if (shouldRestartOnPlay(
      processingState: _player.processingState,
      position: _position,
      duration: _duration,
    )) {
      await seek(Duration.zero);
    }
    await _player.play();
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    await _persistNow();
  }

  @override
  Future<void> pausePlayback() => pause();

  @override
  Future<void> stop() async {
    await _player.stop();
    await _persistNow();
    await super.stop();
  }

  @override
  Future<void> togglePlayPause() async {
    if (isEffectivelyPlaying(_player.playerState)) {
      await pause();
    } else {
      await play();
    }
  }

  @override
  Future<void> seek(Duration position) async {
    final clamped = position < Duration.zero
        ? Duration.zero
        : (_duration > Duration.zero && position > _duration
            ? _duration
            : position);
    if (_subtitles.isNotEmpty) {
      final idx = resolveActiveSubtitleIndex(
        _subtitles,
        clamped.inMilliseconds / 1000.0,
      );
      _activeSentenceIndex = idx;
      if (idx > _maxReachedIndex) {
        _maxReachedIndex = idx;
      }
    }
    await _player.seek(clamped);
    _position = clamped;
    _schedulePersist();
    notifyListeners();
  }

  @override
  Future<void> seekRelative(Duration delta) {
    return seek(_position + delta);
  }

  @override
  Future<void> replayCurrentSentence() {
    if (_subtitles.isEmpty) {
      return seekRelative(const Duration(seconds: -5));
    }
    return jumpToSentence(_activeSentenceIndex, autoPlay: true);
  }

  @override
  Future<void> skipToNext() => nextSentence();

  @override
  Future<void> skipToPrevious() => previousSentence();

  @override
  Future<void> jumpToSentence(int index, {bool autoPlay = true}) async {
    if (_subtitles.isEmpty) return;
    _shadowPausedSentenceIndex = null;
    final clamped = index.clamp(0, _subtitles.length - 1);
    _activeSentenceIndex = clamped;
    if (clamped > _maxReachedIndex) {
      _maxReachedIndex = clamped;
    }
    final targetPos = Duration(
      milliseconds: (_subtitles[clamped].start * 1000).round(),
    );
    await _player.seek(targetPos);
    _position = targetPos;
    if (autoPlay && !_player.playing) {
      await play();
    }
    _schedulePersist();
    notifyListeners();
  }

  @override
  Future<void> nextSentence() {
    if (_onlyStarredPlayback && _starredIndices.isNotEmpty) {
      final next = findNextStarredIndex(_starredIndices, _activeSentenceIndex);
      if (next == null) return Future<void>.value();
      return jumpToSentence(next);
    }
    return jumpToSentence(_activeSentenceIndex + 1);
  }

  @override
  Future<void> previousSentence() {
    if (_onlyStarredPlayback && _starredIndices.isNotEmpty) {
      final prev =
          findPreviousStarredIndex(_starredIndices, _activeSentenceIndex);
      if (prev == null) return Future<void>.value();
      return jumpToSentence(prev);
    }
    return jumpToSentence(_activeSentenceIndex - 1);
  }

  @override
  Future<void> setSpeed(double speed) async {
    _speed = speed;
    await _player.setSpeed(speed);
    notifyListeners();
  }

  @override
  void toggleSingleLoop() {
    _singleSentenceLoop = !_singleSentenceLoop;
    if (_singleSentenceLoop) {
      _pauseAfterEachSentence = false;
      _shadowPausedSentenceIndex = null;
      _abLoopStartIndex = null;
      _abLoopEndIndex = null;
    }
    notifyListeners();
  }

  @override
  void togglePauseAfterEachSentence() {
    _pauseAfterEachSentence = !_pauseAfterEachSentence;
    _shadowPausedSentenceIndex = null;
    if (_pauseAfterEachSentence) {
      _singleSentenceLoop = false;
      _abLoopStartIndex = null;
      _abLoopEndIndex = null;
    }
    notifyListeners();
  }

  @override
  void cycleAbLoop() {
    if (_subtitles.isEmpty) return;
    if (_abLoopStartIndex == null) {
      _abLoopStartIndex = _activeSentenceIndex.clamp(0, _subtitles.length - 1);
      _abLoopEndIndex = null;
    } else if (_abLoopEndIndex == null) {
      final cur = _activeSentenceIndex.clamp(0, _subtitles.length - 1);
      final a = _abLoopStartIndex!;
      _abLoopStartIndex = a <= cur ? a : cur;
      _abLoopEndIndex = a <= cur ? cur : a;
      _singleSentenceLoop = false;
      _pauseAfterEachSentence = false;
      _shadowPausedSentenceIndex = null;
    } else {
      _abLoopStartIndex = null;
      _abLoopEndIndex = null;
    }
    notifyListeners();
  }

  @override
  void clearAbLoop() {
    if (_abLoopStartIndex == null && _abLoopEndIndex == null) return;
    _abLoopStartIndex = null;
    _abLoopEndIndex = null;
    notifyListeners();
  }

  @override
  void setOnlyStarredPlayback(bool enabled) {
    if (_onlyStarredPlayback == enabled) return;
    _onlyStarredPlayback = enabled;
    if (enabled &&
        _starredIndices.isNotEmpty &&
        _subtitles.isNotEmpty &&
        !_starredIndices.contains(_activeSentenceIndex)) {
      final sorted = _starredIndices.toList()..sort();
      final next =
          findNextStarredIndex(_starredIndices, _activeSentenceIndex) ??
              sorted.first;
      jumpToSentence(next, autoPlay: _isPlaying);
      return;
    }
    notifyListeners();
  }

  @override
  void setSleepTimer(Duration? duration, {bool stopAtEpisodeEnd = false}) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepDeadline = null;
    _sleepRemainingNotifier.value = null;
    _sleepAtEpisodeEnd = stopAtEpisodeEnd;
    if (stopAtEpisodeEnd && _singleSentenceLoop) {
      _singleSentenceLoop = false;
    }

    if (duration != null && duration > Duration.zero) {
      _sleepDeadline = DateTime.now().add(duration);
      _sleepRemainingNotifier.value = duration;
      _sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        final deadline = _sleepDeadline;
        if (deadline == null) {
          timer.cancel();
          _sleepRemainingNotifier.value = null;
          return;
        }
        final rem = deadline.difference(DateTime.now());
        if (rem <= Duration.zero) {
          timer.cancel();
          _sleepTimer = null;
          _sleepDeadline = null;
          _sleepRemainingNotifier.value = null;
          if (_player.playing) {
            pause();
          }
          notifyListeners();
        } else {
          // Only notify the sleep timer widget at 1Hz instead of rebuilding
          // the entire subtitle list and player screen every second.
          _sleepRemainingNotifier.value = rem;
        }
      });
    }
    notifyListeners();
  }

  @override
  Future<void> toggleStar(int sentenceIndex) async {
    final bool nowStarred;
    if (_starredIndices.contains(sentenceIndex)) {
      _starredIndices.remove(sentenceIndex);
      nowStarred = false;
    } else {
      _starredIndices.add(sentenceIndex);
      nowStarred = true;
    }
    _starredChanges[sentenceIndex] = MobileStarredChange(
      starred: nowStarred,
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
    notifyListeners();
    await _persistNow();
  }

  @override
  Future<void> stopAndClear() async {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepDeadline = null;
    _sleepRemainingNotifier.value = null;
    _sleepAtEpisodeEnd = false;
    _wasPlayingBeforeInterruption = false;
    await _persistNow();
    await _player.stop();
    try {
      await super.stop();
    } catch (_) {}
    _currentEpisode = null;
    _subtitles = const [];
    _isPlaying = false;
    _position = Duration.zero;
    _duration = Duration.zero;
    _activeSentenceIndex = 0;
    _onlyStarredPlayback = false;
    _pauseAfterEachSentence = false;
    _shadowPausedSentenceIndex = null;
    _abLoopStartIndex = null;
    _abLoopEndIndex = null;
    _starredIndices.clear();
    _starredChanges.clear();
    notifyListeners();
  }

  void _schedulePersist() {
    _persistTimer?.cancel();
    _persistTimer = Timer(const Duration(seconds: 2), () {
      _persistNow();
    });
  }

  Future<void> _persistNow() async {
    _persistTimer?.cancel();
    final ep = _currentEpisode;
    final cb = _onPersistProgress;
    if (ep == null || cb == null) return;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final stars = _starredIndices.toList()..sort();
    final prog = MobileEpisodeProgress(
      episodeId: ep.id,
      positionMs: _position.inMilliseconds,
      durationMs: _duration.inMilliseconds,
      activeSentenceIndex: _activeSentenceIndex,
      totalSentences: _subtitles.length,
      maxReachedIndex: _maxReachedIndex,
      starredIndices: stars,
      starredChanges: Map<int, MobileStarredChange>.unmodifiable(
        _starredChanges,
      ),
      listenedSeconds: _listenedSeconds,
      completed: _completed,
      lastStudiedAt: nowIso,
      updatedAt: nowIso,
    );
    try {
      await cb(prog);
    } catch (_) {}
  }

  @override
  Future<void> onTaskRemoved() async {
    await stopAndClear();
    await super.onTaskRemoved();
  }

  Future<void> disposeHandler() async {
    if (_disposed) return;
    _disposed = true;
    _persistTimer?.cancel();
    _persistTimer = null;
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepRemainingNotifier.dispose();
    await _interruptionSub?.cancel();
    await _noisySub?.cancel();
    await _eventSub?.cancel();
    await _posSub?.cancel();
    await _durSub?.cancel();
    await _stateSub?.cancel();
    await _player.dispose();
  }
}
