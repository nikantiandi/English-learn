import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'generation_models.dart';
import 'models.dart';
import 'state/app_state.dart';
import 'theme.dart';
import 'widgets/generation_options_dialog.dart';

enum _ExistingClipAction { cancel, openExisting, configureNew }

Future<bool> launchGeneration(
  BuildContext context, {
  required GenerationRequest request,
  bool forceRegenerate = false,
  double? initialStartSeconds,
}) async {
  final app = context.read<AppState>();
  final existing = app.findGeneratedEpisode(
    sourceUrl: request.url,
    sourceGuid: request.guid,
    page: (request.isLocal || request.directAudio) ? null : request.page,
  );
  if (existing != null && !forceRegenerate && initialStartSeconds == null) {
    if (!existing.isClip) {
      app.openEpisode(existing);
      return true;
    }
    final action = await _confirmExistingClipAction(context, existing);
    if (action == null ||
        action == _ExistingClipAction.cancel ||
        !context.mounted) {
      return false;
    }
    if (action == _ExistingClipAction.openExisting) {
      app.openEpisode(existing);
      return true;
    }
  }

  final options = await showGenerationOptionsDialog(
    context,
    request: request,
    initial: initialStartSeconds == null
        ? null
        : GenerationOptions(
            skipTranslate: app.skipTranslate,
            withPhone: app.withPhone,
            startSeconds: initialStartSeconds,
          ),
  );
  if (options == null || !context.mounted) return false;

  final wasRunning = app.phase == TaskPhase.running;
  final queueBefore = app.taskQueue.length;
  final startFuture = app.startTask(
    url: request.url,
    page: request.page,
    isLocal: request.isLocal,
    directAudio: request.directAudio,
    title: request.title,
    series: request.series,
    feedUrl: request.feedUrl,
    guid: request.guid,
    skipTranslate: options.skipTranslate,
    withPhone: options.withPhone,
    clipStartSeconds: options.startSeconds,
    clipEndSeconds: options.endSeconds,
  );
  if (wasRunning) {
    await startFuture;
  } else {
    unawaited(startFuture);
  }
  if (wasRunning && context.mounted) {
    final added = app.taskQueue.length > queueBefore;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          added
              ? '已加入精听生成队列（当前待执行 ${app.taskQueue.length} 项）'
              : '该任务已在生成或排队中',
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }
  return true;
}

/// 批量发起多条精听生成任务：共用一次生成设置，按序自动串行生成。
Future<int> launchBatchGeneration(
  BuildContext context, {
  required List<GenerationRequest> requests,
}) async {
  if (requests.isEmpty) return 0;
  if (requests.length == 1) {
    final launched = await launchGeneration(context, request: requests.first);
    return launched ? 1 : 0;
  }
  final app = context.read<AppState>();
  final first = requests.first;
  final options = await showGenerationOptionsDialog(
    context,
    request: GenerationRequest(
      url: first.url,
      isLocal: first.isLocal,
      directAudio: first.directAudio,
      title: '批量生成 ${requests.length} 个音视频（首个：${first.title ?? first.url}）',
      series: first.series,
    ),
  );
  if (options == null || !context.mounted) return 0;

  final now = DateTime.now();
  final tasks = <QueuedGenerationTask>[
    for (var i = 0; i < requests.length; i++)
      QueuedGenerationTask(
        id: 'batch-${now.microsecondsSinceEpoch}-$i',
        url: requests[i].url,
        page: requests[i].page,
        isLocal: requests[i].isLocal,
        directAudio: requests[i].directAudio,
        title: requests[i].title,
        series: requests[i].series,
        feedUrl: requests[i].feedUrl,
        guid: requests[i].guid,
        skipTranslate: options.skipTranslate,
        withPhone: options.withPhone,
        clipStartSeconds: options.startSeconds,
        clipEndSeconds: options.endSeconds,
        enqueuedAt: now,
      ),
  ];
  final count = await app.enqueueTasks(tasks);
  if (count > 0 && context.mounted) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(
      SnackBar(
        content: Text('已将 $count 个精听任务加入队列，将依次自动生成'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }
  return count;
}

Future<_ExistingClipAction?> _confirmExistingClipAction(
  BuildContext context,
  Episode existing,
) {
  return showDialog<_ExistingClipAction>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('已存在该来源的片段'),
      content: Text(
        '已生成片段「${existing.title}」。你可以直接打开已有片段，或重新配置生成完整版 / 其他时间段。',
        style: TextStyle(
          fontSize: 13,
          height: 1.6,
          color: dialogContext.palette.inkSoft,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () =>
              Navigator.of(dialogContext).pop(_ExistingClipAction.cancel),
          child: const Text('取消'),
        ),
        OutlinedButton(
          key: const ValueKey('clip-reconfigure-generation'),
          onPressed: () =>
              Navigator.of(dialogContext).pop(_ExistingClipAction.configureNew),
          child: const Text('生成完整版 / 新片段'),
        ),
        FilledButton(
          key: const ValueKey('clip-open-existing'),
          onPressed: () =>
              Navigator.of(dialogContext).pop(_ExistingClipAction.openExisting),
          child: const Text('打开已有片段'),
        ),
      ],
    ),
  );
}
