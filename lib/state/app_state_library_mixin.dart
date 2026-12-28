part of 'app_state.dart';

mixin _AppStateLibraryMixin on _AppStateBase, _AppStateCheckInMixin {
  Future<void> _loadLibraryView({bool notify = true}) async {
    try {
      libraryView = await _libraryViewService.load();
    } catch (_) {
      libraryView = const LibraryViewPreferences();
    }
    if (notify) notifyListeners();
  }

  Future<void> _loadListeningProgress({bool notify = true}) async {
    try {
      listeningProgress = await _listeningProgressService.load();
    } catch (_) {
      listeningProgress = const ListeningProgressData();
    }
    if (notify) notifyListeners();
  }

  Future<void> _loadLocalSourceHistory({bool notify = true}) async {
    try {
      localSourceHistory = await _localSourceHistoryStore.load();
    } catch (_) {
      localSourceHistory = const [];
    } finally {
      if (notify) notifyListeners();
    }
  }

  Future<void> _persistLocalSourceHistory() {
    final snapshot = List<LocalSourceHistoryEntry>.from(localSourceHistory);
    _localSourceHistorySaveChain = _localSourceHistorySaveChain.then((_) async {
      try {
        await _localSourceHistoryStore.save(snapshot);
      } catch (error, stack) {
        AppLogger.write('AppState.saveLocalSourceHistory', error, stack);
      }
    });
    return _localSourceHistorySaveChain;
  }

  void _recordLocalSourceHistory({
    String? sourceUrl,
    String? sourceGuid,
    int? page,
    String title = '',
    DateTime? processedAt,
    bool isClip = false,
  }) {
    final normalizedUrl = normalizeSourceUrl(sourceUrl ?? '', page: page);
    final normalizedGuid = normalizeSourceGuid(sourceGuid ?? '');
    if (normalizedUrl.isEmpty && normalizedGuid.isEmpty) return;
    localSourceHistory = upsertLocalSourceHistory(
      localSourceHistory,
      LocalSourceHistoryEntry(
        url: normalizedUrl,
        guid: normalizedGuid,
        title: title,
        processedAt: processedAt ?? DateTime.now(),
        isClip: isClip,
      ),
      maxEntries: LocalSourceHistoryStore.maxEntries,
    );
    unawaited(_persistLocalSourceHistory());
  }

  LocalSourceHistoryEntry? findLocalTranscriptionRecord({
    String? sourceUrl,
    String? sourceGuid,
    int? page,
    bool preferClip = false,
  }) {
    return findLocalSourceHistoryEntry(
      localSourceHistory,
      sourceUrl: sourceUrl,
      sourceGuid: sourceGuid,
      page: page,
      preferClip: preferClip,
    );
  }

  EpisodeProgress? progressForEpisode(String dirPath) {
    return listeningProgress.forEpisode(dirPath);
  }

  Future<void> saveEpisodeProgress(
    String dirPath,
    EpisodeProgress progress, {
    int addListenedSeconds = 0,
    DateTime? now,
    bool fromSync = false,
  }) async {
    final normalized = p.normalize(dirPath);
    final existing = listeningProgress.forEpisode(normalized);
    if (addListenedSeconds == 0 &&
        _sameEpisodeProgressState(existing, progress)) {
      return;
    }

    final nextEpisodes = <String, EpisodeProgress>{};
    for (final entry in listeningProgress.episodes.entries) {
      if (!p.equals(entry.key, normalized)) {
        nextEpisodes[entry.key] = entry.value;
      }
    }
    if (progress.hasMeaningfulState) {
      nextEpisodes[normalized] = progress;
    }

    final effectiveNow = now ?? DateTime.now();
    var nextDaily = listeningProgress.dailySeconds;
    if (addListenedSeconds > 0) {
      final key = listeningDayKey(effectiveNow);
      nextDaily = <String, int>{
        ...listeningProgress.dailySeconds,
        key: (listeningProgress.dailySeconds[key] ?? 0) + addListenedSeconds,
      };
    }

    listeningProgress = ListeningProgressData(
      episodes: Map<String, EpisodeProgress>.unmodifiable(nextEpisodes),
      dailySeconds: Map<String, int>.unmodifiable(nextDaily),
    );
    if (!fromSync) {
      _listeningSyncRevision++;
    }
    notifyListeners();
    await _persistListeningProgress();
    if (listeningProgress.todayListenedSeconds(effectiveNow) >=
        autoCheckInListeningSeconds) {
      await recordCheckIn(CheckInSource.listening, now: effectiveNow);
    }
  }

  bool _sameEpisodeProgressState(EpisodeProgress? a, EpisodeProgress b) {
    if (a == null) return !b.hasMeaningfulState;
    if (!b.hasMeaningfulState) return false;
    return a.positionMs == b.positionMs &&
        a.durationMs == b.durationMs &&
        a.activeSentenceIndex == b.activeSentenceIndex &&
        a.totalSentences == b.totalSentences &&
        a.maxReachedIndex == b.maxReachedIndex &&
        a.listenedSeconds == b.listenedSeconds &&
        a.completed == b.completed &&
        a.starredIndices.length == b.starredIndices.length &&
        a.starredIndices.containsAll(b.starredIndices);
  }

  Future<void> resetEpisodeProgress(
    String dirPath, {
    bool keepStarred = true,
  }) async {
    final existing = progressForEpisode(dirPath);
    if (existing == null) return;
    final reset = EpisodeProgress(
      durationMs: existing.durationMs,
      totalSentences: existing.totalSentences,
      starredIndices: keepStarred ? existing.starredIndices : const <int>{},
      listenedSeconds: existing.listenedSeconds,
    );
    await saveEpisodeProgress(dirPath, reset);
  }

  Future<void> _persistListeningProgress() {
    final snapshot = listeningProgress;
    _progressSaveChain = _progressSaveChain.then((_) async {
      try {
        await _listeningProgressService.save(snapshot);
      } catch (error, stack) {
        AppLogger.write('AppState.saveListeningProgress', error, stack);
      }
    });
    return _progressSaveChain;
  }

  Future<void> _applyEpisodeRenameToProgress(
    Episode episode,
    String newPath,
  ) async {
    final existing = listeningProgress.forEpisode(episode.dirPath);
    if (existing == null) return;
    final nextEpisodes = <String, EpisodeProgress>{};
    for (final entry in listeningProgress.episodes.entries) {
      if (!p.equals(entry.key, episode.dirPath)) {
        nextEpisodes[entry.key] = entry.value;
      }
    }
    nextEpisodes[p.normalize(newPath)] = existing;
    listeningProgress = listeningProgress.copyWith(
      episodes: Map<String, EpisodeProgress>.unmodifiable(nextEpisodes),
    );
    notifyListeners();
    await _persistListeningProgress();
  }

  Future<void> _applySeriesRenameToProgress(
    String oldDirectory,
    String newDirectory,
  ) async {
    var changed = false;
    final nextEpisodes = <String, EpisodeProgress>{};
    for (final entry in listeningProgress.episodes.entries) {
      final path = entry.key;
      if (p.equals(path, oldDirectory)) {
        nextEpisodes[p.normalize(newDirectory)] = entry.value;
        changed = true;
      } else if (p.isWithin(oldDirectory, path)) {
        final migrated = p.normalize(
          p.join(newDirectory, p.relative(path, from: oldDirectory)),
        );
        nextEpisodes[migrated] = entry.value;
        changed = true;
      } else {
        nextEpisodes[path] = entry.value;
      }
    }
    if (!changed) return;
    listeningProgress = listeningProgress.copyWith(
      episodes: Map<String, EpisodeProgress>.unmodifiable(nextEpisodes),
    );
    notifyListeners();
    await _persistListeningProgress();
  }

  Future<void> _removeProgressForEpisode(Episode episode) async {
    final existing = listeningProgress.forEpisode(episode.dirPath);
    if (existing == null) return;
    final nextEpisodes = <String, EpisodeProgress>{};
    for (final entry in listeningProgress.episodes.entries) {
      if (!p.equals(entry.key, episode.dirPath)) {
        nextEpisodes[entry.key] = entry.value;
      }
    }
    listeningProgress = listeningProgress.copyWith(
      episodes: Map<String, EpisodeProgress>.unmodifiable(nextEpisodes),
    );
    notifyListeners();
    await _persistListeningProgress();
  }

  Future<void> _removeProgressForSeries(String targetDirectory) async {
    var changed = false;
    final nextEpisodes = <String, EpisodeProgress>{};
    for (final entry in listeningProgress.episodes.entries) {
      final canonical = p.canonicalize(entry.key);
      if (canonical == targetDirectory ||
          p.isWithin(targetDirectory, canonical)) {
        changed = true;
        continue;
      }
      nextEpisodes[entry.key] = entry.value;
    }
    if (!changed) return;
    listeningProgress = listeningProgress.copyWith(
      episodes: Map<String, EpisodeProgress>.unmodifiable(nextEpisodes),
    );
    notifyListeners();
    await _persistListeningProgress();
  }

  Future<void> setLibrarySortMode(LibrarySortMode mode) async {
    if (libraryView.sortMode == mode) return;
    libraryView = libraryView.copyWith(sortMode: mode);
    notifyListeners();
    await _persistLibraryView();
  }

  Future<void> setCustomEpisodeOrder(String series, List<String> paths) async {
    final order = <String, List<String>>{
      ...libraryView.episodeOrder,
      series: List<String>.from(paths),
    };
    libraryView = libraryView.copyWith(
      sortMode: LibrarySortMode.custom,
      episodeOrder: order,
    );
    notifyListeners();
    await _persistLibraryView();
  }

  Future<void> _persistLibraryView() async {
    try {
      await _libraryViewService.save(libraryView);
    } catch (_) {
      // 写入失败时保留本次会话内的排序，不打断使用。
    }
  }

  Future<void> _applyEpisodeRenameToOrder(
    Episode episode,
    String newPath,
  ) async {
    final existing = libraryView.episodeOrder[episode.series];
    if (existing == null ||
        !existing.any((path) => p.equals(path, episode.dirPath))) {
      return;
    }
    final isDirectSeries = p.equals(
      p.normalize(episode.dirPath),
      seriesDirectoryOf(episode),
    );
    final newSeries = isDirectSeries ? p.basename(newPath) : episode.series;
    final updated = existing
        .map((path) => p.equals(path, episode.dirPath) ? newPath : path)
        .toList(growable: false);
    final next = {...libraryView.episodeOrder}..remove(episode.series);
    next[newSeries] = updated;
    libraryView = libraryView.copyWith(episodeOrder: next);
    await _persistLibraryView();
  }

  Future<void> _applySeriesRenameToOrder(
    String oldSeries,
    String oldDirectory,
    String newDirectory,
  ) async {
    final existing = libraryView.episodeOrder[oldSeries];
    if (existing == null) return;
    final updated = existing
        .map((path) {
          if (p.equals(path, oldDirectory)) return newDirectory;
          if (p.isWithin(oldDirectory, path)) {
            return p.join(newDirectory, p.relative(path, from: oldDirectory));
          }
          return path;
        })
        .toList(growable: false);
    final next = {...libraryView.episodeOrder}..remove(oldSeries);
    next[p.basename(newDirectory)] = updated;
    libraryView = libraryView.copyWith(episodeOrder: next);
    await _persistLibraryView();
  }

  Future<void> _removeOrderedEpisode(Episode episode) async {
    final existing = libraryView.episodeOrder[episode.series];
    if (existing == null ||
        !existing.any((path) => p.equals(path, episode.dirPath))) {
      return;
    }
    final updated = existing
        .where((path) => !p.equals(path, episode.dirPath))
        .toList(growable: false);
    final next = {...libraryView.episodeOrder};
    if (updated.isEmpty) {
      next.remove(episode.series);
    } else {
      next[episode.series] = updated;
    }
    libraryView = libraryView.copyWith(episodeOrder: next);
    await _persistLibraryView();
  }

  Future<void> _removeOrderedSeries(String series) async {
    if (!libraryView.episodeOrder.containsKey(series)) return;
    final next = {...libraryView.episodeOrder}..remove(series);
    libraryView = libraryView.copyWith(episodeOrder: next);
    await _persistLibraryView();
  }

  Future<void> refreshLibrary({
    bool notify = true,
    bool silent = false,
    Duration? minInterval,
  }) async {
    if (_refreshing) return;
    if (minInterval != null && _lastLibraryRefreshAt != null) {
      if (DateTime.now().difference(_lastLibraryRefreshAt!) < minInterval) {
        return;
      }
    }
    _refreshing = true;
    final showLoading = !silent || episodes.isEmpty;
    if (showLoading) {
      libraryLoading = true;
      libraryError = null;
      if (notify) notifyListeners();
    }
    var changed = showLoading;
    try {
      final scanned = await _libraryService.scan();
      _lastLibraryRefreshAt = DateTime.now();
      if (!_sameEpisodes(episodes, scanned) || libraryError != null) {
        episodes = scanned;
        libraryError = null;
        changed = true;
      }
    } catch (error) {
      final nextError = '$error';
      if (libraryError != nextError || episodes.isNotEmpty) {
        libraryError = nextError;
        episodes = const [];
        changed = true;
      }
    } finally {
      _refreshing = false;
      if (libraryLoading) {
        libraryLoading = false;
        changed = true;
      }
      if (notify && changed) notifyListeners();
    }
  }

  bool _sameEpisodes(List<Episode> a, List<Episode> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].dirPath != b[i].dirPath ||
          a[i].audioPath != b[i].audioPath ||
          a[i].updatedAt != b[i].updatedAt) {
        return false;
      }
    }
    return true;
  }

  Future<String?> deleteEpisode(Episode episode) async {
    final root = p.canonicalize(config.outputDir);
    final target = p.canonicalize(episode.dirPath);
    if (target == root || !p.isWithin(root, target)) {
      return '这一集不在输出目录中，已拒绝删除。';
    }

    if (activeEpisode?.dirPath == episode.dirPath) {
      activeEpisode = null;
      view = AppView.home;
      notifyListeners();
      // 等精听页释放播放器对音频文件的占用。
      await Future<void>.delayed(const Duration(milliseconds: 350));
    }

    try {
      await _trashService.moveDirectoryToRecycleBin(target);
    } catch (error) {
      return '$error';
    }

    await _removeOrderedEpisode(episode);
    await _removeProgressForEpisode(episode);
    if (findLocalTranscriptionRecord(
          sourceUrl: episode.sourceUrl,
          sourceGuid: episode.sourceGuid,
          preferClip: episode.isClip,
        ) ==
        null) {
      _recordLocalSourceHistory(
        sourceUrl: episode.sourceUrl,
        sourceGuid: episode.sourceGuid,
        title: episode.folder,
        processedAt: episode.updatedAt,
        isClip: episode.isClip,
      );
    }
    episodes = episodes
        .where((item) => item.dirPath != episode.dirPath)
        .toList();
    notifyListeners();
    await refreshLibrary();
    return null;
  }

  String? _validateFolderName(String name) {
    if (name.isEmpty) return '名称不能为空。';
    if (name.length > 120) return '名称太长，请控制在 120 个字符以内。';
    if (RegExp(r'[<>:"/\\|?*\x00-\x1F]').hasMatch(name)) {
      return r'名称不能包含 \ / : * ? " < > | 等字符。';
    }
    if (name.endsWith('.')) return '名称不能以句点结尾。';

    const reserved = {
      'CON',
      'PRN',
      'AUX',
      'NUL',
      'COM1',
      'COM2',
      'COM3',
      'COM4',
      'COM5',
      'COM6',
      'COM7',
      'COM8',
      'COM9',
      'LPT1',
      'LPT2',
      'LPT3',
      'LPT4',
      'LPT5',
      'LPT6',
      'LPT7',
      'LPT8',
      'LPT9',
    };
    if (reserved.contains(name.split('.').first.toUpperCase())) {
      return '这个名称是 Windows 保留名，请换一个。';
    }
    return null;
  }

  /// 返回一集所属的系列目录；兼容系列目录下直接放 sentences.json 的情况。
  String seriesDirectoryOf(Episode episode) {
    final parent = p.dirname(episode.dirPath);
    final root = p.canonicalize(config.outputDir);
    if (p.equals(p.canonicalize(parent), root)) {
      return p.normalize(episode.dirPath);
    }
    return p.normalize(parent);
  }

  Future<String?> renameEpisode(Episode episode, String newName) async {
    final name = newName.trim();
    final invalid = _validateFolderName(name);
    if (invalid != null) return invalid;

    final root = p.canonicalize(config.outputDir);
    final source = p.canonicalize(episode.dirPath);
    final target = p.canonicalize(p.join(p.dirname(source), name));
    if (source == root || !p.isWithin(root, source)) {
      return '这一集不在输出目录中，已拒绝重命名。';
    }
    if (!p.isWithin(root, target)) {
      return '新名称不在输出目录中，已拒绝重命名。';
    }
    final sourceDir = Directory(p.normalize(episode.dirPath));
    final targetPath = p.join(p.dirname(sourceDir.path), name);
    final isCaseOnlyRename = target == source && targetPath != sourceDir.path;
    if (target == source && !isCaseOnlyRename) return null;

    if (activeEpisode?.dirPath == episode.dirPath) {
      if (view == AppView.study) {
        return '正在精听这一集，请先返回列表再重命名。';
      }
      activeEpisode = null;
      // 等精听页释放播放器对音频文件的占用。
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }

    if (!await sourceDir.exists()) {
      return '文件夹不存在，可能已被移动或删除。';
    }
    if (!isCaseOnlyRename &&
        (await Directory(targetPath).exists() ||
            await File(targetPath).exists())) {
      return '同一位置已经有同名的文件或文件夹。';
    }

    try {
      // 不要用 canonicalize 后的路径执行重命名：Windows 下它会统一转成小写。
      await sourceDir.rename(targetPath);
    } on FileSystemException catch (error) {
      return '重命名失败：${error.message}';
    } catch (error) {
      return '重命名失败：$error';
    }

    await _applyEpisodeRenameToOrder(episode, targetPath);
    await _applyEpisodeRenameToProgress(episode, targetPath);
    await refreshLibrary();
    return null;
  }

  Future<String?> renameSeries(List<Episode> group, String newName) async {
    if (group.isEmpty) return '系列文件夹为空。';
    final name = newName.trim();
    final invalid = _validateFolderName(name);
    if (invalid != null) return invalid;

    final directory = seriesDirectoryOf(group.first);
    final root = p.canonicalize(config.outputDir);
    final source = p.canonicalize(directory);
    final target = p.canonicalize(p.join(p.dirname(source), name));
    if (source == root || !p.isWithin(root, source)) {
      return '这个系列不在输出目录中，已拒绝重命名。';
    }
    if (!p.isWithin(root, target)) {
      return '新名称不在输出目录中，已拒绝重命名。';
    }
    final sourceDir = Directory(directory);
    final targetPath = p.join(p.dirname(sourceDir.path), name);
    final isCaseOnlyRename = target == source && targetPath != sourceDir.path;
    if (target == source && !isCaseOnlyRename) return null;

    final active = activeEpisode;
    if (active != null) {
      final activePath = p.canonicalize(active.dirPath);
      if (activePath == source || p.isWithin(source, activePath)) {
        if (view == AppView.study) {
          return '正在精听这个系列里的一集，请先返回列表再重命名。';
        }
        activeEpisode = null;
        await Future<void>.delayed(const Duration(milliseconds: 250));
      }
    }

    if (!await sourceDir.exists()) {
      return '文件夹不存在，可能已被移动或删除。';
    }
    if (!isCaseOnlyRename &&
        (await Directory(targetPath).exists() ||
            await File(targetPath).exists())) {
      return '同一位置已经有同名的文件或文件夹。';
    }

    try {
      // 不要用 canonicalize 后的路径执行重命名：Windows 下它会统一转成小写。
      await sourceDir.rename(targetPath);
    } on FileSystemException catch (error) {
      return '重命名失败：${error.message}';
    } catch (error) {
      return '重命名失败：$error';
    }

    await _applySeriesRenameToOrder(group.first.series, directory, targetPath);
    await _applySeriesRenameToProgress(directory, targetPath);
    await refreshLibrary();
    return null;
  }

  Future<String?> deleteSeries(List<Episode> group) async {
    if (group.isEmpty) return '系列文件夹为空。';
    final directory = seriesDirectoryOf(group.first);
    final root = p.canonicalize(config.outputDir);
    final target = p.canonicalize(directory);
    if (target == root || !p.isWithin(root, target)) {
      return '这个系列不在输出目录中，已拒绝删除。';
    }

    final active = activeEpisode;
    if (active != null) {
      final activePath = p.canonicalize(active.dirPath);
      if (activePath == target || p.isWithin(target, activePath)) {
        activeEpisode = null;
        view = AppView.home;
        notifyListeners();
        // 等精听页释放播放器对音频文件的占用。
        await Future<void>.delayed(const Duration(milliseconds: 350));
      }
    }

    try {
      await _trashService.moveDirectoryToRecycleBin(directory);
    } catch (error) {
      return '$error';
    }

    await _removeOrderedSeries(group.first.series);
    await _removeProgressForSeries(target);
    episodes = episodes.where((item) {
      final path = p.canonicalize(item.dirPath);
      return path != target && !p.isWithin(target, path);
    }).toList();
    notifyListeners();
    await refreshLibrary();
    return null;
  }

  Episode? findGeneratedEpisode({
    String? sourceUrl,
    String? sourceGuid,
    int? page,
    bool preferClip = false,
  }) {
    final normalizedGuid = normalizeSourceGuid(sourceGuid ?? '');
    final normalizedUrl = normalizeSourceUrl(sourceUrl ?? '', page: page);
    if (normalizedGuid.isEmpty && normalizedUrl.isEmpty) {
      return null;
    }
    Episode? fallback;
    for (final episode in episodes) {
      final episodeGuid = normalizeSourceGuid(episode.sourceGuid ?? '');
      final episodeUrl = normalizeSourceUrl(episode.sourceUrl ?? '');
      final matched =
          (normalizedGuid.isNotEmpty &&
              episodeGuid.isNotEmpty &&
              episodeGuid == normalizedGuid) ||
          (normalizedUrl.isNotEmpty &&
              episodeUrl.isNotEmpty &&
              episodeUrl == normalizedUrl);
      if (!matched) continue;
      if (preferClip ? episode.isClip : !episode.isClip) return episode;
      fallback ??= episode;
    }
    return fallback;
  }
}
