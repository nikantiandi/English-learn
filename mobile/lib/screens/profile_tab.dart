import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../services/mobile_offline_dictionary.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';

String _formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}

String _formatListenedDuration(int totalSeconds) {
  if (totalSeconds <= 0) return '0 分钟';
  if (totalSeconds < 60) return '<1 分钟';
  final mins = totalSeconds ~/ 60;
  if (mins < 60) return '$mins 分钟';
  final hours = totalSeconds / 3600.0;
  return '${hours.toStringAsFixed(1)} 小时';
}

String _formatLocalSyncTime(String? isoRaw) {
  if (isoRaw == null || isoRaw.trim().isEmpty) return '尚未同步';
  final parsed = DateTime.tryParse(isoRaw.trim());
  if (parsed == null) return '上次同步：$isoRaw';
  final local = parsed.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  return '上次同步：${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}';
}

class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key});

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  bool _checkingServer = false;
  String? _serverCheckSummary;
  bool? _serverCheckOk;

  Future<void> _checkServerConnectivity() async {
    if (_checkingServer) return;
    final state = context.read<MobileAppState>();
    setState(() {
      _checkingServer = true;
      _serverCheckSummary = null;
      _serverCheckOk = null;
    });
    final sw = Stopwatch()..start();
    try {
      final health = await state.cloudClient.checkHealth(state.serverUrl);
      sw.stop();
      if (!mounted) return;
      setState(() {
        _checkingServer = false;
        _serverCheckOk = true;
        _serverCheckSummary =
            '连接正常 · 服务端 v${health.version} · 延迟 ${sw.elapsedMilliseconds} ms';
      });
    } catch (e) {
      sw.stop();
      if (!mounted) return;
      setState(() {
        _checkingServer = false;
        _serverCheckOk = false;
        _serverCheckSummary = '$e';
      });
    }
  }

  Future<void> _showChangePasswordDialog(BuildContext context) async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _ChangePasswordDialog(),
    );
    if (changed == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('密码修改成功，其他设备已自动退出登录'),
        ),
      );
    }
  }

  Future<void> _confirmClearCache(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清理本地音频缓存'),
        content: const Text('将删除手机本地已缓存的精听音频文件（不会删除云端剧集），下次播放时可重新缓存。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认清理'),
          ),
        ],
      ),
    );
    if (ok == true && context.mounted) {
      await context.read<MobileAppState>().clearAudioCache();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('本地音频缓存已清理')),
        );
      }
    }
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final state = context.read<MobileAppState>();
    final pending = state.pendingSyncCount;
    final decision = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final palette = MobileAppPalette.of(ctx);
        return AlertDialog(
          title: const Text('退出登录'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('确定退出当前账号吗？本地数据将按账号保留，下次登录可继续同步。'),
              if (pending > 0) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: palette.dangerSoft,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: palette.dangerBorder),
                  ),
                  child: Text(
                    '注意：当前有 $pending 项本地学习记录尚未同步到云端，建议先同步后再退出。',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: palette.danger,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'cancel'),
              child: const Text('取消'),
            ),
            if (pending > 0)
              OutlinedButton(
                onPressed: () => Navigator.pop(ctx, 'sync_and_logout'),
                child: const Text('先同步再退出'),
              ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'logout'),
              style: FilledButton.styleFrom(
                backgroundColor: palette.danger,
              ),
              child: Text(pending > 0 ? '仍然退出' : '退出登录'),
            ),
          ],
        );
      },
    );
    if (!context.mounted || decision == null || decision == 'cancel') return;
    if (decision == 'sync_and_logout') {
      try {
        await state.syncNow();
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('同步失败，已取消退出：$e')),
          );
        }
        return;
      }
    }
    if (context.mounted) {
      await state.logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MobileAppState>();
    final user = state.user;
    final palette = MobileAppPalette.of(context);
    final status = state.accountStatus;
    final pendingCount = state.pendingSyncCount;
    final starredAndNotes =
        state.totalStarredSentencesCount + state.totalAnnotationsCount;

    final quotaFraction = status != null && status.storageQuotaBytes > 0
        ? (status.storageUsageBytes / status.storageQuotaBytes).clamp(0.0, 1.0)
        : 0.0;
    final quotaColor = quotaFraction >= 0.9
        ? palette.danger
        : quotaFraction >= 0.8
            ? palette.starActive
            : palette.green;

    return Scaffold(
      appBar: AppBar(
        title: const Text('我的'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: palette.cardBorder),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: palette.accent,
                    child: Text(
                      (user?.displayName.isNotEmpty == true
                              ? user!.displayName[0]
                              : 'U')
                          .toUpperCase(),
                      style: TextStyle(
                        color: palette.onAccent,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?.displayName ?? '未登录',
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w700,
                            color: palette.ink,
                          ),
                        ),
                        Text(
                          '@${user?.username ?? ''}',
                          style: TextStyle(fontSize: 12.5, color: palette.muted),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          state.serverUrl,
                          style: TextStyle(fontSize: 11.5, color: palette.muted),
                        ),
                      ],
                    ),
                  ),
                  if (user?.isAdmin == true)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: palette.greenSoft,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: palette.greenBorder),
                      ),
                      child: Text(
                        '管理员',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: palette.greenDeep,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _StatBox(label: '精听剧集', value: '${state.episodes.length}'),
              const SizedBox(width: 8),
              _StatBox(label: '阅读文章', value: '${state.articles.length}'),
              const SizedBox(width: 8),
              _StatBox(label: '收藏生词', value: '${state.savedWords.length}'),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _StatBox(
                label: '累计精听',
                value: _formatListenedDuration(state.totalListenedSeconds),
              ),
              const SizedBox(width: 8),
              _StatBox(
                label: '已读完',
                value: '${state.completedArticlesCount}',
              ),
              const SizedBox(width: 8),
              _StatBox(
                label: '难句与笔记',
                value: '$starredAndNotes',
              ),
            ],
          ),
          const SizedBox(height: 16),
          // 与电脑端完全一致的 4 套界面风格选择器
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.palette_outlined,
                        size: 18,
                        color: palette.greenDeep,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '界面风格（与电脑端一致）',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: palette.ink,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('跟随系统深浅色'),
                    subtitle: Text(
                      state.followSystemTheme
                          ? '点击下方色块可分别指定日间与夜间配色（日间：${state.preferredLightTheme.label} · 夜间：${state.preferredDarkTheme.label}）'
                          : '浅色：${state.preferredLightTheme.label} · 深色：${state.preferredDarkTheme.label}',
                      style: TextStyle(fontSize: 12, color: palette.muted),
                    ),
                    value: state.followSystemTheme,
                    onChanged: (v) => state.setFollowSystemTheme(v),
                  ),
                  const SizedBox(height: 6),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final cols = constraints.maxWidth >= 260 ? 2 : 1;
                      final tileWidth = cols == 2
                          ? (constraints.maxWidth - 8) / 2
                          : constraints.maxWidth;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final style in MobileAppThemeStyle.values)
                            SizedBox(
                              width: tileWidth,
                              child: _ThemeSwatchTile(
                                style: style,
                                selected: state.followSystemTheme
                                    ? (style == state.preferredLightTheme ||
                                        style == state.preferredDarkTheme)
                                    : state.themeStyle == style,
                                roleBadge: state.followSystemTheme
                                    ? (style == state.preferredLightTheme
                                        ? '日间'
                                        : style == state.preferredDarkTheme
                                            ? '夜间'
                                            : null)
                                    : null,
                                onTap: () => state.setThemeStyle(style),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    state.syncError != null ? Icons.sync_problem : Icons.sync,
                    color: state.syncError != null
                        ? palette.danger
                        : palette.greenDeep,
                  ),
                  title: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('立即双向同步'),
                      if (pendingCount > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: palette.highlight,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: palette.highlightBorder),
                          ),
                          child: Text(
                            '待上传 $pendingCount 项',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: palette.starActive,
                            ),
                          ),
                        ),
                    ],
                  ),
                  subtitle: Text(
                    state.syncError != null
                        ? state.syncError!
                        : _formatLocalSyncTime(state.lastSyncAt),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: state.syncError != null
                        ? TextStyle(color: palette.danger)
                        : null,
                  ),
                  trailing: state.isSyncing
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(Icons.chevron_right, color: palette.muted),
                  onTap: state.isSyncing
                      ? null
                      : () async {
                          try {
                            await state.syncNow(forceFullReading: true);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('云端双向同步完成')),
                              );
                            }
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text('$e')),
                              );
                            }
                          }
                        },
                ),
                if (status != null) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(Icons.cloud_outlined, color: quotaColor),
                    title: Row(
                      children: [
                        const Text('云端空间配额'),
                        const Spacer(),
                        Text(
                          '${(quotaFraction * 100).round()}%',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: quotaColor,
                          ),
                        ),
                      ],
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        Text(
                          '${_formatBytes(status.storageUsageBytes)} / ${_formatBytes(status.storageQuotaBytes)}',
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: quotaFraction,
                            minHeight: 5,
                            color: quotaColor,
                            backgroundColor: palette.panelTint,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    Icons.network_check_outlined,
                    color: _serverCheckOk == false
                        ? palette.danger
                        : palette.greenDeep,
                  ),
                  title: const Text('服务器连通性检测'),
                  subtitle: Text(
                    _serverCheckSummary ?? '点击检测当前云端服务器状态与延迟',
                    style: _serverCheckOk == false
                        ? TextStyle(color: palette.danger)
                        : null,
                  ),
                  trailing: _checkingServer
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Icon(
                          _serverCheckOk == true
                              ? Icons.check_circle_outline
                              : Icons.chevron_right,
                          size: 20,
                          color: _serverCheckOk == true
                              ? palette.greenDeep
                              : palette.muted,
                        ),
                  onTap: _checkingServer ? null : _checkServerConnectivity,
                ),
                const Divider(height: 1),
                ValueListenableBuilder<DictionaryInitState>(
                  valueListenable: state.dictionary.statusListenable,
                  builder: (context, dictStatus, _) {
                    final subtitle = switch (dictStatus) {
                      DictionaryInitState.ready => '已就绪 · 支持离线查词与词形还原',
                      DictionaryInitState.extracting => '首次启动解压中，请稍候…',
                      DictionaryInitState.failed => '初始化失败，点击重试',
                      DictionaryInitState.idle => '点击预热内置离线词典',
                    };
                    return ListTile(
                      leading: Icon(
                        Icons.menu_book_outlined,
                        color: dictStatus == DictionaryInitState.failed
                            ? palette.danger
                            : palette.greenDeep,
                      ),
                      title: const Text('离线英汉词典'),
                      subtitle: Text(
                        subtitle,
                        style: dictStatus == DictionaryInitState.failed
                            ? TextStyle(color: palette.danger)
                            : null,
                      ),
                      trailing: dictStatus == DictionaryInitState.extracting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              dictStatus == DictionaryInitState.ready
                                  ? Icons.check_circle_outline
                                  : Icons.refresh,
                              size: 20,
                              color: dictStatus == DictionaryInitState.ready
                                  ? palette.greenDeep
                                  : palette.muted,
                            ),
                      onTap: dictStatus == DictionaryInitState.ready ||
                              dictStatus == DictionaryInitState.extracting
                          ? null
                          : () {
                              state.dictionary.ensureReady().catchError((_) {});
                            },
                    );
                  },
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    Icons.cleaning_services_outlined,
                    color: palette.inkSoft,
                  ),
                  title: const Text('清理音频缓存'),
                  subtitle: Text('当前占用 ${_formatBytes(state.audioCacheBytes)}'),
                  trailing: Icon(Icons.chevron_right, color: palette.muted),
                  onTap: () => _confirmClearCache(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading:
                      Icon(Icons.password_outlined, color: palette.inkSoft),
                  title: const Text('修改密码'),
                  trailing: Icon(Icons.chevron_right, color: palette.muted),
                  onTap: () => _showChangePasswordDialog(context),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.logout, color: palette.danger),
                  title: Text(
                    '退出登录',
                    style: TextStyle(color: palette.danger),
                  ),
                  onTap: () => _confirmLogout(context),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: Text(
              'English Learn v${state.appVersion}',
              style: TextStyle(fontSize: 12, color: palette.muted),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeSwatchTile extends StatelessWidget {
  const _ThemeSwatchTile({
    required this.style,
    required this.selected,
    required this.onTap,
    this.roleBadge,
  });

  final MobileAppThemeStyle style;
  final bool selected;
  final VoidCallback onTap;
  final String? roleBadge;

  @override
  Widget build(BuildContext context) {
    final p = style.palette;
    final current = MobileAppPalette.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? current.greenSoft : current.panelTint,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? current.green : current.cardBorder,
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: p.bg,
                  borderRadius: BorderRadius.circular(7),
                  border: Border.all(color: p.borderStrong),
                ),
                child: Center(
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: p.green,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      style.label,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? current.greenDeep : current.ink,
                      ),
                    ),
                    if (roleBadge != null)
                      Text(
                        roleBadge!,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: current.greenDeep,
                        ),
                      ),
                  ],
                ),
              ),
              if (selected)
                Icon(Icons.check_circle, size: 16, color: current.greenDeep),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatBox extends StatelessWidget {
  const _StatBox({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final palette = MobileAppPalette.of(context);
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 13),
        decoration: BoxDecoration(
          color: palette.panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: palette.cardBorder),
        ),
        child: Column(
          children: [
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: palette.greenDeep,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: palette.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChangePasswordDialog extends StatefulWidget {
  const _ChangePasswordDialog();

  @override
  State<_ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<_ChangePasswordDialog> {
  final _oldCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _obscureOld = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _oldCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (_oldCtrl.text.isEmpty) {
      setState(() => _error = '请输入当前密码。');
      return;
    }
    if (_newCtrl.text.length < 6) {
      setState(() => _error = '新密码至少 6 位。');
      return;
    }
    if (_newCtrl.text != _confirmCtrl.text) {
      setState(() => _error = '两次输入的新密码不一致。');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await context.read<MobileAppState>().changePassword(
            oldPassword: _oldCtrl.text,
            newPassword: _newCtrl.text,
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_submitting,
      child: AlertDialog(
        title: const Text('修改密码'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _oldCtrl,
                enabled: !_submitting,
                obscureText: _obscureOld,
                decoration: InputDecoration(
                  labelText: '当前密码',
                  suffixIcon: IconButton(
                    tooltip: _obscureOld ? '显示当前密码' : '隐藏当前密码',
                    onPressed: _submitting
                        ? null
                        : () => setState(() => _obscureOld = !_obscureOld),
                    icon: Icon(
                      _obscureOld
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _newCtrl,
                enabled: !_submitting,
                obscureText: _obscureNew,
                decoration: InputDecoration(
                  labelText: '新密码（至少 6 位）',
                  suffixIcon: IconButton(
                    tooltip: _obscureNew ? '显示新密码' : '隐藏新密码',
                    onPressed: _submitting
                        ? null
                        : () => setState(() => _obscureNew = !_obscureNew),
                    icon: Icon(
                      _obscureNew
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _confirmCtrl,
                enabled: !_submitting,
                obscureText: _obscureConfirm,
                decoration: InputDecoration(
                  labelText: '确认新密码',
                  suffixIcon: IconButton(
                    tooltip: _obscureConfirm ? '显示确认密码' : '隐藏确认密码',
                    onPressed: _submitting
                        ? null
                        : () =>
                            setState(() => _obscureConfirm = !_obscureConfirm),
                    icon: Icon(
                      _obscureConfirm
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: TextStyle(color: MobileAppPalette.of(context).danger),
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _submitting ? null : () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('保存'),
          ),
        ],
      ),
    );
  }
}
