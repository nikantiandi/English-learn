import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../podcast/podcast_controller.dart';
import '../practice/application/practice_controller.dart';
import '../practice/domain/models.dart';
import '../reading/application/reading_controller.dart';
import '../services/account_sync_controller.dart';
import '../services/app_backup_service.dart';
import '../services/check_in_store.dart';
import '../services/desktop_sync_coordinator.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/account_avatar.dart';
import '../widgets/account_dialogs.dart';
import '../widgets/settings_card.dart';
import '../widgets/top_strip.dart';
import '../widgets/ui_primitives.dart';

enum _ProfileTab { account, stats, data }

class ProfileView extends StatefulWidget {
  const ProfileView({
    super.key,
    this.backupService,
    this.accountController,
  });

  final AppBackupService? backupService;
  final AccountSyncController? accountController;

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  AccountSyncController? _ownedController;
  _ProfileTab _activeTab = _ProfileTab.account;
  bool _backingUp = false;
  bool _restoring = false;

  AccountSyncController _resolveController(BuildContext context) {
    final provided =
        widget.accountController ?? context.watch<AccountSyncController?>();
    if (provided != null) {
      return provided;
    }
    if (_ownedController == null) {
      final fallback = AccountSyncController(
        backupService: widget.backupService,
        enableBackgroundTimers: false,
      );
      fallback.attachDataSources(
        appState: context.read<AppState>(),
        reading: context.read<ReadingController?>(),
        practice: context.read<PracticeController?>(),
        podcast: context.read<PodcastController?>(),
      );
      unawaited(fallback.init());
      _ownedController = fallback;
    }
    return _ownedController!;
  }

  @override
  void dispose() {
    _ownedController?.dispose();
    super.dispose();
  }

