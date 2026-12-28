part of 'app_state.dart';

mixin _AppStateCheckInMixin on _AppStateBase {
  Map<DateTime, Set<CheckInSource>> get checkInRecords => _checkInRecords;

  Set<DateTime> get checkedDays =>
      Set<DateTime>.unmodifiable(_checkInRecords.keys);

  set checkedDays(Set<DateTime> value) {
    _checkInRecords = _freezeCheckInRecords(<DateTime, Set<CheckInSource>>{
      for (final date in value)
        normalizeCheckInDate(date):
            _checkInRecords[normalizeCheckInDate(date)] ??
            const <CheckInSource>{},
    });
    _persistedCheckInRecords = _checkInRecords;
  }

  Set<CheckInSource> checkInSourcesFor(DateTime date) {
    return _checkInRecords[normalizeCheckInDate(date)] ??
        const <CheckInSource>{};
  }

  Future<void> _loadCheckIns({bool notify = true, bool replace = false}) {
    final existingLoad = _checkInsLoadFuture;
    if (existingLoad != null) {
      if (!replace) return existingLoad;
      return existingLoad.then(
        (_) => _loadCheckIns(notify: notify, replace: true),
      );
    }

    final loadFuture = () async {
      var needsPersistMerged = false;
      Map<DateTime, Set<CheckInSource>>? mergedSnapshot;
      try {
        final loaded = await _checkInStore.loadRecords();
        final frozenLoaded = _freezeCheckInRecords(loaded);
        if (replace) {
          _checkInRecords = frozenLoaded;
          _persistedCheckInRecords = frozenLoaded;
          checkInError = null;
        } else {
          final merged = <DateTime, Set<CheckInSource>>{};
          for (final entry in loaded.entries) {
            merged[normalizeCheckInDate(entry.key)] = Set<CheckInSource>.from(
              entry.value,
            );
          }
          // 保留加载前可能已写入内存的打卡，避免并发覆盖，并在有新增时写回磁盘。
          for (final entry in _checkInRecords.entries) {
            final day = normalizeCheckInDate(entry.key);
            final target = merged[day];
            if (target == null) {
              merged[day] = Set<CheckInSource>.from(entry.value);
              needsPersistMerged = true;
            } else {
              final beforeLen = target.length;
              target.addAll(entry.value);
              if (target.length != beforeLen) {
                needsPersistMerged = true;
              }
            }
          }
          mergedSnapshot = _freezeCheckInRecords(merged);
          _checkInRecords = mergedSnapshot;
          _persistedCheckInRecords = frozenLoaded;
          checkInError = null;
        }
      } catch (error, stack) {
        AppLogger.write('AppState.loadCheckIns', error, stack);
        checkInError = '打卡记录读取失败';
      } finally {
        checkInsLoading = false;
        _checkInsLoadFuture = null;
        if (notify) notifyListeners();
      }

      if (!replace && needsPersistMerged && mergedSnapshot != null) {
        final snapshot = mergedSnapshot;
        _pendingCheckInWrites += 1;
        final saveFuture = _checkInSaveChain.then((_) async {
          try {
            await _checkInStore.saveRecords(snapshot);
            _persistedCheckInRecords = snapshot;
          } catch (error, stack) {
            AppLogger.write(
              'AppState.loadCheckIns.persistMerged',
              error,
              stack,
            );
          }
        });
        _checkInSaveChain = saveFuture;
        await saveFuture;
        _pendingCheckInWrites -= 1;
      }
    }();
    _checkInsLoadFuture = loadFuture;
    return loadFuture;
  }

  Future<void> _syncListeningAutoCheckIn({DateTime? now}) async {
    final effectiveNow = now ?? DateTime.now();
    if (listeningProgress.todayListenedSeconds(effectiveNow) <
        autoCheckInListeningSeconds) {
      return;
    }
    await recordCheckIn(CheckInSource.listening, now: effectiveNow);
  }

  bool isCheckedIn(DateTime date) {
    return _checkInRecords.containsKey(normalizeCheckInDate(date));
  }

  /// 记录某日打卡及触发来源（支持自动触发与手动兜底）。
  ///
  /// 返回值表示本次调用是否「首次点亮」该日期；若当天已打卡但新增了其他学习模块来源，
  /// 会静默追加该来源并落盘，方便日历展示完整学习轨迹。
  Future<bool> recordCheckIn(CheckInSource source, {DateTime? now}) async {
    final today = normalizeCheckInDate(now ?? DateTime.now());
    if (source == CheckInSource.manual && checkInsLoading) return false;

    final pendingLoad = _checkInsLoadFuture;
    if (pendingLoad != null) {
      await pendingLoad;
    }

    final existing = _checkInRecords[today];
    final isFirstForDay = existing == null;
    if (!isFirstForDay) {
      if (source == CheckInSource.manual || existing.contains(source)) {
        return false;
      }
    }

    final next = <DateTime, Set<CheckInSource>>{
      for (final entry in _checkInRecords.entries)
        entry.key: Set<CheckInSource>.from(entry.value),
    };
    next.putIfAbsent(today, () => <CheckInSource>{}).add(source);

    _checkInRecords = _freezeCheckInRecords(next);
    checkInError = null;
    notifyListeners();

    final snapshot = _checkInRecords;
    var failed = false;
    _pendingCheckInWrites += 1;
    final saveFuture = _checkInSaveChain.then((_) async {
      try {
        await _checkInStore.saveRecords(snapshot);
        _persistedCheckInRecords = snapshot;
      } catch (error, stack) {
        failed = true;
        AppLogger.write('AppState.recordCheckIn', error, stack);
      }
    });
    _checkInSaveChain = saveFuture;
    await saveFuture;
    _pendingCheckInWrites -= 1;

    if (failed) {
      if (_pendingCheckInWrites == 0 &&
          !identical(_checkInRecords, _persistedCheckInRecords)) {
        _checkInRecords = _persistedCheckInRecords;
      }
      if (source == CheckInSource.manual) {
        checkInError = '打卡保存失败，请重试';
      }
      notifyListeners();
      return false;
    }
    return isFirstForDay;
  }

  Future<void> checkInToday({DateTime? now}) async {
    await recordCheckIn(CheckInSource.manual, now: now);
  }

  Map<DateTime, Set<CheckInSource>> _freezeCheckInRecords(
    Map<DateTime, Set<CheckInSource>> source,
  ) {
    return Map<DateTime, Set<CheckInSource>>.unmodifiable({
      for (final entry in source.entries)
        normalizeCheckInDate(entry.key): Set<CheckInSource>.unmodifiable(
          entry.value,
        ),
    });
  }
}
