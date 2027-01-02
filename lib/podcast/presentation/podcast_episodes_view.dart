import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models.dart';
import '../../services/app_http_client.dart';
import '../../services/local_source_history_store.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../utils.dart';
import '../../widgets/source_status_caption.dart';
import '../../widgets/ui_primitives.dart';
import '../podcast_controller.dart';
import '../podcast_filters.dart';
import '../podcast_models.dart';
import 'podcast_filter_bar.dart';

class PodcastEpisodesView extends StatefulWidget {
  const PodcastEpisodesView({
    super.key,
    required this.onGenerateEpisode,
    this.onGenerateBatchEpisodes,
  });

  final ValueChanged<PodcastEpisode> onGenerateEpisode;
  final ValueChanged<List<PodcastEpisode>>? onGenerateBatchEpisodes;

  @override
  State<PodcastEpisodesView> createState() => _PodcastEpisodesViewState();
}

class _PodcastEpisodesViewState extends State<PodcastEpisodesView> {
  final TextEditingController _filterController = TextEditingController();
  bool _descriptionExpanded = false;
  bool _subscribing = false;
  bool _selectionMode = false;
  final Set<String> _selectedEpisodeKeys = <String>{};
  PodcastFilterState _filters = const PodcastFilterState();
  int _visibleEpisodeCount = 20;

  String _episodeKey(PodcastEpisode ep) => '${ep.guid}|${ep.audioUrl}';

  void _toggleSelectionMode() {
    setState(() {
      _selectionMode = !_selectionMode;
      if (!_selectionMode) _selectedEpisodeKeys.clear();
    });
  }

  void _toggleEpisodeSelected(PodcastEpisode ep) {
    final key = _episodeKey(ep);
    setState(() {
      if (!_selectedEpisodeKeys.remove(key)) {
        _selectedEpisodeKeys.add(key);
      }
    });
  }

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

