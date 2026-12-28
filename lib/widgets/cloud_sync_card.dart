import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../services/app_logger.dart';
import '../services/cloud_sync_service.dart';
import '../services/cloud_sync_store.dart';
import '../services/desktop_sync_coordinator.dart';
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
    this.onBidirectionalSync,
  });

  final CloudSyncStore? store;
  final CloudSyncService? service;
  final Future<Uint8List> Function() onCreateBackupBytes;
  final Future<void> Function(Uint8List bytes) onRestoreBackupBytes;
  final Future<DesktopSyncResult> Function({bool allowAccountRebind})?
      onBidirectionalSync;

  @override
  State<CloudSyncCard> createState() => _CloudSyncCardState();
}

class _CloudSyncCardState extends State<CloudSyncCard> {
  late final CloudSyncStore _store = widget.store ?? CloudSyncStore();
  late final CloudSyncService _service = widget.service ?? CloudSyncService();

  final TextEditingController _urlController = TextEditingController();
  final TextEditingController _usernameController = TextEditingController();
  final TextEditingController _displayNameController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _inviteController = TextEditingController();

  CloudSyncSettings _settings = const CloudSyncSettings();
  CloudStatus? _remoteStatus;
  String? _statusMessage;
  bool _statusIsError = false;
  bool _isRegisterMode = false;
  bool _authenticating = false;
  bool _syncing = false;
  bool _uploading = false;
  bool _restoring = false;

