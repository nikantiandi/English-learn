import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../services/mobile_offline_dictionary.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';
import '../widgets/account_avatar.dart';
import '../widgets/daily_companion_card.dart';
import '../widgets/edit_profile_dialog.dart';
import '../widgets/settings_primitives.dart';
import 'wrong_book_screen.dart';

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

  Future<void> _openEditProfile() async {
    final saved = await showMobileEditProfileSheet(context);
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('个人资料已更新')),
      );
    }
  }

  Future<void> _copyServerUrl(String url) async {
    if (url.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: url.trim()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已复制服务器地址：$url')),
    );
  }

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

  Future<void> _showSessionsSheet(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const _SessionsSheet(),
    );
  }

  Future<void> _showDeleteAccountDialog(BuildContext context) async {
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _DeleteAccountDialog(),
    );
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

    final (String syncPillLabel, bool syncPillActive, bool syncPillDanger) =
        switch (state.syncState) {
          MobileAccountSyncState.syncing => ('正在同步…', true, false),
          MobileAccountSyncState.synced => ('已开启自动同步', true, false),
          MobileAccountSyncState.paused => ('自动同步已暂停', false, false),
          MobileAccountSyncState.error => ('同步异常', false, true),
        };

    return Scaffold(
      appBar: AppBar(
        title: const Text('我的'),
        actions: [
          IconButton(
            tooltip: state.isSyncing ? '正在同步…' : '立即同步云端',
            onPressed: state.isSyncing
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
            icon: state.isSyncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(Icons.sync, color: palette.inkSoft),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: palette.cardBorder),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
        children: [
          // 1. 账号中心 Hero 卡片（对齐电脑端 ProfileView）
          Card(
            key: const ValueKey('mobile_profile_hero_card'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MobileAccountAvatar(
                        displayName: state.displayName,
                        colorIndex: state.profile.safeColorIndex,
                        imagePath: state.profile.avatarImagePath,
                        size: 58,
                        borderRadius: 17,
                        editable: true,
                        onTap: _openEditProfile,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  state.displayName,
                                  style: TextStyle(
                                    fontSize: 17.5,
                                    fontWeight: FontWeight.w700,
                                    color: palette.ink,
                                  ),
                                ),
                                if (user?.isAdmin == true)
                                  const MobileStatusPill('管理员', active: true),
                                MobileStatusPill(
                                  syncPillLabel,
                                  active: syncPillActive,
                                  danger: syncPillDanger,
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '@${user?.username ?? ''}',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: palette.inkSoft,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              state.profile.effectiveBio,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.2,
                                color: palette.muted,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('mobile_profile_edit_button'),
                        onPressed: _openEditProfile,
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('编辑资料'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _copyServerUrl(state.serverUrl),
                        icon: const Icon(Icons.copy_rounded, size: 15),
                        label: const Text('复制服务器'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // 2. 学习档案统计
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
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: palette.panel,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: palette.cardBorder),
            ),
            child: Row(
              children: [
                Icon(Icons.menu_book_outlined,
                    size: 16, color: palette.greenDeep),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '精读时长：今日 ${_formatListenedDuration(state.todayReadingSeconds)} · '
                    '近 7 天 ${_formatListenedDuration(state.last7DaysReadingSeconds)} · '
                    '累计 ${_formatListenedDuration(state.totalReadingSeconds)}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.2,
                      color: palette.inkSoft,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 4. 界面风格（对齐电脑端 96cdce7 设置中心分组卡片）
          MobileSettingsGroupCard(
            icon: Icons.palette_outlined,
            title: '界面风格（与电脑端一致）',
            subtitle: '共提供 4 套亮色与暗色方案，点击立即生效',
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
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
            ],
          ),
          const SizedBox(height: 14),

          // 4. 每日陪伴卡（多姿态吉祥物 + 随昼夜天色渐变 + 每日金句与打卡）
          const DailyCompanionCard(),
          const SizedBox(height: 14),

          // 5. 听力与朗读偏好（对齐电脑端 96cdce7「听力精听」分组）
          MobileSettingsGroupCard(
            icon: Icons.headphones_outlined,
            title: '听力与朗读偏好',
            subtitle: '设置打开精听与词典朗读时的默认状态',
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '默认字幕模式',
                      style: TextStyle(
                        fontSize: 13.2,
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final (code, label) in const [
                          ('bilingual', '中英对照'),
                          ('englishOnly', '仅英文'),
                          ('blind', '盲听模式'),
                        ])
                          ChoiceChip(
                            selected: state.listeningDisplayMode == code,
                            label: Text(label),
                            onSelected: (_) =>
                                state.setListeningDisplayMode(code),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '默认播放倍速',
                      style: TextStyle(
                        fontSize: 13.2,
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final speed in const [0.75, 1.0, 1.25, 1.5, 2.0])
                          ChoiceChip(
                            selected:
                                (state.listeningSpeed - speed).abs() < 0.01,
                            label: Text('${speed}x'),
                            onSelected: (_) => state.setListeningSpeed(speed),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              SwitchListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                dense: true,
                title: const Text('精听字幕点击查词'),
                subtitle: Text(
                  '关闭后点击字幕仅跳转播放位置',
                  style: TextStyle(fontSize: 12, color: palette.muted),
                ),
                value: state.listeningLookupEnabled,
                onChanged: (v) => state.setListeningLookupEnabled(v),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '单词与例句朗读语速',
                      style: TextStyle(
                        fontSize: 13.2,
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final rate in const [0.75, 1.0, 1.25])
                          ChoiceChip(
                            selected: (state.ttsRate - rate).abs() < 0.01,
                            label: Text('${rate}x'),
                            onSelected: (_) => state.setTtsRate(rate),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '默认发音口音',
                      style: TextStyle(
                        fontSize: 13.2,
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          key: const ValueKey('profile_accent_us'),
                          selected: !state.preferUkAccent,
                          label: const Text('美音 (US)'),
                          onSelected: (_) => state.setPreferUkAccent(false),
                        ),
                        ChoiceChip(
                          key: const ValueKey('profile_accent_uk'),
                          selected: state.preferUkAccent,
                          label: const Text('英音 (UK)'),
                          onSelected: (_) => state.setPreferUkAccent(true),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              SwitchListTile(
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                dense: true,
                title: const Text('学习时自动打卡'),
                subtitle: Text(
                  '完成当日复习、读完文章或累计阅读达 30 秒后自动记录打卡',
                  style: TextStyle(fontSize: 12, color: palette.muted),
                ),
                value: state.autoCheckInOnActivity,
                onChanged: (v) => state.setAutoCheckInOnActivity(v),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 6. 多端云同步（对齐电脑端 ca8e737 自动后台同步开关与状态）
          MobileSettingsGroupCard(
            icon: Icons.cloud_sync_outlined,
            title: '多端云同步',
            subtitle: '在安卓 App 与 Windows 电脑端间双向合并学习记录',
            trailing: MobileStatusPill(
              state.autoSyncEnabled ? '自动同步中' : '手动模式',
              active: state.autoSyncEnabled,
            ),
            children: [
              SwitchListTile(
                key: const ValueKey('mobile_auto_sync_toggle'),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                dense: true,
                title: const Text('自动后台同步'),
                subtitle: Text(
                  '开启后将在启动、前后台切换与学习记录变更时自动静默同步',
                  style: TextStyle(fontSize: 12, color: palette.muted),
                ),
                value: state.autoSyncEnabled,
                onChanged: (v) => state.setAutoSyncEnabled(v),
              ),
              const Divider(height: 1),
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
                      MobileStatusPill(
                        '待上传 $pendingCount 项',
                        warning: true,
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
                      const Expanded(child: Text('云端空间配额')),
                      const SizedBox(width: 8),
                      Text(
                        '${(quotaFraction * 100).round()}%',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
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
                        style: const TextStyle(
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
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
            ],
          ),
          const SizedBox(height: 14),

          // 7. 工具、诊断与账户安全
          MobileSettingsGroupCard(
            icon: Icons.tune_outlined,
            title: '工具与账户',
            subtitle: state.serverUrl,
            children: [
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
                leading: Icon(Icons.assignment_late_outlined,
                    color: palette.greenDeep),
                title: const Text('真题错题本'),
                subtitle: const Text('只读浏览电脑端同步的错题与 AI 解析'),
                trailing: Icon(Icons.chevron_right, color: palette.muted),
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const WrongBookScreen(),
                    ),
                  );
                },
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.devices_outlined, color: palette.inkSoft),
                title: const Text('已登录设备管理'),
                subtitle: const Text('查看并下线其他活跃会话'),
                trailing: Icon(Icons.chevron_right, color: palette.muted),
                onTap: () => _showSessionsSheet(context),
              ),
              const Divider(height: 1),
              ListTile(
                leading: Icon(Icons.password_outlined, color: palette.inkSoft),
                title: const Text('修改密码'),
                trailing: Icon(Icons.chevron_right, color: palette.muted),
                onTap: () => _showChangePasswordDialog(context),
              ),
              const Divider(height: 1),
              ListTile(
                leading:
                    Icon(Icons.person_remove_outlined, color: palette.danger),
                title: Text(
                  '注销账号',
                  style: TextStyle(color: palette.danger),
                ),
                subtitle: const Text('永久删除云端账号与全部同步数据'),
                onTap: () => _showDeleteAccountDialog(context),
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
        constraints: const BoxConstraints(minHeight: 58),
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
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: p.bg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: p.borderStrong),
                ),
                child: Center(
                  child: Container(
                    width: 11,
                    height: 11,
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
                            selected ? FontWeight.w700 : FontWeight.w600,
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
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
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
                fontFeatures: const [FontFeature.tabularFigures()],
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

class _SessionsSheet extends StatefulWidget {
  const _SessionsSheet();

  @override
  State<_SessionsSheet> createState() => _SessionsSheetState();
}

class _SessionsSheetState extends State<_SessionsSheet> {
  List<CloudSessionInfo> _sessions = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await context.read<MobileAppState>().listSessions();
      if (!mounted) return;
      setState(() {
        _sessions = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _loading = false;
      });
    }
  }

  Future<void> _revokeOne(CloudSessionInfo s) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await context.read<MobileAppState>().revokeSession(s.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已下线设备「${s.deviceName}」')),
      );
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('操作失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revokeOthers() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final count = await context.read<MobileAppState>().revokeOtherSessions();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已退出其他 $count 台设备')),
      );
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('操作失败：$e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = MobileAppPalette.of(context);
    final hasOthers = _sessions.any((s) => !s.isCurrent);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  '已登录设备',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                const Spacer(),
                if (hasOthers)
                  TextButton(
                    onPressed: _busy ? null : _revokeOthers,
                    child: Text(
                      '下线其他全部',
                      style: TextStyle(color: palette.danger),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(_error!, style: TextStyle(color: palette.danger)),
                    const SizedBox(height: 10),
                    FilledButton(onPressed: _load, child: const Text('重试')),
                  ],
                ),
              )
            else if (_sessions.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  '暂无活跃会话记录',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: palette.muted),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _sessions.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (ctx, i) {
                    final s = _sessions[i];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        s.isCurrent ? Icons.phone_android : Icons.devices,
                        color: s.isCurrent ? palette.greenDeep : palette.muted,
                      ),
                      title: Row(
                        children: [
                          Flexible(
                            child: Text(
                              s.deviceName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (s.isCurrent) ...[
                            const SizedBox(width: 6),
                            const MobileStatusPill('当前设备', active: true),
                          ],
                        ],
                      ),
                      subtitle: Text(
                        _formatLocalSyncTime(s.lastSeenAt)
                            .replaceFirst('上次同步：', '最近活跃：'),
                        style: TextStyle(fontSize: 12, color: palette.muted),
                      ),
                      trailing: s.isCurrent
                          ? null
                          : TextButton(
                              onPressed: _busy ? null : () => _revokeOne(s),
                              child: Text(
                                '下线',
                                style: TextStyle(color: palette.danger),
                              ),
                            ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _pwdCtrl = TextEditingController();
  bool _obscure = true;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _pwdCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (_pwdCtrl.text.isEmpty) {
      setState(() => _error = '请输入当前登录密码以确认注销。');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await context.read<MobileAppState>().deleteAccount(_pwdCtrl.text);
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
    final palette = MobileAppPalette.of(context);
    return PopScope(
      canPop: !_submitting,
      child: AlertDialog(
        title: Text('注销账号', style: TextStyle(color: palette.danger)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '注销后将永久删除你的云端账号、精听剧集、文章、批注、生词与备份数据，且无法恢复。',
                style: TextStyle(height: 1.45),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _pwdCtrl,
                enabled: !_submitting,
                obscureText: _obscure,
                decoration: InputDecoration(
                  labelText: '输入当前密码确认',
                  suffixIcon: IconButton(
                    tooltip: _obscure ? '显示密码' : '隐藏密码',
                    onPressed: _submitting
                        ? null
                        : () => setState(() => _obscure = !_obscure),
                    icon: Icon(
                      _obscure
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
                  style: TextStyle(color: palette.danger, fontSize: 12.5),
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
            style: FilledButton.styleFrom(backgroundColor: palette.danger),
            child: _submitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('确认永久注销'),
          ),
        ],
      ),
    );
  }
}
