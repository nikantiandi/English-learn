import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../podcast/podcast_controller.dart';
import '../practice/application/practice_controller.dart';
import '../practice/domain/models.dart';
import '../reading/application/reading_controller.dart';
import '../services/app_backup_service.dart';
import '../services/cloud_sync_service.dart';
import '../services/cloud_sync_store.dart';
import '../services/desktop_sync_coordinator.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/cloud_sync_card.dart';
import '../widgets/settings_card.dart';
import '../widgets/top_strip.dart';
import '../widgets/ui_primitives.dart';

class ProfileView extends StatefulWidget {
  const ProfileView({super.key, this.backupService});

  final AppBackupService? backupService;

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  late final AppBackupService _backupService =
      widget.backupService ?? AppBackupService();
  late final CloudSyncStore _cloudSyncStore = CloudSyncStore();
  late final CloudSyncService _cloudSyncService = CloudSyncService();
  late final DesktopSyncCoordinator _syncCoordinator = DesktopSyncCoordinator(
    store: _cloudSyncStore,
    service: _cloudSyncService,
  );
  bool _backingUp = false;
  bool _restoring = false;

  Future<void> _exportBackup() async {
    if (_backingUp || _restoring) return;
    final app = context.read<AppState>();
    final reading = context.read<ReadingController?>();
    final practice = context.read<PracticeController?>();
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
      await app.flushPendingUserDataSaves();
      final bytes = await _backupService.createBackupBytes(
        exportReading: reading?.exportAllData,
        exportPractice: practice?.exportAllData,
      );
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

  Future<void> _restoreBackup() async {
    if (_backingUp || _restoring) return;
    final app = context.read<AppState>();
    final reading = context.read<ReadingController?>();
    final practice = context.read<PracticeController?>();
    final podcast = context.read<PodcastController?>();

    final picked = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'ZIP 备份文件', extensions: ['zip']),
      ],
    );
    if (picked == null || !mounted) return;

    final confirmed = await showAppConfirmDialog(
      context,
      title: '恢复全量学习数据',
      message: '恢复会覆盖当前的阅读文章与积累本、考研练习记录与错题本、精听进度、打卡记录及偏好设置。确认继续？',
      confirmLabel: '确认恢复',
      cancelLabel: '取消',
      danger: true,
      icon: Icons.restore_outlined,
    );
    if (confirmed != true || !mounted) return;

    setState(() => _restoring = true);
    try {
      await app.flushPendingUserDataSaves();
      final bytes = await File(picked.path).readAsBytes();
      await _backupService.restoreBackupBytes(
        bytes,
        importReading: reading?.importAllData,
        importPractice: practice?.importAllData,
      );
      await app.reloadUserData();
      if (podcast != null) {
        await podcast.reloadUserData();
      }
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

  Future<Uint8List> _createBackupSnapshotBytes() async {
    final app = context.read<AppState>();
    final reading = context.read<ReadingController?>();
    final practice = context.read<PracticeController?>();
    await app.flushPendingUserDataSaves();
    return _backupService.createBackupBytes(
      exportReading: reading?.exportAllData,
      exportPractice: practice?.exportAllData,
    );
  }

  Future<DesktopSyncResult> _runBidirectionalSync({
    bool allowAccountRebind = false,
  }) async {
    final app = context.read<AppState>();
    final reading = context.read<ReadingController?>();
    await app.flushPendingUserDataSaves();
    final result = await _syncCoordinator.syncNow(
      allowAccountRebind: allowAccountRebind,
      exportReading: reading?.exportAllData,
      importReading: reading?.importAllData,
      localEpisodes: app.episodes,
      localListening: app.listeningProgress,
      onUpdateListeningProgress: (dirPath, progress) =>
          app.saveEpisodeProgress(dirPath, progress),
    );
    await app.reloadUserData();
    return result;
  }

  Future<void> _restoreBackupSnapshotBytes(Uint8List bytes) async {
    final app = context.read<AppState>();
    final reading = context.read<ReadingController?>();
    final practice = context.read<PracticeController?>();
    final podcast = context.read<PodcastController?>();
    await app.flushPendingUserDataSaves();
    await _backupService.restoreBackupBytes(
      bytes,
      importReading: reading?.importAllData,
      importPractice: practice?.importAllData,
    );
    await app.reloadUserData();
    if (podcast != null) {
      await podcast.reloadUserData();
    }
    // Pull-merge latest cloud SQLite reading/listening state with cleared tombstones
    // so newer mobile additions are preserved after restoring an older desktop ZIP.
    try {
      await _syncCoordinator.reconcileAfterBackupRestore(
        allowAccountRebind: true,
        exportReading: reading?.exportAllData,
        importReading: reading?.importAllData,
        localEpisodes: app.episodes,
        localListening: app.listeningProgress,
        onUpdateListeningProgress: (dirPath, progress) =>
            app.saveEpisodeProgress(dirPath, progress),
      );
      await app.reloadUserData();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('全量备份已恢复，但云端增量合并失败（$error），请稍后点击「双向同步」。'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.read<AppState>();
    final episodes = context.select((AppState state) => state.episodes);
    final libraryLoading = context.select(
      (AppState state) => state.libraryLoading,
    );
    final listening = context.select(
      (AppState state) => state.listeningProgress,
    );
    final reading = context.watch<ReadingController?>();
    final practice = context.watch<PracticeController?>();
    final totalMinutes = listening.totalListenedSeconds ~/ 60;
    final todayMinutes = listening.todayListenedSeconds() ~/ 60;
    final seriesCount = episodes
        .map((episode) => episode.series)
        .toSet()
        .length;
    DateTime? latest;
    for (final episode in episodes) {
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
      children: [
        const TopStrip(
          icon: Icons.badge_outlined,
          label: '学习档案 · 本机',
          showActions: false,
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(32, 10, 32, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _profileHeader(),
                    const SizedBox(height: 18),
                    const _SectionHeading(
                      icon: Icons.headphones_outlined,
                      title: '听力精听',
                    ),
                    const SizedBox(height: 8),
                    _StatGrid(
                      tiles: [
                        _StatTile(
                          icon: Icons.headphones_outlined,
                          label: '精听材料',
                          value: '${episodes.length}',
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
                          icon: Icons.timer_outlined,
                          label: '累计精听',
                          value: '$totalMinutes',
                          unit: '分钟',
                          subtitle: '今日 $todayMinutes 分钟',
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
                      ],
                    ),
                    if (reading != null) ...[
                      const SizedBox(height: 18),
                      const _SectionHeading(
                        icon: Icons.menu_book_outlined,
                        title: '文本阅读',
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
                      const _SectionHeading(
                        icon: Icons.quiz_outlined,
                        title: '题目练习',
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
                    const SizedBox(height: 18),
                    SettingsCard(
                      icon: Icons.folder_open,
                      title: '数据与存储',
                      description:
                          '精听素材保存在输出目录；阅读文章、统一积累本、考研练习与打卡记录存放在用户数据目录。',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SettingsInfoRow('输出目录', app.config.outputDir),
                          SettingsInfoRow(
                            '用户数据目录',
                            _backupService.dataDirectory,
                          ),
                          SettingsInfoRow(
                            'Python 环境',
                            app.config.hasPython ? '已找到' : '未找到',
                            danger: !app.config.hasPython,
                          ),
                          const SizedBox(height: 2),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              SoftActionButton(
                                icon: Icons.folder_open,
                                label: '打开输出目录',
                                onTap: () =>
                                    openInExplorer(app.config.outputDir),
                              ),
                              SoftActionButton(
                                icon: Icons.folder_special_outlined,
                                label: '打开数据目录',
                                onTap: () => openInExplorer(
                                  _backupService.dataDirectory,
                                ),
                              ),
                              if (reading != null)
                                SoftActionButton(
                                  key: const ValueKey('profile-open-notebook'),
                                  icon: Icons.bookmark_border,
                                  label: '查看积累本',
                                  onTap: () {
                                    reading.closeArticle();
                                    reading.requestTab(3);
                                    app.openReading();
                                  },
                                ),
                              SoftActionButton(
                                key: const ValueKey('profile-backup-export'),
                                icon: Icons.archive_outlined,
                                label: _backingUp ? '正在备份…' : '一键备份 (.zip)',
                                loading: _backingUp,
                                onPressed: _backingUp || _restoring
                                    ? null
                                    : _exportBackup,
                              ),
                              SoftActionButton(
                                key: const ValueKey('profile-backup-restore'),
                                icon: Icons.unarchive_outlined,
                                label: _restoring ? '正在恢复…' : '恢复备份 (.zip)',
                                loading: _restoring,
                                onPressed: _backingUp || _restoring
                                    ? null
                                    : _restoreBackup,
                              ),
                              SoftActionButton(
                                icon: Icons.refresh,
                                label: '刷新档案',
                                loading: libraryLoading,
                                onPressed: libraryLoading
                                    ? null
                                    : app.refreshLibrary,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            '备份说明：「一键备份」会打包阅读与积累本、考研练习与错题本、精听进度、打卡和播客订阅；大体积音视频精听素材可直接复制输出目录。',
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.6,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    CloudSyncCard(
                      store: _cloudSyncStore,
                      service: _cloudSyncService,
                      onCreateBackupBytes: _createBackupSnapshotBytes,
                      onRestoreBackupBytes: _restoreBackupSnapshotBytes,
                      onBidirectionalSync: _runBidirectionalSync,
                    ),
                    const SizedBox(height: 14),
                    SettingsCard(
                      icon: Icons.shield_outlined,
                      title: '账户与同步',
                      trailing: const StatusPill('本地模式'),
                      description: 'English-learn 不设账号，也不需要登录。',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const _InfoLine(
                            icon: Icons.computer_outlined,
                            label: '当前设备',
                            value: '这台 Windows 电脑',
                          ),
                          const SizedBox(height: 10),
                          const _InfoLine(
                            icon: Icons.cloud_off_outlined,
                            label: '云同步',
                            value: '未启用 · 后续可选',
                          ),
                          const SizedBox(height: 14),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.logBg,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.cardBorder),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.lock_outline,
                                  size: 14,
                                  color: AppColors.muted,
                                ),
                                SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '所有学习记录都留在本机。以后若支持多设备，同步会作为可选功能加入。',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      height: 1.6,
                                      color: AppColors.muted,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _profileHeader() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: AppColors.accent,
              borderRadius: BorderRadius.circular(18),
            ),
            alignment: Alignment.center,
            child: Text(
              'E',
              style: TextStyle(
                color: AppColors.onAccent,
                fontSize: 30,
                fontWeight: FontWeight.w600,
                fontFamily: 'Georgia',
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '本地学习档案',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const StatusPill('本机'),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'English-learn · 不需要登录',
                  style: TextStyle(fontSize: 13, color: AppColors.inkSoft),
                ),
                const SizedBox(height: 8),
                Text(
                  '精听记录、阅读积累和考研练习都会归档在这台电脑上。',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.6,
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
  const _SectionHeading({required this.icon, required this.title});

  final IconData icon;
  final String title;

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
        ],
      ),
    );
  }
}

class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.tiles});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 600
            ? 3
            : (constraints.maxWidth >= 360 ? 2 : 1);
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
  });

  final IconData icon;
  final String label;
  final String value;
  final String unit;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 15),
        decoration: BoxDecoration(
          color: AppColors.panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 15, color: AppColors.muted),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.muted,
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
                      fontFeatures: [FontFeature.tabularFigures()],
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
                style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 15, color: AppColors.muted),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(fontSize: 12.5, color: AppColors.muted),
        ),
        const Spacer(),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            textAlign: TextAlign.right,
            style: TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
