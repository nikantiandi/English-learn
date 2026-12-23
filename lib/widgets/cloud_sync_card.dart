import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/cloud_sync_service.dart';
import '../services/cloud_sync_store.dart';
import '../theme.dart';
import 'settings_card.dart';
import 'ui_primitives.dart';

class CloudSyncCard extends StatefulWidget {
  const CloudSyncCard({
    super.key,
    this.store,
    this.service,
    required this.onCreateBackupBytes,
    required this.onRestoreBackupBytes,
  });

  final CloudSyncStore? store;
  final CloudSyncService? service;
  final Future<Uint8List> Function() onCreateBackupBytes;
  final Future<void> Function(Uint8List bytes) onRestoreBackupBytes;

  @override
  State<CloudSyncCard> createState() => _CloudSyncCardState();
}

class _CloudSyncCardState extends State<CloudSyncCard> {
  late final CloudSyncStore _store = widget.store ?? CloudSyncStore();
  late final CloudSyncService _service = widget.service ?? CloudSyncService();

  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _tokenController = TextEditingController();

  CloudSyncSettings _settings = const CloudSyncSettings();
  CloudStatus? _remoteStatus;
  String? _statusMessage;
  bool _statusIsError = false;
  bool _testing = false;
  bool _uploading = false;
  bool _restoring = false;

