import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models.dart';
import '../../services/app_http_client.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../podcast_controller.dart';
import '../podcast_filters.dart';
import '../podcast_models.dart';
import 'podcast_filter_bar.dart';

class PodcastEpisodesView extends StatefulWidget {
  const PodcastEpisodesView({super.key, required this.onGenerateEpisode});

  final ValueChanged<PodcastEpisode> onGenerateEpisode;

  @override
  State<PodcastEpisodesView> createState() => _PodcastEpisodesViewState();
}

class _PodcastEpisodesViewState extends State<PodcastEpisodesView> {
  final TextEditingController _filterController = TextEditingController();
  bool _descriptionExpanded = false;
  PodcastFilterState _filters = const PodcastFilterState();
  int _visibleEpisodeCount = 20;

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  String? _previewHttpProxy(
    PodcastController controller,
    AppState app,
    String audioUrl,
  ) {
    if (controller.hasPreviewProxyResolver) return null;
    final dl = app.downloadSettings;
    final uri = Uri.tryParse(audioUrl);
    if (uri == null) return null;
    return resolveMediaProxyUrl(
      uri,
      proxyMode: dl.proxyMode,
      rawProxyUrl: dl.hasProxyAuth ? null : dl.proxyUrl,
      bypassCnDirect: dl.bypassCnDirect,
    );
  }