  Future<void> _openEditProfile(AccountSyncController controller) async {
    final saved = await showEditProfileDialog(context, controller);
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('个人资料已更新。'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _openCloudAuth(
    AccountSyncController controller, {
    bool registerMode = false,
  }) async {
    final ok = await showCloudAuthDialog(
      context,
      controller,
      initialRegisterMode: registerMode,
    );
    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已登录 ${controller.handleLabel}，自动同步已就绪。'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<bool> _confirmAccountRebind(AccountSyncController controller) async {
    final ok = await showAppConfirmDialog(
      context,
      title: '检测到切换了云端账号',
      message:
          '当前电脑本地数据此前同步绑定的是另一个账号。继续同步会将本机文章、生词与进度合并到 ${controller.handleLabel}，确认继续？',
      confirmLabel: '确认合并到当前账号',
      cancelLabel: '取消',
      danger: true,
      icon: Icons.switch_account_outlined,
    );
    return ok == true;
  }

  Future<void> _triggerSyncNow(AccountSyncController controller) async {
    try {
      await controller.syncNow(allowAccountRebind: false, silent: false);
    } on AccountSwitchConfirmationRequired {
      if (!mounted) return;
      final confirmed = await _confirmAccountRebind(controller);
      if (!confirmed || !mounted) return;
      try {
        await controller.syncNow(allowAccountRebind: true, silent: false);
      } catch (_) {}
    } catch (_) {
      // 错误信息已写入 controller.statusMessage
    }
  }

  Future<void> _confirmLogout(AccountSyncController controller) async {
    final confirmed = await showAppConfirmDialog(
      context,
      title: '退出云端账号',
      message: '退出后将暂停多端云同步并切换为本地账号模式，本机保存的学习记录与资料不会被删除。确认退出？',
      confirmLabel: '退出登录',
      cancelLabel: '取消',
      icon: Icons.logout_outlined,
    );
    if (confirmed != true || !mounted) return;
    await controller.logout();
  }

  Future<void> _uploadCloudBackup(AccountSyncController controller) async {
    if (controller.needsAccountRebindConfirmation) {
      final confirmed = await _confirmAccountRebind(controller);
      if (!confirmed || !mounted) return;
    }
    try {
      final meta = await controller.uploadCloudBackup();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '云端全量备份上传成功（${AccountSyncController.formatByteSize(meta.sizeBytes)}）。',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {}
  }

  Future<void> _restoreCloudBackup(AccountSyncController controller) async {
    if (controller.needsAccountRebindConfirmation) {
      final confirmed = await _confirmAccountRebind(controller);
      if (!confirmed || !mounted) return;
    }
    final confirmed = await showAppConfirmDialog(
      context,
      title: '从云端恢复学习数据',
      message: '将下载云端最新全量备份（含考研练习、错题本、打卡、资料与偏好），并自动合并手机端最新的阅读与听力进度。确认继续？',
      confirmLabel: '确认恢复',
      cancelLabel: '取消',
      danger: true,
      icon: Icons.cloud_download_outlined,
    );
    if (confirmed != true || !mounted) return;
    try {
      await controller.restoreCloudBackup();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('已从云端恢复学习数据。'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {}
  }

  Future<void> _copyServerUrl(String url) async {
    if (url.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: url.trim()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已复制服务器地址：$url'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _exportLocalBackup(AccountSyncController controller) async {
    if (_backingUp || _restoring) return;
    final now = DateTime.now();
    final stamp =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final location = await getSaveLocation(
      suggestedName: 'English-learn-backup-$stamp.zip',
      acceptedTypeGroups: const [
        XTypeGroup(label: 'ZIP 备份文件', extensions: ['zip']),
      ],
    );
    if (location == null || !mounted) return;

    setState(() => _backingUp = true);
    try {
      final bytes = await controller.createBackupSnapshotBytes();
      await File(location.path).writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('已备份学习数据至 ${location.path}'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('备份失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _backingUp = false);
    }
  }

  Future<void> _restoreLocalBackup(AccountSyncController controller) async {
    if (_backingUp || _restoring) return;
    final picked = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'ZIP 备份文件', extensions: ['zip']),
      ],
    );
    if (picked == null || !mounted) return;

    final confirmed = await showAppConfirmDialog(
      context,
      title: '恢复全量学习数据',
      message: '恢复会覆盖当前的阅读文章与积累本、考研练习记录与错题本、精听进度、打卡记录、个人资料及偏好设置。确认继续？',
      confirmLabel: '确认恢复',
      cancelLabel: '取消',
      danger: true,
      icon: Icons.restore_outlined,
    );
    if (confirmed != true || !mounted) return;

    setState(() => _restoring = true);
    try {
      final bytes = await File(picked.path).readAsBytes();
      await controller.restoreLocalBackupBytes(bytes);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('学习数据已恢复。'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('恢复失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _restoring = false);
    }
  }

  int _computeCurrentStreak(Set<DateTime> checkedDays) {
    if (checkedDays.isEmpty) return 0;
    final today = normalizeCheckInDate(DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));
    var cursor = checkedDays.contains(today)
        ? today
        : (checkedDays.contains(yesterday) ? yesterday : null);
    if (cursor == null) return 0;
    var streak = 0;
    while (checkedDays.contains(cursor!)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return streak;
  }

  String _formatSyncTime(DateTime? dt) {
    if (dt == null) return '尚未同步';
    final local = dt.toLocal();
    final diff = DateTime.now().difference(local);
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    if (diff.inSeconds < 45) return '刚刚（$hh:$mm）';
    if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前（$hh:$mm）';
    if (diff.inHours < 24) return '${diff.inHours} 小时前（$hh:$mm）';
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  String _formatJoinDate(DateTime? dt) {
    if (dt == null) return '';
    final local = dt.toLocal();
    return '${local.year}年${local.month}月';
  }

  @override
  Widget build(BuildContext context) {
    final controller = _resolveController(context);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => _buildPage(context, controller),
    );
  }

  Widget _buildPage(BuildContext context, AccountSyncController controller) {
    final app = context.read<AppState>();
    final episodes = context.select((AppState s) => s.episodes);
    final libraryLoading = context.select((AppState s) => s.libraryLoading);
    final listening = context.select((AppState s) => s.listeningProgress);
    final checkedDays = context.select((AppState s) => s.checkedDays);
    final reading = context.watch<ReadingController?>();
    final practice = context.watch<PracticeController?>();

    final streakDays = _computeCurrentStreak(checkedDays);
    final todayChecked = checkedDays.contains(
      normalizeCheckInDate(DateTime.now()),
    );

    final topLabel = controller.isLoggedIn
        ? '个人账号 · ${controller.handleLabel}'
        : '个人账号 · 本机';

    return Column(
      children: [
        TopStrip(
          icon: controller.isLoggedIn
              ? Icons.verified_user_outlined
              : Icons.person_outline,
          label: topLabel,
          showActions: false,
          trailing: controller.isLoggedIn
              ? AppIconButton(
                  key: const ValueKey('profile-top-sync-button'),
                  icon: Icons.sync,
                  tooltip: controller.syncing ? '正在同步…' : '立即同步云端',
                  semanticLabel: '立即同步云端',
                  loading: controller.syncing,
                  onPressed: controller.busy
                      ? null
                      : () => _triggerSyncNow(controller),
                )
              : null,
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(32, 16, 32, 32),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 820),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildHeroCard(
                      controller: controller,
                      totalCheckedDays: checkedDays.length,
                      streakDays: streakDays,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: SlidingSegmentedControl<_ProfileTab>(
                            value: _activeTab,
                            expand: true,
                            options: const [
                              SegmentedOption<_ProfileTab>(
                                key: ValueKey('profile-tab-account'),
                                value: _ProfileTab.account,
                                icon: Icons.manage_accounts_outlined,
                                label: '账号与同步',
                              ),
                              SegmentedOption<_ProfileTab>(
                                key: ValueKey('profile-tab-stats'),
                                value: _ProfileTab.stats,
                                icon: Icons.insights_outlined,
                                label: '学习档案',
                              ),
                              SegmentedOption<_ProfileTab>(
                                key: ValueKey('profile-tab-data'),
                                value: _ProfileTab.data,
                                icon: Icons.folder_outlined,
                                label: '数据与备份',
                              ),
                            ],
                            onChanged: (tab) =>
                                setState(() => _activeTab = tab),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    switch (_activeTab) {
                      _ProfileTab.account => _buildAccountTab(controller),
                      _ProfileTab.stats => _buildStatsTab(
                        app: app,
                        episodes: episodes,
                        listening: listening,
                        checkedDaysCount: checkedDays.length,
                        streakDays: streakDays,
                        todayChecked: todayChecked,
                        reading: reading,
                        practice: practice,
                      ),
                      _ProfileTab.data => _buildDataTab(
                        app: app,
                        controller: controller,
                        libraryLoading: libraryLoading,
                      ),
                    },
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeroCard({
    required AccountSyncController controller,
    required int totalCheckedDays,
    required int streakDays,
  }) {
    final (String pillLabel, bool pillActive, bool pillDanger) =
        switch (controller.syncState) {
          AccountSyncState.localOnly => ('本地账号', false, false),
          AccountSyncState.syncing => ('正在同步…', true, false),
          AccountSyncState.synced => ('已开启自动同步', true, false),
          AccountSyncState.paused => ('自动同步已暂停', false, false),
          AccountSyncState.needsConfirm => ('待确认账号合并', false, true),
          AccountSyncState.error => ('同步异常', false, true),
        };

    return Container(
      key: const ValueKey('profile-account-hero'),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x06000000),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 600;
          final actions = Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              AppButton(
                key: const ValueKey('profile-edit-button'),
                icon: Icons.edit_outlined,
                label: '编辑资料',
                variant: AppButtonVariant.secondary,
                onPressed: () => _openEditProfile(controller),
              ),
              if (controller.isLoggedIn)
                AppButton(
                  key: const ValueKey('profile-sync-now-button'),
                  icon: Icons.sync,
                  label: controller.syncing ? '同步中…' : '立即同步',
                  variant: AppButtonVariant.primary,
                  loading: controller.syncing,
                  onPressed: controller.busy
                      ? null
                      : () => _triggerSyncNow(controller),
                )
              else
                AppButton(
                  key: const ValueKey('profile-login-button'),
                  icon: Icons.login_outlined,
                  label: '登录云账号',
                  variant: AppButtonVariant.primary,
                  onPressed: () => _openCloudAuth(controller),
                ),
            ],
          );

          final identity = Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      controller.displayName,
                      style: TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        height: 1.2,
                        color: AppColors.ink,
                      ),
                    ),
                    StatusPill(
                      pillLabel,
                      active: pillActive,
                      danger: pillDanger,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      controller.handleLabel,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AppColors.inkSoft,
                      ),
                    ),
                    _HeroDot(),
                    Text(
                      '累计打卡 $totalCheckedDays 天',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (streakDays > 0) ...[
                      _HeroDot(),
                      Text(
                        '连续 $streakDays 天',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.greenDeep,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  controller.profile.effectiveBio,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.5,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AccountAvatar(
                      displayName: controller.displayName,
                      colorIndex: controller.profile.safeColorIndex,
                      imagePath: controller.profile.avatarImagePath,
                      size: 64,
                      borderRadius: 18,
                      editable: true,
                      onTap: () => _openEditProfile(controller),
                    ),
                    const SizedBox(width: 16),
                    identity,
                  ],
                ),
                const SizedBox(height: 14),
                actions,
              ],
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AccountAvatar(
                displayName: controller.displayName,
                colorIndex: controller.profile.safeColorIndex,
                imagePath: controller.profile.avatarImagePath,
                size: 68,
                borderRadius: 20,
                editable: true,
                onTap: () => _openEditProfile(controller),
              ),
              const SizedBox(width: 18),
              identity,
              const SizedBox(width: 16),
              actions,
            ],
          );
        },
      ),
    );
  }

  Widget _buildAccountTab(AccountSyncController controller) {
    final cloud = controller.cloud;
    final status = controller.cloudStatus;
    final joinLabel = _formatJoinDate(controller.profile.createdAt);
    final lastBackupAt = cloud.lastBackupAt ?? status?.backup?.uploadedAt;
    final lastBackupSize = cloud.lastBackupSizeBytes ?? status?.backup?.sizeBytes;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (controller.needsAccountRebindConfirmation) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.highlight,
              borderRadius: BorderRadius.circular(AppRadii.card),
              border: Border.all(color: AppColors.highlightBorder),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.switch_account_outlined,
                  size: 18,
                  color: AppColors.starActive,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '当前本机数据此前绑定了另一个云端账号，确认合并后才会恢复自动同步。',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.5,
                      color: AppColors.inkSoft,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                AppButton(
                  label: '确认合并',
                  size: AppButtonSize.compact,
                  variant: AppButtonVariant.primary,
                  onPressed: controller.busy
                      ? null
                      : () async {
                          final ok = await _confirmAccountRebind(controller);
                          if (ok && mounted) {
                            try {
                              await controller.syncNow(
                                allowAccountRebind: true,
                                silent: false,
                              );
                            } catch (_) {}
                          }
                        },
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (controller.statusMessage != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: controller.statusIsError
                  ? AppColors.dangerSoft
                  : AppColors.greenSoft,
              borderRadius: BorderRadius.circular(AppRadii.lg),
              border: Border.all(
                color: controller.statusIsError
                    ? AppColors.dangerBorder
                    : AppColors.greenBorder,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  controller.statusIsError
                      ? Icons.error_outline
                      : Icons.check_circle_outline,
                  size: 16,
                  color: controller.statusIsError
                      ? AppColors.danger
                      : AppColors.greenDeep,
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    controller.statusMessage!,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.45,
                      color: controller.statusIsError
                          ? AppColors.danger
                          : AppColors.greenDeep,
                    ),
                  ),
                ),
                AppIconButton(
                  icon: Icons.close,
                  size: 28,
                  iconSize: 14,
                  tooltip: '关闭提示',
                  semanticLabel: '关闭状态提示',
                  onPressed: controller.clearStatusMessage,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        SettingsGroupCard(
          icon: Icons.badge_outlined,
          title: '个人资料与身份',
          subtitle: '昵称、头像与学习目标保存在本机并随备份保留',
          children: [
            SettingsItemRow(
              title: '显示昵称与头像',
              subtitle: controller.displayName,
              trailing: AppButton(
                label: '编辑资料',
                size: AppButtonSize.compact,
                onPressed: () => _openEditProfile(controller),
              ),
            ),
            SettingsItemRow(
              title: '学习目标',
              subtitle: controller.profile.effectiveBio,
              trailing: AppButton(
                label: '修改目标',
                size: AppButtonSize.compact,
                variant: AppButtonVariant.ghost,
                onPressed: () => _openEditProfile(controller),
              ),
            ),
            SettingsItemRow(
              title: '云端账号',
              subtitle: controller.isLoggedIn
                  ? '${cloud.displayName ?? cloud.username}（@${cloud.username}）'
                  : '未登录，当前使用本机离线账号',
              trailing: controller.isLoggedIn
                  ? AppButton(
                      key: const ValueKey('profile-logout-button'),
                      icon: Icons.logout_outlined,
                      label: '退出登录',
                      size: AppButtonSize.compact,
                      variant: AppButtonVariant.danger,
                      onPressed: controller.busy
                          ? null
                          : () => _confirmLogout(controller),
                    )
                  : Wrap(
                      spacing: 8,
                      children: [
                        AppButton(
                          label: '注册账号',
                          size: AppButtonSize.compact,
                          variant: AppButtonVariant.secondary,
                          onPressed: () => _openCloudAuth(
                            controller,
                            registerMode: true,
                          ),
                        ),
                        AppButton(
                          label: '登录',
                          size: AppButtonSize.compact,
                          variant: AppButtonVariant.primary,
                          onPressed: () => _openCloudAuth(controller),
                        ),
                      ],
                    ),
            ),
            SettingsItemRow(
              title: '当前设备',
              subtitle: joinLabel.isEmpty
                  ? controller.deviceName
                  : '${controller.deviceName} · 创建于 $joinLabel',
              trailing: const StatusPill('桌面端', active: true),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (controller.isLoggedIn)
          SettingsGroupCard(
            icon: Icons.cloud_sync_outlined,
            title: '多端云同步',
            subtitle: '在电脑端与安卓 App 之间自动双向合并阅读文章、积累本生词与精听进度',
            trailing: StatusPill(
              controller.autoSyncEnabled ? '自动同步中' : '手动模式',
              active: controller.autoSyncEnabled,
            ),
            children: [
              SettingsItemRow(
                title: '自动后台同步',
                subtitle: '开启后将在启动软件、切回窗口以及生词/阅读/精听进度变更后自动静默同步，不打断当前阅读。',
                trailing: AppToggleSwitch(
                  key: const ValueKey('profile-auto-sync-toggle'),
                  value: controller.autoSyncEnabled,
                  semanticLabel: '自动后台同步开关',
                  onChanged: (next) => controller.setAutoSyncEnabled(next),
                ),
              ),
              SettingsItemRow(
                title: '最近双向同步',
                subtitle: controller.syncing
                    ? '正在与云端合并阅读与精听进度…'
                    : _formatSyncTime(controller.lastSyncedAt),
                trailing: AppButton(
                  icon: Icons.sync,
                  label: controller.syncing ? '正在同步…' : '立即同步',
                  size: AppButtonSize.compact,
                  loading: controller.syncing,
                  onPressed: controller.busy
                      ? null
                      : () => _triggerSyncNow(controller),
                ),
              ),
              SettingsItemRow(
                title: '云端空间与内容',
                subtitle: status == null
                    ? '点击右侧刷新可查看云端容量与多端数据概览'
                    : '文章 ${status.articleCount} 篇 · 生词 ${status.savedWordCount} 词 · 云端精听 ${status.episodeCount} 集',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (status != null) ...[
                      _StorageUsageBadge(
                        usedBytes: status.storageUsageBytes,
                        quotaBytes: status.storageQuotaBytes,
                      ),
                      const SizedBox(width: 8),
                    ],
                    AppIconButton(
                      icon: Icons.refresh,
                      tooltip: '刷新云端状态',
                      semanticLabel: '刷新云端状态',
                      loading: controller.refreshingStatus,
                      onPressed: controller.refreshingStatus
                          ? null
                          : () => controller.refreshCloudStatus(),
                    ),
                  ],
                ),
              ),
              SettingsItemRow(
                title: '云端全量快照',
                subtitle: lastBackupAt == null
                    ? '尚未上传过全量备份（含考研练习、错题本、打卡记录与偏好）'
                    : '最近备份：${_formatSyncTime(lastBackupAt)}'
                          '${lastBackupSize == null ? '' : '（${AccountSyncController.formatByteSize(lastBackupSize)}）'}',
                trailing: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    AppButton(
                      key: const ValueKey('profile-cloud-upload'),
                      icon: Icons.cloud_upload_outlined,
                      label: controller.uploadingBackup ? '上传中…' : '上传备份',
                      size: AppButtonSize.compact,
                      loading: controller.uploadingBackup,
                      onPressed: controller.busy
                          ? null
                          : () => _uploadCloudBackup(controller),
                    ),
                    AppButton(
                      key: const ValueKey('profile-cloud-restore'),
                      icon: Icons.cloud_download_outlined,
                      label: controller.restoringBackup ? '恢复中…' : '云端恢复',
                      size: AppButtonSize.compact,
                      loading: controller.restoringBackup,
                      onPressed: controller.busy
                          ? null
                          : () => _restoreCloudBackup(controller),
                    ),
                  ],
                ),
              ),
              SettingsItemRow(
                title: '同步服务器',
                subtitle: cloud.serverUrl,
                trailing: AppButton(
                  key: const ValueKey('profile-copy-server-url'),
                  icon: Icons.smartphone_outlined,
                  label: '复制给手机端',
                  size: AppButtonSize.compact,
                  onPressed: () => _copyServerUrl(cloud.serverUrl),
                ),
              ),
            ],
          )
        else
          SettingsGroupCard(
            icon: Icons.cloud_outlined,
            title: '多端云同步',
            subtitle: '登录云端账号后，无需反复手动点击即可在电脑端与安卓 App 间自动同步',
            trailing: const StatusPill('未登录', active: false),
            children: [
              const _CloudBenefitRow(
                icon: Icons.sync_rounded,
                title: '无感自动双向同步',
                description: '电脑端与安卓 App 自动合并阅读文章、积累本生词、标注与精听进度。',
              ),
              const _CloudBenefitRow(
                icon: Icons.cloud_done_outlined,
                title: '云端全量快照保护',
                description: '支持一键上传或恢复考研练习、错题本、打卡记录与个人资料。',
              ),
              const _CloudBenefitRow(
                icon: Icons.lock_outline,
                title: '离线优先，隐私自主',
                description: '不登录也能完整使用全部本地功能，登录凭据仅加密存放在 Windows 安全存储中。',
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    AppButton(
                      key: const ValueKey('profile-cloud-cta-button'),
                      icon: Icons.login_outlined,
                      label: '登录云端账号',
                      variant: AppButtonVariant.primary,
                      onPressed: () => _openCloudAuth(controller),
                    ),
                    AppButton(
                      icon: Icons.person_add_outlined,
                      label: '注册新账号',
                      variant: AppButtonVariant.secondary,
                      onPressed: () =>
                          _openCloudAuth(controller, registerMode: true),
                    ),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildStatsTab({
    required AppState app,
    required List<dynamic> episodes,
    required dynamic listening,
    required int checkedDaysCount,
    required int streakDays,
    required bool todayChecked,
    required ReadingController? reading,
    required PracticeController? practice,
  }) {
    final totalMinutes = (listening.totalListenedSeconds as int) ~/ 60;
    final todayMinutes = (listening.todayListenedSeconds() as int) ~/ 60;
    final seriesCount = app.episodes.map((e) => e.series).toSet().length;
    DateTime? latest;
    for (final episode in app.episodes) {
      if (latest == null || episode.updatedAt.isAfter(latest)) {
        latest = episode.updatedAt;
      }
    }

    final readingArticleCount = reading?.articles.length ?? 0;
    final readingCompletedCount =
        reading?.articles
            .where((item) => item.progress?.completedAt != null)
            .length ??
        0;
    final reading30Minutes =
        (reading?.readingTrend.fold<int>(
              0,
              (sum, day) => sum + day.activeSeconds,
            ) ??
            0) ~/
        60;
    final reading30Words =
        reading?.readingTrend.fold<int>(0, (sum, day) => sum + day.wordsRead) ??
        0;
    final savedWordCount = reading?.savedWords.length ?? 0;
    final annotationCount = reading?.savedAnnotations.length ?? 0;

    final submittedAttempts =
        practice?.attemptHistory
            .where((a) => a.status == AttemptStatus.submitted)
            .length ??
        0;
    final activeWrongCount =
        practice?.wrongEntries
            .where((e) => e.status == WrongEntryStatus.active)
            .length ??
        0;
    final totalObj =
        practice?.sectionStats.fold<int>(
          0,
          (sum, s) => sum + s.totalAnswered,
        ) ??
        0;
    final correctObj =
        practice?.sectionStats.fold<int>(0, (sum, s) => sum + s.correctCount) ??
        0;
    final accuracyLabel = totalObj == 0
        ? '—'
        : '${(correctObj * 100 / totalObj).round()}%';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StatGrid(
          maxColumns: 4,
          tiles: [
            _StatTile(
              icon: Icons.local_fire_department_outlined,
              label: '累计打卡',
              value: '$checkedDaysCount',
              unit: '天',
              subtitle: todayChecked
                  ? '今日已打卡 · 连续 $streakDays 天'
                  : (streakDays > 0 ? '连续 $streakDays 天' : '今日待打卡'),
              accent: true,
            ),
            _StatTile(
              icon: Icons.timer_outlined,
              label: '累计精听',
              value: '$totalMinutes',
              unit: '分钟',
              subtitle: '今日 $todayMinutes 分钟',
            ),
            _StatTile(
              icon: Icons.auto_stories_outlined,
              label: '近 30 天阅读',
              value: '$reading30Minutes',
              unit: '分钟',
              subtitle: '累计 $reading30Words 词',
            ),
            _StatTile(
              icon: Icons.bookmark_border_rounded,
              label: '积累本生词',
              value: '$savedWordCount',
              unit: '词',
              subtitle: '短语与笔记 $annotationCount 条',
              onTap: reading == null
                  ? null
                  : () {
                      reading.closeArticle();
                      reading.requestTab(3);
                      app.openReading();
                    },
            ),
          ],
        ),
        const SizedBox(height: 18),
        _SectionHeading(
          icon: Icons.headphones_outlined,
          title: '听力精听',
          actionLabel: '前往精听',
          onAction: app.openHome,
        ),
        const SizedBox(height: 8),
        _StatGrid(
          tiles: [
            _StatTile(
              icon: Icons.headphones_outlined,
              label: '精听材料',
              value: '${app.episodes.length}',
              unit: '篇',
            ),
            _StatTile(
              icon: Icons.folder_outlined,
              label: '覆盖系列',
              value: '$seriesCount',
              unit: '个',
            ),
            _StatTile(
              icon: Icons.schedule,
              label: '最近更新',
              value: latest == null ? '—' : formatDateLabel(latest),
            ),
            _StatTile(
              icon: Icons.task_alt_outlined,
              label: '已听完',
              value: '${listening.completedEpisodeCount}',
              unit: '篇',
            ),
            _StatTile(
              icon: Icons.star_border_rounded,
              label: '难句收藏',
              value: '${listening.totalStarredCount}',
              unit: '句',
            ),
            _StatTile(
              icon: Icons.today_outlined,
              label: '今日精听',
              value: '$todayMinutes',
              unit: '分钟',
              subtitle: '累计 $totalMinutes 分钟',
            ),
          ],
        ),
        if (reading != null) ...[
          const SizedBox(height: 18),
          _SectionHeading(
            icon: Icons.menu_book_outlined,
            title: '文本阅读',
            actionKey: const ValueKey('profile-open-notebook'),
            actionLabel: '查看积累本',
            onAction: () {
              reading.closeArticle();
              reading.requestTab(3);
              app.openReading();
            },
          ),
          const SizedBox(height: 8),
          _StatGrid(
            tiles: [
              _StatTile(
                icon: Icons.menu_book_outlined,
                label: '阅读文章',
                value: '$readingArticleCount',
                unit: '篇',
                subtitle: '已读完 $readingCompletedCount 篇',
              ),
              _StatTile(
                icon: Icons.auto_stories_outlined,
                label: '近 30 天阅读',
                value: '$reading30Minutes',
                unit: '分钟',
                subtitle: '累计 $reading30Words 词',
              ),
              _StatTile(
                icon: Icons.bookmark_border_rounded,
                label: '积累本生词',
                value: '$savedWordCount',
                unit: '词',
                subtitle: '短语与笔记 $annotationCount 条',
              ),
            ],
          ),
        ],
        if (practice != null) ...[
          const SizedBox(height: 18),
          _SectionHeading(
            icon: Icons.quiz_outlined,
            title: '题目练习',
            actionLabel: '前往练习',
            onAction: app.openPractice,
          ),
          const SizedBox(height: 8),
          _StatGrid(
            tiles: [
              _StatTile(
                icon: Icons.assignment_turned_in_outlined,
                label: '考研练习',
                value: '$submittedAttempts',
                unit: '次',
                subtitle: '已完成提交',
              ),
              _StatTile(
                icon: Icons.error_outline,
                label: '待复习错题',
                value: '$activeWrongCount',
                unit: '题',
              ),
              _StatTile(
                icon: Icons.insights_outlined,
                label: '客观题正确率',
                value: accuracyLabel,
                subtitle: totalObj == 0
                    ? '尚未提交客观题'
                    : '$correctObj / $totalObj 题',
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildDataTab({
    required AppState app,
    required AccountSyncController controller,
    required bool libraryLoading,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsGroupCard(
          icon: Icons.archive_outlined,
          title: '本地全量备份',
          subtitle: '打包阅读与积累本、考研练习与错题本、精听进度、打卡记录、个人资料和播客订阅',
          children: [
            SettingsItemRow(
              title: '导出备份文件 (.zip)',
              subtitle: '将全部学习记录导出为本地压缩包，方便换机或长期归档；大体积音视频素材可直接复制输出目录。',
              trailing: AppButton(
                key: const ValueKey('profile-backup-export'),
                icon: Icons.archive_outlined,
                label: _backingUp ? '正在备份…' : '一键备份 (.zip)',
                variant: AppButtonVariant.primary,
                size: AppButtonSize.compact,
                loading: _backingUp,
                onPressed: _backingUp || _restoring
                    ? null
                    : () => _exportLocalBackup(controller),
              ),
            ),
            SettingsItemRow(
              title: '从本地备份恢复',
              subtitle: '导入先前导出的 .zip 备份包并覆盖当前本机学习数据。',
              trailing: AppButton(
                key: const ValueKey('profile-backup-restore'),
                icon: Icons.unarchive_outlined,
                label: _restoring ? '正在恢复…' : '恢复备份 (.zip)',
                size: AppButtonSize.compact,
                loading: _restoring,
                onPressed: _backingUp || _restoring
                    ? null
                    : () => _restoreLocalBackup(controller),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SettingsGroupCard(
          icon: Icons.folder_open_outlined,
          title: '数据与存储',
          subtitle: '精听素材保存在输出目录，其余学习数据库与配置存放在用户数据目录',
          children: [
            SettingsItemRow(
              title: '输出目录',
              subtitle: app.config.outputDir,
              trailing: AppButton(
                icon: Icons.folder_open,
                label: '打开目录',
                size: AppButtonSize.compact,
                onPressed: () => openInExplorer(app.config.outputDir),
              ),
            ),
            SettingsItemRow(
              title: '用户数据目录',
              subtitle: controller.dataDirectory,
              trailing: AppButton(
                icon: Icons.folder_special_outlined,
                label: '打开目录',
                size: AppButtonSize.compact,
                onPressed: () => openInExplorer(controller.dataDirectory),
              ),
            ),
            SettingsItemRow(
              title: 'Python 环境',
              subtitle: app.config.hasPython
                  ? '已检测到可用的本地 Python 转写环境'
                  : '未找到本地 Python 环境，请前往「设置中心 → 生成环境」检查',
              titleTrailing: StatusPill(
                app.config.hasPython ? '已就绪' : '未找到',
                active: app.config.hasPython,
                danger: !app.config.hasPython,
              ),
              trailing: AppButton(
                icon: Icons.refresh,
                label: '刷新档案',
                size: AppButtonSize.compact,
                loading: libraryLoading,
                onPressed: libraryLoading ? null : app.refreshLibrary,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _HeroDot extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 3,
      height: 3,
      decoration: BoxDecoration(
        color: AppColors.muted.withValues(alpha: 0.65),
        shape: BoxShape.circle,
      ),
    );
  }
}

class _StorageUsageBadge extends StatelessWidget {
  const _StorageUsageBadge({
    required this.usedBytes,
    required this.quotaBytes,
  });

  final int usedBytes;
  final int quotaBytes;

  @override
  Widget build(BuildContext context) {
    final usedLabel = AccountSyncController.formatByteSize(usedBytes);
    final hasQuota = quotaBytes > 0;
    final ratio = hasQuota
        ? (usedBytes / quotaBytes).clamp(0.0, 1.0).toDouble()
        : 0.0;
    final label = hasQuota
        ? '$usedLabel / ${AccountSyncController.formatByteSize(quotaBytes)}'
        : '已用 $usedLabel';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.inkSoft,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        if (hasQuota) ...[
          const SizedBox(height: 5),
          SizedBox(
            width: 112,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 5,
                backgroundColor: AppColors.sliderInactive,
                valueColor: AlwaysStoppedAnimation<Color>(
                  ratio > 0.85 ? AppColors.danger : AppColors.green,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _CloudBenefitRow extends StatelessWidget {
  const _CloudBenefitRow({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              color: AppColors.panelTint,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.cardBorder),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 15, color: AppColors.greenDeep),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  description,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.5,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({
    required this.icon,
    required this.title,
    this.actionLabel,
    this.actionKey,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String? actionLabel;
  final Key? actionKey;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Row(
        children: [
          Icon(icon, size: 15, color: AppColors.greenDeep),
          const SizedBox(width: 6),
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.inkSoft,
            ),
          ),
          const Spacer(),
          if (actionLabel != null && onAction != null)
            AppButton(
              key: actionKey,
              label: actionLabel!,
              trailingIcon: Icons.arrow_forward_rounded,
              variant: AppButtonVariant.ghost,
              size: AppButtonSize.compact,
              onPressed: onAction,
            ),
        ],
      ),
    );
  }
}

class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.tiles, this.maxColumns = 3});

  final List<Widget> tiles;
  final int maxColumns;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = maxColumns >= 4 && constraints.maxWidth >= 720
            ? 4
            : (constraints.maxWidth >= 560
                  ? (maxColumns < 3 ? maxColumns : 3)
                  : (constraints.maxWidth >= 340 ? 2 : 1));
        final rows = <Widget>[];
        for (var start = 0; start < tiles.length; start += columns) {
          final end = (start + columns).clamp(0, tiles.length);
          final rowChildren = <Widget>[];
          for (var col = 0; col < columns; col++) {
            if (col > 0) {
              rowChildren.add(const SizedBox(width: 10));
            }
            if (start + col < end) {
              rowChildren.add(Expanded(child: tiles[start + col]));
            } else {
              rowChildren.add(const Expanded(child: SizedBox.shrink()));
            }
          }
          if (rows.isNotEmpty) {
            rows.add(const SizedBox(height: 10));
          }
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: rowChildren,
              ),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        );
      },
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
    this.unit = '',
    this.subtitle,
    this.accent = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final String unit;
  final String? subtitle;
  final bool accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 15),
      decoration: BoxDecoration(
        color: accent ? AppColors.greenSoft : AppColors.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: accent ? AppColors.greenBorder : AppColors.cardBorder,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                icon,
                size: 15,
                color: accent ? AppColors.greenDeep : AppColors.muted,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: accent ? AppColors.greenDeep : AppColors.muted,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(
                  unit,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              maxLines: 1,
              style: TextStyle(fontSize: 12, color: AppColors.muted),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );

    if (onTap == null) {
      return MergeSemantics(child: content);
    }

    return MergeSemantics(
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          splashFactory: NoSplash.splashFactory,
          hoverColor: AppColors.hover.withValues(alpha: 0.45),
          onTap: onTap,
          child: content,
        ),
      ),
    );
  }
}
