import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import '../widgets/settings_card.dart';
import '../widgets/top_strip.dart';

class ProfileView extends StatelessWidget {
  const ProfileView({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final episodes = app.episodes;
    final listening = app.listeningProgress;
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
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _StatTile(
                            icon: Icons.headphones_outlined,
                            label: '精听材料',
                            value: '${episodes.length}',
                            unit: '篇',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _StatTile(
                            icon: Icons.folder_outlined,
                            label: '覆盖系列',
                            value: '$seriesCount',
                            unit: '个',
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _StatTile(
                            icon: Icons.schedule,
                            label: '最近更新',
                            value: latest == null
                                ? '—'
                                : formatDateLabel(latest),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _StatTile(
                              icon: Icons.timer_outlined,
                              label: '累计精听',
                              value: '$totalMinutes',
                              unit: '分钟',
                              subtitle: '今日 $todayMinutes 分钟',
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _StatTile(
                              icon: Icons.task_alt_outlined,
                              label: '已听完',
                              value: '${listening.completedEpisodeCount}',
                              unit: '篇',
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _StatTile(
                              icon: Icons.star_border_rounded,
                              label: '难句收藏',
                              value: '${listening.totalStarredCount}',
                              unit: '句',
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SettingsCard(
                      icon: Icons.folder_open,
                      title: '数据与存储',
                      description: '精听材料保存在输出目录；词库与练习数据存放在系统用户目录。',
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SettingsInfoRow('输出目录', app.config.outputDir),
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
                                icon: Icons.refresh,
                                label: '刷新档案',
                                onTap: app.refreshLibrary,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            '备份：精听材料直接复制输出目录；阅读文章与笔记保存在系统用户目录的阅读数据库中。',
                            style: TextStyle(
                              fontSize: 11,
                              height: 1.6,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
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
                            child: const Row(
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
                                      fontSize: 11.5,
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
        color: Colors.white,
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
            child: const Text(
              'E',
              style: TextStyle(
                color: Colors.white,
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
                Row(
                  children: [
                    const Text(
                      '本地学习档案',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const StatusPill('本机'),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'English-learn · 不需要登录',
                  style: TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
                ),
                const SizedBox(height: 8),
                const Text(
                  '精听记录、生词和练习都会归档在这台电脑上。',
                  style: TextStyle(
                    fontSize: 12,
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
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: AppColors.muted),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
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
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: AppColors.ink,
                  ),
                ),
              ),
              if (unit.isNotEmpty) ...[
                const SizedBox(width: 4),
                Text(
                  unit,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5, color: AppColors.muted),
            ),
          ],
        ],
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
          style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
        ),
        const Spacer(),
        Flexible(
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.right,
            style: const TextStyle(fontSize: 11.5, color: AppColors.inkSoft),
          ),
        ),
      ],
    );
  }
}
