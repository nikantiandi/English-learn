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
import 'podcast_episodes_view.dart';
import 'podcast_filter_bar.dart';
import 'podcast_preview_bar.dart';

class PodcastDiscoverView extends StatefulWidget {
  const PodcastDiscoverView({super.key, required this.onGenerateEpisode});

  final ValueChanged<PodcastEpisode> onGenerateEpisode;

  @override
  State<PodcastDiscoverView> createState() => _PodcastDiscoverViewState();
}

class _PodcastDiscoverViewState extends State<PodcastDiscoverView> {
  late final TextEditingController _searchController;
  PodcastFilterState _filters = const PodcastFilterState();
  int _visibleShowCount = 12;
  int _visibleEpisodeCount = 20;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(
      text: context.read<PodcastController>().searchQuery,
    );
  }

  @override
  void dispose() {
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

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PodcastController>();
    final app = context.read<AppState>();
    context.select((AppState state) => (state.episodes, state.downloadSettings));

    final mainBody = controller.activeShow != null
        ? PodcastEpisodesView(onGenerateEpisode: widget.onGenerateEpisode)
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
        const PodcastPreviewBar(),
      ],
    );
  }

  Widget _buildSearchBar(PodcastController controller) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 5, 6, 5),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          if (controller.isSearchActive)
            TextButton.icon(
              key: const ValueKey('podcast-search-back'),
              onPressed: () => _clearSearch(controller),
              icon: const Icon(Icons.arrow_back, size: 14),
              label: const Text('返回精选'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.greenDeep,
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                textStyle: const TextStyle(fontSize: 12),
              ),
            )
          else ...[
            Icon(
              _looksLikeUrl ? Icons.link : Icons.search,
              size: 16,
              color: AppColors.muted,
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: TextField(
              key: const ValueKey('podcast-search-field'),
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submitInput(),
              style: TextStyle(fontSize: 13.5, color: AppColors.ink),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: '搜中/英文主题找英语播客与单集，或粘贴 RSS / Apple Podcasts 链接…',
                hintStyle: TextStyle(fontSize: 13, color: AppColors.muted),
              ),
            ),
          ),
          if (_searchController.text.trim().isNotEmpty)
            IconButton(
              tooltip: '清除',
              onPressed: () => _clearSearch(controller),
              icon: const Icon(Icons.close, size: 15),
              color: AppColors.muted,
              constraints: const BoxConstraints.tightFor(width: 28, height: 28),
              padding: EdgeInsets.zero,
            ),
          const SizedBox(width: 4),
          FilledButton(
            key: const ValueKey('podcast-search-submit'),
            onPressed: controller.searching ? null : _submitInput,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: AppColors.onAccent,
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              textStyle: const TextStyle(fontSize: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: controller.searching
                ? SizedBox(
                    width: 13,
                    height: 13,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.8,
                      color: AppColors.onAccent,
                    ),
                  )
                : Text(_looksLikeUrl ? '解析链接' : '搜索'),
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
                color: AppColors.greenSoft,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.greenBorder),
              ),
              child: Text(
                '已转为英文搜索：${terms.join(' / ')}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: AppColors.greenDeep,
                ),
              ),
            ),
          Text(
            '相关单集 ${controller.searchEpisodeResults.length} 集 · 相关节目 ${controller.searchResults.length} 个（仅英文）',
            style: TextStyle(fontSize: 12, color: AppColors.inkSoft),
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
          _CategoryPill(
            label:
                category == PodcastCategory.subscribed &&
                    controller.subscriptions.isNotEmpty
                ? '${category.label} (${controller.subscriptions.length})'
                : category.label,
            selected: controller.selectedCategory == category,
            onTap: () => controller.setCategory(category),
          ),
        if (controller.subscriptions.isNotEmpty)
          TextButton.icon(
            key: const ValueKey('podcast-refresh-subscriptions'),
            onPressed: controller.refreshingSubscriptions
                ? null
                : () => _refreshSubscriptions(controller),
            icon: controller.refreshingSubscriptions
                ? SizedBox(
                    width: 12,
                    height: 12,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.6,
                      color: AppColors.greenDeep,
                    ),
                  )
                : Icon(Icons.sync_rounded, size: 14, color: AppColors.greenDeep),
            label: Text(
              controller.refreshingSubscriptions ? '检查更新中…' : '检查订阅更新',
            ),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.greenDeep,
              minimumSize: const Size(0, 28),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              textStyle: const TextStyle(fontSize: 11.5),
            ),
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
                color: AppColors.green,
              ),
            ),
            SizedBox(height: 10),
            Text(
              '正在检索相关英文播客与单集…',
              style: TextStyle(fontSize: 12.5, color: AppColors.muted),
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
          style: TextStyle(fontSize: 12.5, color: AppColors.muted),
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
                  mainAxisExtent: 152,
                ),
                itemCount: shows.length,
                itemBuilder: (context, index) {
                  final show = shows[index];
                  return _PodcastShowCard(
                    show: show,
                    subscribed: controller.isSubscribed(show.feedUrl),
                    newCount: controller.newEpisodeCount(show.feedUrl),
                    onTap: () => _openShow(show),
                    onToggleSubscribe: () =>
                        controller.toggleSubscription(show),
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
            style: TextStyle(fontSize: 12.5, color: AppColors.muted),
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
                        color: AppColors.greenDeep,
                      ),
                      SizedBox(width: 6),
                      Text(
                        '相关英文单集',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        '可直接试听或一键生成精听',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.muted,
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
                    final isCurrentPreview =
                        controller.previewEpisode?.guid == ep.guid &&
                        controller.previewEpisode?.audioUrl == ep.audioUrl;
                    final isPlayingThis =
                        isCurrentPreview && controller.previewPlaying;
                    return _SearchEpisodeCard(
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
                        color: AppColors.greenDeep,
                      ),
                      SizedBox(width: 6),
                      Text(
                        '相关英文播客节目',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.ink,
                        ),
                      ),
                      SizedBox(width: 8),
                      Text(
                        '点开查看节目详细介绍与单集',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.muted,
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
                    mainAxisExtent: 152,
                  ),
                  delegate: SliverChildBuilderDelegate((context, index) {
                    final show = shows[index];
                    return _PodcastShowCard(
                      show: show,
                      subscribed: controller.isSubscribed(show.feedUrl),
                      newCount: controller.newEpisodeCount(show.feedUrl),
                      onTap: () => _openShow(show),
                      onToggleSubscribe: () =>
                          controller.toggleSubscription(show),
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
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.expand_more, size: 15),
        label: const Text('加载更多'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.greenDeep,
          side: BorderSide(color: AppColors.border),
          minimumSize: const Size(0, 32),
          textStyle: const TextStyle(fontSize: 11.5),
        ),
      ),
    );
  }
}