  Future<void> _toggleSubscription(
    PodcastController controller,
    PodcastShow show,
  ) async {
    if (_subscribing) return;
    setState(() => _subscribing = true);
    try {
      await controller.toggleSubscription(show);
    } finally {
      if (mounted) setState(() => _subscribing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PodcastController>();
    final app = context.read<AppState>();
    context.select(
      (AppState state) =>
          (state.episodes, state.downloadSettings, state.localSourceHistory),
    );
    final show = controller.activeShow;
    if (show == null) return const SizedBox.shrink();

    var activeTranscribedCount = 0;
    var historyTranscribedCount = 0;
    for (final ep in controller.activeEpisodes) {
      final generated = app.findGeneratedEpisode(
        sourceUrl: ep.audioUrl,
        sourceGuid: ep.guid,
      );
      if (generated != null) {
        activeTranscribedCount++;
      } else if (app.findLocalTranscriptionRecord(
            sourceUrl: ep.audioUrl,
            sourceGuid: ep.guid,
          ) !=
          null) {
        historyTranscribedCount++;
      }
    }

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
    final selectedEpisodes = [
      for (final ep in allFiltered)
        if (_selectedEpisodeKeys.contains(_episodeKey(ep))) ep,
    ];
    final ungeneratedVisible = [
      for (final ep in filtered)
        if (app.findGeneratedEpisode(
              sourceUrl: ep.audioUrl,
              sourceGuid: ep.guid,
            ) ==
            null)
          ep,
    ];

    final headerCard = Padding(
      padding: const EdgeInsets.fromLTRB(28, 8, 28, 14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.palette.panelTint,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: context.palette.cardBorder),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                AppButton(
                  key: const ValueKey('podcast-episodes-back'),
                  label: '返回发现',
                  icon: Icons.arrow_back,
                  variant: AppButtonVariant.ghost,
                  size: AppButtonSize.compact,
                  onPressed: controller.closeShow,
                ),
                const Spacer(),
                if (widget.onGenerateBatchEpisodes != null &&
                    controller.activeEpisodes.isNotEmpty) ...[
                  AppButton(
                    key: const ValueKey('podcast-episodes-batch-toggle'),
                    label: _selectionMode ? '退出批量' : '批量生成',
                    icon: _selectionMode ? Icons.check : Icons.checklist,
                    variant: _selectionMode
                        ? AppButtonVariant.primary
                        : AppButtonVariant.secondary,
                    size: AppButtonSize.compact,
                    onPressed: _toggleSelectionMode,
                  ),
                  const SizedBox(width: 8),
                ],
                if (show.feedUrl.isNotEmpty) ...[
                  AppButton(
                    key: const ValueKey('podcast-episodes-subscribe'),
                    label: subscribed ? '已订阅' : '订阅节目',
                    icon: subscribed ? Icons.star_rounded : Icons.star_outline,
                    variant: AppButtonVariant.secondary,
                    size: AppButtonSize.compact,
                    backgroundColor: subscribed
                        ? context.palette.greenSoft
                        : context.palette.panel,
                    borderColor: subscribed
                        ? context.palette.greenBorder
                        : context.palette.border,
                    foregroundColor: subscribed
                        ? context.palette.greenDeep
                        : context.palette.inkSoft,
                    loading: _subscribing,
                    onPressed: _subscribing
                        ? null
                        : () => _toggleSubscription(controller, show),
                  ),
                  const SizedBox(width: 8),
                  AppIconButton(
                    icon: Icons.refresh,
                    tooltip: '刷新最新单集',
                    semanticLabel: '刷新最新单集',
                    size: 34,
                    iconSize: 17,
                    loading: controller.feedLoading,
                    onPressed: controller.feedLoading
                        ? null
                        : () => controller.openShow(show, forceRefresh: true),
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
                        maxLines: 2,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                          color: context.palette.ink,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        [
                          if (show.author.isNotEmpty) show.author,
                          if (show.levelTag.isNotEmpty) show.levelTag,
                          if (controller.feedFromCache) '离线缓存',
                          if (controller.activeEpisodes.isNotEmpty)
                            '已加载 ${controller.activeEpisodes.length} 集',
                          if (activeTranscribedCount > 0)
                            '已转写 $activeTranscribedCount 集',
                          if (activeTranscribedCount == 0 &&
                              historyTranscribedCount > 0)
                            '曾转写 $historyTranscribedCount 集',
                        ].join(' · '),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: context.palette.muted,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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
                  color: context.palette.dangerSoft,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: context.palette.danger.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 14,
                      color: context.palette.danger,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '刷新失败：${controller.feedError!}',
                        maxLines: 2,
                        style: TextStyle(
                          fontSize: 12,
                          color: context.palette.danger,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (controller.activeEpisodes.isNotEmpty) ...[
              const SizedBox(height: 12),
              _EpisodeFilterField(
                controller: _filterController,
                onChanged: (_) => setState(() {
                  _visibleEpisodeCount = 20;
                }),
                onClear: () => setState(() {
                  _visibleEpisodeCount = 20;
                }),
              ),
              const SizedBox(height: 10),
              PodcastFilterBar(state: _filters, onChanged: _updateFilters),
              if (_selectionMode) ...[
                const SizedBox(height: 10),
                Container(
                  key: const ValueKey('podcast-episodes-batch-bar'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: context.palette.panel,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: context.palette.border),
                  ),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '已选 ${selectedEpisodes.length} 集',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: context.palette.ink,
                        ),
                      ),
                      if (ungeneratedVisible.isNotEmpty)
                        AppButton(
                          label: '勾选未生成 (${ungeneratedVisible.length})',
                          variant: AppButtonVariant.ghost,
                          size: AppButtonSize.compact,
                          onPressed: () => setState(() {
                            for (final ep in ungeneratedVisible) {
                              _selectedEpisodeKeys.add(_episodeKey(ep));
                            }
                          }),
                        ),
                      if (_selectedEpisodeKeys.isNotEmpty)
                        AppButton(
                          label: '清空选择',
                          variant: AppButtonVariant.ghost,
                          size: AppButtonSize.compact,
                          onPressed: () =>
                              setState(_selectedEpisodeKeys.clear),
                        ),
                      AppButton(
                        key: const ValueKey('podcast-episodes-batch-submit'),
                        label: '加入队列 (${selectedEpisodes.length})',
                        icon: Icons.queue_music_rounded,
                        variant: AppButtonVariant.primary,
                        size: AppButtonSize.compact,
                        onPressed: selectedEpisodes.isEmpty
                            ? null
                            : () {
                                final batch = List<PodcastEpisode>.from(
                                  selectedEpisodes,
                                );
                                setState(() {
                                  _selectionMode = false;
                                  _selectedEpisodeKeys.clear();
                                });
                                widget.onGenerateBatchEpisodes!(batch);
                              },
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );

    return CustomScrollView(
      key: const ValueKey('podcast-episodes-scroll'),
      slivers: [
        SliverToBoxAdapter(child: headerCard),
        if (controller.feedLoading && controller.activeEpisodes.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: context.palette.green,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '正在整理外部音频源…',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.palette.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          )
        else if (controller.feedError != null &&
            controller.activeEpisodes.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: _FeedErrorBox(
                message: controller.feedError!,
                onRetry: () => controller.openShow(show, forceRefresh: true),
                onOpenSettings: app.openNetworkSettings,
              ),
            ),
          )
        else if (filtered.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Text(
                  '没有匹配的单集',
                  style: TextStyle(fontSize: 12.5, color: context.palette.muted),
                ),
              ),
            ),
          )
        else ...[
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 12),
            sliver: SliverList.separated(
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final ep = filtered[index];
                final generated = app.findGeneratedEpisode(
                  sourceUrl: ep.audioUrl,
                  sourceGuid: ep.guid,
                );
                final history = app.findLocalTranscriptionRecord(
                  sourceUrl: ep.audioUrl,
                  sourceGuid: ep.guid,
                );
                final isCurrentPreview =
                    controller.previewEpisode?.guid == ep.guid &&
                    controller.previewEpisode?.audioUrl == ep.audioUrl;
                final isPlayingThis =
                    isCurrentPreview && controller.previewPlaying;

                return _EpisodeRowCard(
                  episode: ep,
                  generatedEpisode: generated,
                  historyRecord: history,
                  isPlayingPreview: isPlayingThis,
                  selectionMode: _selectionMode,
                  selected: _selectedEpisodeKeys.contains(_episodeKey(ep)),
                  onToggleSelected: () => _toggleEpisodeSelected(ep),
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
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Center(
                  child: AppButton(
                    label: '加载更多',
                    icon: Icons.expand_more,
                    variant: AppButtonVariant.secondary,
                    size: AppButtonSize.compact,
                    foregroundColor: context.palette.greenDeep,
                    onPressed: () => setState(() => _visibleEpisodeCount += 20),
                  ),
                ),
              ),
            ),
        ],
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
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.palette.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.info_outline,
                size: 14,
                color: context.palette.greenDeep,
              ),
              const SizedBox(width: 6),
              Text(
                '节目简介',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.palette.ink,
                ),
              ),
              const Spacer(),
              if (isLong)
                AppButton(
                  key: const ValueKey('podcast-show-intro-toggle'),
                  label: _descriptionExpanded ? '收起简介' : '展开全部简介',
                  variant: AppButtonVariant.ghost,
                  size: AppButtonSize.compact,
                  foregroundColor: context.palette.greenDeep,
                  onPressed: () => setState(
                    () => _descriptionExpanded = !_descriptionExpanded,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (desc.isNotEmpty)
            if (_descriptionExpanded && isLong)
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 150),
                child: SingleChildScrollView(
                  child: Text(
                    desc,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.55,
                      color: context.palette.inkSoft,
                    ),
                  ),
                ),
              )
            else
              Text(
                desc,
                maxLines: isLong ? 4 : null,
                overflow: isLong ? TextOverflow.ellipsis : TextOverflow.visible,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.55,
                  color: context.palette.inkSoft,
                ),
              )
          else if (controller.feedLoading)
            Text(
              '正在加载节目详细介绍…',
              style: TextStyle(fontSize: 12, color: context.palette.muted),
            )
          else
            Text(
              '该节目暂未提供详细介绍，可先浏览下方单集简介与试听。',
              style: TextStyle(fontSize: 12, color: context.palette.muted),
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
    this.historyRecord,
    required this.isPlayingPreview,
    this.selectionMode = false,
    this.selected = false,
    this.onToggleSelected,
    required this.onPreview,
    required this.onGenerate,
    required this.onOpenGenerated,
  });