  void _updateFilters(PodcastFilterState next) {
    setState(() {
      _filters = next;
      _visibleEpisodeCount = 20;
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PodcastController>();
    final app = context.read<AppState>();
    context.select((AppState state) => (state.episodes, state.downloadSettings));
    final show = controller.activeShow;
    if (show == null) return const SizedBox.shrink();

    final subscribed = controller.isSubscribed(show.feedUrl);
    final query = _filterController.text.trim().toLowerCase();
    final queryFiltered = query.isEmpty
        ? controller.activeEpisodes
        : controller.activeEpisodes
              .where(
                (ep) =>
                    ep.title.toLowerCase().contains(query) ||
                    ep.summary.toLowerCase().contains(query) ||
                    '${ep.index}'.contains(query),
              )
              .toList(growable: false);
    final allFiltered = filterAndSortEpisodes(
      queryFiltered,
      _filters,
      isGenerated: (episode) =>
          app.findGeneratedEpisode(
            sourceUrl: episode.audioUrl,
            sourceGuid: episode.guid,
          ) !=
          null,
      showText: (_) =>
          '${show.title} ${show.titleZh} ${show.author} ${show.levelTag} '
          '${show.description}',
    );
    final filtered = allFiltered
        .take(math.min(allFiltered.length, _visibleEpisodeCount))
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 8, 28, 14),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.panelTint,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.cardBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    TextButton.icon(
                      key: const ValueKey('podcast-episodes-back'),
                      onPressed: controller.closeShow,
                      icon: const Icon(Icons.arrow_back, size: 15),
                      label: const Text('返回发现'),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.inkSoft,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 30),
                        textStyle: const TextStyle(fontSize: 12),
                      ),
                    ),
                    const Spacer(),
                    if (show.feedUrl.isNotEmpty) ...[
                      OutlinedButton.icon(
                        key: const ValueKey('podcast-episodes-subscribe'),
                        onPressed: () => controller.toggleSubscription(show),
                        icon: Icon(
                          subscribed ? Icons.star_rounded : Icons.star_outline,
                          size: 15,
                          color: subscribed
                              ? AppColors.greenDeep
                              : AppColors.inkSoft,
                        ),
                        label: Text(subscribed ? '已订阅' : '订阅节目'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: subscribed
                              ? AppColors.greenDeep
                              : AppColors.inkSoft,
                          backgroundColor: subscribed
                              ? AppColors.greenSoft
                              : AppColors.panel,
                          side: BorderSide(
                            color: subscribed
                                ? AppColors.greenBorder
                                : AppColors.border,
                          ),
                          minimumSize: const Size(0, 32),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          textStyle: const TextStyle(fontSize: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: '刷新最新单集',
                        onPressed: controller.feedLoading
                            ? null
                            : () =>
                                  controller.openShow(show, forceRefresh: true),
                        icon: const Icon(Icons.refresh, size: 17),
                        color: AppColors.inkSoft,
                        constraints: const BoxConstraints.tightFor(
                          width: 32,
                          height: 32,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    PodcastArtworkTile(
                      artworkUrl: show.artworkUrl,
                      title: show.title,
                      size: 62,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            show.title,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            [
                              if (show.author.isNotEmpty) show.author,
                              if (show.levelTag.isNotEmpty) show.levelTag,
                              if (controller.feedFromCache) '离线缓存',
                              if (controller.activeEpisodes.isNotEmpty)
                                '已加载 ${controller.activeEpisodes.length} 集',
                            ].join(' · '),
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildShowIntroBlock(show, controller),
                if (controller.feedError != null &&
                    controller.activeEpisodes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.dangerSoft,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: AppColors.danger.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 14,
                          color: AppColors.danger,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '刷新失败：${controller.feedError!}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppColors.danger,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (controller.activeEpisodes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: AppColors.panel,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.search,
                          size: 15,
                          color: AppColors.muted,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TextField(
                            key: const ValueKey('podcast-episode-filter'),
                            controller: _filterController,
                            onChanged: (_) => setState(() {
                              _visibleEpisodeCount = 20;
                            }),
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppColors.ink,
                            ),
                            decoration: InputDecoration(
                              isDense: true,
                              border: InputBorder.none,
                              hintText: '在当前节目中筛选单集标题或关键词…',
                              hintStyle: TextStyle(
                                fontSize: 12,
                                color: AppColors.muted,
                              ),
                            ),
                          ),
                        ),
                        if (query.isNotEmpty)
                          InkWell(
                            onTap: () {
                              _filterController.clear();
                              setState(() {});
                            },
                            child: Icon(
                              Icons.close,
                              size: 14,
                              color: AppColors.muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  PodcastFilterBar(state: _filters, onChanged: _updateFilters),
                ],
              ],
            ),
          ),
        ),
        Expanded(
          child: controller.feedLoading && controller.activeEpisodes.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.green,
                        ),
                      ),
                      SizedBox(height: 10),
                      Text(
                        '正在整理外部音频源…',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                )
              : controller.feedError != null &&
                    controller.activeEpisodes.isEmpty
              ? _FeedErrorBox(
                  message: controller.feedError!,
                  onRetry: () => controller.openShow(show, forceRefresh: true),
                  onOpenSettings: app.openNetworkSettings,
                )
              : filtered.isEmpty
              ? Center(
                  child: Text(
                    '没有匹配的单集',
                    style: TextStyle(fontSize: 12.5, color: AppColors.muted),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(28, 0, 28, 12),
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final ep = filtered[index];
                          final generated = app.findGeneratedEpisode(
                            sourceUrl: ep.audioUrl,
                            sourceGuid: ep.guid,
                          );
                          final isCurrentPreview =
                              controller.previewEpisode?.guid == ep.guid &&
                              controller.previewEpisode?.audioUrl ==
                                  ep.audioUrl;
                          final isPlayingThis =
                              isCurrentPreview && controller.previewPlaying;

                          return _EpisodeRowCard(
                            episode: ep,
                            generatedEpisode: generated,
                            isPlayingPreview: isPlayingThis,
                            onPreview: () => controller.togglePreview(
                              ep,
                              httpProxy: _previewHttpProxy(
                                controller,
                                app,
                                ep.audioUrl,
                              ),
                            ),
                            onGenerate: () => widget.onGenerateEpisode(ep),
                            onOpenGenerated: generated == null
                                ? null
                                : () {
                                    controller.stopPreview();
                                    app.openEpisode(generated);
                                  },
                          );
                        },
                      ),
                    ),
                    if (filtered.length < allFiltered.length)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Center(
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                setState(() => _visibleEpisodeCount += 20),
                            icon: const Icon(Icons.expand_more, size: 15),
                            label: const Text('加载更多'),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.greenDeep,
                              side: BorderSide(color: AppColors.border),
                              minimumSize: const Size(0, 32),
                              textStyle: const TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildShowIntroBlock(PodcastShow show, PodcastController controller) {
    final desc = show.description.trim();
    final isLong = desc.length > 220;

    return Container(
      key: const ValueKey('podcast-show-intro'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.info_outline,
                size: 14,
                color: AppColors.greenDeep,
              ),
              const SizedBox(width: 6),
              Text(
                '节目简介',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const Spacer(),
              if (isLong)
                InkWell(
                  key: const ValueKey('podcast-show-intro-toggle'),
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => setState(
                    () => _descriptionExpanded = !_descriptionExpanded,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Text(
                      _descriptionExpanded ? '收起简介' : '展开全部简介',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: AppColors.greenDeep,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (desc.isNotEmpty)
            Text(
              desc,
              maxLines: _descriptionExpanded || !isLong ? null : 4,
              overflow: _descriptionExpanded || !isLong
                  ? TextOverflow.visible
                  : TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.55,
                color: AppColors.inkSoft,
              ),
            )
          else if (controller.feedLoading)
            Text(
              '正在加载节目详细介绍…',
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            )
          else
            Text(
              '该节目暂未提供详细介绍，可先浏览下方单集简介与试听。',
              style: TextStyle(fontSize: 12, color: AppColors.muted),
            ),
        ],
      ),
    );
  }
}

class _EpisodeRowCard extends StatelessWidget {
  const _EpisodeRowCard({
    required this.episode,
    required this.generatedEpisode,
    required this.isPlayingPreview,
    required this.onPreview,
    required this.onGenerate,
    required this.onOpenGenerated,
  });

  final PodcastEpisode episode;
  final Episode? generatedEpisode;
  final bool isPlayingPreview;
  final VoidCallback onPreview;
  final VoidCallback onGenerate;
  final VoidCallback? onOpenGenerated;

  @override
  Widget build(BuildContext context) {
    final metaParts = <String>[
      '第 ${episode.index} 集',
      if (episode.publishedAt.isNotEmpty) episode.publishedAt,
      if (episode.durationSeconds > 0) formatClock(episode.duration),
    ];

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isPlayingPreview ? AppColors.green : AppColors.cardBorder,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  episode.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  metaParts.join(' · '),
                  style: TextStyle(
                    fontSize: 11.5,
                    color: AppColors.muted,
                  ),
                ),
                if (episode.summary.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    episode.summary,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: AppColors.inkSoft,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 14),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton.icon(
                key: ValueKey('podcast-preview-${episode.guid}'),
                onPressed: onPreview,
                icon: Icon(
                  isPlayingPreview
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  size: 15,
                ),
                label: Text(isPlayingPreview ? '暂停' : '试听'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: isPlayingPreview
                      ? AppColors.greenDeep
                      : AppColors.inkSoft,
                  backgroundColor: isPlayingPreview
                      ? AppColors.greenSoft
                      : AppColors.panel,
                  side: BorderSide(
                    color: isPlayingPreview
                        ? AppColors.greenBorder
                        : AppColors.border,
                  ),
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  textStyle: const TextStyle(fontSize: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (generatedEpisode != null)
                FilledButton.icon(
                  onPressed: generatedEpisode!.isClip
                      ? onGenerate
                      : onOpenGenerated,
                  icon: const Icon(Icons.headphones_outlined, size: 14),
                  label: Text(
                    generatedEpisode!.isClip ? '已有片段' : '已生成 · 去精听',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.greenSoft,
                    foregroundColor: AppColors.greenDeep,
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                )
              else
                FilledButton.icon(
                  onPressed: onGenerate,
                  icon: const Icon(Icons.auto_awesome, size: 14),
                  label: const Text('生成精听'),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: AppColors.onAccent,
                    minimumSize: const Size(0, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    textStyle: const TextStyle(fontSize: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeedErrorBox extends StatelessWidget {
  const _FeedErrorBox({
    required this.message,
    required this.onRetry,
    required this.onOpenSettings,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppColors.panelTint,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.cardBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.cloud_off_outlined,
                size: 28,
                color: AppColors.danger,
              ),
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.6,
                  color: AppColors.inkSoft,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton(
                    onPressed: onOpenSettings,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.inkSoft,
                      side: BorderSide(color: AppColors.border),
                      minimumSize: const Size(0, 32),
                      textStyle: const TextStyle(fontSize: 12),
                    ),
                    child: const Text('网络设置'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: onRetry,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: AppColors.onAccent,
                      minimumSize: const Size(0, 32),
                      textStyle: const TextStyle(fontSize: 12),
                    ),
                    child: const Text('重试'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PodcastArtworkTile extends StatelessWidget {
  const PodcastArtworkTile({
    super.key,
    required this.artworkUrl,
    required this.title,
    this.size = 52,
  });

  final String artworkUrl;
  final String title;
  final double size;

  String get _initials {
    final cleaned = title.trim();
    if (cleaned.isEmpty) return 'EN';
    final words = cleaned.split(RegExp(r'\s+'));
    if (words.length >= 2) {
      return '${words[0][0]}${words[1][0]}'.toUpperCase();
    }
    return cleaned.substring(0, cleaned.length >= 2 ? 2 : 1).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.greenSoft,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: AppColors.greenBorder),
      ),
      alignment: Alignment.center,
      child: Text(
        _initials,
        style: TextStyle(
          fontSize: size * 0.3,
          fontWeight: FontWeight.w700,
          color: AppColors.greenDeep,
          letterSpacing: 0.4,
        ),
      ),
    );

    final trimmed = artworkUrl.trim();
    if (trimmed.isEmpty) return fallback;
    if (trimmed.startsWith('assets/')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Image.asset(
          trimmed,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => fallback,
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(11),
      child: Image.network(
        trimmed,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}