class _SearchEpisodeCard extends StatelessWidget {
  const _SearchEpisodeCard({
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
      if (episode.showTitle.isNotEmpty) episode.showTitle,
      if (episode.publishedAt.isNotEmpty) episode.publishedAt,
      if (episode.durationSeconds > 0) formatClock(episode.duration),
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isPlayingPreview ? AppColors.green : AppColors.cardBorder,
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
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      metaParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    key: ValueKey('podcast-search-preview-${episode.guid}'),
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
          if (episode.summary.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              episode.summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.48,
                color: AppColors.inkSoft,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.greenSoft : AppColors.panelTint,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? AppColors.greenBorder : AppColors.cardBorder,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color: selected ? AppColors.greenDeep : AppColors.inkSoft,
            ),
          ),
        ),
      ),
    );
  }
}

class _PodcastShowCard extends StatelessWidget {
  const _PodcastShowCard({
    required this.show,
    required this.subscribed,
    required this.newCount,
    required this.onTap,
    required this.onToggleSubscribe,
  });

  final PodcastShow show;
  final bool subscribed;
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
    return Material(
      color: AppColors.panel,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        hoverColor: AppColors.hover,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.cardBorder),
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
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.ink,
                                ),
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
                                  color: AppColors.greenSoft,
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  '$newCount 新',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: AppColors.greenDeep,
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
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Tooltip(
                    message: subscribed ? '取消订阅' : '收藏订阅',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: onToggleSubscribe,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Icon(
                          subscribed ? Icons.star_rounded : Icons.star_outline,
                          size: 17,
                          color: subscribed
                              ? AppColors.greenDeep
                              : AppColors.muted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: Text(
                  show.description.isNotEmpty
                      ? show.description
                      : _fallbackOverview(show),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.48,
                    color: AppColors.inkSoft,
                  ),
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
        color: AppColors.dangerSoft,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.dangerBorder),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, size: 15, color: AppColors.danger),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: AppColors.danger),
            ),
          ),
          TextButton(
            onPressed: onOpenSettings,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.inkSoft,
              minimumSize: const Size(0, 28),
              textStyle: const TextStyle(fontSize: 11.5),
            ),
            child: const Text('网络设置'),
          ),
        ],
      ),
    );
  }
}
