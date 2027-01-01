import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../library_sorting.dart';
import '../reading/presentation/recent_reading_sidebar.dart';
import '../models.dart';
import '../services/account_sync_controller.dart';
import '../services/app_logger.dart';
import '../services/update_controller.dart';
import '../services/update_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../utils.dart';
import 'account_avatar.dart';
import 'command_palette_dialog.dart';
import 'dialogs.dart';
import 'sidebar_widgets.dart';
import 'ui_primitives.dart';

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
  bool _deleting = false;
  bool _profileFocused = false;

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
            bool sidebarCollapsed,
            List<Episode> episodes,
            bool loading,
            String? error,
            LibrarySortMode sortMode,
            Map<String, List<String>> episodeOrder,
            TaskPhase phase,
            int stepIndex,
            String? taskTitle,
            bool taskIsLocal,
            int queuedCount,
          })
        >(
          (app) => (
            view: app.view,
            settingsOpen: app.settingsOpen,
            sidebarCollapsed: app.preferences.sidebarCollapsed,
            episodes: app.episodes,
            loading: app.libraryLoading,
            error: app.libraryError,
            sortMode: app.libraryView.sortMode,
            episodeOrder: app.libraryView.episodeOrder,
            phase: app.phase,
            stepIndex: app.stepIndex,
            taskTitle: app.taskTitle,
            taskIsLocal: app.taskIsLocal,
            queuedCount: app.taskQueue.length,
          ),
        );
    final app = context.read<AppState>();
    final availableUpdate = context.select<UpdateController?, UpdateInfo?>(
      (u) => u?.availableUpdate,
    );
    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final showLibrary =
        snapshot.view == AppView.home || snapshot.view == AppView.study;
    final isReading = snapshot.view == AppView.reading;
    final showBackgroundTask =
        snapshot.phase != TaskPhase.idle && snapshot.view != AppView.home;
    final query = showLibrary
        ? _searchController.text.trim().toLowerCase()
        : '';
    if (showLibrary && !snapshot.sidebarCollapsed) {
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

    return AnimatedContainer(
      duration: disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 170),
      curve: Curves.easeOutCubic,
      width: snapshot.sidebarCollapsed ? 64 : 268,
      child: ClipRect(
        child: LayoutBuilder(
          builder: (context, constraints) {
            if (snapshot.sidebarCollapsed || constraints.maxWidth < 210) {
              return _buildCollapsedRail(
                context,
                snapshot.view,
                snapshot.settingsOpen,
                app,
                showBackgroundTask: showBackgroundTask,
                phase: snapshot.phase,
                stepIndex: snapshot.stepIndex,
                taskIsLocal: snapshot.taskIsLocal,
                queuedCount: snapshot.queuedCount,
                availableUpdate: availableUpdate,
              );
            }
            return Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: NavTile(
                          key: const ValueKey('nav-overview'),
                          icon: Icons.space_dashboard_outlined,
                          label: '首页',
                          selected: snapshot.view == AppView.overview,
                          onTap: app.openOverview,
                        ),
                      ),
                      const SizedBox(width: 4),
                      _collapseButton(app),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _commandPaletteButton(context),
                  const SizedBox(height: 12),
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
                    Divider(height: 1, color: context.palette.border),
                    const SizedBox(height: 12),
                    const Expanded(child: RecentReadingSidebar()),
                  ] else if (showLibrary) ...[
                    const SizedBox(height: 14),
                    Divider(height: 1, color: context.palette.border),
                    const SizedBox(height: 12),
                    SectionLabel(
                      '最近精听',
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (snapshot.episodes.isNotEmpty) ...[
                            LibrarySortButton(
                              mode: snapshot.sortMode,
                              onSelected: (mode) =>
                                  app.setLibrarySortMode(mode),
                            ),
                            const SizedBox(width: 4),
                          ],
                          if (snapshot.loading || _deleting)
                            const SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(
                                strokeWidth: 1.5,
                              ),
                            )
                          else if (snapshot.episodes.isNotEmpty)
                            Text(
                              query.isEmpty
                                  ? '${snapshot.episodes.length}'
                                  : '${filteredEpisodes.length}/${snapshot.episodes.length}',
                              style: TextStyle(
                                fontSize: 11,
                                color: context.palette.muted,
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
                                  fontSize: 12.5,
                                  color: context.palette.muted,
                                  height: 1.6,
                                ),
                              ),
                            )
                          : filteredEpisodes.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
                              child: Text(
                                '没有找到匹配的听力材料',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: context.palette.muted,
                                  height: 1.6,
                                ),
                              ),
                            )
                          : canReorder
                          ? ReorderableListView.builder(
                              scrollController: _scrollController,
                              padding: EdgeInsets.zero,
                              buildDefaultDragHandles: false,
                              itemCount: recentEntries.length,
                              proxyDecorator: (child, index, animation) {
                                return Material(
                                  color: context.palette.panel,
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
                              itemBuilder: (context, index) => _buildRecentItem(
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
                              itemBuilder: (context, index) => _buildRecentItem(
                                context: context,
                                index: index,
                                recentEntries: recentEntries,
                                episodesBySeries: episodesBySeries,
                                canReorder: false,
                                app: app,
                              ),
                            ),
                    ),
                  ] else
                    const Spacer(),
                  if (showBackgroundTask) ...[
                    const SizedBox(height: 8),
                    _BackgroundTaskBanner(
                      phase: snapshot.phase,
                      stepIndex: snapshot.stepIndex,
                      taskTitle: snapshot.taskTitle,
                      taskIsLocal: snapshot.taskIsLocal,
                      queuedCount: snapshot.queuedCount,
                      onTap: app.openHome,
                    ),
                  ],
                  const SizedBox(height: 8),
                  Divider(height: 1, color: context.palette.border),
                  const SizedBox(height: 6),
                  _footer(context, app, availableUpdate: availableUpdate),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildCollapsedRail(
    BuildContext context,
    AppView view,
    bool settingsOpen,
    AppState app, {
    required bool showBackgroundTask,
    required TaskPhase phase,
    required int stepIndex,
    required bool taskIsLocal,
    required int queuedCount,
    UpdateInfo? availableUpdate,
  }) {
    final profileSelected = view == AppView.profile;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          AppIconButton(
            key: const ValueKey('sidebar-collapse-toggle'),
            icon: Icons.chevron_right_rounded,
            tooltip: '展开侧栏',
            size: AppControlSizes.iconButton,
            iconSize: 18,
            color: context.palette.inkSoft,
            onPressed: () => app.setSidebarCollapsed(false),
          ),
          const SizedBox(height: 6),
          AppIconButton(
            key: const ValueKey('sidebar-command-palette-button'),
            icon: Icons.search_rounded,
            tooltip: '快速跳转 (Ctrl+K)',
            size: AppControlSizes.iconButton,
            iconSize: 18,
            color: context.palette.inkSoft,
            onPressed: () => showCommandPalette(context),
          ),
          const SizedBox(height: 8),
          NavTile(
            key: const ValueKey('nav-overview'),
            icon: Icons.space_dashboard_outlined,
            label: '首页',
            compact: true,
            selected: view == AppView.overview,
            onTap: app.openOverview,
          ),
          const SizedBox(height: 8),
          Divider(height: 1, color: context.palette.border),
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
          if (showBackgroundTask) ...[
            _CollapsedTaskIndicator(
              phase: phase,
              stepIndex: stepIndex,
              taskIsLocal: taskIsLocal,
              queuedCount: queuedCount,
              onTap: app.openHome,
            ),
            const SizedBox(height: 8),
          ],
          Divider(height: 1, color: context.palette.border),
          const SizedBox(height: 8),
          _collapsedAccountButton(context, app, profileSelected),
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
            tooltip: availableUpdate != null
                ? '设置中心 · 发现新版本 v${availableUpdate.version}'
                : '设置中心',
            shortcutKeys: const ['Ctrl', ','],
            selected: settingsOpen,
            showBadge: availableUpdate != null,
            onTap: app.openSettings,
          ),
        ],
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
            border: Border(left: BorderSide(color: context.palette.cardBorder)),
          ),
          child: EpisodeProgressTile(
            episode: episode,
            onMorePressed: (position) =>
                _showEpisodeMenu(context, position, episode),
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
                          color: context.palette.muted,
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
      color: context.palette.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: context.palette.border),
      ),
      constraints: const BoxConstraints(minWidth: 210),
      items: [
        PopupMenuItem<String>(
          value: 'folder',
          height: 38,
          child: Row(
            children: [
              Icon(Icons.folder_open, size: 15, color: context.palette.inkSoft),
              SizedBox(width: 8),
              Text(
                '打开文件夹所在位置',
                style: TextStyle(fontSize: 12.5, color: context.palette.inkSoft),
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
                color: context.palette.inkSoft,
              ),
              SizedBox(width: 8),
              Text(
                '重命名',
                style: TextStyle(fontSize: 12.5, color: context.palette.inkSoft),
              ),
            ],
          ),
        ),
        PopupMenuDivider(height: 1, color: context.palette.cardBorder),
        PopupMenuItem<String>(
          value: 'delete',
          enabled: !_deleting,
          height: 38,
          child: Row(
            children: [
              Icon(
                Icons.delete_outline,
                size: 15,
                color: _deleting ? context.palette.muted : context.palette.danger,
              ),
              const SizedBox(width: 8),
              Text(
                '删除',
                style: TextStyle(
                  fontSize: 12.5,
                  color: _deleting ? context.palette.muted : context.palette.danger,
                ),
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
      color: context.palette.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: context.palette.border),
      ),
      constraints: const BoxConstraints(minWidth: 210),
      items: [
        PopupMenuItem<String>(
          value: 'folder',
          height: 38,
          child: Row(
            children: [
              Icon(Icons.folder_open, size: 15, color: context.palette.inkSoft),
              SizedBox(width: 8),
              Text(
                '打开文件夹所在位置',
                style: TextStyle(fontSize: 12.5, color: context.palette.inkSoft),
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
                color: context.palette.inkSoft,
              ),
              SizedBox(width: 8),
              Text(
                '重命名',
                style: TextStyle(fontSize: 12.5, color: context.palette.inkSoft),
              ),
            ],
          ),
        ),
        PopupMenuDivider(height: 1, color: context.palette.cardBorder),
        PopupMenuItem<String>(
          value: 'delete',
          enabled: !_deleting,
          height: 38,
          child: Row(
            children: [
              Icon(
                Icons.delete_outline,
                size: 15,
                color: _deleting ? context.palette.muted : context.palette.danger,
              ),
              const SizedBox(width: 8),
              Text(
                '删除整个系列',
                style: TextStyle(
                  fontSize: 12.5,
                  color: _deleting ? context.palette.muted : context.palette.danger,
                ),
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
      barrierColor: context.palette.dialogBarrier,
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
    if (_deleting) return;
    final app = context.read<AppState>();
    final series = group.first.series;
    final confirmed = await showAppConfirmDialog(
      context,
      title: '删除整个系列？',
      message:
          '「$series」整个文件夹都会被移到 Windows 回收站。\n\n'
          '该目录下的所有分集、音频和字幕都会一起删除；'
          '之后可以从回收站恢复。',
      confirmLabel: '删除整个系列',
      cancelLabel: '取消',
      danger: true,
      icon: Icons.delete_outline,
    );

    if (confirmed != true || !mounted) return;

    setState(() => _deleting = true);
    try {
      final error = await app.deleteSeries(group);
      if (!mounted) return;
      _showDeleteResultSnack(error, entireSeries: true);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  Future<void> _renameEpisode(Episode episode) async {
    final app = context.read<AppState>();
    final renamed = await showDialog<bool>(
      context: context,
      barrierColor: context.palette.dialogBarrier,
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
    if (_deleting) return;
    final app = context.read<AppState>();
    final confirmed = await showAppConfirmDialog(
      context,
      title: '移到回收站？',
      message:
          '「${episode.title}」的文件夹会被移到 Windows 回收站，'
          '以后可以从回收站恢复。',
      confirmLabel: '移到回收站',
      cancelLabel: '取消',
      danger: true,
      icon: Icons.delete_outline,
    );

    if (confirmed != true || !mounted) return;

    setState(() => _deleting = true);
    try {
      final error = await app.deleteEpisode(episode);
      if (!mounted) return;
      _showDeleteResultSnack(error, entireSeries: false);
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  void _showDeleteResultSnack(String? error, {required bool entireSeries}) {
    final success = error == null;
    final availableWidth = MediaQuery.sizeOf(context).width - 32;
    final snackWidth = math.min(420.0, math.max(240.0, availableWidth));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          key: const ValueKey('delete-feedback-snackbar'),
          backgroundColor: context.palette.panel,
          width: snackWidth,
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          elevation: 8,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: context.palette.border),
          ),
          duration: Duration(seconds: success ? 3 : 5),
          behavior: SnackBarBehavior.floating,
          showCloseIcon: true,
          closeIconColor: context.palette.muted,
          content: Row(
            children: [
              Container(
                key: ValueKey(
                  success ? 'delete-success-icon' : 'delete-error-icon',
                ),
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: success ? context.palette.greenSoft : context.palette.dangerSoft,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  success ? Icons.delete_outline : Icons.error_outline,
                  size: 18,
                  color: success ? context.palette.greenDeep : context.palette.danger,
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
                        color: context.palette.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      success ? '可从 Windows 回收站恢复' : ellipsize(error, 90),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.45,
                        color: context.palette.inkSoft,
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

  Widget _commandPaletteButton(BuildContext context) {
    return Semantics(
      button: true,
      label: '打开全局命令面板（快捷键 Ctrl+K）',
      child: Tooltip(
        message: '快速跳转与搜索 (Ctrl+K)',
        child: Material(
          color: context.palette.panelTint,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            key: const ValueKey('sidebar-command-palette-button'),
            borderRadius: BorderRadius.circular(10),
            splashFactory: NoSplash.splashFactory,
            hoverColor: context.palette.hover,
            onTap: () => showCommandPalette(context),
            child: Container(
              height: 34,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: context.palette.border),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.search_rounded,
                    size: 15,
                    color: context.palette.muted,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      '快速跳转…',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: context.palette.muted,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: context.palette.panel,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: context.palette.cardBorder),
                    ),
                    child: Text(
                      'Ctrl K',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: context.palette.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _collapseButton(AppState app) {
    return AppIconButton(
      key: const ValueKey('sidebar-collapse-toggle'),
      icon: Icons.chevron_left_rounded,
      tooltip: '收起侧栏',
      size: AppControlSizes.iconButtonCompact,
      iconSize: 18,
      color: context.palette.muted,
      onPressed: () => app.setSidebarCollapsed(true),
    );
  }

  Color? _accountStatusDot(AccountSyncController? account) {
    if (account == null) return null;
    return switch (account.syncState) {
      AccountSyncState.synced || AccountSyncState.syncing => context.palette.green,
      AccountSyncState.needsConfirm => context.palette.starActive,
      AccountSyncState.error => context.palette.danger,
      AccountSyncState.localOnly || AccountSyncState.paused => null,
    };
  }

  Widget _collapsedAccountButton(
    BuildContext context,
    AppState app,
    bool selected,
  ) {
    final account = context.watch<AccountSyncController?>();
    if (account == null) {
      return FooterIcon(
        key: const ValueKey('sidebar-profile-button'),
        icon: Icons.person_outline,
        tooltip: '学习档案',
        selected: selected,
        onTap: app.openProfile,
      );
    }
    return Semantics(
      button: true,
      selected: selected,
      label: '学习档案 · ${account.displayName}',
      child: Tooltip(
        message: '学习档案',
        child: Material(
          color: selected ? context.palette.navActive : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            key: const ValueKey('sidebar-profile-button'),
            borderRadius: BorderRadius.circular(10),
            splashFactory: NoSplash.splashFactory,
            hoverColor: context.palette.hover,
            onTap: app.openProfile,
            child: SizedBox(
              width: 38,
              height: 36,
              child: Center(
                child: AccountAvatar(
                  displayName: account.displayName,
                  colorIndex: account.profile.safeColorIndex,
                  imagePath: account.profile.avatarImagePath,
                  size: 26,
                  borderRadius: 8,
                  statusDotColor: _accountStatusDot(account),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _footer(
    BuildContext context,
    AppState app, {
    UpdateInfo? availableUpdate,
  }) {
    final profileSelected = app.view == AppView.profile;
    final account = context.watch<AccountSyncController?>();
    final displayName = account?.displayName ?? '学习档案';
    final (String? subtitle, Color subtitleColor) = account == null
        ? (null, context.palette.muted)
        : switch (account.syncState) {
            AccountSyncState.syncing => ('正在同步…', context.palette.greenDeep),
            AccountSyncState.synced => (
              '${account.handleLabel} · 已同步',
              context.palette.muted,
            ),
            AccountSyncState.paused => (
              '${account.handleLabel} · 手动同步',
              context.palette.muted,
            ),
            AccountSyncState.needsConfirm => (
              '${account.handleLabel} · 待确认',
              context.palette.starActive,
            ),
            AccountSyncState.error => (
              '${account.handleLabel} · 同步异常',
              context.palette.danger,
            ),
            AccountSyncState.localOnly => ('本地账号', context.palette.muted),
          };
    return Row(
      children: [
        Expanded(
          child: Semantics(
            button: true,
            selected: profileSelected,
            label: '学习档案 · $displayName',
            child: Tooltip(
              message: '学习档案',
              child: TactilePress(
                pressedScale: 0.98,
                child: Material(
                  color: profileSelected
                      ? context.palette.navActive
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadii.sm),
                  child: InkWell(
                    key: const ValueKey('sidebar-profile-button'),
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                    splashFactory: NoSplash.splashFactory,
                    hoverColor: context.palette.hover,
                    onTap: app.openProfile,
                    onFocusChange: (focused) {
                      if (_profileFocused != focused) {
                        setState(() => _profileFocused = focused);
                      }
                    },
                    child: DecoratedBox(
                      position: DecorationPosition.foreground,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadii.sm),
                        border: _profileFocused
                            ? Border.all(
                                color: context.palette.focusRing,
                                width: 2.0,
                              )
                            : null,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 40),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 5,
                          ),
                          child: Row(
                            children: [
                              ExcludeSemantics(
                                child: account != null
                                    ? AccountAvatar(
                                        displayName: displayName,
                                        colorIndex:
                                            account.profile.safeColorIndex,
                                        imagePath:
                                            account.profile.avatarImagePath,
                                        size: 28,
                                        borderRadius: 9,
                                        statusDotColor:
                                            _accountStatusDot(account),
                                      )
                                    : Container(
                                        width: 26,
                                        height: 26,
                                        decoration: BoxDecoration(
                                          color: profileSelected
                                              ? context.palette.greenSoft
                                              : context.palette.panelTint,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                            color: profileSelected
                                                ? context.palette.greenDeep
                                                      .withValues(alpha: 0.45)
                                                : context.palette.border,
                                          ),
                                        ),
                                        alignment: Alignment.center,
                                        child: Icon(
                                          Icons.person_outline,
                                          size: 14.5,
                                          color: profileSelected
                                              ? context.palette.greenDeep
                                              : context.palette.inkSoft,
                                        ),
                                      ),
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      displayName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        height: 1.2,
                                        color: profileSelected
                                            ? context.palette.ink
                                            : context.palette.inkSoft,
                                        fontWeight: profileSelected
                                            ? FontWeight.w600
                                            : FontWeight.w500,
                                      ),
                                    ),
                                    if (subtitle != null) ...[
                                      const SizedBox(height: 1),
                                      Text(
                                        subtitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          height: 1.2,
                                          color: subtitleColor,
                                        ),
                                      ),
                                    ],
                                  ],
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
          tooltip: availableUpdate != null
              ? '设置中心 · 发现新版本 v${availableUpdate.version}'
              : '设置中心',
          shortcutKeys: const ['Ctrl', ','],
          selected: app.settingsOpen,
          showBadge: availableUpdate != null,
          onTap: app.openSettings,
        ),
      ],
    );
  }
}

class _BackgroundTaskBanner extends StatelessWidget {
  const _BackgroundTaskBanner({
    required this.phase,
    required this.stepIndex,
    required this.taskTitle,
    required this.taskIsLocal,
    required this.queuedCount,
    required this.onTap,
  });

  final TaskPhase phase;
  final int stepIndex;
  final String? taskTitle;
  final bool taskIsLocal;
  final int queuedCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final steps = ['解析', taskIsLocal ? '提取' : '下载', '转写', '切句', '翻译'];
    final clampedStep = stepIndex.clamp(0, steps.length - 1);
    final queueSuffix = queuedCount > 0 ? ' · 排队 +$queuedCount' : '';
    final (
      Color bg,
      Color border,
      Color accent,
      String status,
      IconData icon,
    ) = switch (phase) {
      TaskPhase.running => (
        context.palette.greenSoft,
        context.palette.greenBorder,
        context.palette.greenDeep,
        '生成中 ${clampedStep + 1}/5 · ${steps[clampedStep]}$queueSuffix',
        Icons.graphic_eq,
      ),
      TaskPhase.success => (
        context.palette.greenSoft,
        context.palette.greenBorder,
        context.palette.greenDeep,
        '精听生成完成 · 点击查看',
        Icons.check_circle_outline,
      ),
      TaskPhase.failure => (
        context.palette.dangerSoft,
        context.palette.danger.withValues(alpha: 0.35),
        context.palette.danger,
        '精听生成失败 · 点击查看',
        Icons.error_outline,
      ),
      TaskPhase.stopped => (
        context.palette.panelTint,
        context.palette.border,
        context.palette.inkSoft,
        '精听任务已停止 · 点击查看',
        Icons.pause_circle_outline,
      ),
      TaskPhase.idle => (
        context.palette.panelTint,
        context.palette.border,
        context.palette.muted,
        '',
        Icons.circle,
      ),
    };

    return Semantics(
      button: true,
      label: '$status，点击返回精听生成进度',
      child: Tooltip(
        message: '返回查看精听生成进度',
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(AppRadii.sm),
          child: InkWell(
            key: const ValueKey('sidebar-background-task-banner'),
            borderRadius: BorderRadius.circular(AppRadii.sm),
            splashFactory: NoSplash.splashFactory,
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadii.sm),
                border: Border.all(color: border),
              ),
              child: Row(
                children: [
                  if (phase == TaskPhase.running)
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: accent,
                      ),
                    )
                  else
                    Icon(icon, size: 15, color: accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          status,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: accent,
                          ),
                        ),
                        if (taskTitle != null && taskTitle!.isNotEmpty)
                          Text(
                            taskTitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: context.palette.inkSoft,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, size: 14, color: accent),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CollapsedTaskIndicator extends StatelessWidget {
  const _CollapsedTaskIndicator({
    required this.phase,
    required this.stepIndex,
    required this.taskIsLocal,
    required this.queuedCount,
    required this.onTap,
  });

  final TaskPhase phase;
  final int stepIndex;
  final bool taskIsLocal;
  final int queuedCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final steps = ['解析', taskIsLocal ? '提取' : '下载', '转写', '切句', '翻译'];
    final clampedStep = stepIndex.clamp(0, steps.length - 1);
    final queueSuffix = queuedCount > 0 ? '（排队 +$queuedCount）' : '';
    final tooltip = switch (phase) {
      TaskPhase.running =>
        '生成中 ${clampedStep + 1}/5 · ${steps[clampedStep]}$queueSuffix',
      TaskPhase.success => '精听生成完成 · 点击查看',
      TaskPhase.failure => '精听生成失败 · 点击查看',
      TaskPhase.stopped => '精听任务已停止 · 点击查看',
      TaskPhase.idle => '',
    };
    final accent = phase == TaskPhase.failure
        ? context.palette.danger
        : context.palette.greenDeep;
    final bg = phase == TaskPhase.failure
        ? context.palette.dangerSoft
        : context.palette.greenSoft;

    return Tooltip(
      message: tooltip,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          key: const ValueKey('sidebar-background-task-banner'),
          borderRadius: BorderRadius.circular(9),
          onTap: onTap,
          child: SizedBox(
            width: 38,
            height: 36,
            child: Center(
              child: phase == TaskPhase.running
                  ? SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.8,
                        color: accent,
                      ),
                    )
                  : Icon(
                      phase == TaskPhase.failure
                          ? Icons.error_outline
                          : phase == TaskPhase.success
                          ? Icons.check_circle_outline
                          : Icons.pause_circle_outline,
                      size: 16,
                      color: accent,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
