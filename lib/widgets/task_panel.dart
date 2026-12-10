import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../generation_models.dart';
import '../services/app_logger.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';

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

class TaskPanel extends StatefulWidget {
  const TaskPanel({super.key});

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

  List<String> _stepLabelsFor(AppState app) => [
    '解析',
    app.taskIsLocal ? '提取' : '下载',
    '转写',
    '切句',
    '翻译',
  ];

  @override
  void dispose() {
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
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients) {
          _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
        }
      });
    }

    return SizedBox(
      height: 306,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.panel,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.border),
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
      TaskPhase.running => ('正在生成精听材料', AppColors.greenDeep, Icons.autorenew),
      TaskPhase.success => ('生成完成', AppColors.greenDeep, Icons.check_circle),
      TaskPhase.failure => ('生成失败', AppColors.danger, Icons.error_outline),
      TaskPhase.stopped => ('已停止', AppColors.muted, Icons.stop_circle),
      TaskPhase.idle => ('就绪', AppColors.muted, Icons.circle_outlined),
    };

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 2),
      child: Row(
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 7),
          Text(
            title,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
          if (app.taskIsLocal) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.greenSoft,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                '本地文件',
                style: TextStyle(fontSize: 10, color: AppColors.greenDeep),
              ),
            ),
          ] else if (app.taskPage != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.greenSoft,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                '第 ${app.taskPage} 集',
                style: TextStyle(
                  fontSize: 10,
                  color: AppColors.greenDeep,
                ),
              ),
            ),
          ],
          if (app.taskClipStartSeconds != null ||
              app.taskClipEndSeconds != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.panelTint,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Text(
                '片段 ${formatGenerationClock(app.taskClipStartSeconds ?? 0)}-'
                '${app.taskClipEndSeconds == null ? '尾' : formatGenerationClock(app.taskClipEndSeconds!)}',
                style: TextStyle(fontSize: 10, color: AppColors.inkSoft),
              ),
            ),
          ],
          const SizedBox(width: 10),
          if (app.phase == TaskPhase.running) ...[
            Text(
              '步骤 ${app.stepIndex + 1}/5',
              style: TextStyle(fontSize: 11, color: AppColors.muted),
            ),
            const SizedBox(width: 8),
            ValueListenableBuilder<Duration>(
              valueListenable: _elapsed,
              builder: (context, elapsed, _) {
                final estimate = _estimateRemaining(app, elapsed);
                return Row(
                  children: [
                    Text(
                      '已用时 ${formatClock(elapsed)}',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                      ),
                    ),
                    if (estimate != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        '粗估 ${formatClock(estimate)}',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ],
          const Spacer(),
          if (app.logs.isNotEmpty)
            IconButton(
              tooltip: '导出日志',
              onPressed: _exportLogs,
              icon: const Icon(Icons.download_outlined, size: 15),
              color: AppColors.muted,
              constraints: const BoxConstraints.tightFor(width: 28, height: 28),
              padding: EdgeInsets.zero,
            ),
          if (app.phase == TaskPhase.running)
            TextButton.icon(
              onPressed: app.cancelTask,
              icon: const Icon(Icons.stop_circle_outlined, size: 15),
              label: const Text('停止'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.inkSoft,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 28),
                textStyle: const TextStyle(fontSize: 11.5),
              ),
            )
          else
            IconButton(
              onPressed: app.dismissTask,
              icon: const Icon(Icons.close, size: 16),
              color: AppColors.muted,
              tooltip: '收起任务',
              constraints: const BoxConstraints.tightFor(width: 28, height: 28),
              padding: EdgeInsets.zero,
              style: IconButton.styleFrom(
                hoverColor: AppColors.hover,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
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
        ? AppColors.danger
        : done
        ? AppColors.green
        : active
        ? AppColors.accent
        : AppColors.border;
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
            fontSize: 9.5,
            color: done || active
                ? AppColors.inkSoft
                : AppColors.muted.withValues(alpha: 0.8),
          ),
        ),
      ],
    );
  }

  Widget _logArea(AppState app) {
    return Container(
      margin: const EdgeInsets.fromLTRB(14, 4, 14, 4),
      decoration: BoxDecoration(
        color: AppColors.logBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.cardBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: app.logs.isEmpty
          ? Center(
              child: Text(
                '等待 Python 输出…',
                style: TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            )
          : Scrollbar(
              controller: _scrollController,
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
                        fontSize: 11,
                        height: 1.45,
                        fontFamily: 'Consolas',
                        color: entry.isError
                            ? AppColors.danger
                            : AppColors.muted,
                      ),
                    ),
                  );
                },
              ),
            ),
    );
  }

  Widget _footer(BuildContext context, AppState app) {
    final content = switch (app.phase) {
      TaskPhase.running => Row(
        children: [
          SizedBox(
            width: 11,
            height: 11,
            child: CircularProgressIndicator(
              strokeWidth: 1.6,
              color: AppColors.green,
            ),
          ),
          SizedBox(width: 8),
          Text(
            '首次运行需要下载 Whisper 模型，请耐心等待',
            style: TextStyle(fontSize: 10.5, color: AppColors.muted),
          ),
        ],
      ),
      TaskPhase.success => Row(
        children: [
          Icon(Icons.check_circle, size: 13, color: AppColors.greenDeep),
          const SizedBox(width: 6),
          Text(
            '材料已写入输出目录',
            style: TextStyle(fontSize: 11, color: AppColors.inkSoft),
          ),
          const Spacer(),
          TextButton(
            onPressed: () => openInExplorer(app.config.outputDir),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.inkSoft,
              minimumSize: const Size(0, 30),
              textStyle: const TextStyle(fontSize: 11.5),
            ),
            child: const Text('输出目录'),
          ),
          const SizedBox(width: 6),
          FilledButton(
            onPressed: app.lastGenerated == null
                ? null
                : () => app.openEpisode(app.lastGenerated!),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: AppColors.onAccent,
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
              textStyle: const TextStyle(fontSize: 11.5),
            ),
            child: const Text('打开精听'),
          ),
        ],
      ),
      TaskPhase.failure => Row(
        children: [
          Expanded(
            child: Text(
              app.taskError ?? '生成失败',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: AppColors.danger),
            ),
          ),
          if (!app.taskIsLocal && _mentionsNetworkOrCookie(app.taskError))
            TextButton(
              key: const ValueKey('task-open-network-settings'),
              onPressed: app.openNetworkSettings,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.inkSoft,
                minimumSize: const Size(0, 30),
                textStyle: const TextStyle(fontSize: 11.5),
              ),
              child: const Text('网络设置'),
            ),
          TextButton(
            onPressed: app.taskUrl == null ? null : app.retryTask,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.greenDeep,
              minimumSize: const Size(0, 30),
              textStyle: const TextStyle(fontSize: 11.5),
            ),
            child: const Text('重试'),
          ),
        ],
      ),
      TaskPhase.stopped => Row(
        children: [
          Text(
            '任务已停止，可以重新开始。',
            style: TextStyle(fontSize: 11, color: AppColors.muted),
          ),
          const Spacer(),
          TextButton(
            onPressed: app.taskUrl == null ? null : app.retryTask,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.greenDeep,
              minimumSize: const Size(0, 30),
              textStyle: const TextStyle(fontSize: 11.5),
            ),
            child: const Text('重新开始'),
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
