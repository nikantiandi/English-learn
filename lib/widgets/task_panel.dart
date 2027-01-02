import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../generation_models.dart';
import '../services/app_logger.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import 'mascot_art.dart';
import 'ui_primitives.dart';

final RegExp _querySecretPattern = RegExp(
  r'([?&](?:api[_-]?key|access[_-]?token|token)=)[^&\s]+',
  caseSensitive: false,
);

/// 导出任务日志前的脱敏函数：隐藏代理凭据、Bearer Token、API Key 与 URL 敏感参数。
String sanitizeTaskLogLine(String value) {
  return AppLogger.redactSensitive(value).replaceAllMapped(
    _querySecretPattern,
    (match) => '${match[1]}***',
  );
}

/// 顶置非阻塞任务状态条：默认单行展示进度与快捷操作，不遮挡页面浏览与继续排队；
/// 点击「展开详情」后显示完整 [TaskPanel] 日志与队列管理。
class CollapsibleTaskBar extends StatefulWidget {
  const CollapsibleTaskBar({super.key});

  @override
  State<CollapsibleTaskBar> createState() => _CollapsibleTaskBarState();
}

class _CollapsibleTaskBarState extends State<CollapsibleTaskBar> {
  bool _expanded = false;
  TaskPhase? _lastPhase;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (app.phase == TaskPhase.idle) {
      _expanded = false;
      _lastPhase = TaskPhase.idle;
      return const SizedBox.shrink();
    }
    // 刚进入失败状态时自动展开一次，方便直接查看报错与日志。
    if (_lastPhase != app.phase && app.phase == TaskPhase.failure) {
      _expanded = true;
    }
    _lastPhase = app.phase;

    if (_expanded) {
      return Padding(
        key: const ValueKey('home-task-strip'),
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
        child: TaskPanel(
          onCollapse: () => setState(() => _expanded = false),
        ),
      );
    }

    final (title, color, icon) = switch (app.phase) {
      TaskPhase.running => ('正在生成', context.palette.greenDeep, Icons.autorenew),
      TaskPhase.success => ('生成完成', context.palette.greenDeep, Icons.check_circle),
      TaskPhase.failure => ('生成失败', context.palette.danger, Icons.error_outline),
      TaskPhase.stopped => ('已停止', context.palette.muted, Icons.stop_circle),
      TaskPhase.idle => ('就绪', context.palette.muted, Icons.circle_outlined),
    };
    final stepNames = [
      '解析',
      app.taskIsLocal ? '提取' : '下载',
      '转写',
      '切句',
      '翻译',
    ];
    final clampedStep = app.stepIndex.clamp(0, stepNames.length - 1);
    final stepCaption = app.phase == TaskPhase.running
        ? '步骤 ${clampedStep + 1}/5 · ${stepNames[clampedStep]}'
        : (app.phase == TaskPhase.failure
              ? (app.taskError ?? '生成失败')
              : (app.phase == TaskPhase.success
                    ? (app.lastGenerated?.title ?? app.taskTitle ?? '材料已写入输出目录')
                    : (app.taskQueue.isEmpty
                          ? '任务已停止'
                          : '队列仍有 ${app.taskQueue.length} 项待执行')));
    final progress = app.phase == TaskPhase.success
        ? 1.0
        : app.phase == TaskPhase.running
        ? ((clampedStep + 0.5) / stepNames.length).clamp(0.1, 0.95)
        : 0.0;

