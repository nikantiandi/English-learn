// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';
import 'listening_player_screen.dart';

String _formatDuration(double seconds) {
  final total = seconds.round().clamp(0, 999999);
  final m = total ~/ 60;
  final s = total % 60;
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class ListeningTab extends StatelessWidget {
  const ListeningTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MobileAppState>();
    final episodes = state.episodes;
    final palette = MobileAppPalette.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: Image.asset(
                'assets/brand/app_mark.png',
                width: 24,
                height: 24,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
            const SizedBox(width: 9),
            const Text('听力精听'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '同步云端',
            onPressed: state.isSyncing
                ? null
                : () async {
                    try {
                      await state.syncNow();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('已同步最新精听列表')),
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
      body: RefreshIndicator(
        onRefresh: () async {
          try {
            await state.syncNow();
          } catch (_) {}
        },
        child: episodes.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 60),
                  Icon(
                    Icons.headphones_outlined,
                    size: 52,
                    color: palette.muted,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '暂无精听剧集',
                    textAlign: TextAlign.center,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '下拉刷新获取云端公共示例音频，或在 Windows 电脑端精听页点击「推送手机」。',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: palette.muted, height: 1.45),
                  ),
                ],
              )
            : ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                itemCount: episodes.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final ep = episodes[index];
                  final prog = state.episodeProgress[ep.id];
                  final cached = state.isEpisodeCached(ep);
                  final isCurrent = state.playback.currentEpisode?.id == ep.id;
                  return _EpisodeCard(
                    episode: ep,
                    progress: prog,
                    cached: cached,
                    isCurrent: isCurrent,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ListeningPlayerScreen(episode: ep),
                        ),
                      );
                    },
                  );
                },
              ),
      ),
    );
  }
}

class _EpisodeCard extends StatelessWidget {
  const _EpisodeCard({
    required this.episode,
    required this.progress,
    required this.cached,
    required this.isCurrent,
    required this.onTap,
  });

  final MobileListeningEpisode episode;
  final MobileEpisodeProgress? progress;
  final bool cached;
  final bool isCurrent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = MobileAppPalette.of(context);
    final pct = progress?.percent ?? 0.0;

    return Card(
      color: isCurrent ? palette.greenSoft : palette.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isCurrent ? palette.greenBorder : palette.cardBorder,
          width: isCurrent ? 1.4 : 1.0,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2.5,
                    ),
                    decoration: BoxDecoration(
                      color: palette.greenSoft,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: palette.greenBorder),
                    ),
                    child: Text(
                      episode.series,
                      style: TextStyle(
                        fontSize: 11,
                        color: palette.greenDeep,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (episode.isDemo) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2.5,
                      ),
                      decoration: BoxDecoration(
                        color: palette.highlight,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: palette.highlightBorder),
                      ),
                      child: Text(
                        '公共示例',
                        style: TextStyle(
                          fontSize: 11,
                          color: palette.starActive,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const Spacer(),
                  Icon(
                    cached ? Icons.offline_pin : Icons.cloud_download_outlined,
                    size: 15,
                    color: cached ? palette.greenDeep : palette.muted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    cached ? '已缓存' : _formatBytes(episode.audioSizeBytes),
                    style: TextStyle(
                      fontSize: 11.5,
                      color: cached ? palette.greenDeep : palette.muted,
                      fontWeight: cached ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Text(
                episode.title,
                style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: palette.ink,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    '${episode.sentenceCount} 句 · ${_formatDuration(episode.duration)}',
                    style: TextStyle(fontSize: 12, color: palette.muted),
                  ),
                  if (progress != null &&
                      progress!.starredIndices.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    Icon(Icons.star, size: 14, color: palette.starActive),
                    const SizedBox(width: 2),
                    Text(
                      '${progress!.starredIndices.length} 难句',
                      style: TextStyle(fontSize: 12, color: palette.muted),
                    ),
                  ],
                  const Spacer(),
                  if (pct > 0)
                    Text(
                      progress?.completed == true
                          ? '已完成'
                          : '${(pct * 100).round()}%',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: palette.greenDeep,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
              if (pct > 0) ...[
                const SizedBox(height: 9),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: pct,
                    minHeight: 3.5,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
