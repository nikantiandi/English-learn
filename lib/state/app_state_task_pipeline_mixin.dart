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
    final trimmed = url.trim();
    if (trimmed.isEmpty || phase == TaskPhase.running || _starting) return;
    if (clipStartSeconds != null &&
        (!clipStartSeconds.isFinite || clipStartSeconds < 0)) {
      return;
    }
    if (clipEndSeconds != null &&
        (!clipEndSeconds.isFinite ||
            clipEndSeconds <= (clipStartSeconds ?? 0))) {
      return;
    }

    final effectivePage = (isLocal || directAudio) ? null : page;
    final effectiveSkipTranslate = skipTranslate ?? this.skipTranslate;
    final effectiveWithPhone = withPhone ?? this.withPhone;
    final before = episodes.map((episode) => episode.dirPath).toSet();
    _starting = true;
    phase = TaskPhase.running;
    logs.clear();
    for (var i = 0; i < steps.length; i++) {
      steps[i] = '';
    }
    stepIndex = 0;
    taskUrl = trimmed;
    taskStartedAt = DateTime.now();
    taskPage = effectivePage;
    taskIsLocal = isLocal;
    taskDirectAudio = directAudio;
    taskTitle = title?.trim();
    taskSeries = series?.trim();
    taskFeedUrl = feedUrl?.trim();
    taskGuid = guid?.trim();
    taskClipStartSeconds = clipStartSeconds;
    taskClipEndSeconds = clipEndSeconds;
    taskSkipTranslate = effectiveSkipTranslate;
    taskWithPhone = effectiveWithPhone;
    taskResume = resume;
    taskError = null;
    lastGenerated = null;
    _recordTaskStarted();
    notifyListeners();

    try {
      final outcome = await _pipelineService.run(
        url: trimmed,
        page: effectivePage,
        skipTranslate: effectiveSkipTranslate,
        phone: effectiveWithPhone,
        directAudio: directAudio,
        title: taskTitle,
        series: taskSeries,
        feedUrl: taskFeedUrl,
        guid: taskGuid,
        clipStartSeconds: clipStartSeconds,
        clipEndSeconds: clipEndSeconds,
        resume: resume,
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
          logs.add(const LogEntry('完成，已加入最近任务。', false));
          _emitTaskCompleted(
            TaskCompletionNotice(
              success: true,
              title: '精听任务已完成',
              message: lastGenerated?.title ?? taskTitle ?? '点击查看生成的剧集。',
              episode: lastGenerated,
            ),
          );
        case PipelineStatus.cancelled:
          phase = TaskPhase.stopped;
          _recordTaskFinished(TaskPhase.stopped);
          logs.add(const LogEntry('任务已停止。', false));
        case PipelineStatus.failure:
          phase = TaskPhase.failure;
          taskError = outcome.message;
          _recordTaskFinished(TaskPhase.failure, error: outcome.message);
          logs.add(LogEntry('生成失败：${outcome.message}', true));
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
    } catch (error) {
      phase = TaskPhase.failure;
      taskError = '$error';
      _recordTaskFinished(TaskPhase.failure, error: '$error');
      logs.add(LogEntry('$error', true));
      _emitTaskCompleted(
        TaskCompletionNotice(
          success: false,
          title: '精听任务失败',
          message: '$error',
        ),
      );
    } finally {
      _logNotifyTimer?.cancel();
      _logNotifyTimer = null;
      _starting = false;
      notifyListeners();
    }
  }

  void _scheduleLogNotify() {
    if (_logNotifyTimer != null) return;
    _logNotifyTimer = Timer(const Duration(milliseconds: 80), () {
      _logNotifyTimer = null;
      notifyListeners();
    });
  }

  Future<void> cancelTask() async {
    if (phase != TaskPhase.running) return;
    await _pipelineService.cancel();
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
