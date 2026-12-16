import 'dart:async';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../services/backend_service.dart';
import '../theme.dart';
import '../utils.dart';
import 'settings_card.dart';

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

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsInfoRow(
          'BiliSub 目录',
          widget.config.bilisubRoot,
          danger: result != null && !result.rootExists,
        ),
        SettingsInfoRow(
          'Python 环境',
          result == null
              ? '检查中…'
              : !result.pythonExists
              ? '未找到'
              : !result.pythonHealthy
              ? '启动异常'
              : (result.pythonVersion ?? '已找到'),
          danger:
              result != null && (!result.pythonExists || !result.pythonHealthy),
          trailing: result == null
              ? null
              : StatusPill(
                  result.pythonExists && result.pythonHealthy ? '就绪' : '异常',
                  active: result.pythonExists && result.pythonHealthy,
                  danger: !result.pythonExists || !result.pythonHealthy,
                ),
        ),
        SettingsInfoRow(
          '入口文件',
          result == null ? '检查中…' : (result.mainExists ? '已找到' : '未找到'),
          danger: result != null && !result.mainExists,
          trailing: result == null
              ? null
              : StatusPill(
                  result.mainExists ? '正常' : '缺失',
                  active: result.mainExists,
                  danger: !result.mainExists,
                ),
        ),
        SettingsInfoRow(
          '配置文件',
          result == null ? '检查中…' : (result.configExists ? '已找到' : '未找到'),
          danger: result != null && !result.configExists,
          trailing: result == null
              ? null
              : StatusPill(
                  result.configExists ? '正常' : '缺失',
                  active: result.configExists,
                  danger: !result.configExists,
                ),
        ),
        SettingsInfoRow(
          '输出目录',
          result == null ? '检查中…' : (result.outputExists ? '已找到' : '将在首次生成时创建'),
          danger: false,
        ),
        if (result != null && result.issues.isNotEmpty) ...[
          const SizedBox(height: 4),
          for (final issue in result.issues)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '${issue.title}：${issue.detail}',
                style: TextStyle(
                  fontSize: 11,
                  height: 1.5,
                  color: AppColors.danger,
                ),
              ),
            ),
        ],
        if (_message != null) ...[
          const SizedBox(height: 4),
          Text(
            _message!,
            style: TextStyle(
              fontSize: 11.5,
              height: 1.5,
              color: _messageIsError ? AppColors.danger : AppColors.greenDeep,
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (_loading) ...[
          Text(
            '正在检查后端环境…',
            style: TextStyle(fontSize: 11, color: AppColors.muted),
          ),
          const SizedBox(height: 8),
        ],
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            SoftActionButton(
              icon: Icons.refresh,
              label: '重新检查',
              compact: true,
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
          ],
        ),
      ],
    );
  }
}
