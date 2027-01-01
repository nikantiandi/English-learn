import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/app_http_client.dart';
import '../services/update_controller.dart';
import '../services/update_service.dart';
import '../theme.dart';
import 'brand_mark.dart';
import 'settings_card.dart';
import 'ui_primitives.dart';

class UpdateControls extends StatefulWidget {
  const UpdateControls({
    super.key,
    this.service,
    this.controller,
    this.onAfterLaunchInstaller,
  });

  final UpdateService? service;
  final UpdateController? controller;
  final VoidCallback? onAfterLaunchInstaller;

  @override
  State<UpdateControls> createState() => _UpdateControlsState();
}

class _UpdateControlsState extends State<UpdateControls> {
  late final UpdateController _controller;
  late final bool _ownsController;

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else if (widget.service != null) {
      _controller = UpdateController(
        service: widget.service!,
        ownsService: false,
      );
      _ownsController = true;
    } else {
      UpdateController? provided;
      try {
        provided = context.read<UpdateController>();
      } catch (_) {
        provided = null;
      }
      if (provided != null) {
        _controller = provided;
        _ownsController = false;
      } else {
        AppHttpClientFactory? factory;
        try {
          factory = context.read<AppHttpClientFactory>();
        } catch (_) {
          factory = null;
        }
        _controller = UpdateController(
          service: UpdateService(httpClientFactory: factory),
        );
        _ownsController = true;
      }
    }
    unawaited(_controller.loadVersion());
  }

  Future<void> _promptInstall(UpdateInfo update) async {
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      barrierColor: context.palette.dialogBarrier,
      builder: (context) => AlertDialog(
        backgroundColor: context.palette.panel,
        title: Text(
          '发现新版本 ${update.version}',
          style: TextStyle(color: context.palette.ink),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: SingleChildScrollView(
            child: Text(
              update.notes.isEmpty ? '暂无更新说明。' : update.notes,
              style: TextStyle(color: context.palette.inkSoft, height: 1.55),
            ),
          ),
        ),
        actions: [
          AppButton(
            label: '稍后',
            variant: AppButtonVariant.ghost,
            onPressed: () => Navigator.of(context).pop(false),
          ),
          AppButton(
            label: '下载并安装',
            variant: AppButtonVariant.primary,
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    unawaited(
      _controller.downloadAndInstall(
        update,
        onAfterLaunchInstaller: widget.onAfterLaunchInstaller,
      ),
    );
  }

  Future<void> _check() async {
    final update = await _controller.checkForUpdate();
    if (update == null || !mounted) return;
    await _promptInstall(update);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final busy = _controller.checking || _controller.downloading;
        final pendingUpdate = _controller.availableUpdate;
        final subtitle =
            _controller.message ??
            (pendingUpdate != null
                ? '发现新版本 v${pendingUpdate.version}，点击右侧查看更新说明并安装'
                : (_controller.versionLoaded
                      ? '当前版本 v${_controller.currentVersion} · 本地优先，支持可选云同步'
                      : '正在读取应用版本…'));
        final subtitleColor = _controller.message != null
            ? (_controller.messageIsError
                  ? context.palette.danger
                  : context.palette.greenDeep)
            : (pendingUpdate != null
                  ? context.palette.greenDeep
                  : context.palette.muted);
        final buttonLabel = _controller.downloading
            ? '下载中…'
            : (_controller.checking
                  ? '检查中…'
                  : (pendingUpdate != null
                        ? '更新到 v${pendingUpdate.version}'
                        : '检查更新'));

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: context.palette.panel,
            borderRadius: BorderRadius.circular(AppRadii.card),
            border: Border.all(color: context.palette.cardBorder),
            boxShadow: context.palette.isDark
                ? null
                : const [
                    BoxShadow(
                      color: Color(0x06000000),
                      blurRadius: 10,
                      offset: Offset(0, 2),
                    ),
                  ],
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
                          _controller.versionLoaded
                              ? 'English-learn v${_controller.currentVersion}'
                              : 'English-learn',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: context.palette.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.45,
                            color: subtitleColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (pendingUpdate != null && !busy) ...[
                    AppIconButton(
                      key: const ValueKey('update-recheck-button'),
                      icon: Icons.refresh,
                      tooltip: '重新检查更新',
                      size: AppControlSizes.iconButtonCompact,
                      iconSize: 16,
                      onPressed: _check,
                    ),
                    const SizedBox(width: 6),
                  ],
                  SoftActionButton(
                    icon: Icons.system_update_alt,
                    label: buttonLabel,
                    compact: true,
                    onTap: busy
                        ? null
                        : (pendingUpdate != null
                              ? () => _promptInstall(pendingUpdate)
                              : _check),
                  ),
                ],
              ),
              if (busy) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    minHeight: 3,
                    value: _controller.downloading
                        ? _controller.downloadProgress
                        : null,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }
}
