import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';

import '../services/app_http_client.dart';
import '../services/update_service.dart';
import '../theme.dart';
import 'brand_mark.dart';
import 'settings_card.dart';

class UpdateControls extends StatefulWidget {
  const UpdateControls({
    super.key,
    this.service,
    this.onAfterLaunchInstaller,
  });

  final UpdateService? service;
  final VoidCallback? onAfterLaunchInstaller;

  @override
  State<UpdateControls> createState() => _UpdateControlsState();
}

class _UpdateControlsState extends State<UpdateControls> {
  late final UpdateService _service;
  late final bool _ownsService;
  String _currentVersion = '读取中…';
  bool _versionLoaded = false;
  bool _checking = false;
  bool _downloading = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _ownsService = widget.service == null;
    AppHttpClientFactory? factory;
    try {
      factory = context.read<AppHttpClientFactory>();
    } catch (_) {
      factory = null;
    }
    _service = widget.service ?? UpdateService(httpClientFactory: factory);
    unawaited(_loadVersion());
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (!mounted) return;
      setState(() {
        _currentVersion = info.version;
        _versionLoaded = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _currentVersion = '未知';
        _versionLoaded = false;
      });
    }
  }

  Future<void> _check() async {
    if (_checking || _downloading) return;
    if (!_versionLoaded) {
      await _loadVersion();
      if (!mounted) return;
      if (!_versionLoaded) {
        setState(() {
          _message = '无法读取当前应用版本号，请稍后重试。';
          _messageIsError = true;
        });
        return;
      }
    }
    setState(() {
      _checking = true;
      _message = null;
      _messageIsError = false;
    });
    try {
      final update = await _service.checkForUpdate(_currentVersion);
      if (!mounted) return;
      if (update == null) {
        setState(() => _message = '当前已是最新版本。');
        return;
      }
      final confirmed = await showDialog<bool>(
        context: context,
        barrierColor: AppColors.dialogBarrier,
        builder: (context) => AlertDialog(
          backgroundColor: AppColors.panel,
          title: Text(
            '发现新版本 ${update.version}',
            style: TextStyle(color: AppColors.ink),
          ),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Text(
                update.notes.isEmpty ? '暂无更新说明。' : update.notes,
                style: TextStyle(color: AppColors.inkSoft, height: 1.55),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('稍后'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('下载并安装'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      await _downloadAndInstall(update);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = '$error';
        _messageIsError = true;
      });
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _downloadAndInstall(UpdateInfo update) async {
    setState(() {
      _downloading = true;
      _message = '正在下载并校验安装包…';
      _messageIsError = false;
    });
    try {
      final installer = await _service.downloadInstaller(update);
      if (!mounted) return;
      setState(() => _message = '安装包已校验，正在启动安装程序…');
      await _service.launchInstaller(installer);
      if (!mounted) return;
      setState(() => _message = '安装程序已启动，应用即将关闭以完成升级…');
      final afterLaunch = widget.onAfterLaunchInstaller;
      if (afterLaunch != null) {
        afterLaunch();
      } else if (!Platform.environment.containsKey('FLUTTER_TEST')) {
        Timer(const Duration(milliseconds: 600), () => exit(0));
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = '$error';
        _messageIsError = true;
      });
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = _message ??
        (_versionLoaded ? '当前版本 v$_currentVersion · 本地优先，无账号' : '正在读取应用版本…');
    final subtitleColor = _message != null
        ? (_messageIsError ? AppColors.danger : AppColors.greenDeep)
        : AppColors.muted;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.panelTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const BrandMark(size: 36),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _versionLoaded
                          ? 'English-learn v$_currentVersion'
                          : 'English-learn',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.45,
                        color: subtitleColor,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SoftActionButton(
                icon: Icons.system_update_alt,
                label: _checking ? '检查中…' : '检查更新',
                onTap: _checking || _downloading ? null : _check,
              ),
            ],
          ),
          if (_checking || _downloading) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: const LinearProgressIndicator(minHeight: 3),
            ),
          ],
        ],
      ),
    );
  }

  @override
  void dispose() {
    if (_ownsService) {
      _service.dispose();
    }
    super.dispose();
  }
}