  bool get _busy => _authenticating || _syncing || _uploading || _restoring;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _usernameController.dispose();
    _displayNameController.dispose();
    _passwordController.dispose();
    _inviteController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final loaded = await _store.load();
      if (!mounted) return;
      if (_urlController.text.isEmpty) {
        _urlController.text = loaded.serverUrl.isNotEmpty
            ? loaded.serverUrl
            : 'http://47.93.63.138:8765';
      }
      setState(() => _settings = loaded);
    } catch (error, stack) {
      AppLogger.write('CloudSyncCard.loadSettings', error, stack);
    }
  }

  Future<void> _submitAuth() async {
    if (_busy) return;
    final rawUrl = _urlController.text.trim();
    final username = _usernameController.text.trim();
    final password = _passwordController.text;
    if (username.length < 3) {
      setState(() {
        _statusMessage = '用户名至少 3 位（字母、数字、下划线或连字符）。';
        _statusIsError = true;
      });
      return;
    }
    if (password.length < 6) {
      setState(() {
        _statusMessage = '密码长度至少 6 位。';
        _statusIsError = true;
      });
      return;
    }

    String normalizedUrl;
    try {
      normalizedUrl = normalizeCloudServerUrl(rawUrl);
    } on FormatException catch (e) {
      setState(() {
        _statusMessage = e.message;
        _statusIsError = true;
      });
      return;
    }

    setState(() {
      _authenticating = true;
      _statusMessage = null;
      _statusIsError = false;
    });

    try {
      final auth = _isRegisterMode
          ? await _service.register(
              serverUrl: normalizedUrl,
              username: username,
              password: password,
              displayName: _displayNameController.text.trim(),
              inviteCode: _inviteController.text.trim(),
            )
          : await _service.login(
              serverUrl: normalizedUrl,
              username: username,
              password: password,
            );
      final saved = await _store.saveAccountSession(
        serverUrl: normalizedUrl,
        accessToken: auth.accessToken,
        userId: auth.userId,
        username: auth.username,
        displayName: auth.displayName,
      );
      if (!mounted) return;
      _urlController.text = saved.serverUrl;
      _passwordController.clear();
      setState(() {
        _settings = saved;
        _statusMessage = _isRegisterMode
            ? '注册并登录成功：@${auth.username}'
            : '登录成功：@${auth.username}';
        _statusIsError = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _statusMessage = '$error';
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _authenticating = false);
    }
  }

  Future<void> _logout() async {
    if (_busy) return;
    final token = await _store.readToken();
    if (_settings.serverUrl.isNotEmpty && token != null && token.isNotEmpty) {
      await _service.logout(serverUrl: _settings.serverUrl, token: token);
    }
    final cleared = await _store.clearAccountSession();
    if (!mounted) return;
    setState(() {
      _settings = cleared;
      _remoteStatus = null;
      _statusMessage = '已退出云端账号登录（本机数据不受影响）。';
      _statusIsError = false;
    });
  }

  Future<(String, String)?> _requireActiveCredentials() async {
    final token = await _store.readToken();
    if (!_settings.isLoggedIn || token == null || token.isEmpty) {
      if (mounted) {
        setState(() {
          _statusMessage = '请先使用账号和密码登录云端服务。';
          _statusIsError = true;
        });
      }
      return null;
    }
    return (_settings.serverUrl, token);
  }

  Future<bool> _confirmAccountRebindIfNeeded() async {
    if (_settings.boundUserId == null ||
        _settings.boundUserId!.isEmpty ||
        _settings.userId == null ||
        _settings.boundUserId == _settings.userId) {
      return true;
    }
    final ok = await showAppConfirmDialog(
      context,
      title: '检测到切换了云端账号',
      message:
          '当前电脑本地数据此前同步绑定的是另一个账号。继续同步会将本机文章、生词与进度合并到 @${_settings.username ?? ''}，确认继续？',
      confirmLabel: '确认合并到新账号',
      cancelLabel: '取消',
      danger: true,
      icon: Icons.switch_account_outlined,
    );
    return ok == true;
  }

  Future<void> _runBidirectionalSync() async {
    if (_busy || widget.onBidirectionalSync == null) return;
    final creds = await _requireActiveCredentials();
    if (creds == null || !mounted) return;

    setState(() {
      _syncing = true;
      _statusMessage = null;
      _statusIsError = false;
    });
    try {
      DesktopSyncResult result;
      try {
        result = await widget.onBidirectionalSync!(allowAccountRebind: false);
      } on AccountSwitchConfirmationRequired {
        if (!mounted) return;
        final confirmed = await _confirmAccountRebindIfNeeded();
        if (!confirmed || !mounted) return;
        result = await widget.onBidirectionalSync!(allowAccountRebind: true);
      }
      final reloaded = await _store.load();
      if (!mounted) return;
      setState(() {
        _settings = reloaded;
        _statusMessage =
            '双向同步完成 · 文章 ${result.articleCount} 篇 · 生词 ${result.savedWordCount} 词';
        _statusIsError = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _statusMessage = '双向同步失败：$error';
        _statusIsError = true;
      });
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _uploadBackup() async {
    if (_busy) return;
    final creds = await _requireActiveCredentials();
    if (creds == null || !mounted) return;
    if (!await _confirmAccountRebindIfNeeded() || !mounted) return;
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
        _statusMessage = '已上传全量备份至云端（${_formatBytes(meta.sizeBytes)}）。';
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
    final creds = await _requireActiveCredentials();
    if (creds == null || !mounted) return;
    if (!await _confirmAccountRebindIfNeeded() || !mounted) return;
    final (url, token) = creds;

    final confirmed = await showAppConfirmDialog(
      context,
      title: '从云端恢复学习数据',
      message: '将下载云端最新全量备份（含考研练习、错题本、打卡与偏好），并自动拉取合并手机端最新的阅读与听力进度。确认继续？',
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
      final reloaded = await _store.load();
      if (!mounted) return;
      setState(() {
        _settings = reloaded;
        _statusMessage = '已从云端恢复学习数据（${_formatBytes(bytes.length)}）。';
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

  Future<void> _copyServerUrl() async {
    final raw = _urlController.text.trim();
    if (raw.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: raw));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已复制服务器地址：$raw'),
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
      fillColor: context.palette.bg,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: context.palette.cardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: context.palette.cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadii.md),
        borderSide: BorderSide(color: context.palette.green),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lastTime = _settings.lastBackupAt ?? _remoteStatus?.backup?.uploadedAt;
    final lastSize =
        _settings.lastBackupSizeBytes ?? _remoteStatus?.backup?.sizeBytes;
    final loggedIn = _settings.isLoggedIn;

    return SettingsCard(
      icon: Icons.cloud_sync_outlined,
      title: '多端云同步（安卓 App & 电脑端）',
      description:
          '使用同一账号登录电脑端与安卓 App，支持阅读文章、生词笔记与精听进度双向合并，并保留电脑全量备份与精听推送。',
      trailing: loggedIn
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: context.palette.greenSoft,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: context.palette.greenBorder.withValues(alpha: 0.7),
                ),
              ),
              child: Text(
                '@${_settings.username ?? ''}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: context.palette.greenDeep,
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
            enabled: !_busy && !loggedIn,
            decoration: _fieldDecoration(
              label: '云服务器地址',
              hint: '例如 http://47.93.63.138:8765',
            ),
          ),
          if (!loggedIn) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('账号登录'),
                  selected: !_isRegisterMode,
                  onSelected: (_) => setState(() => _isRegisterMode = false),
                ),
                ChoiceChip(
                  label: const Text('注册新账号'),
                  selected: _isRegisterMode,
                  onSelected: (_) => setState(() => _isRegisterMode = true),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('cloud-sync-username-field'),
              controller: _usernameController,
              enabled: !_busy,
              decoration: _fieldDecoration(
                label: '用户名',
                hint: '3-32 位字母、数字、下划线或连字符',
              ),
            ),
            if (_isRegisterMode) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _displayNameController,
                enabled: !_busy,
                decoration: _fieldDecoration(
                  label: '昵称（可选）',
                  hint: '显示名称',
                ),
              ),
            ],
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('cloud-sync-password-field'),
              controller: _passwordController,
              enabled: !_busy,
              obscureText: true,
              onSubmitted: (_) => _submitAuth(),
              decoration: _fieldDecoration(
                label: '密码',
                hint: '至少 6 位',
              ),
            ),
            if (_isRegisterMode) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _inviteController,
                enabled: !_busy,
                decoration: _fieldDecoration(
                  label: '邀请码（若服务器要求）',
                  hint: '默认留空即可',
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SoftActionButton(
                  key: const ValueKey('cloud-sync-auth-submit'),
                  icon: _isRegisterMode
                      ? Icons.person_add_outlined
                      : Icons.login_outlined,
                  label: _authenticating
                      ? '正在提交…'
                      : (_isRegisterMode ? '注册并登录' : '登录账号'),
                  loading: _authenticating,
                  onPressed: _busy ? null : _submitAuth,
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 10),
            SettingsInfoRow(
              '当前账号',
              '${_settings.displayName ?? _settings.username} (@${_settings.username})',
            ),
            if (_settings.lastReadingSyncAt != null)
              SettingsInfoRow(
                '最近双向同步',
                _formatTime(_settings.lastReadingSyncAt!),
              ),
            if (lastTime != null)
              SettingsInfoRow(
                '最近全量备份',
                lastSize == null
                    ? _formatTime(lastTime)
                    : '${_formatTime(lastTime)}（${_formatBytes(lastSize)}）',
              ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (widget.onBidirectionalSync != null)
                  SoftActionButton(
                    key: const ValueKey('cloud-sync-bidirectional'),
                    icon: Icons.sync,
                    label: _syncing ? '正在同步…' : '双向同步（阅读与听力）',
                    loading: _syncing,
                    onPressed: _busy ? null : _runBidirectionalSync,
                  ),
                SoftActionButton(
                  key: const ValueKey('cloud-sync-upload'),
                  icon: Icons.cloud_upload_outlined,
                  label: _uploading ? '正在上传…' : '上传全量备份',
                  loading: _uploading,
                  onPressed: _busy ? null : _uploadBackup,
                ),
                SoftActionButton(
                  key: const ValueKey('cloud-sync-restore'),
                  icon: Icons.cloud_download_outlined,
                  label: _restoring ? '正在恢复…' : '从云端恢复备份',
                  loading: _restoring,
                  onPressed: _busy ? null : _restoreBackup,
                ),
                SoftActionButton(
                  key: const ValueKey('cloud-sync-copy-url'),
                  icon: Icons.smartphone_outlined,
                  label: '复制服务器地址',
                  onPressed: _busy ? null : _copyServerUrl,
                ),
                SoftActionButton(
                  key: const ValueKey('cloud-sync-logout'),
                  icon: Icons.logout_outlined,
                  label: '退出登录',
                  onPressed: _busy ? null : _logout,
                ),
              ],
            ),
          ],
          if (_statusMessage != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              decoration: BoxDecoration(
                color: _statusIsError
                    ? context.palette.dangerSoft
                    : context.palette.greenSoft,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(
                  color: _statusIsError
                      ? context.palette.dangerBorder
                      : context.palette.greenBorder,
                ),
              ),
              child: Text(
                _statusMessage!,
                style: TextStyle(
                  fontSize: 12.5,
                  color: _statusIsError
                      ? context.palette.danger
                      : context.palette.greenDeep,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
