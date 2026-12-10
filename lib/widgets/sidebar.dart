import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../library_sorting.dart';
import '../reading/presentation/recent_reading_sidebar.dart';
import '../models.dart';
import '../services/app_logger.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import 'brand_mark.dart';
import 'dialogs.dart';
import 'sidebar_widgets.dart';

class Sidebar extends StatefulWidget {
  const Sidebar({super.key});

  @override
  State<Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<Sidebar> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _collapsedSeries = <String>{};
  int _collapsedVersion = 0;
  bool _railCollapsed = false;

  List<Episode>? _cachedEpisodes;
  LibrarySortMode? _cachedSortMode;
  Map<String, List<String>>? _cachedEpisodeOrder;
  String? _cachedQuery;
  int _cachedCollapsedVersion = -1;
  List<Episode> _cachedFiltered = const [];
  List<MapEntry<String, List<Episode>>> _cachedSeriesGroups = const [];
  Map<String, List<Episode>> _cachedEpisodesBySeries = const {};
  List<RecentEntry> _cachedRecentEntries = const [];

  @override
  void dispose() {
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _ensureLibraryEntries({
    required List<Episode> episodes,
    required LibrarySortMode sortMode,
    required Map<String, List<String>> episodeOrder,
    required String query,
  }) {
    final dataChanged =
        !identical(_cachedEpisodes, episodes) ||
        _cachedSortMode != sortMode ||
        !identical(_cachedEpisodeOrder, episodeOrder) ||
        _cachedQuery != query;
    if (!dataChanged && _cachedCollapsedVersion == _collapsedVersion) {
      return;
    }

    if (dataChanged) {
      _cachedEpisodes = episodes;
      _cachedSortMode = sortMode;
      _cachedEpisodeOrder = episodeOrder;
      _cachedQuery = query;

      _cachedFiltered = query.isEmpty
          ? episodes
          : episodes
                .where(
                  (episode) =>
                      episode.title.toLowerCase().contains(query) ||
                      episode.series.toLowerCase().contains(query) ||
                      episode.folder.toLowerCase().contains(query),
                )
                .toList(growable: false);
      _cachedSeriesGroups = groupAndSortEpisodes(
        _cachedFiltered,
        sortMode,
        episodeOrder,
      );
      _cachedEpisodesBySeries = <String, List<Episode>>{
        for (final group in _cachedSeriesGroups) group.key: group.value,
      };
    }

    _cachedCollapsedVersion = _collapsedVersion;
    final recentEntries = <RecentEntry>[];
    for (final group in _cachedSeriesGroups) {
      final expanded = !_collapsedSeries.contains(group.key);
      recentEntries.add(
        RecentEntry.folder(group.key, group.value.length, expanded),
      );
      if (expanded) {
        for (final episode in group.value) {
          recentEntries.add(RecentEntry.episode(group.key, episode));
        }
      }
    }
    _cachedRecentEntries = recentEntries;
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = context
        .select<
          AppState,
          ({
            AppView view,
            bool settingsOpen,
            List<Episode> episodes,
            bool loading,
            String? error,
            LibrarySortMode sortMode,
            Map<String, List<String>> episodeOrder,
          })
        >(
          (app) => (
            view: app.view,
            settingsOpen: app.settingsOpen,
            episodes: app.episodes,
            loading: app.libraryLoading,
            error: app.libraryError,
            sortMode: app.libraryView.sortMode,
            episodeOrder: app.libraryView.episodeOrder,
          ),
        );
    final app = context.read<AppState>();
    final showLibrary =
        snapshot.view == AppView.home || snapshot.view == AppView.study;
    final isReading = snapshot.view == AppView.reading;
    final query = showLibrary
        ? _searchController.text.trim().toLowerCase()
        : '';
    if (showLibrary) {
      _ensureLibraryEntries(
        episodes: snapshot.episodes,
        sortMode: snapshot.sortMode,
        episodeOrder: snapshot.episodeOrder,
        query: query,
      );
    }
    final filteredEpisodes = showLibrary ? _cachedFiltered : const <Episode>[];
    final seriesGroups = showLibrary
        ? _cachedSeriesGroups
        : const <MapEntry<String, List<Episode>>>[];
    final episodesBySeries = showLibrary
        ? _cachedEpisodesBySeries
        : const <String, List<Episode>>{};
    final recentEntries = showLibrary
        ? _cachedRecentEntries
        : const <RecentEntry>[];
    final canReorder =
        snapshot.sortMode == LibrarySortMode.custom && query.isEmpty;
    if (_railCollapsed) {
      return _buildCollapsedRail(
        context,
        snapshot.view,
        snapshot.settingsOpen,
        app,
      );
    }
    return SizedBox(
      width: 268,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _brand(),
            const SizedBox(height: 14),
            NavTile(
              key: const ValueKey('nav-overview'),
              icon: Icons.space_dashboard_outlined,
              label: '首页',
              selected: snapshot.view == AppView.overview,
              onTap: app.openOverview,
            ),
            const SizedBox(height: 14),
            const SectionLabel('学习'),
            const SizedBox(height: 5),
            NavTile(
              key: const ValueKey('nav-listening'),
              icon: Icons.headphones_outlined,
              label: '听力精听',
              selected:
                  snapshot.view == AppView.home ||
                  snapshot.view == AppView.study,
              onTap: app.openHome,
            ),
            const SizedBox(height: 2),
            NavTile(
              key: const ValueKey('nav-reading'),
              icon: Icons.menu_book_outlined,
              label: '文本阅读',
              selected: snapshot.view == AppView.reading,
              onTap: app.openReading,
            ),
            const SizedBox(height: 2),
            NavTile(
              key: const ValueKey('nav-practice'),
              icon: Icons.quiz_outlined,
              label: '题目练习',
              selected: snapshot.view == AppView.practice,
              onTap: app.openPractice,
            ),
            if (isReading) ...[
              const SizedBox(height: 14),
              Divider(height: 1, color: AppColors.border),
              const SizedBox(height: 12),
              const Expanded(child: RecentReadingSidebar()),
            ] else if (showLibrary) ...[
              const SizedBox(height: 14),
              Divider(height: 1, color: AppColors.border),
              const SizedBox(height: 12),
              SectionLabel(
                '最近精听',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (snapshot.episodes.isNotEmpty) ...[
                      LibrarySortButton(
                        mode: snapshot.sortMode,
                        onSelected: (mode) => app.setLibrarySortMode(mode),
                      ),
                      const SizedBox(width: 4),
                    ],
                    if (snapshot.loading)
                      const SizedBox(
                        width: 11,
                        height: 11,
                        child: CircularProgressIndicator(strokeWidth: 1.4),
                      )
                    else if (snapshot.episodes.isNotEmpty)
                      Text(
                        query.isEmpty
                            ? '${snapshot.episodes.length}'
                            : '${filteredEpisodes.length}/${snapshot.episodes.length}',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.muted,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (snapshot.episodes.isNotEmpty) ...[
                LibrarySearchField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  onClear: () {
                    _searchController.clear();
                    setState(() {});
                  },
                ),
                const SizedBox(height: 6),
              ],
              Expanded(
                child: snapshot.episodes.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                        child: Text(
                          snapshot.error ??
                              (snapshot.loading ? '正在扫描任务…' : '暂无任务'),
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                            height: 1.6,
                          ),
                        ),
                      )
                    : filteredEpisodes.isEmpty
                    ? Padding(
                        padding: EdgeInsets.fromLTRB(8, 10, 8, 0),
                        child: Text(
                          '没有找到匹配的听力材料',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                            height: 1.6,
                          ),
                        ),
                      )
                    : Scrollbar(
                        controller: _scrollController,
                        child: canReorder
                            ? ReorderableListView.builder(
                                scrollController: _scrollController,
                                padding: EdgeInsets.zero,
                                buildDefaultDragHandles: false,
                                itemCount: recentEntries.length,
                                proxyDecorator: (child, index, animation) {
                                  return Material(
                                    color: AppColors.panel,
                                    elevation: 6,
                                    borderRadius: BorderRadius.circular(8),
                                    child: child,
                                  );
                                },
                                onReorderItem: (oldIndex, newIndex) =>
                                    _handleReorder(
                                      entries: recentEntries,
                                      groups: seriesGroups,
                                      oldIndex: oldIndex,
                                      newIndex: newIndex,
                                      enabled: canReorder,
                                      app: app,
                                    ),
                                itemBuilder: (context, index) =>
                                    _buildRecentItem(
                                      context: context,
                                      index: index,
                                      recentEntries: recentEntries,
                                      episodesBySeries: episodesBySeries,
                                      canReorder: true,
                                      app: app,
                                    ),
                              )
                            : ListView.builder(
                                controller: _scrollController,
                                padding: EdgeInsets.zero,
                                itemCount: recentEntries.length,
                                itemBuilder: (context, index) =>
                                    _buildRecentItem(
                                      context: context,
                                      index: index,
                                      recentEntries: recentEntries,
                                      episodesBySeries: episodesBySeries,
                                      canReorder: false,
                                      app: app,
                                    ),
                              ),
                      ),
              ),
            ] else
              const Spacer(),
            const SizedBox(height: 8),
            Divider(height: 1, color: AppColors.border),
            const SizedBox(height: 6),
            _footer(context, app),
          ],
        ),
      ),
    );
  }

  Widget _buildCollapsedRail(
    BuildContext context,
    AppView view,
    bool settingsOpen,
    AppState app,
  ) {
    final profileSelected = view == AppView.profile;
    return SizedBox(
      width: 64,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 14, 6, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Tooltip(
              message: '展开侧栏',
              child: IconButton(
                key: const ValueKey('sidebar-collapse-toggle'),
                onPressed: () => setState(() => _railCollapsed = false),
                icon: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: AppColors.inkSoft,
                ),
                constraints: const BoxConstraints.tightFor(
                  width: 36,
                  height: 36,
                ),
                padding: EdgeInsets.zero,
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  hoverColor: AppColors.hover,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            NavTile(
              key: const ValueKey('nav-overview'),
              icon: Icons.space_dashboard_outlined,
              label: '首页',
              compact: true,
              selected: view == AppView.overview,
              onTap: app.openOverview,
            ),
            const SizedBox(height: 8),
            Divider(height: 1, color: AppColors.border),
            const SizedBox(height: 8),
            NavTile(
              key: const ValueKey('nav-listening'),
              icon: Icons.headphones_outlined,
              label: '听力精听',
              compact: true,
              selected: view == AppView.home || view == AppView.study,
              onTap: app.openHome,
            ),
            const SizedBox(height: 4),
            NavTile(
              key: const ValueKey('nav-reading'),
              icon: Icons.menu_book_outlined,
              label: '文本阅读',
              compact: true,
              selected: view == AppView.reading,
              onTap: app.openReading,
            ),
            const SizedBox(height: 4),
            NavTile(
              key: const ValueKey('nav-practice'),
              icon: Icons.quiz_outlined,
              label: '题目练习',
              compact: true,
              selected: view == AppView.practice,
              onTap: app.openPractice,
            ),
            const Spacer(),
            Divider(height: 1, color: AppColors.border),
            const SizedBox(height: 8),
            FooterIcon(
              icon: Icons.person_outline,
              tooltip: '学习档案',
              selected: profileSelected,
              onTap: app.openProfile,
            ),
            const SizedBox(height: 4),
            FooterIcon(
              icon: Icons.help_outline,
              tooltip: '使用说明',
              onTap: () => showHelpDialog(context),
            ),
            const SizedBox(height: 4),
            FooterIcon(
              key: const ValueKey('sidebar-settings-button'),
              icon: Icons.settings_outlined,
              tooltip: '设置中心',
              shortcutKeys: const ['Ctrl', ','],
              selected: settingsOpen,
              onTap: app.openSettings,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentItem({
    required BuildContext context,
    required int index,
    required List<RecentEntry> recentEntries,
    required Map<String, List<Episode>> episodesBySeries,
    required bool canReorder,
    required AppState app,
  }) {
    final entry = recentEntries[index];
    if (entry.isFolder) {
      final groupEpisodes = episodesBySeries[entry.series] ?? const <Episode>[];
      return Listener(
        key: ValueKey('series-folder-${entry.series}'),
        onPointerDown: (event) {
          if ((event.buttons & kSecondaryMouseButton) != 0) {
            _showSeriesMenu(groupEpisodes, event.position);
          }
        },
        child: Padding(
          padding: EdgeInsets.only(bottom: entry.expanded ? 0 : 4),
          child: SeriesFolderTile(
            series: entry.series,
            count: entry.count,
            expanded: entry.expanded,
            onMorePressed: (position) => _showSeriesMenu(groupEpisodes, position),
            onTap: () {
              setState(() {
                if (entry.expanded) {
                  _collapsedSeries.add(entry.series);
                } else {
                  _collapsedSeries.remove(entry.series);
                }
                _collapsedVersion++;
              });
            },
          ),
        ),
      );
    }

    final episode = entry.episode!;
    final isLastOfGroup =
        index == recentEntries.length - 1 || recentEntries[index + 1].isFolder;
    return Listener(
      key: ValueKey('episode-row-${episode.dirPath}'),
      onPointerDown: (event) {
        if ((event.buttons & kSecondaryMouseButton) != 0) {
          _showEpisodeMenu(context, event.position, episode);
        }
      },
      child: Padding(
        padding: EdgeInsets.only(bottom: isLastOfGroup ? 4 : 0),
        child: Container(
          margin: const EdgeInsets.only(left: 15),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: AppColors.cardBorder)),
          ),
          child: EpisodeProgressTile(
            episode: episode,
            onMorePressed: canReorder
                ? null
                : (position) => _showEpisodeMenu(context, position, episode),
            trailing: canReorder
                ? Tooltip(
                    message: '拖动调整顺序',
                    child: ReorderableDragStartListener(
                      key: ValueKey('episode-drag-${episode.dirPath}'),
                      index: index,
                      child: Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(
                          Icons.drag_indicator,
                          size: 14,
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  )
                : null,
            onTap: () => app.openEpisode(episode),
          ),
        ),
      ),
    );
  }

  void _handleReorder({
    required List<RecentEntry> entries,
    required List<MapEntry<String, List<Episode>>> groups,
    required int oldIndex,
    required int newIndex,
    required bool enabled,
    required AppState app,
  }) {
    try {
      _applyReorder(
        entries: entries,
        groups: groups,
        oldIndex: oldIndex,
        newIndex: newIndex,
        enabled: enabled,
        app: app,
      );
    } catch (error, stack) {
      // 拖动期间如果列表刚好被刷新，索引可能失效；记录后忽略这次排序。
      AppLogger.write('Sidebar.reorder', error, stack);
    }
  }

  void _applyReorder({
    required List<RecentEntry> entries,
    required List<MapEntry<String, List<Episode>>> groups,
    required int oldIndex,
    required int newIndex,
    required bool enabled,
    required AppState app,
  }) {
    if (!enabled || oldIndex < 0 || oldIndex >= entries.length) return;
    final dragged = entries[oldIndex];
    final episode = dragged.episode;
    if (episode == null) return;

    final after = List<RecentEntry>.from(entries)..removeAt(oldIndex);
    final target = newIndex.clamp(0, after.length);

    final positions = <int>[];
    for (var i = 0; i < after.length; i++) {
      final entry = after[i];
      if (entry.episode != null && entry.series == dragged.series) {
        positions.add(i);
      }
    }
    if (positions.isEmpty) return;

    final insertion = target.clamp(positions.first, positions.last + 1);
    final newLocal = positions.where((index) => index < insertion).length;

    MapEntry<String, List<Episode>>? group;
    for (final candidate in groups) {
      if (candidate.key == dragged.series) {
        group = candidate;
        break;
      }
    }
    if (group == null) return;
    final current = List<Episode>.from(group.value);
    final oldLocal = current.indexWhere(
      (item) => item.dirPath == episode.dirPath,
    );
    if (oldLocal < 0 || newLocal == oldLocal) return;

    final moved = current.removeAt(oldLocal);
    current.insert(newLocal.clamp(0, current.length), moved);
    app.setCustomEpisodeOrder(
      dragged.series,
      current.map((item) => item.dirPath).toList(growable: false),
    );
  }

  Future<void> _showEpisodeMenu(
    BuildContext context,
    Offset globalPosition,
    Episode episode,
  ) async {
    final overlay = Overlay.of(context).context.findRenderObject();
    if (overlay is! RenderBox) return;
    final local = overlay.globalToLocal(globalPosition);
    final position = RelativeRect.fromLTRB(
      local.dx,
      local.dy,
      overlay.size.width - local.dx,
      overlay.size.height - local.dy,
    );

    final action = await showMenu<String>(
      context: context,
      position: position,
      color: AppColors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: AppColors.border),
      ),
      constraints: const BoxConstraints(minWidth: 210),
      items: [
        PopupMenuItem<String>(
          value: 'folder',
          height: 38,
          child: Row(
            children: [
              Icon(Icons.folder_open, size: 15, color: AppColors.inkSoft),
              SizedBox(width: 8),
              Text(
                '打开文件夹所在位置',
                style: TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
              ),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'rename',
          height: 38,
          child: Row(
            children: [
              Icon(
                Icons.drive_file_rename_outline,
                size: 15,
                color: AppColors.inkSoft,
              ),
              SizedBox(width: 8),
              Text(
                '重命名',
                style: TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
              ),
            ],
          ),
        ),
        PopupMenuDivider(height: 1, color: AppColors.cardBorder),
        PopupMenuItem<String>(
          value: 'delete',
          height: 38,
          child: Row(
            children: [
              Icon(Icons.delete_outline, size: 15, color: AppColors.danger),
              SizedBox(width: 8),
              Text(
                '删除',
                style: TextStyle(fontSize: 12.5, color: AppColors.danger),
              ),
            ],
          ),
        ),
      ],
    );

    if (!mounted) return;
    switch (action) {
      case 'folder':
        openInExplorer(episode.dirPath);
      case 'rename':
        await _renameEpisode(episode);
      case 'delete':
        await _deleteEpisode(episode);
    }
  }

  Future<void> _showSeriesMenu(
    List<Episode> group,
    Offset globalPosition,
  ) async {
    final overlay = Overlay.of(context).context.findRenderObject();
    if (overlay is! RenderBox) return;
    final local = overlay.globalToLocal(globalPosition);
    final position = RelativeRect.fromLTRB(
      local.dx,
      local.dy,
      overlay.size.width - local.dx,
      overlay.size.height - local.dy,
    );

    final action = await showMenu<String>(
      context: context,
      position: position,
      color: AppColors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: AppColors.border),
      ),
      constraints: const BoxConstraints(minWidth: 210),
      items: [
        PopupMenuItem<String>(
          value: 'folder',
          height: 38,
          child: Row(
            children: [
              Icon(Icons.folder_open, size: 15, color: AppColors.inkSoft),
              SizedBox(width: 8),
              Text(
                '打开文件夹所在位置',
                style: TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
              ),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'rename',
          height: 38,
          child: Row(
            children: [
              Icon(
                Icons.drive_file_rename_outline,
                size: 15,
                color: AppColors.inkSoft,
              ),
              SizedBox(width: 8),
              Text(
                '重命名',
                style: TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
              ),
            ],
          ),
        ),
        PopupMenuDivider(height: 1, color: AppColors.cardBorder),
        PopupMenuItem<String>(
          value: 'delete',
          height: 38,
          child: Row(
            children: [
              Icon(Icons.delete_outline, size: 15, color: AppColors.danger),
              SizedBox(width: 8),
              Text(
                '删除整个系列',
                style: TextStyle(fontSize: 12.5, color: AppColors.danger),
              ),
            ],
          ),
        ),
      ],
    );

    if (!mounted) return;
    switch (action) {
      case 'folder':
        openInExplorer(context.read<AppState>().seriesDirectoryOf(group.first));
      case 'rename':
        await _renameSeries(group);
      case 'delete':
        await _deleteSeries(group);
    }
  }

  Future<void> _renameSeries(List<Episode> group) async {
    final app = context.read<AppState>();
    final renamed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.16),
      builder: (_) => RenameFolderDialog(
        title: '重命名系列文件夹',
        description: '会修改磁盘上的系列文件夹名称，里面的所有分集都会随目录一起更新。',
        initialName: group.first.series,
        onRename: (name) => app.renameSeries(group, name),
      ),
    );
    if (renamed != true || !mounted) return;
    _showRenamedSnack();
  }

  Future<void> _deleteSeries(List<Episode> group) async {
    final series = group.first.series;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.panel,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            '删除整个系列？',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          content: Text(
            '「$series」整个文件夹都会被移到 Windows 回收站。\n\n'
            '该目录下的所有分集、音频和字幕都会一起删除；'
            '之后可以从回收站恢复。',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.7,
              color: AppColors.inkSoft,
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.inkSoft,
                textStyle: const TextStyle(fontSize: 12),
              ),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.danger,
                foregroundColor: AppColors.onAccent,
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                textStyle: const TextStyle(fontSize: 12),
              ),
              child: const Text('删除整个系列'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    final error = await context.read<AppState>().deleteSeries(group);
    if (!mounted) return;

    _showDeleteResultSnack(error, entireSeries: true);
  }

  Future<void> _renameEpisode(Episode episode) async {
    final app = context.read<AppState>();
    final renamed = await showDialog<bool>(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.16),
      builder: (_) => RenameFolderDialog(
        title: '重命名听力材料',
        description: '会同时修改磁盘上的文件夹名称，精听标题也会随之更新。',
        initialName: episode.folder,
        onRename: (name) => app.renameEpisode(episode, name),
      ),
    );
    if (renamed != true || !mounted) return;
    _showRenamedSnack();
  }

  void _showRenamedSnack() {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('已重命名。'),
          duration: Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _deleteEpisode(Episode episode) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.panel,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: Text(
            '移到回收站？',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          content: Text(
            '「${episode.title}」的文件夹会被移到 Windows 回收站，'
            '以后可以从回收站恢复。',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.7,
              color: AppColors.inkSoft,
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.inkSoft,
                textStyle: const TextStyle(fontSize: 12),
              ),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.danger,
                foregroundColor: AppColors.onAccent,
                minimumSize: const Size(0, 34),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                textStyle: const TextStyle(fontSize: 12),
              ),
              child: const Text('移到回收站'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    final error = await context.read<AppState>().deleteEpisode(episode);
    if (!mounted) return;

    _showDeleteResultSnack(error, entireSeries: false);
  }

  void _showDeleteResultSnack(String? error, {required bool entireSeries}) {
    final success = error == null;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const ValueKey('delete-feedback-snackbar'),
          backgroundColor: AppColors.panel,
          width: 420,
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          elevation: 8,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: AppColors.border),
          ),
          duration: Duration(seconds: success ? 3 : 5),
          behavior: SnackBarBehavior.floating,
          showCloseIcon: true,
          closeIconColor: AppColors.muted,
          content: Row(
            children: [
              Container(
                key: ValueKey(
                  success ? 'delete-success-icon' : 'delete-error-icon',
                ),
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: success ? AppColors.greenSoft : AppColors.dangerSoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  success ? Icons.delete_outline : Icons.error_outline,
                  size: 18,
                  color: success ? AppColors.greenDeep : AppColors.danger,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      success ? (entireSeries ? '系列已移到回收站' : '已移到回收站') : '删除失败',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.25,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      success ? '可从 Windows 回收站恢复' : ellipsize(error, 90),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.45,
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
  }

  Widget _brand() {
    return Row(
      children: [
        const BrandMark(size: 30),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            'English-learn',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
        ),
        Tooltip(
          message: '收起侧栏',
          child: IconButton(
            key: const ValueKey('sidebar-collapse-toggle'),
            onPressed: () => setState(() => _railCollapsed = true),
            icon: Icon(
              Icons.chevron_left_rounded,
              size: 17,
              color: AppColors.muted,
            ),
            constraints: const BoxConstraints.tightFor(width: 28, height: 28),
            padding: EdgeInsets.zero,
            style: IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              hoverColor: AppColors.hover,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(7),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _footer(BuildContext context, AppState app) {
    final profileSelected = app.view == AppView.profile;
    return Row(
      children: [
        Expanded(
          child: Semantics(
            button: true,
            selected: profileSelected,
            label: '学习档案',
            child: Tooltip(
              message: '学习档案',
              child: Material(
                color: profileSelected
                    ? AppColors.navActive
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  hoverColor: AppColors.hover,
                  onTap: app.openProfile,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 5,
                    ),
                    child: Row(
                      children: [
                        ExcludeSemantics(
                          child: Container(
                            width: 22,
                            height: 22,
                            decoration: BoxDecoration(
                              color: AppColors.greenBorder,
                              shape: BoxShape.circle,
                              border: profileSelected
                                  ? Border.all(
                                      color: AppColors.greenDeep.withValues(
                                        alpha: 0.45,
                                      ),
                                    )
                                  : null,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              'E',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.greenDeep,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'English-learn',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: profileSelected
                                  ? AppColors.ink
                                  : AppColors.inkSoft,
                              fontWeight: profileSelected
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 4),
        FooterIcon(
          icon: Icons.help_outline,
          tooltip: '使用说明',
          onTap: () => showHelpDialog(context),
        ),
        const SizedBox(width: 2),
        FooterIcon(
          key: const ValueKey('sidebar-settings-button'),
          icon: Icons.settings_outlined,
          tooltip: '设置中心',
          shortcutKeys: const ['Ctrl', ','],
          selected: app.settingsOpen,
          onTap: app.openSettings,
        ),
      ],
    );
  }
}
