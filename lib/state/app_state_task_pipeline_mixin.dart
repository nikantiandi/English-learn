part of 'app_state.dart';

mixin _AppStateTaskPipelineMixin on _AppStateBase, _AppStateLibraryMixin {
  static final RegExp _stepLinePattern = RegExp(r'^\[(\d)/5\]');

  Stream<TaskCompletionNotice> get onTaskCompleted =>
      _taskCompletionController.stream;

  void _emitTaskCompleted(TaskCompletionNotice notice) {
    if (_disposed || _taskCompletionController.isClosed) return;
    _taskCompletionController.add(notice);
  }

  Future<void> _loadTaskHistory({bool notify = true}) async {
    var reconciled = false;
    try {
      final loaded = await _taskHistoryService.load();
      taskHistory = List<TaskHistoryEntry>.unmodifiable([
        for (final entry in loaded)
          if (entry.status == TaskPhase.running.name &&
              entry.id != _activeTaskHistoryId)
            () {
              reconciled = true;
              return entry.copyWith(
                status: TaskPhase.stopped.name,
                finishedAt: entry.finishedAt ?? entry.startedAt,
                error: (entry.error == null || entry.error!.isEmpty)
                    ? '应用退出时任务中断'
                    : entry.error,
              );
            }()
          else
            entry,
      ]);
      if (reconciled) {
        unawaited(_persistTaskHistory());
      }
    } catch (_) {
      taskHistory = const [];
    } finally {
      if (notify) notifyListeners();
    }
  }

  Future<void> _persistTaskHistory() {
    final snapshot = List<TaskHistoryEntry>.from(taskHistory);
    _taskHistorySaveChain = _taskHistorySaveChain.then((_) async {
      try {
        await _taskHistoryService.save(snapshot);
      } catch (error, stack) {
        AppLogger.write('AppState.saveTaskHistory', error, stack);
      }
    });
    return _taskHistorySaveChain;
  }

  void _recordTaskStarted() {
    final now = DateTime.now();
    final id = '${now.microsecondsSinceEpoch}';
    _activeTaskHistoryId = id;
    final entry = TaskHistoryEntry(
      id: id,
      title: taskTitle?.isNotEmpty == true
          ? taskTitle!
          : (taskSeries?.isNotEmpty == true ? taskSeries! : taskUrl ?? '未命名任务'),
      source: taskUrl ?? '',
      status: TaskPhase.running.name,
      startedAt: now,
      clipStartSeconds: taskClipStartSeconds,
      clipEndSeconds: taskClipEndSeconds,
      page: taskPage,
      isLocal: taskIsLocal,
      directAudio: taskDirectAudio,
      series: taskSeries,
      feedUrl: taskFeedUrl,
      guid: taskGuid,
    );
    taskHistory = List<TaskHistoryEntry>.unmodifiable(
      [entry, ...taskHistory].take(50),
    );
    notifyListeners();
    unawaited(_persistTaskHistory());
  }

  void _recordTaskFinished(TaskPhase status, {String? error}) {
    final id = _activeTaskHistoryId;
    if (id == null) return;
    taskHistory = List<TaskHistoryEntry>.unmodifiable([
      for (final entry in taskHistory)
        if (entry.id == id)
          entry.copyWith(
            status: status.name,
            finishedAt: DateTime.now(),
            error: error,
          )
        else
          entry,
    ]);
    _activeTaskHistoryId = null;
    notifyListeners();
    unawaited(_persistTaskHistory());
  }

  Future<void> clearTaskHistory() async {
    taskHistory = const [];
    notifyListeners();
    await _persistTaskHistory();
  }

  Future<void> removeTaskHistoryEntry(String id) async {
    final next = taskHistory.where((entry) => entry.id != id).toList();
    if (next.length == taskHistory.length) return;
    taskHistory = List<TaskHistoryEntry>.unmodifiable(next);
    notifyListeners();
    await _persistTaskHistory();
  }

  String? get _activeTaskDedupeKey {
    if (phase != TaskPhase.running || taskUrl == null) return null;
    return '${taskUrl!.trim()}|${taskPage ?? ''}|$taskIsLocal|$taskDirectAudio|'
        '${taskGuid?.trim() ?? ''}|${taskClipStartSeconds ?? ''}|'
        '${taskClipEndSeconds ?? ''}';
  }

  QueuedGenerationTask? _buildValidatedTask({
    required String url,
    int? page,
    bool isLocal = false,
    bool directAudio = false,
    String? title,
    String? series,
    String? feedUrl,
    String? guid,
    bool? skipTranslate,
    bool? withPhone,
    double? clipStartSeconds,
    double? clipEndSeconds,
    bool resume = false,
  }) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return null;
    if (clipStartSeconds != null &&
        (!clipStartSeconds.isFinite || clipStartSeconds < 0)) {
      return null;
    }
    if (clipEndSeconds != null &&
        (!clipEndSeconds.isFinite ||
            clipEndSeconds <= (clipStartSeconds ?? 0))) {
      return null;
    }
    final effectivePage = (isLocal || directAudio) ? null : page;
    return QueuedGenerationTask(
      id: 'q-${DateTime.now().microsecondsSinceEpoch}-${++_taskQueueSeq}',
      url: trimmed,
      page: effectivePage,
      isLocal: isLocal,
      directAudio: directAudio,
      title: title?.trim(),
      series: series?.trim(),
      feedUrl: feedUrl?.trim(),
      guid: guid?.trim(),
      skipTranslate: skipTranslate ?? this.skipTranslate,
      withPhone: withPhone ?? this.withPhone,
      clipStartSeconds: clipStartSeconds,
      clipEndSeconds: clipEndSeconds,
      resume: resume,
      enqueuedAt: DateTime.now(),
    );
  }

  bool _isDuplicateTask(QueuedGenerationTask candidate) {
    final key = candidate.dedupeKey;
    if (_activeTaskDedupeKey == key) return true;
    return _taskQueue.any((existing) => existing.dedupeKey == key);
  }

  /// 发起单条生成任务：若当前已有任务在运行，则自动加入串行队列等待执行。
  Future<void> startTask({
    required String url,
    int? page,
    bool isLocal = false,
    bool directAudio = false,
    String? title,
    String? series,
    String? feedUrl,
    String? guid,
    bool? skipTranslate,
    bool? withPhone,
    double? clipStartSeconds,
    double? clipEndSeconds,
    bool resume = false,
  }) async {
    final task = _buildValidatedTask(
      url: url,
      page: page,
      isLocal: isLocal,
      directAudio: directAudio,
      title: title,
      series: series,
      feedUrl: feedUrl,
      guid: guid,
      skipTranslate: skipTranslate,
      withPhone: withPhone,
      clipStartSeconds: clipStartSeconds,
      clipEndSeconds: clipEndSeconds,
      resume: resume,
    );
    if (task == null) return;

    if (phase == TaskPhase.running || _starting) {
      if (!_isDuplicateTask(task)) {
        _taskQueue.add(task);
        notifyListeners();
      }
      return;
    }

    await _runTaskLoop(task);
  }

  /// 批量入队多条精听任务；若当前空闲立即启动首条，其余自动依次串行执行。
  Future<int> enqueueTasks(List<QueuedGenerationTask> tasks) async {
    if (tasks.isEmpty) return 0;
    final accepted = <QueuedGenerationTask>[];
    final seen = <String>{
      ?_activeTaskDedupeKey,
      for (final item in _taskQueue) item.dedupeKey,
    };
    for (final raw in tasks) {
      final validated = _buildValidatedTask(
        url: raw.url,
        page: raw.page,
        isLocal: raw.isLocal,
        directAudio: raw.directAudio,
        title: raw.title,
        series: raw.series,
        feedUrl: raw.feedUrl,
        guid: raw.guid,
        skipTranslate: raw.skipTranslate,
        withPhone: raw.withPhone,
        clipStartSeconds: raw.clipStartSeconds,
        clipEndSeconds: raw.clipEndSeconds,
        resume: raw.resume,
      );
      if (validated == null) continue;
      if (!seen.add(validated.dedupeKey)) continue;
      accepted.add(validated);
    }
    if (accepted.isEmpty) return 0;

    if (phase == TaskPhase.running || _starting) {
      _taskQueue.addAll(accepted);
      notifyListeners();
      return accepted.length;
    }

    final first = accepted.first;
    if (accepted.length > 1) {
      _taskQueue.addAll(accepted.skip(1));
    }
    unawaited(_runTaskLoop(first));
    return accepted.length;
  }

  void removeQueuedTask(String taskId) {
    final before = _taskQueue.length;
    _taskQueue.removeWhere((item) => item.id == taskId);
    if (_taskQueue.length != before) {
      notifyListeners();
    }
  }

  void clearTaskQueue() {
    if (_taskQueue.isEmpty) return;
    _taskQueue.clear();
    notifyListeners();
  }

  Future<void> resumeTaskQueue() async {
    if (phase == TaskPhase.running || _starting || _taskQueue.isEmpty) return;
    final next = _taskQueue.removeAt(0);
    await _runTaskLoop(next);
  }

  Future<void> _runTaskLoop(QueuedGenerationTask initialTask) async {
    QueuedGenerationTask? current = initialTask;
    while (current != null && !_disposed) {
      final status = await _executeSingleTask(current);
      if (_disposed) break;
      if (status == PipelineStatus.cancelled) {
        // 用户主动停止当前任务时暂停推进，保留剩余队列由用户决定继续或清空。
        break;
      }
      if (_taskQueue.isEmpty) {
        break;
      }
      current = _taskQueue.removeAt(0);
    }
  }

  Future<PipelineStatus> _executeSingleTask(QueuedGenerationTask task) async {
    final before = episodes.map((episode) => episode.dirPath).toSet();
    _starting = true;
    phase = TaskPhase.running;
    logs.clear();
    for (var i = 0; i < steps.length; i++) {
      steps[i] = '';
    }
    stepIndex = 0;
    taskUrl = task.url;
    taskStartedAt = DateTime.now();
    taskPage = task.page;
    taskIsLocal = task.isLocal;
    taskDirectAudio = task.directAudio;
    taskTitle = task.title;
    taskSeries = task.series;
    taskFeedUrl = task.feedUrl;
    taskGuid = task.guid;
    taskClipStartSeconds = task.clipStartSeconds;
    taskClipEndSeconds = task.clipEndSeconds;
    taskSkipTranslate = task.skipTranslate;
    taskWithPhone = task.withPhone;
    taskResume = task.resume;
    taskError = null;
    lastGenerated = null;
    _recordTaskStarted();
    notifyListeners();

    PipelineStatus finalStatus = PipelineStatus.failure;
    try {
      final outcome = await _pipelineService.run(
        url: task.url,
        page: task.page,
        skipTranslate: task.skipTranslate,
        phone: task.withPhone,
        directAudio: task.directAudio,
        title: taskTitle,
        series: taskSeries,
        feedUrl: taskFeedUrl,
        guid: taskGuid,
        clipStartSeconds: task.clipStartSeconds,
        clipEndSeconds: task.clipEndSeconds,
        resume: task.resume,
        onLog: (line, isError) {
          logs.add(LogEntry(line, isError));
          if (logs.length > 900) logs.removeRange(0, 200);
          final match = _stepLinePattern.firstMatch(line);
          if (match != null) {
            final step = int.parse(match.group(1)!);
            stepIndex = (step - 1).clamp(0, steps.length - 1);
            steps[stepIndex] = line;
            _logNotifyTimer?.cancel();
            _logNotifyTimer = null;
            notifyListeners();
            return;
          }
          _scheduleLogNotify();
        },
      );

      finalStatus = outcome.status;
      switch (outcome.status) {
        case PipelineStatus.success:
          await refreshLibrary();
          final fresh = episodes
              .where((episode) => !before.contains(episode.dirPath))
              .toList();
          final isClipTask =
              taskClipStartSeconds != null || taskClipEndSeconds != null;
          lastGenerated = fresh.isNotEmpty
              ? fresh.first
              : findGeneratedEpisode(
                      sourceUrl: taskUrl,
                      sourceGuid: taskGuid,
                      page: taskPage,
                      preferClip: isClipTask,
                    ) ??
                    episodes
                        .where(
                          (episode) =>
                              (taskTitle == null ||
                                  episode.folder == taskTitle) &&
                              (taskSeries == null ||
                                  episode.series == taskSeries),
                        )
                        .firstOrNull ??
                    (episodes.isNotEmpty ? episodes.first : null);
          stepIndex = steps.length - 1;
          phase = TaskPhase.success;
          if (!taskIsLocal) {
            _recordLocalSourceHistory(
              sourceUrl: taskUrl,
              sourceGuid: taskGuid,
              page: taskPage,
              title: lastGenerated?.folder ?? taskTitle ?? '',
              processedAt: DateTime.now(),
              isClip: isClipTask,
            );
          }
          _recordTaskFinished(TaskPhase.success);
          logs.add(
            LogEntry(
              _taskQueue.isEmpty
                  ? '完成，已加入最近任务。'
                  : '完成，即将自动开始队列下一项（剩余 ${_taskQueue.length} 项）…',
              false,
            ),
          );
          if (_taskQueue.isEmpty) {
            _emitTaskCompleted(
              TaskCompletionNotice(
                success: true,
                title: '精听任务已完成',
                message: lastGenerated?.title ?? taskTitle ?? '点击查看生成的剧集。',
                episode: lastGenerated,
              ),
            );
          }
        case PipelineStatus.cancelled:
          phase = TaskPhase.stopped;
          _recordTaskFinished(TaskPhase.stopped);
          logs.add(
            LogEntry(
              _taskQueue.isEmpty
                  ? '任务已停止。'
                  : '当前任务已停止（队列中仍有 ${_taskQueue.length} 项待执行）。',
              false,
            ),
          );
        case PipelineStatus.failure:
          phase = TaskPhase.failure;
          taskError = outcome.message;
          _recordTaskFinished(TaskPhase.failure, error: outcome.message);
          logs.add(LogEntry('生成失败：${outcome.message}', true));
          if (_taskQueue.isEmpty) {
            _emitTaskCompleted(
              TaskCompletionNotice(
                success: false,
                title: '精听任务失败',
                message: outcome.message.isNotEmpty
                    ? outcome.message
                    : '点击返回工作台查看任务日志。',
              ),
            );
          }
      }
    } catch (error) {
      finalStatus = PipelineStatus.failure;
      phase = TaskPhase.failure;
      taskError = '$error';
      _recordTaskFinished(TaskPhase.failure, error: '$error');
      logs.add(LogEntry('$error', true));
      if (_taskQueue.isEmpty) {
        _emitTaskCompleted(
          TaskCompletionNotice(
            success: false,
            title: '精听任务失败',
            message: '$error',
          ),
        );
      }
    } finally {
      _logNotifyTimer?.cancel();
      _logNotifyTimer = null;
      _starting = false;
      notifyListeners();
    }
    return finalStatus;
  }

  void _scheduleLogNotify() {
    if (_logNotifyTimer != null) return;
    _logNotifyTimer = Timer(const Duration(milliseconds: 80), () {
      _logNotifyTimer = null;
      notifyListeners();
    });
  }

  bool get hasWarmTranscriptionWorker => _pipelineService.hasWarmWorker;
  int? get warmTranscriptionWorkerPid => _pipelineService.activeWorkerPid;

  /// 手动关闭空闲中的常驻 Whisper Worker，立即释放内存与显存占用。
  Future<bool> releaseTranscriptionWorker() async {
    if (phase == TaskPhase.running || !_pipelineService.hasWarmWorker) {
      return false;
    }
    await _pipelineService.shutdownWorker();
    notifyListeners();
    return true;
  }

  Future<void> cancelTask() async {
    if (phase != TaskPhase.running) return;
    await _pipelineService.cancel();
  }

  /// 应用退出或升级重启前清空队列并强制终止运行中任务及空闲常驻 Whisper Worker。
  Future<void> terminateAllTasksAndWorkersForExit() async {
    _taskQueue.clear();
    if (phase == TaskPhase.running) {
      try {
        await _pipelineService.cancel().timeout(
          const Duration(milliseconds: 1200),
        );
      } catch (_) {
        // 超时或异常时由下方同步清理兜底。
      }
    }
    _pipelineService.cancelSync();
  }

  Future<void> retryTask() async {
    final url = taskUrl;
    if (url == null || url.trim().isEmpty) return;
    await startTask(
      url: url,
      page: taskPage,
      isLocal: taskIsLocal,
      directAudio: taskDirectAudio,
      title: taskTitle,
      series: taskSeries,
      feedUrl: taskFeedUrl,
      guid: taskGuid,
      skipTranslate: taskSkipTranslate,
      withPhone: taskWithPhone,
      clipStartSeconds: taskClipStartSeconds,
      clipEndSeconds: taskClipEndSeconds,
      resume: true,
    );
  }

  void dismissTask() {
    phase = TaskPhase.idle;
    logs.clear();
    _taskQueue.clear();
    stepIndex = -1;
    taskError = null;
    taskUrl = null;
    taskPage = null;
    taskIsLocal = false;
    taskDirectAudio = false;
    taskTitle = null;
    taskSeries = null;
    taskFeedUrl = null;
    taskGuid = null;
    taskClipStartSeconds = null;
    taskClipEndSeconds = null;
    taskSkipTranslate = null;
    taskWithPhone = null;
    taskResume = false;
    notifyListeners();
  }
}
