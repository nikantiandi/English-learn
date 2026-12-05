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

  List<Episode>? _cachedEpisodes;
  LibrarySortMode? _cachedSortMode;
  Map<String, List<String>>? _cachedEpisodeOrder;
  String? _cachedQuery;
  int _cachedCollapsedVersion = -1;
  List<Episode> _cachedFiltered = const [];
  List<MapEntry<String, List<Episode>>> _cachedSeriesGroups = const [];
  Map<String, List<Episode>> _cachedEpisodesBySeries = const {};
  List<_RecentEntry> _cachedRecentEntries = const [];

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
    final recentEntries = <_RecentEntry>[];
    for (final group in _cachedSeriesGroups) {
      final expanded = !_collapsedSeries.contains(group.key);
      recentEntries.add(
        _RecentEntry.folder(group.key, group.value.length, expanded),
      );
      if (expanded) {
        for (final episode in group.value) {
          recentEntries.add(_RecentEntry.episode(group.key, episode));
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
            List<Episode> episodes,
            bool loading,
            String? error,
            LibrarySortMode sortMode,
            Map<String, List<String>> episodeOrder,
          })
        >(
          (app) => (
            view: app.view,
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
        : const <_RecentEntry>[];
    final canReorder =
        snapshot.sortMode == LibrarySortMode.custom && query.isEmpty;
    return SizedBox(
      width: 268,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _brand(),
            const SizedBox(height: 14),
            _NavTile(
              key: const ValueKey('nav-overview'),
              icon: Icons.space_dashboard_outlined,
              label: '首页',
              selected: snapshot.view == AppView.overview,
              onTap: app.openOverview,
            ),
            const SizedBox(height: 16),
            const _SectionLabel('学习'),
            const SizedBox(height: 5),
            _NavTile(
              key: const ValueKey('nav-listening'),
              icon: Icons.headphones_outlined,
              label: '听力精听',
              selected:
                  snapshot.view == AppView.home ||
                  snapshot.view == AppView.study,
              onTap: app.openHome,
            ),
            const SizedBox(height: 2),
            _NavTile(
              key: const ValueKey('nav-reading'),
              icon: Icons.menu_book_outlined,
              label: '文本阅读',
              selected: snapshot.view == AppView.reading,
              onTap: app.openReading,
            ),
            const SizedBox(height: 2),
            _NavTile(
              key: const ValueKey('nav-practice'),
              icon: Icons.quiz_outlined,
              label: '题目练习',
              selected: snapshot.view == AppView.practice,
              onTap: app.openPractice,
            ),
            if (isReading) ...[
              const SizedBox(height: 20),
              const Expanded(child: RecentReadingSidebar()),
            ] else if (showLibrary) ...[
              const SizedBox(height: 20),
              _SectionLabel(
                '最近精听',
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (snapshot.episodes.isNotEmpty) ...[
                      _LibrarySortButton(
                        mode: snapshot.sortMode,
                        onSelected: (mode) => app.setLibrarySortMode(mode),
                      ),
                      const SizedBox(width: 2),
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
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: AppColors.muted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (snapshot.episodes.isNotEmpty) ...[
                _LibrarySearchField(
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
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.muted,
                            height: 1.6,
                          ),
                        ),
                      )
                    : filteredEpisodes.isEmpty
                    ? const Padding(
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
                                    color: Colors.white,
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
            _footer(context, app),
          ],
        ),
      ),
    );
  }

  Widget _buildRecentItem({
    required BuildContext context,
    required int index,
    required List<_RecentEntry> recentEntries,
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
          child: _SeriesFolderTile(
            series: entry.series,
            count: entry.count,
            expanded: entry.expanded,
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
          decoration: const BoxDecoration(
            border: Border(left: BorderSide(color: Color(0xFFE8E5D3))),
          ),
          child: _EpisodeProgressTile(
            episode: episode,
            trailing: canReorder
                ? Tooltip(
                    message: '拖动调整顺序',
                    child: ReorderableDragStartListener(
                      key: ValueKey('episode-drag-${episode.dirPath}'),
                      index: index,
                      child: const Padding(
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
    required List<_RecentEntry> entries,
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
    required List<_RecentEntry> entries,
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

    final after = List<_RecentEntry>.from(entries)..removeAt(oldIndex);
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
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppColors.border),
      ),
      constraints: const BoxConstraints(minWidth: 210),
      items: const [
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
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppColors.border),
      ),
      constraints: const BoxConstraints(minWidth: 210),
      items: const [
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
      builder: (_) => _RenameFolderDialog(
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
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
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
            style: const TextStyle(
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
                foregroundColor: Colors.white,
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
      builder: (_) => _RenameFolderDialog(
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
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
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
            style: const TextStyle(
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
                foregroundColor: Colors.white,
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
            side: const BorderSide(color: AppColors.border),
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
                      style: const TextStyle(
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
                      style: const TextStyle(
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
        const Expanded(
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
      ],
    );
  }

  Widget _footer(BuildContext context, AppState app) {
    final profileSelected = app.view == AppView.profile;
    return Row(
      children: [
        Expanded(
          child: Tooltip(
            message: '学习档案',
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              hoverColor: AppColors.hover,
              onTap: app.openProfile,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: const Color(0xFFDDE4C8),
                        shape: BoxShape.circle,
                        border: profileSelected
                            ? Border.all(
                                color: AppColors.greenDeep.withValues(
                                  alpha: 0.35,
                                ),
                              )
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: const Text(
                        'E',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.greenDeep,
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
        _FooterIcon(
          icon: Icons.help_outline,
          tooltip: '使用说明',
          onTap: () => showHelpDialog(context),
        ),
        _FooterIcon(
          icon: Icons.settings_outlined,
          tooltip: '设置中心',
          selected: app.view == AppView.settings,
          onTap: app.openSettings,
        ),
      ],
    );
  }
}

class _LibrarySearchField extends StatelessWidget {
  const _LibrarySearchField({
    required this.controller,
    required this.onChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final hasText = controller.text.isNotEmpty;
    return Container(
      height: 30,
      padding: const EdgeInsets.only(left: 8, right: 3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.search, size: 14, color: AppColors.muted),
          const SizedBox(width: 5),
          Expanded(
            child: TextField(
              key: const ValueKey('library-search-field'),
              controller: controller,
              onChanged: onChanged,
              cursorColor: AppColors.greenDeep,
              cursorHeight: 12,
              style: const TextStyle(fontSize: 11.5, color: AppColors.ink),
              decoration: const InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: '搜索标题或来源',
                hintStyle: TextStyle(fontSize: 11.5, color: AppColors.muted),
              ),
            ),
          ),
          if (hasText)
            Tooltip(
              message: '清除搜索',
              child: InkWell(
                key: const ValueKey('library-search-clear'),
                borderRadius: BorderRadius.circular(5),
                onTap: onClear,
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.close, size: 12, color: AppColors.muted),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _RecentEntry {
  const _RecentEntry.folder(this.series, this.count, this.expanded)
    : episode = null;

  const _RecentEntry.episode(this.series, this.episode)
    : count = 0,
      expanded = true;

  final String series;
  final int count;
  final Episode? episode;
  final bool expanded;

  bool get isFolder => episode == null;
}

class _LibrarySortButton extends StatelessWidget {
  const _LibrarySortButton({required this.mode, required this.onSelected});

  final LibrarySortMode mode;
  final ValueChanged<LibrarySortMode> onSelected;

  static IconData _iconFor(LibrarySortMode mode) => switch (mode) {
    LibrarySortMode.time => Icons.schedule,
    LibrarySortMode.episode => Icons.format_list_numbered,
    LibrarySortMode.name => Icons.sort_by_alpha,
    LibrarySortMode.custom => Icons.drag_indicator,
  };

  Future<void> _openMenu(BuildContext context) async {
    final box = context.findRenderObject();
    final overlay = Overlay.of(
      context,
      rootOverlay: true,
    ).context.findRenderObject();
    if (box is! RenderBox || overlay is! RenderBox) return;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final position = RelativeRect.fromLTRB(
      topLeft.dx,
      topLeft.dy + box.size.height + 3,
      overlay.size.width - topLeft.dx - box.size.width,
      overlay.size.height - topLeft.dy - box.size.height - 3,
    );

    final selected = await showMenu<LibrarySortMode>(
      context: context,
      position: position,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppColors.border),
      ),
      constraints: const BoxConstraints(minWidth: 240),
      items: [
        for (final option in LibrarySortMode.values)
          PopupMenuItem<LibrarySortMode>(
            value: option,
            height: 46,
            child: Row(
              children: [
                Icon(
                  _iconFor(option),
                  size: 15,
                  color: option == mode
                      ? AppColors.greenDeep
                      : AppColors.inkSoft,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        option.label,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: option == mode
                              ? AppColors.ink
                              : AppColors.inkSoft,
                          fontWeight: option == mode
                              ? FontWeight.w500
                              : FontWeight.w400,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        option.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (option == mode)
                  const Icon(Icons.check, size: 14, color: AppColors.greenDeep),
              ],
            ),
          ),
        const PopupMenuDivider(height: 1, color: AppColors.cardBorder),
        const PopupMenuItem<LibrarySortMode>(
          enabled: false,
          height: 30,
          child: Text(
            '自定义排序下可拖动分集右侧手柄',
            style: TextStyle(fontSize: 10, color: AppColors.muted),
          ),
        ),
      ],
    );
    if (selected != null) onSelected(selected);
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: '排序：${mode.label}',
      waitDuration: const Duration(milliseconds: 300),
      child: InkWell(
        key: const ValueKey('library-sort-button'),
        borderRadius: BorderRadius.circular(6),
        hoverColor: AppColors.hover,
        onTap: () => _openMenu(context),
        child: const Padding(
          padding: EdgeInsets.all(3),
          child: Icon(Icons.swap_vert, size: 14, color: AppColors.muted),
        ),
      ),
    );
  }
}

class _SeriesFolderTile extends StatelessWidget {
  const _SeriesFolderTile({
    required this.series,
    required this.count,
    required this.expanded,
    required this.onTap,
  });

  final String series;
  final int count;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        hoverColor: AppColors.hover,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Row(
            children: [
              AnimatedRotation(
                turns: expanded ? 0 : -0.25,
                duration: const Duration(milliseconds: 140),
                child: const Icon(
                  Icons.expand_more,
                  size: 14,
                  color: AppColors.muted,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                expanded ? Icons.folder_open : Icons.folder_outlined,
                size: 15,
                color: expanded ? AppColors.greenDeep : AppColors.muted,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  series,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.inkSoft,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '$count',
                style: const TextStyle(fontSize: 10, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text, {this.trailing});

  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          Text(
            text,
            style: const TextStyle(
              fontSize: 11,
              color: AppColors.muted,
              letterSpacing: 0.3,
            ),
          ),
          const Spacer(),
          ?trailing,
        ],
      ),
    );
  }
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.navActive : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        hoverColor: AppColors.hover,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
          child: Row(
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? AppColors.ink : AppColors.inkSoft,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    color: selected ? AppColors.ink : AppColors.inkSoft,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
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

class _EpisodeTile extends StatelessWidget {
  const _EpisodeTile({
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.progress,
    this.completed = false,
    this.trailing,
  });

  final bool selected;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final double? progress;
  final bool completed;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.navActive : Colors.transparent,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        hoverColor: AppColors.hover,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            children: [
              const Icon(
                Icons.description_outlined,
                size: 14,
                color: AppColors.muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.inkSoft,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppColors.muted,
                      ),
                    ),
                    if (progress != null) ...[
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: progress!.clamp(0.0, 1.0),
                          minHeight: 2,
                          backgroundColor: const Color(0xFFE7E4D3),
                          color: completed
                              ? AppColors.greenDeep
                              : AppColors.green,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 2), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

class _RenameFolderDialog extends StatefulWidget {
  const _RenameFolderDialog({
    required this.title,
    required this.description,
    required this.initialName,
    required this.onRename,
  });

  final String title;
  final String description;
  final String initialName;
  final Future<String?> Function(String name) onRename;

  @override
  State<_RenameFolderDialog> createState() => _RenameFolderDialogState();
}

class _RenameFolderDialogState extends State<_RenameFolderDialog> {
  late final TextEditingController _controller;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName)
      ..selection = TextSelection(
        baseOffset: 0,
        extentOffset: widget.initialName.length,
      );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '名称不能为空。');
      return;
    }
    if (name == widget.initialName) {
      Navigator.of(context).pop(false);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.onRename(name);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _saving = false;
        _error = error;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const ValueKey('rename-folder-dialog'),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        widget.title,
        style: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: AppColors.ink,
        ),
      ),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.description,
              style: const TextStyle(
                fontSize: 12.5,
                height: 1.7,
                color: AppColors.inkSoft,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('rename-folder-field'),
              controller: _controller,
              autofocus: true,
              enabled: !_saving,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              style: const TextStyle(fontSize: 13, color: AppColors.ink),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                prefixIcon: const Icon(
                  Icons.folder_outlined,
                  size: 16,
                  color: AppColors.muted,
                ),
                prefixIconConstraints: const BoxConstraints(minWidth: 34),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 11,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Color(0xFFE7E5D1)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Color(0xFFE7E5D1)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: AppColors.green),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(
                  fontSize: 11,
                  height: 1.5,
                  color: AppColors.danger,
                ),
              ),
            ],
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.inkSoft,
            textStyle: const TextStyle(fontSize: 12),
          ),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const ValueKey('rename-folder-save'),
          onPressed: _saving ? null : _save,
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.accent,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 34),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            textStyle: const TextStyle(fontSize: 12),
          ),
          child: Text(_saving ? '保存中…' : '保存'),
        ),
      ],
    );
  }
}

class _FooterIcon extends StatelessWidget {
  const _FooterIcon({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.selected = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: selected ? AppColors.navActive : Colors.transparent,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          hoverColor: AppColors.hover,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Icon(
              icon,
              size: 15,
              color: selected ? AppColors.ink : AppColors.inkSoft,
            ),
          ),
        ),
      ),
    );
  }
}

/// 仅订阅单集的选中态与进度展示字段，切集或每 5 秒落盘进度时只更新受影响的行，不重建整个侧栏。
class _EpisodeProgressTile extends StatelessWidget {
  const _EpisodeProgressTile({
    required this.episode,
    required this.trailing,
    required this.onTap,
  });

  final Episode episode;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final info = context
        .select<
          AppState,
          ({
            bool selected,
            bool hasStarted,
            bool completed,
            int progressPercent,
            double ratio,
            int starredCount,
          })
        >((app) {
          final selected =
              app.view == AppView.study &&
              app.activeEpisode?.dirPath == episode.dirPath;
          final progress = app.progressForEpisode(episode.dirPath);
          if (progress == null) {
            return (
              selected: selected,
              hasStarted: false,
              completed: false,
              progressPercent: 0,
              ratio: 0.0,
              starredCount: 0,
            );
          }
          return (
            selected: selected,
            hasStarted: progress.hasStarted,
            completed: progress.completed,
            progressPercent: progress.progressPercent,
            ratio: progress.hasStarted ? progress.progressRatio : 0.0,
            starredCount: progress.starredIndices.length,
          );
        });

    final subtitleParts = <String>[
      formatDateLabel(episode.updatedAt),
      if (info.completed)
        '已听完'
      else if (info.hasStarted && info.progressPercent > 0)
        '已听 ${info.progressPercent}%',
      if (info.starredCount > 0) '★${info.starredCount}',
    ];

    return _EpisodeTile(
      selected: info.selected,
      title: episode.title,
      subtitle: subtitleParts.join(' · '),
      progress: info.hasStarted ? info.ratio : null,
      completed: info.completed,
      trailing: trailing,
      onTap: onTap,
    );
  }
}