    return Container(
      key: const ValueKey('home-task-strip'),
      margin: const EdgeInsets.fromLTRB(20, 10, 20, 4),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: context.palette.panelTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: app.phase == TaskPhase.failure
              ? context.palette.dangerBorder
              : context.palette.border,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (app.phase == TaskPhase.running)
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: context.palette.greenDeep,
                  ),
                )
              else
                Icon(icon, size: 15, color: color),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
              if (app.taskTitle?.trim().isNotEmpty == true) ...[
                const SizedBox(width: 8),
                Flexible(
                  flex: 2,
                  child: Text(
                    app.taskTitle!.trim(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: context.palette.ink,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Expanded(
                flex: 3,
                child: Text(
                  stepCaption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: app.phase == TaskPhase.failure
                        ? context.palette.danger
                        : context.palette.muted,
                  ),
                ),
              ),
              if (app.taskQueue.isNotEmpty) ...[
                const SizedBox(width: 8),
                Container(
                  key: const ValueKey('home-task-strip-queue-badge'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: context.palette.accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    '排队 +${app.taskQueue.length}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: context.palette.accent,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              if (app.phase == TaskPhase.success && app.lastGenerated != null)
                AppButton(
                  label: '打开精听',
                  variant: AppButtonVariant.primary,
                  size: AppButtonSize.compact,
                  onPressed: () => app.openEpisode(app.lastGenerated!),
                ),
              if (app.phase == TaskPhase.stopped && app.taskQueue.isNotEmpty)
                AppButton(
                  label: '继续队列 (${app.taskQueue.length})',
                  variant: AppButtonVariant.primary,
                  size: AppButtonSize.compact,
                  onPressed: app.resumeTaskQueue,
                ),
              if (app.phase == TaskPhase.failure && app.taskUrl != null)
                AppButton(
                  label: '重试',
                  variant: AppButtonVariant.ghost,
                  size: AppButtonSize.compact,
                  foregroundColor: context.palette.greenDeep,
                  onPressed: app.retryTask,
                ),
              const SizedBox(width: 4),
              AppButton(
                key: const ValueKey('home-task-strip-expand'),
                label: '展开日志',
                icon: Icons.unfold_more_rounded,
                variant: AppButtonVariant.ghost,
                size: AppButtonSize.compact,
                onPressed: () => setState(() => _expanded = true),
              ),
              if (app.phase == TaskPhase.running)
                AppButton(
                  label: '停止',
                  icon: Icons.stop_circle_outlined,
                  variant: AppButtonVariant.ghost,
                  size: AppButtonSize.compact,
                  onPressed: app.cancelTask,
                )
              else
                AppIconButton(
                  icon: Icons.close,
                  size: AppControlSizes.iconButtonCompact,
                  iconSize: 15,
                  iconColor: context.palette.muted,
                  tooltip: '关闭提示条',
                  onPressed: app.dismissTask,
                ),
            ],
          ),
          if (app.phase == TaskPhase.running) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 3,
                backgroundColor: context.palette.border,
                color: context.palette.green,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class TaskPanel extends StatefulWidget {
  const TaskPanel({super.key, this.onCollapse});

  final VoidCallback? onCollapse;

  @override
  State<TaskPanel> createState() => _TaskPanelState();
}

class _TaskPanelState extends State<TaskPanel> {
  final ScrollController _scrollController = ScrollController();
  final ValueNotifier<Duration> _elapsed = ValueNotifier(Duration.zero);
  Timer? _elapsedTimer;
  DateTime? _startedAt;
  String? _activeTaskUrl;
  bool _wasRunning = false;
  String _lastLogSignature = '';
  bool _autoScroll = true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onLogScroll);
  }

  void _onLogScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final atBottom = (pos.maxScrollExtent - pos.pixels) <= 40;
    if (_autoScroll != atBottom) {
      setState(() => _autoScroll = atBottom);
    }
  }

  void _scrollLogsToBottom() {
    if (!_scrollController.hasClients) return;
    setState(() => _autoScroll = true);
    _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
  }

  List<String> _stepLabelsFor(AppState app) => [
    '解析',
    app.taskIsLocal ? '提取' : '下载',
    '转写',
    '切句',
    '翻译',
  ];

  @override
  void dispose() {
    _scrollController.removeListener(_onLogScroll);
    _elapsedTimer?.cancel();
    _elapsed.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _syncElapsedTimer(AppState app) {
    final running = app.phase == TaskPhase.running;
    final sharedStart = app.taskStartedAt;
    if (running &&
        (!_wasRunning ||
            _activeTaskUrl != app.taskUrl ||
            (sharedStart != null && _startedAt != sharedStart))) {
      _startedAt = sharedStart ?? DateTime.now();
      final diff = DateTime.now().difference(_startedAt!);
      _elapsed.value = diff.isNegative ? Duration.zero : diff;
    }
    _activeTaskUrl = app.taskUrl;
    if (running && _elapsedTimer == null) {
      _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        final startedAt = _startedAt;
        if (startedAt == null || !mounted) return;
        final diff = DateTime.now().difference(startedAt);
        _elapsed.value = diff.isNegative ? Duration.zero : diff;
      });
    } else if (!running) {
      _elapsedTimer?.cancel();
      _elapsedTimer = null;
    }
    _wasRunning = running;
  }

  Duration? _estimateRemaining(AppState app, Duration elapsed) {
    const weights = [1, 3, 8, 2, 4];
    if (app.phase != TaskPhase.running || app.stepIndex <= 0) return null;
    final completed = weights
        .take(app.stepIndex)
        .fold<int>(0, (sum, value) => sum + value);
    final remaining = weights
        .skip(app.stepIndex)
        .fold<int>(0, (sum, value) => sum + value);
    if (completed <= 0 || remaining <= 0) return null;
    return Duration(
      seconds: (elapsed.inSeconds * remaining / completed).round(),
    );
  }

  String _logSignature(AppState app) {
    if (app.logs.isEmpty) return '0';
    return '${app.logs.length}:${app.logs.first.text}:${app.logs.last.text}';
  }

  Future<void> _copyLogs() async {
    final app = context.read<AppState>();
    if (app.logs.isEmpty) return;
    final text = app.logs
        .map((entry) => sanitizeTaskLogLine(entry.text))
        .join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('任务日志已复制到剪贴板。'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
  }

  Future<void> _exportLogs() async {
    final app = context.read<AppState>();
    if (app.logs.isEmpty) return;
    final location = await getSaveLocation(
      suggestedName:
          'english-learn-task-${DateTime.now().millisecondsSinceEpoch}.log',
      acceptedTypeGroups: const [
        XTypeGroup(label: '日志文件', extensions: ['log']),
      ],
    );
    if (location == null || !mounted) return;
    final text = app.logs.map((entry) => sanitizeTaskLogLine(entry.text)).join('\n');
    try {
      await File(location.path).writeAsString(text, encoding: utf8, flush: true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('任务日志导出失败：$error'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('任务日志已导出。'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    _syncElapsedTimer(app);
    final signature = _logSignature(app);
    if (signature != _lastLogSignature) {
      _lastLogSignature = signature;
      if (_autoScroll) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_autoScroll && _scrollController.hasClients) {
            _scrollController.jumpTo(
              _scrollController.position.maxScrollExtent,
            );
          }
        });
      }
    }

    return SizedBox(
      height: 306,
      child: Container(
        decoration: BoxDecoration(
          color: context.palette.panel,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: context.palette.border),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0A000000),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          children: [
            _header(context, app),
            _steps(app),
            if (app.taskQueue.isNotEmpty) _queueBar(context, app),
            const SizedBox(height: 2),
            Expanded(child: _logArea(app)),
            _footer(context, app),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, AppState app) {
    final (title, color, icon) = switch (app.phase) {
      TaskPhase.running => ('正在生成精听材料', context.palette.greenDeep, Icons.autorenew),
      TaskPhase.success => ('生成完成', context.palette.greenDeep, Icons.check_circle),
      TaskPhase.failure => ('生成失败', context.palette.danger, Icons.error_outline),
      TaskPhase.stopped => ('已停止', context.palette.muted, Icons.stop_circle),
      TaskPhase.idle => ('就绪', context.palette.muted, Icons.circle_outlined),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 15, color: color),
                    const SizedBox(width: 7),
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                  ],
                ),
                if (app.taskIsLocal)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: context.palette.greenSoft,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      '本地文件',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.palette.greenDeep,
                      ),
                    ),
                  )
                else if (app.taskPage != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: context.palette.greenSoft,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      '第 ${app.taskPage} 集',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.palette.greenDeep,
                      ),
                    ),
                  ),
                if (app.taskClipStartSeconds != null ||
                    app.taskClipEndSeconds != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: context.palette.panelTint,
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      '片段 ${formatGenerationClock(app.taskClipStartSeconds ?? 0)}-'
                      '${app.taskClipEndSeconds == null ? '尾' : formatGenerationClock(app.taskClipEndSeconds!)}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: context.palette.inkSoft,
                      ),
                    ),
                  ),
                if (app.taskQueue.isNotEmpty)
                  Container(
                    key: const ValueKey('task-queue-badge'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: context.palette.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      '排队 +${app.taskQueue.length}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: context.palette.accent,
                      ),
                    ),
                  ),
                if (app.phase == TaskPhase.running) ...[
                  Text(
                    '步骤 ${app.stepIndex + 1}/5',
                    style: TextStyle(fontSize: 11.5, color: context.palette.muted),
                  ),
                  ValueListenableBuilder<Duration>(
                    valueListenable: _elapsed,
                    builder: (context, elapsed, _) {
                      final estimate = _estimateRemaining(app, elapsed);
                      return Wrap(
                        spacing: 8,
                        children: [
                          Text(
                            '已用时 ${formatClock(elapsed)}',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: context.palette.muted,
                            ),
                          ),
                          if (estimate != null)
                            Text(
                              '粗估 ${formatClock(estimate)}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: context.palette.muted,
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (app.logs.isNotEmpty) ...[
                AppIconButton(
                  key: const ValueKey('task-copy-logs'),
                  tooltip: '复制日志',
                  size: AppControlSizes.iconButtonCompact,
                  iconSize: 15,
                  iconColor: context.palette.muted,
                  onPressed: _copyLogs,
                  icon: Icons.copy_outlined,
                ),
                AppIconButton(
                  tooltip: '导出日志',
                  size: AppControlSizes.iconButtonCompact,
                  iconSize: 16,
                  iconColor: context.palette.muted,
                  onPressed: _exportLogs,
                  icon: Icons.download_outlined,
                ),
              ],
              if (widget.onCollapse != null) ...[
                const SizedBox(width: 2),
                AppIconButton(
                  key: const ValueKey('task-collapse-panel'),
                  tooltip: '折叠为顶部状态条',
                  size: AppControlSizes.iconButtonCompact,
                  iconSize: 16,
                  iconColor: context.palette.muted,
                  onPressed: widget.onCollapse,
                  icon: Icons.unfold_less_rounded,
                ),
              ],
              if (app.phase == TaskPhase.running) ...[
                if (app.logs.isNotEmpty || widget.onCollapse != null)
                  const SizedBox(width: 4),
                AppButton(
                  label: '停止',
                  icon: Icons.stop_circle_outlined,
                  variant: AppButtonVariant.ghost,
                  size: AppButtonSize.compact,
                  onPressed: app.cancelTask,
                ),
              ] else ...[
                if (app.logs.isNotEmpty || widget.onCollapse != null)
                  const SizedBox(width: 4),
                AppIconButton(
                  onPressed: app.dismissTask,
                  icon: Icons.close,
                  size: AppControlSizes.iconButtonCompact,
                  iconSize: 16,
                  iconColor: context.palette.muted,
                  tooltip: '收起任务',
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _steps(AppState app) {
    final labels = _stepLabelsFor(app);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 6, 14, 4),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++) ...[
            if (i > 0) const SizedBox(width: 5),
            Expanded(child: _stepSegment(app, i, labels[i])),
          ],
        ],
      ),
    );
  }

  Widget _stepSegment(AppState app, int index, String label) {
    final done = app.phase == TaskPhase.success || index < app.stepIndex;
    final active = index == app.stepIndex && app.phase == TaskPhase.running;
    final failed = index == app.stepIndex && app.phase == TaskPhase.failure;
    final color = failed
        ? context.palette.danger
        : done
        ? context.palette.green
        : active
        ? context.palette.accent
        : context.palette.border;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          height: 4,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            color: done || active
                ? context.palette.inkSoft
                : context.palette.muted.withValues(alpha: 0.8),
          ),
        ),
      ],
    );
  }

  Widget _queueBar(BuildContext context, AppState app) {
    final queue = app.taskQueue;
    return Container(
      key: const ValueKey('task-queue-bar'),
      height: 30,
      margin: const EdgeInsets.fromLTRB(14, 2, 14, 2),
      padding: const EdgeInsets.only(left: 8, right: 4),
      decoration: BoxDecoration(
        color: context.palette.panelTint,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.palette.cardBorder),
      ),
      child: Row(
        children: [
          Icon(
            Icons.queue_music_outlined,
            size: 13.5,
            color: context.palette.muted,
          ),
          const SizedBox(width: 5),
          Text(
            '待执行 (${queue.length})',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: context.palette.inkSoft,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: queue.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final item = queue[index];
                return Center(
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(7, 2, 3, 2),
                    decoration: BoxDecoration(
                      color: context.palette.panel,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: context.palette.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 160),
                          child: Text(
                            item.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: context.palette.inkSoft,
                            ),
                          ),
                        ),
                        const SizedBox(width: 2),
                        InkWell(
                          key: ValueKey('task-queue-remove-${item.id}'),
                          borderRadius: BorderRadius.circular(4),
                          onTap: () => app.removeQueuedTask(item.id),
                          child: Padding(
                            padding: const EdgeInsets.all(2),
                            child: Icon(
                              Icons.close,
                              size: 12,
                              color: context.palette.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(width: 4),
          AppButton(
            key: const ValueKey('task-queue-clear'),
            label: '清空',
            variant: AppButtonVariant.ghost,
            size: AppButtonSize.compact,
            onPressed: app.clearTaskQueue,
          ),
        ],
      ),
    );
  }

  Widget _logArea(AppState app) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 4),
      decoration: BoxDecoration(
        color: context.palette.logBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.palette.cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: app.logs.isEmpty
          ? Center(
              child: Text(
                '等待 Python 输出…',
                style: TextStyle(fontSize: 12, color: context.palette.muted),
              ),
            )
          : Stack(
              children: [
                SelectionArea(
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                    itemCount: app.logs.length,
                    itemBuilder: (context, index) {
                      final entry = app.logs[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Text(
                          entry.text,
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.45,
                            fontFamily: 'Consolas',
                            color: entry.isError
                                ? context.palette.danger
                                : context.palette.muted,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                if (!_autoScroll)
                  Positioned(
                    right: 8,
                    bottom: 6,
                    child: AppButton(
                      key: const ValueKey('task-logs-scroll-bottom'),
                      label: '跳到底部',
                      icon: Icons.arrow_downward_rounded,
                      variant: AppButtonVariant.secondary,
                      size: AppButtonSize.compact,
                      onPressed: _scrollLogsToBottom,
                    ),
                  ),
              ],
            ),
    );
  }

  String _runningCompanionHint(AppState app) {
    return switch (app.stepIndex) {
      0 => '正在解析来源，稍等一下喵…',
      1 => app.taskIsLocal ? '正在提取本地音轨，马上开始转写…' : '正在拉取音视频，先喝口水…',
      2 => '正在转写字幕，首次运行会先下载 Whisper 模型，请耐心等待…',
      3 => '正在切分句子与时间轴，很快就好…',
      _ => '正在润色双语字幕，马上就能精听啦…',
    };
  }

  Widget _footer(BuildContext context, AppState app) {
    final content = switch (app.phase) {
      TaskPhase.running => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            const MascotCatSticker(size: 30, showHalo: false),
            const SizedBox(width: 8),
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 1.6,
                color: context.palette.green,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                _runningCompanionHint(app),
                style: TextStyle(fontSize: 12, color: context.palette.muted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
      TaskPhase.success => Row(
        children: [
          Icon(Icons.check_circle, size: 14, color: context.palette.greenDeep),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              '材料已写入输出目录',
              style: TextStyle(fontSize: 12, color: context.palette.inkSoft),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          AppButton(
            label: '输出目录',
            variant: AppButtonVariant.ghost,
            size: AppButtonSize.compact,
            onPressed: () => openInExplorer(app.config.outputDir),
          ),
          const SizedBox(width: 6),
          AppButton(
            label: '打开精听',
            variant: AppButtonVariant.primary,
            size: AppButtonSize.compact,
            onPressed: app.lastGenerated == null
                ? null
                : () => app.openEpisode(app.lastGenerated!),
          ),
        ],
      ),
      TaskPhase.failure => Row(
        children: [
          Expanded(
            child: Text(
              app.taskError ?? '生成失败',
              maxLines: 1,
              style: TextStyle(fontSize: 12, color: context.palette.danger),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (!app.taskIsLocal && _mentionsNetworkOrCookie(app.taskError)) ...[
            const SizedBox(width: 8),
            AppButton(
              key: const ValueKey('task-open-network-settings'),
              label: '网络设置',
              variant: AppButtonVariant.ghost,
              size: AppButtonSize.compact,
              onPressed: app.openNetworkSettings,
            ),
          ],
          const SizedBox(width: 6),
          AppButton(
            label: '重试',
            variant: AppButtonVariant.ghost,
            size: AppButtonSize.compact,
            foregroundColor: context.palette.greenDeep,
            onPressed: app.taskUrl == null ? null : app.retryTask,
          ),
        ],
      ),
      TaskPhase.stopped => Row(
        children: [
          Expanded(
            child: Text(
              app.taskQueue.isEmpty
                  ? '任务已停止，可以重新开始。'
                  : '任务已停止，队列仍有 ${app.taskQueue.length} 项待执行。',
              style: TextStyle(fontSize: 12, color: context.palette.muted),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (app.taskQueue.isNotEmpty) ...[
            const SizedBox(width: 8),
            AppButton(
              key: const ValueKey('task-resume-queue'),
              label: '继续队列 (${app.taskQueue.length})',
              variant: AppButtonVariant.primary,
              size: AppButtonSize.compact,
              onPressed: app.resumeTaskQueue,
            ),
          ],
          const SizedBox(width: 6),
          AppButton(
            label: '重新开始',
            variant: AppButtonVariant.ghost,
            size: AppButtonSize.compact,
            foregroundColor: context.palette.greenDeep,
            onPressed: app.taskUrl == null ? null : app.retryTask,
          ),
        ],
      ),
      TaskPhase.idle => const SizedBox.shrink(),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 10, 8),
      child: content,
    );
  }

  bool _mentionsNetworkOrCookie(String? error) {
    if (error == null || error.isEmpty) return false;
    final low = error.toLowerCase();
    return error.contains('代理') || low.contains('cookie');
  }
}
