// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';
import '../widgets/sync_error_banner.dart';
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

enum _ListeningSort {
  newest('默认排序'),
  recentStudied('最近学习'),
  duration('音频时长'),
  uncompleted('未完成优先');

  const _ListeningSort(this.label);
  final String label;
}

class ListeningTab extends StatefulWidget {
  const ListeningTab({super.key});

  @override
  State<ListeningTab> createState() => _ListeningTabState();
}

class _ListeningTabState extends State<ListeningTab> {
  String _query = '';
  String _seriesFilter = 'all';
  _ListeningSort _sort = _ListeningSort.newest;
  final Map<String, double> _cachingProgress = {};

  Future<void> _preCacheEpisode(MobileListeningEpisode ep) async {
    if (_cachingProgress.containsKey(ep.id)) return;
    setState(() => _cachingProgress[ep.id] = 0.0);
    try {
      await context.read<MobileAppState>().preCacheEpisode(
        ep,
        onDownloadProgress: (received, total) {
          if (!mounted) return;
          setState(() {
            _cachingProgress[ep.id] =
                total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
          });
        },
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已缓存「${ep.title}」到本地')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('缓存失败：$e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _cachingProgress.remove(ep.id));
      }
    }
  }

  Future<void> _deleteEpisodeCache(MobileListeningEpisode ep) async {
    await context.read<MobileAppState>().deleteEpisodeCache(ep);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('已清理「${ep.title}」本地缓存')),
      );
    }
  }

  Future<void> _confirmDeleteEpisode(MobileListeningEpisode ep) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('删除云端剧集'),
        content: Text('确定从云端与本地缓存删除「${ep.title}」吗？（不影响电脑端本地素材）'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<MobileAppState>().deleteUserEpisode(ep);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('已删除该云端剧集')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MobileAppState>();
    final episodes = state.episodes;
    final palette = MobileAppPalette.of(context);
    final q = _query.trim().toLowerCase();

    final seriesSet = <String>{
      for (final ep in episodes)
        if (ep.series.trim().isNotEmpty) ep.series.trim(),
    };
    final seriesList = seriesSet.toList()..sort();
    final activeSeries =
        seriesSet.contains(_seriesFilter) ? _seriesFilter : 'all';

    final filtered = episodes.where((ep) {
      if (activeSeries != 'all' && ep.series.trim() != activeSeries) {
        return false;
      }
      if (q.isEmpty) return true;
      return ep.title.toLowerCase().contains(q) ||
          ep.series.toLowerCase().contains(q);
    }).toList();

    filtered.sort((a, b) {
      final pa = state.episodeProgress[a.id];
      final pb = state.episodeProgress[b.id];
      return switch (_sort) {
        _ListeningSort.newest => 0,
        _ListeningSort.recentStudied => (pb?.lastStudiedAt ?? pb?.updatedAt ?? '')
            .compareTo(pa?.lastStudiedAt ?? pa?.updatedAt ?? ''),
        _ListeningSort.duration => b.duration.compareTo(a.duration),
        _ListeningSort.uncompleted => () {
            final aDone = pa?.completed == true ? 1 : 0;
            final bDone = pb?.completed == true ? 1 : 0;
            if (aDone != bDone) return aDone.compareTo(bDone);
            return (pb?.percent ?? 0.0).compareTo(pa?.percent ?? 0.0);
          }(),
      };
    });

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
          PopupMenuButton<_ListeningSort>(
            tooltip: '排序方式',
            initialValue: _sort,
            onSelected: (v) => setState(() => _sort = v),
            itemBuilder: (_) => [
              for (final s in _ListeningSort.values)
                PopupMenuItem(
                  value: s,
                  child: Row(
                    children: [
                      if (_sort == s)
                        Icon(Icons.check, size: 16, color: palette.greenDeep)
                      else
                        const SizedBox(width: 16),
                      const SizedBox(width: 8),
                      Text(s.label),
                    ],
                  ),
                ),
            ],
            icon: Icon(Icons.sort, color: palette.inkSoft),
          ),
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
      body: Column(
        children: [
          const SyncErrorBanner(),
          if (episodes.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: TextField(
                key: const ValueKey('listening_search_field'),
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  hintText: '搜索精听标题或系列…',
                  prefixIcon: Icon(Icons.search, size: 20),
                ),
              ),
            ),
            if (seriesList.length > 1)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        selected: activeSeries == 'all',
                        label: const Text('全部系列'),
                        onSelected: (_) =>
                            setState(() => _seriesFilter = 'all'),
                      ),
                    ),
                    for (final s in seriesList)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          selected: activeSeries == s,
                          label: Text(s),
                          onSelected: (_) =>
                              setState(() => _seriesFilter = s),
                        ),
                      ),
                  ],
                ),
              ),
          ],
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                try {
                  await state.syncNow();
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('$e')),
                    );
                  }
                }
              },
              child: filtered.isEmpty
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
                          episodes.isEmpty ? '暂无精听剧集' : '没有匹配的精听剧集',
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          episodes.isEmpty
                              ? '下拉刷新获取云端公共示例音频，或在 Windows 电脑端精听页点击「推送手机」。'
                              : '可尝试清空搜索词或切换系列筛选。',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: palette.muted, height: 1.45),
                        ),
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final ep = filtered[index];
                        final prog = state.episodeProgress[ep.id];
                        final cached = state.isEpisodeCached(ep);
                        final isCurrent =
                            state.playback.currentEpisode?.id == ep.id;
                        final dlProgress = _cachingProgress[ep.id];
                        return _EpisodeCard(
                          episode: ep,
                          progress: prog,
                          cached: cached,
                          isCurrent: isCurrent,
                          downloadProgress: dlProgress,
                          onPreCache: () => _preCacheEpisode(ep),
                          onDeleteCache: () => _deleteEpisodeCache(ep),
                          onDeleteCloud: ep.isDemo
                              ? null
                              : () => _confirmDeleteEpisode(ep),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    ListeningPlayerScreen(episode: ep),
                              ),
                            );
                          },
                        );
                      },
                    ),
            ),
          ),
        ],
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
    required this.onPreCache,
    required this.onDeleteCache,
    this.downloadProgress,
    this.onDeleteCloud,
  });

  final MobileListeningEpisode episode;
  final MobileEpisodeProgress? progress;
  final bool cached;
  final bool isCurrent;
  final double? downloadProgress;
  final VoidCallback onTap;
  final VoidCallback onPreCache;
  final VoidCallback onDeleteCache;
  final VoidCallback? onDeleteCloud;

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
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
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
                  if (downloadProgress != null) ...[
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        value: downloadProgress! > 0 ? downloadProgress : null,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${(downloadProgress! * 100).round()}%',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: palette.greenDeep,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ] else ...[
                    Icon(
                      cached
                          ? Icons.offline_pin
                          : Icons.cloud_download_outlined,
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
                  PopupMenuButton<String>(
                    tooltip: '更多操作',
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.more_vert,
                      size: 18,
                      color: palette.muted,
                    ),
                    onSelected: (action) {
                      if (action == 'cache') onPreCache();
                      if (action == 'clear_cache') onDeleteCache();
                      if (action == 'delete_cloud') onDeleteCloud?.call();
                    },
                    itemBuilder: (_) => [
                      if (!cached)
                        const PopupMenuItem(
                          value: 'cache',
                          child: Row(
                            children: [
                              Icon(Icons.download_for_offline_outlined,
                                  size: 18),
                              SizedBox(width: 8),
                              Text('预先缓存音频'),
                            ],
                          ),
                        )
                      else
                        const PopupMenuItem(
                          value: 'clear_cache',
                          child: Row(
                            children: [
                              Icon(Icons.cleaning_services_outlined, size: 18),
                              SizedBox(width: 8),
                              Text('清理本集缓存'),
                            ],
                          ),
                        ),
                      if (onDeleteCloud != null)
                        PopupMenuItem(
                          value: 'delete_cloud',
                          child: Row(
                            children: [
                              Icon(Icons.delete_outline,
                                  size: 18, color: palette.danger),
                              const SizedBox(width: 8),
                              Text(
                                '删除云端剧集',
                                style: TextStyle(color: palette.danger),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  episode.title,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: palette.ink,
                    height: 1.35,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Row(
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
              ),
              if (pct > 0) ...[
                const SizedBox(height: 9),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: pct,
                      minHeight: 3.5,
                    ),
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