  final PodcastEpisode episode;
  final Episode? generatedEpisode;
  final LocalSourceHistoryEntry? historyRecord;
  final bool isPlayingPreview;
  final bool selectionMode;
  final bool selected;
  final VoidCallback? onToggleSelected;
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
    final hasGenerated = generatedEpisode != null;
    final hasHistory = !hasGenerated && historyRecord != null;
    final statusDate = hasGenerated
        ? (historyRecord?.processedAt ?? generatedEpisode!.updatedAt)
        : historyRecord?.processedAt;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
      decoration: BoxDecoration(
        color: selected ? context.palette.greenSoft : context.palette.panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected || isPlayingPreview
              ? context.palette.green
              : (hasGenerated ? context.palette.greenBorder : context.palette.cardBorder),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (selectionMode) ...[
            Checkbox(
              key: ValueKey('podcast-episode-check-${episode.guid}'),
              value: selected,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
              onChanged: (_) => onToggleSelected?.call(),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  episode.title,
                  maxLines: 2,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                    color: context.palette.ink,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  metaParts.join(' · '),
                  style: TextStyle(
                    fontSize: 12,
                    color: context.palette.muted,
                  ),
                ),
                if (episode.summary.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    episode.summary,
                    maxLines: 3,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.5,
                      color: context.palette.inkSoft,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppButton(
                    key: ValueKey('podcast-preview-${episode.guid}'),
                    label: isPlayingPreview ? '暂停' : '试听',
                    icon: isPlayingPreview
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    variant: AppButtonVariant.secondary,
                    size: AppButtonSize.compact,
                    foregroundColor: isPlayingPreview
                        ? context.palette.greenDeep
                        : context.palette.inkSoft,
                    backgroundColor: isPlayingPreview
                        ? context.palette.greenSoft
                        : context.palette.panel,
                    borderColor: isPlayingPreview
                        ? context.palette.greenBorder
                        : context.palette.border,
                    onPressed: onPreview,
                  ),
                  const SizedBox(width: 8),
                  if (hasGenerated)
                    AppButton(
                      label: generatedEpisode!.isClip ? '已有片段' : '已生成 · 去精听',
                      icon: Icons.headphones_outlined,
                      variant: AppButtonVariant.secondary,
                      size: AppButtonSize.compact,
                      backgroundColor: context.palette.greenSoft,
                      borderColor: context.palette.greenBorder,
                      foregroundColor: context.palette.greenDeep,
                      onPressed: generatedEpisode!.isClip
                          ? onGenerate
                          : onOpenGenerated,
                    )
                  else
                    AppButton(
                      label: '生成精听',
                      icon: Icons.auto_awesome,
                      variant: AppButtonVariant.primary,
                      size: AppButtonSize.compact,
                      onPressed: onGenerate,
                    ),
                ],
              ),
              if (hasGenerated) ...[
                const SizedBox(height: 6),
                SourceStatusCaption(
                  label: generatedEpisode!.isClip ? '本地已有片段' : '本地已转写',
                  active: true,
                  date: statusDate,
                  tooltip: generatedEpisode!.isClip
                      ? '本地已生成该集片段，可继续生成完整版或新片段'
                      : '本地已完成转写，点击上方按钮可直接进入精听',
                ),
              ] else if (hasHistory) ...[
                const SizedBox(height: 6),
                SourceStatusCaption(
                  label: historyRecord!.isClip ? '曾转写片段' : '曾转写',
                  active: false,
                  date: statusDate,
                  tooltip: '此前曾在本地转写过该集（当前精听库中已移除），可重新生成',
                ),
              ],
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
            color: context.palette.panelTint,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.palette.cardBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.cloud_off_outlined,
                size: 28,
                color: context.palette.danger,
              ),
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.6,
                  color: context.palette.inkSoft,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AppButton(
                    label: '网络设置',
                    variant: AppButtonVariant.secondary,
                    size: AppButtonSize.compact,
                    onPressed: onOpenSettings,
                  ),
                  const SizedBox(width: 8),
                  AppButton(
                    label: '重试',
                    variant: AppButtonVariant.primary,
                    size: AppButtonSize.compact,
                    onPressed: onRetry,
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
        color: context.palette.greenSoft,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: context.palette.greenBorder),
      ),
      alignment: Alignment.center,
      child: Text(
        _initials,
        style: TextStyle(
          fontSize: size * 0.3,
          fontWeight: FontWeight.w700,
          color: context.palette.greenDeep,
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

class _EpisodeFilterField extends StatefulWidget {
  const _EpisodeFilterField({
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  State<_EpisodeFilterField> createState() => _EpisodeFilterFieldState();
}

class _EpisodeFilterFieldState extends State<_EpisodeFilterField> {
  final FocusNode _focusNode = FocusNode();
  bool _hovered = false;
  bool _focused = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.controller.text.isNotEmpty;
    _focusNode.addListener(_onFocusChange);
    widget.controller.addListener(_onTextChange);
  }

  @override
  void didUpdateWidget(covariant _EpisodeFilterField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_onTextChange);
      widget.controller.addListener(_onTextChange);
      _hasText = widget.controller.text.isNotEmpty;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChange);
    widget.controller.removeListener(_onTextChange);
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChange() {
    final next = _focusNode.hasFocus;
    if (_focused != next) setState(() => _focused = next);
  }

  void _onTextChange() {
    final next = widget.controller.text.isNotEmpty;
    if (_hasText != next) setState(() => _hasText = next);
  }

  @override
  Widget build(BuildContext context) {
    final borderColor = _focused
        ? context.palette.focusRing
        : (_hovered ? context.palette.borderStrong : context.palette.border);
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        height: AppControlSizes.button,
        decoration: BoxDecoration(
          color: context.palette.panel,
          borderRadius: BorderRadius.circular(AppRadii.md),
          border: Border.all(
            color: borderColor,
            width: _focused ? 2.0 : 1.0,
          ),
        ),
        child: Row(
          children: [
            const SizedBox(width: 10),
            Icon(Icons.search_rounded, size: 16, color: context.palette.muted),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                key: const ValueKey('podcast-episode-filter'),
                controller: widget.controller,
                focusNode: _focusNode,
                onChanged: widget.onChanged,
                textAlignVertical: TextAlignVertical.center,
                style: TextStyle(
                  fontFamily: AppTypography.fontFamily,
                  fontSize: 13,
                  height: 1.25,
                  color: context.palette.ink,
                ),
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  hintText: '在当前节目中筛选单集标题或关键词…',
                  hintStyle: TextStyle(
                    fontFamily: AppTypography.fontFamily,
                    fontSize: 13,
                    color: context.palette.muted,
                  ),
                ),
              ),
            ),
            if (_hasText)
              Padding(
                padding: const EdgeInsets.only(right: 2),
                child: AppIconButton(
                  icon: Icons.close_rounded,
                  tooltip: '清除筛选',
                  semanticLabel: '清除筛选',
                  size: 32,
                  iconSize: 15,
                  iconColor: context.palette.muted,
                  onPressed: () {
                    widget.controller.clear();
                    widget.onClear();
                  },
                ),
              )
            else
              const SizedBox(width: 10),
          ],
        ),
      ),
    );
  }
}
