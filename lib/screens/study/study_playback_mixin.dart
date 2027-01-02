part of '../study_screen.dart';

mixin _StudyPlaybackMixin
    on _StudyScreenStateBase, _StudyWordLookupMixin, _StudyEpisodeLoaderMixin {
  void _scheduleLoopReplay({
    required int loopIndex,
    required Duration start,
    Duration? end,
  }) {
    _cancelLoopPauseTimer();
    final player = _player;
    if (_loopPauseMs <= 0) {
      _armPendingSeek(start, sentenceEnd: end);
      _setPosition(start, force: true);
      if (player != null && _ready.value) {
        player.seek(start);
        player.play();
      }
      return;
    }
    _holdActiveIndex = loopIndex;
    player?.pause();
    _loopPauseTimer = Timer(Duration(milliseconds: _loopPauseMs), () {
      _loopPauseTimer = null;
      if (_disposed || !mounted || _loopIndex != loopIndex) return;
      _holdActiveIndex = null;
      _pausedAtSentenceEnd = false;
      _playbackLastIndex = loopIndex;
      _active.value = loopIndex;
      _armPendingSeek(start, sentenceEnd: end);
      _setPosition(start, force: true);
      final currentPlayer = _player;
      if (currentPlayer != null && _ready.value) {
        currentPlayer.seek(start);
        currentPlayer.play();
      }
    });
  }

  @override
  void _onPlaybackCompleted() {
    final sentences = _sentences;
    final loopIdx = _loopIndex;
    if (loopIdx != null &&
        sentences != null &&
        loopIdx >= 0 &&
        loopIdx < sentences.length) {
      final sentence = sentences[loopIdx];
      final start = sentence.startTime;
      _lastLoopSeek = DateTime.now();
      _holdActiveIndex = null;
      _pausedAtSentenceEnd = false;
      _playbackLastIndex = loopIdx;
      _active.value = loopIdx;
      _scheduleLoopReplay(
        loopIndex: loopIdx,
        start: start,
        end: sentence.endTime,
      );
      return;
    }

    _stopListenTimer();
    _clearPendingSeek();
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

  @override
  void _onPosition(Duration position) {
    if (_disposed || !_ready.value) return;

    final pendingTarget = _pendingSeekTarget;
    final pendingSetAt = _pendingSeekSetAt;
    if (pendingTarget != null && pendingSetAt != null) {
      if (isStalePreSeekPosition(
        position: position,
        target: pendingTarget,
        targetSentenceEnd: _pendingSeekTargetEnd,
        elapsedSinceSeek: DateTime.now().difference(pendingSetAt),
      )) {
        return;
      }
      _clearPendingSeek();
    }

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
      final loopIdx = _loopIndex;
      if (loopIdx != null &&
          _loopPauseTimer == null &&
          (_lastLoopSeek == null ||
              now.difference(_lastLoopSeek!) >
                  const Duration(milliseconds: 400))) {
        _lastLoopSeek = now;
        final loopEnd =
            (loopIdx >= 0 && loopIdx < sentences.length)
            ? sentences[loopIdx].endTime
            : null;
        _scheduleLoopReplay(
          loopIndex: loopIdx,
          start: loopTarget,
          end: loopEnd,
        );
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
        final targetSentence = sentences[jumpTarget];
        final targetStart = targetSentence.startTime;
        _armPendingSeek(targetStart, sentenceEnd: targetSentence.endTime);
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
    if (_playing.value || _loopPauseTimer != null) {
      _cancelLoopPauseTimer();
      _pausedAtSentenceEnd = false;
      _clearPendingSeek();
      _holdActiveIndex = _active.value;
      player.pause();
      return;
    }

    if (_onlyStarred && _starred.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('当前暂无收藏的难句，请先关闭「仅看难句」或收藏句子'),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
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
    _cancelLoopPauseTimer();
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
    final targetSentence = sentences[index];
    final start = targetSentence.startTime;
    _armPendingSeek(start, sentenceEnd: targetSentence.endTime);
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
    final player = _player;
    if (_switchingEpisode || !_ready.value || player == null) return;
    _cancelLoopPauseTimer();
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
    Duration? sentenceEnd;
    if (sentences != null && sentences.isNotEmpty) {
      final idx = sentenceIndexFor(resolved, sentences);
      sentenceEnd = sentences[idx].endTime;
      _active.value = idx;
      _playbackLastIndex = idx;
      if (!keepPauseState || _playing.value) {
        _recordReached(idx);
      }
      if (_autoFollow) _scrollToRaw(idx);
    }

    _armPendingSeek(resolved, sentenceEnd: sentenceEnd);
    player.seek(resolved);
    unawaited(_flushProgress());
  }

  void _nudge(int seconds) {
    _seekTo(_position.value + Duration(seconds: seconds));
  }

  void _playLine(int index) {
    if (_switchingEpisode) return;
    final sentences = _sentences;
    if (sentences == null || index < 0 || index >= sentences.length) return;
    _cancelLoopPauseTimer();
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
    _armPendingSeek(sentence.startTime, sentenceEnd: sentence.endTime);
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
    _cancelLoopPauseTimer();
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
      _armPendingSeek(sentence.startTime, sentenceEnd: sentence.endTime);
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
    var removed = false;
    final nowIso = DateTime.now().toUtc().toIso8601String();
    setState(() {
      if (!_starred.add(index)) {
        _starred.remove(index);
        removed = true;
      }
      _starredChanges[index] = StarredSentenceChange(
        starred: !removed,
        updatedAt: nowIso,
      );
      _invalidateIndexCaches();
      if (removed && _onlyStarred && _loopIndex == index) {
        _loopIndex = null;
      }
    });
    if (removed && _onlyStarred && _starred.isEmpty) {
      _stopAfterIndex = null;
      _stopAfterArmed = false;
      _stopAfterStartedAt = null;
      _pendingJumpTarget = null;
      _pausedAtSentenceEnd = false;
      _clearPendingSeek();
      if (_playing.value) {
        _holdActiveIndex = _active.value;
        _player?.pause();
      }
    }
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

  Future<void> _restartFromBeginning() async {
    if (_restarting) return;
    _dismissWordLookup();
    final episode = _episode;
    final sentences = _sentences;
    if (episode == null || sentences == null) return;
    final seq = _loadSeq;
    setState(() => _restarting = true);
    try {
      final startIdx = _onlyStarred && _starred.isNotEmpty
          ? (_starred.toList()..sort()).first
          : 0;
      final startPos = (startIdx > 0 && startIdx < sentences.length)
          ? sentences[startIdx].startTime
          : Duration.zero;
      if (_pendingListenedSeconds > 0) {
        await _flushProgress();
        if (_disposed || !mounted || _loadSeq != seq) return;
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
      if (_disposed || !mounted || _loadSeq != seq) return;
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
    } finally {
      if (!_disposed && mounted && _loadSeq == seq) {
        setState(() => _restarting = false);
      }
    }
  }
}
