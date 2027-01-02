part of '../study_screen.dart';

mixin _StudyEpisodeLoaderMixin on _StudyScreenStateBase {
  void _resetEpisodeState(Episode? nextEpisode) {
    _cancelLoopPauseTimer();
    _lookupContextCancelToken?.cancel();
    _lookupContextCancelToken = null;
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
    _retryingAudio = false;
    _restarting = false;

    _loopIndex = null;
    _stopAfterIndex = null;
    _stopAfterArmed = false;
    _stopAfterStartedAt = null;
    _holdActiveIndex = null;
    _preSeekInTailWindow = false;
    _lastLoopSeek = null;
    _lastJumpSeek = null;
    _pendingJumpTarget = null;
    _clearPendingSeek();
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
    _lookupDragDelta = Offset.zero;
    _lookupPinned = false;
    _lookupLoading = false;
    _lookupResult = null;
    _lookupError = null;
    _lookupCanRetry = false;
    _lookupSaved = false;
    _lookupSaving = false;
    _lookupContextMeaning = null;
    _lookupContextLoading = false;
    _lookupContextError = null;
    _lookupContextSaved = false;
    _pointerOverPopover = false;
    _searchOpen = false;
    _searchController.clear();
    _searchMatches = const [];
    _searchMatchCursor = 0;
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
    _retryingAudio = false;
    _restarting = false;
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

    final pendingJump = _app.takePendingStudySentenceIndex(episode.dirPath);
    if (pendingJump != null && sentences.isNotEmpty) {
      restoreIndex = pendingJump.clamp(0, maxAllowedIndex);
      restoreMs = sentences[restoreIndex].startTime.inMilliseconds;
    }

    _sentences = sentences;
    _starred
      ..clear()
      ..addAll(validStars);
    _starredChanges
      ..clear()
      ..addAll({
        for (final entry
            in (saved?.starredChanges ?? const <int, StarredSentenceChange>{})
                .entries)
          if (entry.key >= 0 && entry.key < sentences.length)
            entry.key: entry.value,
      });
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
      const missingMsg = '这一集没有找到音频文件（audio.*），只能阅读文本。';
      _audioError = missingMsg;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_disposed || !mounted || _loadSeq != seq) return;
        setState(() => _audioError = missingMsg);
      });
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
      await player.setVolume(_muted ? 0.0 : _volume);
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
    if (_retryingAudio) return;
    final audioPath = _episode?.audioPath;
    if (audioPath == null) return;
    final seq = _loadSeq;
    setState(() {
      _retryingAudio = true;
      _audioError = null;
      _audioBuffering = false;
      _ready.value = false;
    });
    try {
      await _openAudio(audioPath, seq, _position.value.inMilliseconds);
    } finally {
      if (!_disposed && mounted && _loadSeq == seq) {
        setState(() => _retryingAudio = false);
      }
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
      if (_ticksSinceSave >= 15) {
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
        _starred.isEmpty &&
        _starredChanges.isEmpty) {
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
      starredChanges: Map<int, StarredSentenceChange>.unmodifiable(
        _starredChanges,
      ),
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
}
