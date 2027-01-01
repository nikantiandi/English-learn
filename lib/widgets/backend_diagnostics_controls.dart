import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../services/app_logger.dart';
import '../services/backend_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import 'settings_card.dart';
import 'ui_primitives.dart';

class BackendDiagnosticsControls extends StatefulWidget {
  const BackendDiagnosticsControls({
    super.key,
    required this.config,
    this.service,
  });

  final AppConfig config;
  final BackendService? service;

  @override
  State<BackendDiagnosticsControls> createState() =>
      _BackendDiagnosticsControlsState();
}

class _BackendDiagnosticsControlsState
    extends State<BackendDiagnosticsControls> {
  late final BackendService _service = widget.service ?? const BackendService();
  BackendCheckResult? _result;
  bool _loading = false;
  bool _releasingWorker = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _message = null;
      _messageIsError = false;
    });
    try {
      final result = await _service.check(widget.config);
      if (!mounted) return;
      setState(() => _result = result);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = '$error';
        _messageIsError = true;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _selectDirectory() async {
    final path = await getDirectoryPath(
      confirmButtonText: '选择后端目录',
      initialDirectory: widget.config.bilisubRoot,
    );
    if (path == null || !mounted) return;
    try {
      await _service.saveBackendPath(path);
      if (!mounted) return;
      setState(() {
        _message = '后端路径已保存，重启应用后生效。';
        _messageIsError = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = '$error';
        _messageIsError = true;
      });
    }
  }

  Future<void> _copyPath(String label, String path) async {
    await Clipboard.setData(ClipboardData(text: path));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('已复制$label：$path'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _releaseWorker(AppState app) async {
    if (_releasingWorker) return;
    setState(() {
      _releasingWorker = true;
      _message = null;
      _messageIsError = false;
    });
    try {
      final released = await app.releaseTranscriptionWorker();
      if (!mounted) return;
      setState(() {
        _message = released
            ? '已释放常驻转写进程及 Whisper 模型内存。'
            : '当前没有可释放的空闲常驻进程。';
        _messageIsError = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = '释放常驻进程失败：$error';
        _messageIsError = true;
      });
    } finally {
      if (mounted) setState(() => _releasingWorker = false);
    }
  }

  Future<void> _openLogDirectory() async {
    try {
      final dir = await AppLogger.instance.ensureLogDirectory();
      await openInExplorer(dir.path);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = '无法打开日志目录：$error';
        _messageIsError = true;
      });
    }
  }

  Future<void> _exportDiagnostics() async {
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}-${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
    final location = await getSaveLocation(
      suggestedName: 'english-learn-diagnostics-$stamp.zip',
      acceptedTypeGroups: const [
        XTypeGroup(label: '诊断压缩包', extensions: ['zip']),
      ],
    );
    if (location == null || !mounted) return;
    try {
      final file = await AppLogger.instance.exportDiagnosticBundle(
        location.path,
        extraInfo: {
          'bilisubRoot': widget.config.bilisubRoot,
          'backendReady': _result?.issues.isEmpty,
          'backendIssueCount': _result?.issues.length,
        },
      );
      if (!mounted) return;
      setState(() {
        _message = '已导出脱敏诊断包：${file.path}';
        _messageIsError = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = '导出诊断包失败：$error';
        _messageIsError = true;
      });
    }
  }

  Widget _buildHealthPill(BackendCheckResult? result) {
    if (_loading || result == null) {
      return const StatusPill('检查中…', active: false);
    }
    if (result.issues.isEmpty) {
      return const StatusPill('环境就绪', active: true);
    }
    return StatusPill(
      '发现 ${result.issues.length} 项异常',
      active: false,
      danger: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    AppState? appState;
    try {
      appState = context.watch<AppState>();
    } on ProviderNotFoundException {
      appState = null;
    }
    final hasWarmWorker = appState?.hasWarmTranscriptionWorker == true;
    final workerPid = appState?.warmTranscriptionWorkerPid;
    final taskRunning = appState?.phase == TaskPhase.running;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroupCard(
          icon: Icons.graphic_eq,
          title: 'BiliSub 后端诊断',
          subtitle: '转写与下载管线运行依赖；更换后端路径后需重启应用生效',
          trailing: _buildHealthPill(result),
          children: [
            SettingsItemRow(
              title: 'BiliSub 目录',
              subtitle: widget.config.bilisubRoot,
              stacked: true,
              trailing: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (result != null)
                    StatusPill(
                      result.rootExists ? '已找到' : '目录缺失',
                      active: result.rootExists,
                      danger: !result.rootExists,
                    ),
                  AppButton(
                    icon: Icons.copy_outlined,
                    label: '复制路径',
                    variant: AppButtonVariant.ghost,
                    size: AppButtonSize.compact,
                    onPressed: () =>
                        _copyPath('BiliSub 目录', widget.config.bilisubRoot),
                  ),
                ],
              ),
            ),
            SettingsItemRow(
              title: 'Python 环境',
              subtitle: result == null
                  ? '检查中…'
                  : !result.pythonExists
                  ? '未找到可执行文件'
                  : !result.pythonHealthy
                  ? '启动异常'
                  : (result.pythonVersion ?? '已找到可用解释器'),
              trailing: result == null
                  ? const StatusPill('检查中…', active: false)
                  : StatusPill(
                      result.pythonExists && result.pythonHealthy
                          ? '就绪'
                          : '异常',
                      active: result.pythonExists && result.pythonHealthy,
                      danger: !result.pythonExists || !result.pythonHealthy,
                    ),
            ),
            SettingsItemRow(
              title: '入口文件',
              subtitle: result == null
                  ? '检查中…'
                  : (result.mainExists ? '已找到主入口脚本' : '未找到主入口脚本'),
              trailing: result == null
                  ? const StatusPill('检查中…', active: false)
                  : StatusPill(
                      result.mainExists ? '正常' : '缺失',
                      active: result.mainExists,
                      danger: !result.mainExists,
                    ),
            ),
            SettingsItemRow(
              title: '配置文件',
              subtitle: result == null
                  ? '检查中…'
                  : (result.configExists ? '已找到 config.json' : '未找到 config.json'),
              trailing: result == null
                  ? const StatusPill('检查中…', active: false)
                  : StatusPill(
                      result.configExists ? '正常' : '缺失',
                      active: result.configExists,
                      danger: !result.configExists,
                    ),
            ),
            SettingsItemRow(
              title: '输出目录',
              subtitle: widget.config.outputDir,
              stacked: true,
              trailing: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (result != null)
                    StatusPill(
                      result.outputExists ? '已找到' : '首次生成时创建',
                      active: result.outputExists,
                    ),
                  AppButton(
                    icon: Icons.copy_outlined,
                    label: '复制路径',
                    variant: AppButtonVariant.ghost,
                    size: AppButtonSize.compact,
                    onPressed: () =>
                        _copyPath('输出目录', widget.config.outputDir),
                  ),
                ],
              ),
            ),
            if (appState != null)
              SettingsItemRow(
                title: '常驻转写进程（Whisper 模型缓存）',
                subtitle: hasWarmWorker
                    ? (taskRunning
                          ? '正在执行转写任务（PID ${workerPid ?? '-'}），任务结束后可手动释放或等待自动空闲退出'
                          : '模型已热驻留（PID ${workerPid ?? '-'}），可随时手动释放以回收内存/显存')
                    : '当前未驻留，发起音频转写任务时自动按需启动',
                trailing: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusPill(
                      hasWarmWorker ? '热驻留中' : '已释放',
                      active: hasWarmWorker,
                    ),
                    AppButton(
                      key: const ValueKey('release-whisper-worker-button'),
                      icon: Icons.memory_outlined,
                      label: _releasingWorker ? '释放中…' : '释放模型内存',
                      variant: AppButtonVariant.secondary,
                      size: AppButtonSize.compact,
                      loading: _releasingWorker,
                      onPressed:
                          hasWarmWorker && !taskRunning && !_releasingWorker
                          ? () => _releaseWorker(appState!)
                          : null,
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (result != null && result.issues.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: context.palette.dangerSoft,
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(color: context.palette.dangerBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < result.issues.length; i++)
                            Padding(
                              padding: EdgeInsets.only(
                                bottom: i == result.issues.length - 1 ? 0 : 6,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 1.5),
                                    child: Icon(
                                      Icons.error_outline,
                                      size: 14,
                                      color: context.palette.danger,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      '${result.issues[i].title}：${result.issues[i].detail}',
                                      style: TextStyle(
                                        fontSize: 12,
                                        height: 1.5,
                                        color: context.palette.danger,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_message != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: _messageIsError
                            ? context.palette.dangerSoft
                            : context.palette.greenSoft,
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: Border.all(
                          color: _messageIsError
                              ? context.palette.dangerBorder
                              : context.palette.greenBorder,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 1.5),
                            child: Icon(
                              _messageIsError
                                  ? Icons.error_outline
                                  : Icons.check_circle_outline,
                              size: 14,
                              color: _messageIsError
                                  ? context.palette.danger
                                  : context.palette.greenDeep,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              _message!,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.5,
                                color: _messageIsError
                                    ? context.palette.danger
                                    : context.palette.greenDeep,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      SoftActionButton(
                        icon: Icons.refresh,
                        label: _loading ? '检查中…' : '重新检查',
                        compact: true,
                        loading: _loading,
                        onTap: _loading ? null : _check,
                      ),
                      SoftActionButton(
                        icon: Icons.folder_open,
                        label: '选择后端目录',
                        compact: true,
                        onTap: _loading ? null : _selectDirectory,
                      ),
                      SoftActionButton(
                        icon: Icons.open_in_new,
                        label: '打开后端目录',
                        compact: true,
                        onTap: () => openInExplorer(widget.config.bilisubRoot),
                      ),
                      SoftActionButton(
                        icon: Icons.folder_special_outlined,
                        label: '打开输出目录',
                        compact: true,
                        onTap: result?.outputExists == true
                            ? () => openInExplorer(widget.config.outputDir)
                            : null,
                      ),
                      SoftActionButton(
                        icon: Icons.article_outlined,
                        label: '打开日志目录',
                        compact: true,
                        onTap: _openLogDirectory,
                      ),
                      SoftActionButton(
                        icon: Icons.archive_outlined,
                        label: '导出诊断包',
                        compact: true,
                        onTap: _exportDiagnostics,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