  bool get _busy => _testing || _uploading || _restoring;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final loaded = await _store.load();
      if (!mounted) return;
      if (_urlController.text.isEmpty) {
        _urlController.text = loaded.serverUrl;
      }
      setState(() => _settings = loaded);
    } catch (_) {
      // Keep default state when settings file is unreadable.
    }
  }

  Future<(String, String)?> _saveAndResolveCredentials() async {
    final rawUrl = _urlController.text.trim();
    final typedToken = _tokenController.text.trim();
    try {
      final normalizedUrl = normalizeCloudServerUrl(rawUrl);
      final saved = await _store.save(
        serverUrl: normalizedUrl,
        token: typedToken.isEmpty ? null : typedToken,
      );
      final token = typedToken.isNotEmpty
          ? typedToken
          : await _store.readToken();
      if (!mounted) return null;
      _urlController.text = saved.serverUrl;
      if (typedToken.isNotEmpty) {
        _tokenController.clear();
      }
      setState(() => _settings = saved);
      if (token == null || token.isEmpty) {
        setState(() {
          _statusMessage = '请先粘贴服务器生成的个人访问密钥（Token）。';
          _statusIsError = true;
        });
        return null;
      }
      return (saved.serverUrl, token);
    } on FormatException catch (e) {
      if (mounted) {
        setState(() {
          _statusMessage = e.message;
          _statusIsError = true;
        });
      }
      return null;
    }
  }

  Future<void> _saveAndTest() async {
    if (_busy) return;
    final creds = await _saveAndResolveCredentials();
    if (creds == null || !mounted) return;
    final (url, token) = creds;

    setState(() {
      _testing = true;
      _statusMessage = null;
      _statusIsError = false;
    });
    try {
      final status = await _service.testConnection(
        serverUrl: url,
        token: token,
      );
      if (!mounted) return;
      setState(() {
        _remoteStatus = status;
        _statusMessage =
            '连接成功 · 已推送 ${status.episodeCount} 集精听 · 云端占用 ${_formatBytes(status.storageUsageBytes)}';
        _statusIsError = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _statusMessage = '$error';
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _uploadBackup() async {
    if (_busy) return;
    final creds = await _saveAndResolveCredentials();
    if (creds == null || !mounted) return;
    final (url, token) = creds;

    setState(() {
      _uploading = true;
      _statusMessage = null;
      _statusIsError = false;
    });
    try {
      final zipBytes = await widget.onCreateBackupBytes();
      final meta = await _service.uploadBackup(
        serverUrl: url,
        token: token,
        zipBytes: zipBytes,
      );
      final updated = await _store.recordBackupSuccess(
        syncedAt: meta.uploadedAt ?? DateTime.now().toUtc(),
        sha256: meta.sha256,
        sizeBytes: meta.sizeBytes,
      );
      if (!mounted) return;
      setState(() {
        _settings = updated;
        _statusMessage = '已上传最新学习备份至云端（${_formatBytes(meta.sizeBytes)}）。';
        _statusIsError = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('云端备份成功（${_formatBytes(meta.sizeBytes)}）'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _statusMessage = '上传失败：$error';
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _restoreBackup() async {
    if (_busy) return;
    final creds = await _saveAndResolveCredentials();
    if (creds == null || !mounted) return;
    final (url, token) = creds;

    final confirmed = await showAppConfirmDialog(
      context,
      title: '从云端恢复学习数据',
      message: '恢复会用云端最新快照覆盖当前的阅读与积累本、考研练习与错题本、精听进度、打卡记录及偏好设置。确认继续？',
      confirmLabel: '确认恢复',
      cancelLabel: '取消',
      danger: true,
      icon: Icons.cloud_download_outlined,
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _restoring = true;
      _statusMessage = null;
      _statusIsError = false;
    });
    try {
      final bytes = await _service.downloadLatestBackup(
        serverUrl: url,
        token: token,
      );
      await widget.onRestoreBackupBytes(bytes);
      if (!mounted) return;
      setState(() {
        _statusMessage = '已从云端恢复最新学习数据（${_formatBytes(bytes.length)}）。';
        _statusIsError = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('已从云端恢复学习数据。'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _statusMessage = '恢复失败：$error';
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  Future<void> _copyMobileUrl() async {
    final raw = _urlController.text.trim();
    if (raw.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: raw));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已复制手机复习站地址：$raw'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  static String _formatTime(DateTime dt) {
    final local = dt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  InputDecoration _fieldDecoration({
    required String label,
    required String hint,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      isDense: true,
      filled: true,
      fillColor: AppColors.bg,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: AppColors.cardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: AppColors.cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: AppColors.green),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lastTime = _settings.lastBackupAt ?? _remoteStatus?.backup?.uploadedAt;
    final lastSize =
        _settings.lastBackupSizeBytes ?? _remoteStatus?.backup?.sizeBytes;

    return SettingsCard(
      icon: Icons.cloud_sync_outlined,
      title: '个人云端同步与手机复习',
      description:
          '连接你的个人阿里云服务器，实现一键云端备份/恢复，并在手机浏览器打开同一地址复习生词本、错题本和推送的精听素材。',
      trailing: _settings.hasToken
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.greenSoft,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: AppColors.greenBorder.withValues(alpha: 0.7),
                ),
              ),
              child: Text(
                '密钥已安全保存',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.greenDeep,
                ),
              ),
            )
          : null,
      child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  key: const ValueKey('cloud-sync-url-field'),
                  controller: _urlController,
                  enabled: !_busy,
                  decoration: _fieldDecoration(
                    label: '云服务器地址',
                    hint: '例如 http://47.93.63.138:8765',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  key: const ValueKey('cloud-sync-token-field'),
                  controller: _tokenController,
                  enabled: !_busy,
                  obscureText: true,
                  decoration: _fieldDecoration(
                    label: '个人访问密钥 (Token)',
                    hint: _settings.hasToken
                        ? '已保存在 Windows 安全存储中，留空保持不变'
                        : '粘贴服务器安装脚本输出的访问密钥',
                  ),
                ),
                if (lastTime != null) ...[
                  const SizedBox(height: 10),
                  SettingsInfoRow(
                    '最近云端备份',
                    lastSize == null
                        ? _formatTime(lastTime)
                        : '${_formatTime(lastTime)}（${_formatBytes(lastSize)}）',
                  ),
                ],
                if (_statusMessage != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _statusIsError
                          ? AppColors.dangerSoft
                          : AppColors.greenSoft,
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      border: Border.all(
                        color: _statusIsError
                            ? AppColors.dangerBorder
                            : AppColors.greenBorder,
                      ),
                    ),
                    child: Text(
                      _statusMessage!,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: _statusIsError
                            ? AppColors.danger
                            : AppColors.greenDeep,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    SoftActionButton(
                      key: const ValueKey('cloud-sync-save-test'),
                      icon: Icons.wifi_tethering_outlined,
                      label: _testing ? '正在测试…' : '保存并测试连接',
                      loading: _testing,
                      onPressed: _busy ? null : _saveAndTest,
                    ),
                    SoftActionButton(
                      key: const ValueKey('cloud-sync-upload'),
                      icon: Icons.cloud_upload_outlined,
                      label: _uploading ? '正在上传…' : '上传到云端',
                      loading: _uploading,
                      onPressed: _busy ? null : _uploadBackup,
                    ),
                    SoftActionButton(
                      key: const ValueKey('cloud-sync-restore'),
                      icon: Icons.cloud_download_outlined,
                      label: _restoring ? '正在恢复…' : '从云端恢复',
                      loading: _restoring,
                      onPressed: _busy ? null : _restoreBackup,
                    ),
                    if (_settings.serverUrl.isNotEmpty)
                      SoftActionButton(
                        key: const ValueKey('cloud-sync-copy-url'),
                        icon: Icons.smartphone_outlined,
                        label: '复制手机访问地址',
                        onPressed: _busy ? null : _copyMobileUrl,
                      ),
                  ],
                ),
              ],
            ),
    );
  }
}
