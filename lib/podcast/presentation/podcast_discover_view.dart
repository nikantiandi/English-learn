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
import 'podcast_episodes_view.dart';
import 'podcast_filter_bar.dart';
import 'podcast_preview_bar.dart';

class PodcastDiscoverView extends StatefulWidget {
  const PodcastDiscoverView({
    super.key,
    required this.onGenerateEpisode,
    this.onGenerateBatchEpisodes,
    this.onClipFromPreview,
  });

  final ValueChanged<PodcastEpisode> onGenerateEpisode;
  final ValueChanged<List<PodcastEpisode>>? onGenerateBatchEpisodes;
  final void Function(PodcastEpisode episode, Duration position)?
  onClipFromPreview;

  @override
  State<PodcastDiscoverView> createState() => _PodcastDiscoverViewState();
}

class _PodcastDiscoverViewState extends State<PodcastDiscoverView> {
  late final TextEditingController _searchController;
  final FocusNode _searchFocusNode = FocusNode();
  bool _searchFocused = false;
  PodcastFilterState _filters = const PodcastFilterState();
  int _visibleShowCount = 12;
  int _visibleEpisodeCount = 20;
  final Set<String> _subscribingFeeds = <String>{};

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: context.read<PodcastController>().searchQuery,
    );
    _searchFocusNode.addListener(_handleSearchFocus);
  }

  void _handleSearchFocus() {
    final next = _searchFocusNode.hasFocus;
    if (_searchFocused != next) {
      setState(() => _searchFocused = next);
    }
  }

  @override
  void dispose() {
    _searchFocusNode.removeListener(_handleSearchFocus);
    _searchFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  bool get _looksLikeUrl {
    final text = _searchController.text.trim().toLowerCase();
    return text.startsWith('http://') || text.startsWith('https://');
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

  Future<void> _refreshSubscriptions(PodcastController controller) async {
    await controller.refreshSubscriptions();
    if (!mounted) return;
    final summary = controller.lastRefreshSummary;
    if (summary == null || summary.total == 0) return;
    final String message;
    if (summary.failed >= summary.total) {
      message = '检查订阅更新失败（${summary.failed}/${summary.total}），请检查网络或代理设置。';
    } else if (summary.failed > 0) {
      message = summary.newEpisodes > 0
          ? '已更新 ${summary.succeeded}/${summary.total} 个订阅，发现 ${summary.newEpisodes} 个新单集（${summary.failed} 个失败）。'
          : '已检查 ${summary.succeeded}/${summary.total} 个订阅，暂无新单集（${summary.failed} 个失败）。';
    } else if (summary.newEpisodes > 0) {
      message = '已检查 ${summary.total} 个订阅，发现 ${summary.newEpisodes} 个新单集。';
    } else {
      message = '已检查 ${summary.total} 个订阅，暂无新单集。';
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  void _updateFilters(PodcastFilterState next) {
    setState(() {
      _filters = next;
      _visibleShowCount = 12;
      _visibleEpisodeCount = 20;
    });
  }

  PodcastFilterState _clearEpisodeOnlyFilters(PodcastFilterState state) {
    final keepSort =
        state.sort == PodcastSort.recommended ||
        state.sort == PodcastSort.title;
    return state.copyWith(
      duration: PodcastDurationFilter.all,
      date: PodcastDateFilter.all,
      generation: PodcastGenerationFilter.all,
      sort: keepSort ? state.sort : PodcastSort.recommended,
    );
  }

  void _clearSearch(PodcastController controller) {
    _searchController.clear();
    controller.clearSearch();
    setState(() {
      _filters = _clearEpisodeOnlyFilters(_filters);
      _visibleShowCount = 12;
      _visibleEpisodeCount = 20;
    });
  }

  Future<void> _submitInput() async {
    _visibleShowCount = 12;
    _visibleEpisodeCount = 20;
    final text = _searchController.text.trim();
    final controller = context.read<PodcastController>();
    if (text.isEmpty) {
      controller.clearSearch();
      setState(() {
        _filters = _clearEpisodeOnlyFilters(_filters);
      });
      return;
    }
    if (_looksLikeUrl) {
      final singleEp = await controller.resolveExternalUrl(text);
      if (singleEp != null && mounted) {
        widget.onGenerateEpisode(singleEp);
      }
      return;
    }
    await controller.search(text);
  }

  Future<void> _openShow(PodcastShow show) async {
    await context.read<PodcastController>().openShow(show);
  }

  Future<void> _toggleSubscription(
    PodcastController controller,
    PodcastShow show,
  ) async {
    if (_subscribingFeeds.contains(show.feedUrl)) return;
    setState(() => _subscribingFeeds.add(show.feedUrl));
    try {
      await controller.toggleSubscription(show);
    } finally {
      if (mounted) {
        setState(() => _subscribingFeeds.remove(show.feedUrl));
      }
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

    final mainBody = controller.activeShow != null
        ? PodcastEpisodesView(
            onGenerateEpisode: widget.onGenerateEpisode,
            onGenerateBatchEpisodes: widget.onGenerateBatchEpisodes,
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 6, 28, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildSearchBar(controller),
                    const SizedBox(height: 12),
                    _buildCategoryRow(controller),
                    const SizedBox(height: 8),
                    PodcastFilterBar(
                      state: _filters,
                      showEpisodeFilters: controller.isSearchActive,
                      onChanged: _updateFilters,
                    ),
                    if (controller.searchError != null) ...[
                      const SizedBox(height: 10),
                      _InlineErrorBanner(
                        message: controller.searchError!,
                        onOpenSettings: app.openNetworkSettings,
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(child: _buildBody(controller, app)),
            ],
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: mainBody),
        PodcastPreviewBar(onClipFromPreview: widget.onClipFromPreview),
      ],
    );
  }

  Widget _buildSearchBar(PodcastController controller) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 5, 6, 5),
      decoration: BoxDecoration(
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: _searchFocused ? context.palette.focusRing : context.palette.border,
          width: _searchFocused ? 2.0 : 1.0,
        ),
      ),
      child: Row(
        children: [
          if (controller.isSearchActive) ...[
            AppButton(
              key: const ValueKey('podcast-search-back'),
              label: '返回精选',
              icon: Icons.arrow_back,
              variant: AppButtonVariant.ghost,
              size: AppButtonSize.compact,
              foregroundColor: context.palette.greenDeep,
              onPressed: () => _clearSearch(controller),
            ),
            const SizedBox(width: 4),
          ] else ...[
            Icon(
              _looksLikeUrl ? Icons.link : Icons.search,
              size: 16,
              color: context.palette.muted,
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: TextField(
              key: const ValueKey('podcast-search-field'),
              controller: _searchController,
              focusNode: _searchFocusNode,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submitInput(),
              style: TextStyle(fontSize: 13.5, color: context.palette.ink),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                hintText: '搜中/英文主题找英语播客与单集，或粘贴 RSS / Apple Podcasts 链接…',
                hintStyle: TextStyle(fontSize: 13, color: context.palette.muted),
              ),
            ),
          ),
          if (_searchController.text.trim().isNotEmpty)
            AppIconButton(
              icon: Icons.close,
              tooltip: '清除搜索',
              semanticLabel: '清除搜索',
              size: 34,
              iconSize: 15,
              iconColor: context.palette.muted,
              onPressed: () => _clearSearch(controller),
            ),
          const SizedBox(width: 4),
          AppButton(
            key: const ValueKey('podcast-search-submit'),
            label: _looksLikeUrl ? '解析链接' : '搜索',
            variant: AppButtonVariant.primary,
            size: AppButtonSize.compact,
            loading: controller.searching,
            onPressed: controller.searching ? null : _submitInput,
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryRow(PodcastController controller) {
    if (controller.isSearchActive) {
      final terms = controller.searchTranslatedTerms;
      return Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (terms.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: context.palette.greenSoft,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: context.palette.greenBorder),
              ),
              child: Text(
                '已转为英文搜索：${terms.join(' / ')}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: context.palette.greenDeep,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          Text(
            '相关单集 ${controller.searchEpisodeResults.length} 集 · 相关节目 ${controller.searchResults.length} 个（仅英文）',
            style: TextStyle(fontSize: 12.5, color: context.palette.inkSoft),
          ),
        ],
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final category in PodcastCategory.values)
          AppChoiceChip(
            label:
                category == PodcastCategory.subscribed &&
                    controller.subscriptions.isNotEmpty
                ? '${category.label} (${controller.subscriptions.length})'
                : category.label,
            selected: controller.selectedCategory == category,
            onTap: () => controller.setCategory(category),
          ),
        if (controller.subscriptions.isNotEmpty)
          AppButton(
            key: const ValueKey('podcast-refresh-subscriptions'),
            label: controller.refreshingSubscriptions ? '检查更新中…' : '检查订阅更新',
            icon: Icons.sync_rounded,
            variant: AppButtonVariant.ghost,
            size: AppButtonSize.compact,
            foregroundColor: context.palette.greenDeep,
            loading: controller.refreshingSubscriptions,
            onPressed: controller.refreshingSubscriptions
                ? null
                : () => _refreshSubscriptions(controller),
          ),
      ],
    );
  }

  Widget _buildBody(PodcastController controller, AppState app) {
    if (controller.searching) {
      return Center(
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
            SizedBox(height: 10),
            Text(
              '正在检索相关英文播客与单集…',
              style: TextStyle(fontSize: 12.5, color: context.palette.muted),
            ),
          ],
        ),
      );
    }

    if (controller.isSearchActive) {
      return _buildSearchResultsBody(controller, app);
    }

    final allShows = filterAndSortShows(controller.visibleShows, _filters);
    if (allShows.isEmpty) {
      final emptyMessage =
          controller.selectedCategory == PodcastCategory.subscribed
          ? '还没有订阅节目，点开任意播客卡片即可收藏订阅'
          : '没有符合筛选条件的节目';
      return Center(
        child: Text(
          emptyMessage,
          style: TextStyle(fontSize: 12.5, color: context.palette.muted),
        ),
      );
    }
    final visibleCount = math.min(allShows.length, _visibleShowCount);
    final shows = allShows.take(visibleCount).toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 960 ? 3 : 2;
              return GridView.builder(
                padding: const EdgeInsets.fromLTRB(28, 4, 28, 12),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  mainAxisExtent: 184,
                ),
                itemCount: shows.length,
                itemBuilder: (context, index) {
                  final show = shows[index];
                  return _PodcastShowCard(
                    show: show,
                    subscribed: controller.isSubscribed(show.feedUrl),
                    subscribing: _subscribingFeeds.contains(show.feedUrl),
                    newCount: controller.newEpisodeCount(show.feedUrl),
                    onTap: () => _openShow(show),
                    onToggleSubscribe: () =>
                        _toggleSubscription(controller, show),
                  );
                },
              );
            },
          ),
        ),
        if (visibleCount < allShows.length)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _LoadMoreButton(
              onPressed: () => setState(() => _visibleShowCount += 12),
            ),
          ),
      ],
    );
  }

  Widget _buildSearchResultsBody(PodcastController controller, AppState app) {
    final showTextByFeed = <String, String>{
      for (final show in controller.searchResults)
        show.feedUrl.trim():
            '${show.title} ${show.titleZh} ${show.author} ${show.levelTag} '
            '${show.description}',
    };
    final allShows = filterAndSortShows(controller.searchResults, _filters);
    final allEpisodes = filterAndSortEpisodes(
      controller.searchEpisodeResults,
      _filters,
      isGenerated: (episode) =>
          app.findGeneratedEpisode(
            sourceUrl: episode.audioUrl,
            sourceGuid: episode.guid,
          ) !=
          null,
      showText: (episode) => showTextByFeed[episode.feedUrl.trim()] ?? '',
    );
    final shows = allShows
        .take(math.min(allShows.length, _visibleShowCount))
        .toList(growable: false);
    final episodes = allEpisodes
        .take(math.min(allEpisodes.length, _visibleEpisodeCount))
        .toList(growable: false);

    if (shows.isEmpty && episodes.isEmpty) {
      return Center(
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 28),
          child: Text(
            '未找到与该主题相关的英文播客或单集，可以换个更通用的英文关键词，或直接粘贴 RSS 链接',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: context.palette.muted),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 960 ? 3 : 2;
        return CustomScrollView(
          slivers: [
            if (episodes.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(28, 4, 28, 10),
                  child: Row(
                    children: [
                      Icon(
                        Icons.graphic_eq,
                        size: 15,
                        color: context.palette.greenDeep,
                      ),
                      SizedBox(width: 6),
                      Text(
                        '相关英文单集',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: context.palette.ink,
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        '可直接试听或一键生成精听',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.palette.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(28, 0, 28, 18),
                sliver: SliverList.separated(
                  itemCount: episodes.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final ep = episodes[index];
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
                    return _SearchEpisodeCard(
                      episode: ep,
                      generatedEpisode: generated,
                      historyRecord: history,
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
              if (episodes.length < allEpisodes.length)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _LoadMoreButton(
                      onPressed: () =>
                          setState(() => _visibleEpisodeCount += 20),
                    ),
                  ),
                ),
            ],
            if (shows.isNotEmpty) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(28, 4, 28, 10),
                  child: Row(
                    children: [
                      Icon(
                        Icons.podcasts,
                        size: 15,
                        color: context.palette.greenDeep,
                      ),
                      SizedBox(width: 6),
                      Text(
                        '相关英文播客节目',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: context.palette.ink,
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        '点开查看节目详细介绍与单集',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.palette.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(28, 0, 28, 12),
                sliver: SliverGrid(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    mainAxisExtent: 184,
                  ),
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final show = shows[index];
                    return _PodcastShowCard(
                      show: show,
                      subscribed: controller.isSubscribed(show.feedUrl),
                      subscribing: _subscribingFeeds.contains(show.feedUrl),
                      newCount: controller.newEpisodeCount(show.feedUrl),
                      onTap: () => _openShow(show),
                      onToggleSubscribe: () =>
                          _toggleSubscription(controller, show),
                    );
                  }, childCount: shows.length),
                ),
              ),
              if (shows.length < allShows.length)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: _LoadMoreButton(
                      onPressed: () => setState(() => _visibleShowCount += 12),
                    ),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

class _LoadMoreButton extends StatelessWidget {
  const _LoadMoreButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AppButton(
        label: '加载更多',
        icon: Icons.expand_more,
        variant: AppButtonVariant.secondary,
        size: AppButtonSize.compact,
        foregroundColor: context.palette.greenDeep,
        onPressed: onPressed,
      ),
    );
  }
}

class _SearchEpisodeCard extends StatelessWidget {
  const _SearchEpisodeCard({
    required this.episode,
    required this.generatedEpisode,
    this.historyRecord,
    required this.isPlayingPreview,
    required this.onPreview,
    required this.onGenerate,
    required this.onOpenGenerated,
  });

  final PodcastEpisode episode;
  final Episode? generatedEpisode;
  final LocalSourceHistoryEntry? historyRecord;
  final bool isPlayingPreview;
  final VoidCallback onPreview;
  final VoidCallback onGenerate;
  final VoidCallback? onOpenGenerated;

  @override
  Widget build(BuildContext context) {
    final metaParts = <String>[
      if (episode.showTitle.isNotEmpty) episode.showTitle,
      if (episode.publishedAt.isNotEmpty) episode.publishedAt,
      if (episode.durationSeconds > 0) formatClock(episode.duration),
    ];
    final hasGenerated = generatedEpisode != null;
    final hasHistory = !hasGenerated && historyRecord != null;
    final statusDate = hasGenerated
        ? (historyRecord?.processedAt ?? generatedEpisode!.updatedAt)
        : historyRecord?.processedAt;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: context.palette.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isPlayingPreview
              ? context.palette.green
              : (hasGenerated ? context.palette.greenBorder : context.palette.cardBorder),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PodcastArtworkTile(
                artworkUrl: episode.artworkUrl,
                title: episode.title,
                size: 46,
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      episode.displayTitle,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: context.palette.ink,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      metaParts.join(' · '),
                      style: TextStyle(
                        fontSize: 12,
                        color: context.palette.muted,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppButton(
                        key: ValueKey('podcast-search-preview-${episode.guid}'),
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
                          label: generatedEpisode!.isClip
                              ? '已有片段'
                              : '已生成 · 去精听',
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
          if (episode.summary.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              episode.summary,
              maxLines: 2,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.48,
                color: context.palette.inkSoft,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}

class _PodcastShowCard extends StatelessWidget {
  const _PodcastShowCard({
    required this.show,
    required this.subscribed,
    required this.subscribing,
    required this.newCount,
    required this.onTap,
    required this.onToggleSubscribe,
  });

  final PodcastShow show;
  final bool subscribed;
  final bool subscribing;
  final int newCount;
  final VoidCallback onTap;
  final VoidCallback onToggleSubscribe;

  String _fallbackOverview(PodcastShow show) {
    final parts = <String>[
      if (show.levelTag.isNotEmpty) show.levelTag,
      if (show.author.isNotEmpty) '由 ${show.author} 制作',
    ];
    if (parts.isNotEmpty) {
      return '${parts.join(' · ')}，点开查看节目详细介绍与单集内容。';
    }
    return '点开查看该节目的详细介绍与单集内容。';
  }

  @override
  Widget build(BuildContext context) {
    final overview = show.description.isNotEmpty
        ? show.description
        : _fallbackOverview(show);

    return Material(
      color: context.palette.panel,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        hoverColor: context.palette.hover,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: context.palette.cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PodcastArtworkTile(
                    artworkUrl: show.artworkUrl,
                    title: show.title,
                    size: 46,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                show.displayTitle,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: context.palette.ink,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (newCount > 0) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: context.palette.greenSoft,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  '$newCount 新',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: context.palette.greenDeep,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          [
                            if (show.author.isNotEmpty) show.author,
                            if (show.levelTag.isNotEmpty) show.levelTag,
                          ].join(' · '),
                          style: TextStyle(
                            fontSize: 12,
                            color: context.palette.muted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  AppIconButton(
                    icon: subscribed ? Icons.star_rounded : Icons.star_outline,
                    tooltip: subscribed ? '取消订阅' : '收藏订阅',
                    semanticLabel: subscribed ? '取消订阅' : '收藏订阅',
                    size: 34,
                    iconSize: 17,
                    active: subscribed,
                    loading: subscribing,
                    onPressed: subscribing ? null : onToggleSubscribe,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Text(
                  overview,
                  maxLines: 3,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.48,
                    color: context.palette.inkSoft,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InlineErrorBanner extends StatelessWidget {
  const _InlineErrorBanner({
    required this.message,
    required this.onOpenSettings,
  });

  final String message;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: context.palette.dangerSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: context.palette.dangerBorder),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 15, color: context.palette.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              style: TextStyle(fontSize: 12.5, color: context.palette.danger),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          AppButton(
            label: '网络设置',
            variant: AppButtonVariant.ghost,
            size: AppButtonSize.compact,
            onPressed: onOpenSettings,
          ),
        ],
      ),
    );
  }
}
