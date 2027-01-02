import 'dart:async';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../application/reading_controller.dart';
import '../data/reading_backup.dart';
import '../domain/models.dart';
import '../domain/text_utils.dart';
import '../../theme.dart';
import '../../widgets/mascot_art.dart';
import '../../widgets/ui_primitives.dart';
import 'widgets/article_action_dialogs.dart';

enum _ArticleFilter {
  all('全部'),
  reading('在读'),
  completed('已读完'),
  annotated('有笔记');

  const _ArticleFilter(this.label);

  final String label;
}

enum _ArticleSort {
  recentRead('按最近阅读'),
  importedAt('导入时间'),
  wordCount('阅读词数'),
  difficulty('文章难度');

  const _ArticleSort(this.label);

  final String label;
}

enum _ArticleAction { rename, editContent, organize, delete }

enum _DataAction { clearAiCache, backup, restore, openDirectory }

class ArticleLibraryView extends StatefulWidget {
  const ArticleLibraryView({
    super.key,
    required this.onImport,
    required this.onDiscover,
    required this.onOpen,
  });

  final VoidCallback onImport;
  final VoidCallback onDiscover;
  final ValueChanged<ArticleListItem> onOpen;

  @override
  State<ArticleLibraryView> createState() => _ArticleLibraryViewState();
}

class _ArticleLibraryViewState extends State<ArticleLibraryView> {
  static const Duration _searchDebounceDuration = Duration(milliseconds: 160);

  final _searchController = TextEditingController();
  _ArticleFilter _filter = _ArticleFilter.all;
  _ArticleSort _sort = _ArticleSort.recentRead;
  ArticleDifficulty? _difficulty;
  String? _folderFilter;
  String? _tagFilter;
  bool _batchMode = false;
  final Set<String> _selectedArticleIds = {};

  Timer? _searchDebounce;
  int _searchRevision = 0;
  String _ftsQuery = '';
  Set<String>? _ftsMatchedIds;

  // 派生状态缓存：避免无关 UI 刷新重复遍历与排序文章列表。
  List<ArticleListItem>? _cachedMetaSource;
  List<String> _cachedFolders = const [];
  List<String> _cachedTags = const [];
  ArticleListItem? _cachedContinueItem;

  List<ArticleListItem>? _cachedFilterSource;
  String _cachedQuery = '';
  Set<String>? _cachedFtsIds;
  _ArticleFilter? _cachedFilter;
  _ArticleSort? _cachedSort;
  ArticleDifficulty? _cachedDifficulty;
  String? _cachedFolder;
  String? _cachedTag;
  List<ArticleListItem> _cachedFiltered = const [];

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String raw) {
    final normalized = raw.trim().toLowerCase();
    _searchDebounce?.cancel();
    _searchRevision++;
    if (normalized.isEmpty) {
      setState(() {
        _ftsQuery = '';
        _ftsMatchedIds = null;
      });
      return;
    }
    setState(() {});
    final revision = _searchRevision;
    _searchDebounce = Timer(_searchDebounceDuration, () {
      unawaited(_runFullTextSearch(normalized, revision));
    });
  }

  Future<void> _runFullTextSearch(String normalizedQuery, int revision) async {
    if (!mounted) return;
    final controller = context.read<ReadingController>();
    try {
      final matched = await controller.searchArticleIds(normalizedQuery);
      if (!mounted || revision != _searchRevision) return;
      setState(() {
        _ftsQuery = normalizedQuery;
        _ftsMatchedIds = matched;
      });
    } catch (_) {
      // 全正文查询异常时保留本地摘要匹配结果，不中断输入体验。
    }
  }

  void _refreshDerivedMetadata(List<ArticleListItem> articles) {
    if (identical(_cachedMetaSource, articles)) return;
    final hadPrevious = _cachedMetaSource != null;
    _cachedMetaSource = articles;
    _cachedFolders = {
      for (final item in articles)
        if (item.article.folder?.isNotEmpty == true) item.article.folder!,
    }.toList()..sort();
    _cachedTags = {
      for (final item in articles) ...item.article.tags,
    }.toList()..sort();
    _cachedContinueItem = articles
        .where((item) => item.isStarted && !item.isCompleted)
        .firstOrNull;
    final activeQuery = _searchController.text.trim().toLowerCase();
    if (hadPrevious && activeQuery.isNotEmpty) {
      final revision = ++_searchRevision;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        unawaited(_runFullTextSearch(activeQuery, revision));
      });
    }
  }

  List<ArticleListItem> _computeFiltered({
    required List<ArticleListItem> articles,
    required String query,
    required Set<String>? activeFtsIds,
    required String? effectiveFolder,
    required String? effectiveTag,
  }) {
    if (identical(_cachedFilterSource, articles) &&
        _cachedQuery == query &&
        identical(_cachedFtsIds, activeFtsIds) &&
        _cachedFilter == _filter &&
        _cachedSort == _sort &&
        _cachedDifficulty == _difficulty &&
        _cachedFolder == effectiveFolder &&
        _cachedTag == effectiveTag) {
      return _cachedFiltered;
    }
    final next =
        articles
            .where((item) {
              if (query.isNotEmpty) {
                if (activeFtsIds != null) {
                  if (!activeFtsIds.contains(item.article.id)) return false;
                } else if (!item.searchText.contains(query)) {
                  return false;
                }
              }
              if (_difficulty != null &&
                  item.article.difficulty != _difficulty) {
                return false;
              }
              if (effectiveFolder != null &&
                  item.article.folder != effectiveFolder) {
                return false;
              }
              if (effectiveTag != null &&
                  !item.article.tags.contains(effectiveTag)) {
                return false;
              }
              return switch (_filter) {
                _ArticleFilter.all => true,
                _ArticleFilter.reading => item.isStarted && !item.isCompleted,
                _ArticleFilter.completed => item.isCompleted,
                _ArticleFilter.annotated => item.annotationCount > 0,
              };
            })
            .toList(growable: false)
          ..sort((a, b) {
            return switch (_sort) {
              _ArticleSort.recentRead => b.lastReadAt.compareTo(a.lastReadAt),
              _ArticleSort.importedAt => b.article.createdAt.compareTo(
                a.article.createdAt,
              ),
              _ArticleSort.wordCount => b.article.wordCount.compareTo(
                a.article.wordCount,
              ),
              _ArticleSort.difficulty => b.article.difficulty.index.compareTo(
                a.article.difficulty.index,
              ),
            };
          });
    _cachedFilterSource = articles;
    _cachedQuery = query;
    _cachedFtsIds = activeFtsIds;
    _cachedFilter = _filter;
    _cachedSort = _sort;
    _cachedDifficulty = _difficulty;
    _cachedFolder = effectiveFolder;
    _cachedTag = effectiveTag;
    _cachedFiltered = next;
    return next;
  }

  @override
  Widget build(BuildContext context) {
    final articles = context.select<ReadingController, List<ArticleListItem>>(
      (c) => c.articles,
    );
    _refreshDerivedMetadata(articles);
    final query = _searchController.text.trim().toLowerCase();
    final activeFtsIds = query.isNotEmpty && _ftsQuery == query
        ? _ftsMatchedIds
        : null;
    final folders = _cachedFolders;
    final tags = _cachedTags;
    final effectiveFolder = folders.contains(_folderFilter)
        ? _folderFilter
        : null;
    final effectiveTag = tags.contains(_tagFilter) ? _tagFilter : null;
    final filtered = _computeFiltered(
      articles: articles,
      query: query,
      activeFtsIds: activeFtsIds,
      effectiveFolder: effectiveFolder,
      effectiveTag: effectiveTag,
    );
    final hasScopedFilters =
        _difficulty != null || effectiveFolder != null || effectiveTag != null;
    final continueItem = hasScopedFilters
        ? filtered
              .where((item) => item.isStarted && !item.isCompleted)
              .firstOrNull
        : _cachedContinueItem;

    final hasActiveFilters =
        _filter != _ArticleFilter.all ||
        _difficulty != null ||
        effectiveFolder != null ||
        effectiveTag != null ||
        query.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 14, 28, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _TodayReadingCardHost(),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final searchField = AppSearchField(
                controller: _searchController,
                hintText: '搜索标题或正文',
                onChanged: _onSearchChanged,
                focusRingColor: context.palette.focusRing,
              );
              final batchButton = AppButton(
                key: const ValueKey('reading-batch-mode'),
                label: _batchMode ? '完成批量' : '批量管理',
                icon: _batchMode ? Icons.check : Icons.checklist,
                variant: _batchMode
                    ? AppButtonVariant.primary
                    : AppButtonVariant.secondary,
                onPressed: _toggleBatchMode,
              );
              final dataMenu = PopupMenuButton<_DataAction>(
                tooltip: '数据管理',
                onOpened: () => unawaited(
                  context.read<ReadingController>().refreshAiCacheStats(),
                ),
                onSelected: _handleDataAction,
                itemBuilder: (context) {
                  final entries = context
                      .read<ReadingController>()
                      .aiCacheEntries;
                  return [
                    PopupMenuItem(
                      value: _DataAction.clearAiCache,
                      child: Text('清理 AI 缓存（$entries 条）'),
                    ),
                    const PopupMenuItem(
                      value: _DataAction.backup,
                      child: Text('备份阅读数据'),
                    ),
                    const PopupMenuItem(
                      value: _DataAction.restore,
                      child: Text('恢复阅读数据'),
                    ),
                    const PopupMenuItem(
                      value: _DataAction.openDirectory,
                      child: Text('打开数据目录'),
                    ),
                  ];
                },
                child: const AppDropdownTrigger(
                  label: '数据',
                  icon: Icons.dataset_outlined,
                  tooltip: '数据管理',
                ),
              );
              final recycleButton = AppButton(
                label: '回收站',
                icon: Icons.delete_outline,
                onPressed: _openRecycleBin,
              );
              final importButton = AppButton(
                label: '导入文章',
                icon: Icons.add,
                variant: AppButtonVariant.primary,
                onPressed: widget.onImport,
              );

              if (constraints.maxWidth < 680) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    searchField,
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        batchButton,
                        dataMenu,
                        recycleButton,
                        importButton,
                      ],
                    ),
                  ],
                );
              }

              return Row(
                children: [
                  Expanded(child: searchField),
                  const SizedBox(width: 10),
                  batchButton,
                  const SizedBox(width: 8),
                  dataMenu,
                  const SizedBox(width: 8),
                  recycleButton,
                  const SizedBox(width: 8),
                  importButton,
                ],
              );
            },
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final filter in _ArticleFilter.values)
                AppChoiceChip(
                  label: filter.label,
                  selected: _filter == filter,
                  onTap: () => setState(() => _filter = filter),
                ),
              _LibraryFilterMenu<ArticleDifficulty?>(
                key: const ValueKey('reading-filter-difficulty'),
                label: _difficulty?.label ?? '全部难度',
                tooltip: '按难度筛选',
                value: _difficulty,
                active: _difficulty != null,
                minWidth: 212,
                options: const [
                  _LibraryFilterOption<ArticleDifficulty?>(
                    value: null,
                    label: '全部难度',
                    dividerAfter: true,
                  ),
                  _LibraryFilterOption<ArticleDifficulty?>(
                    value: ArticleDifficulty.elementary,
                    label: '基础',
                    trailing: '四级基础',
                  ),
                  _LibraryFilterOption<ArticleDifficulty?>(
                    value: ArticleDifficulty.intermediate,
                    label: '中级',
                    trailing: '四级 / 六级',
                  ),
                  _LibraryFilterOption<ArticleDifficulty?>(
                    value: ArticleDifficulty.advanced,
                    label: '高级',
                    trailing: '六级 / 考研',
                  ),
                  _LibraryFilterOption<ArticleDifficulty?>(
                    value: ArticleDifficulty.expert,
                    label: '挑战',
                    trailing: '考研 / 雅思',
                    dividerAfter: true,
                  ),
                  _LibraryFilterOption<ArticleDifficulty?>(
                    value: ArticleDifficulty.unknown,
                    label: '难度待评估',
                  ),
                ],
                onChanged: (value) => setState(() => _difficulty = value),
              ),
              _LibraryFilterMenu<_ArticleSort>(
                key: const ValueKey('reading-filter-sort'),
                label: _sort.label,
                tooltip: '排序方式',
                value: _sort,
                minWidth: 164,
                options: [
                  for (final sort in _ArticleSort.values)
                    _LibraryFilterOption<_ArticleSort>(
                      value: sort,
                      label: sort.label,
                    ),
                ],
                onChanged: (value) => setState(() => _sort = value),
              ),
              if (folders.isNotEmpty || effectiveFolder != null)
                _LibraryFilterMenu<String?>(
                  key: const ValueKey('reading-filter-folder'),
                  label: effectiveFolder ?? '全部文件夹',
                  tooltip: '按文件夹筛选',
                  value: effectiveFolder,
                  active: effectiveFolder != null,
                  minWidth: 176,
                  options: [
                    const _LibraryFilterOption<String?>(
                      value: null,
                      label: '全部文件夹',
                      dividerAfter: true,
                    ),
                    for (final folder in folders)
                      _LibraryFilterOption<String?>(
                        value: folder,
                        label: folder,
                      ),
                  ],
                  onChanged: (value) => setState(() => _folderFilter = value),
                ),
              if (tags.isNotEmpty || effectiveTag != null)
                _LibraryFilterMenu<String?>(
                  key: const ValueKey('reading-filter-tag'),
                  label: effectiveTag ?? '全部标签',
                  tooltip: '按标签筛选',
                  value: effectiveTag,
                  active: effectiveTag != null,
                  minWidth: 168,
                  options: [
                    const _LibraryFilterOption<String?>(
                      value: null,
                      label: '全部标签',
                      dividerAfter: true,
                    ),
                    for (final tag in tags)
                      _LibraryFilterOption<String?>(
                        value: tag,
                        label: tag,
                      ),
                  ],
                  onChanged: (value) => setState(() => _tagFilter = value),
                ),
              if (hasActiveFilters)
                AppButton(
                  label: '重置筛选',
                  icon: Icons.filter_alt_off_outlined,
                  variant: AppButtonVariant.ghost,
                  size: AppButtonSize.compact,
                  foregroundColor: context.palette.greenDeep,
                  onPressed: () {
                    _searchDebounce?.cancel();
                    _searchRevision++;
                    _searchController.clear();
                    setState(() {
                      _ftsQuery = '';
                      _ftsMatchedIds = null;
                      _filter = _ArticleFilter.all;
                      _difficulty = null;
                      _folderFilter = null;
                      _tagFilter = null;
                    });
                  },
                ),
            ],
          ),
          if (_batchMode) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: context.palette.panelTint,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: context.palette.border),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '已选 ${_selectedArticleIds.length} 篇',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: context.palette.ink,
                    ),
                  ),
                  AppButton(
                    label: filtered.isNotEmpty &&
                            filtered.every(
                              (item) => _selectedArticleIds.contains(
                                item.article.id,
                              ),
                            )
                        ? '取消全选'
                        : '全选当前',
                    variant: AppButtonVariant.ghost,
                    size: AppButtonSize.compact,
                    onPressed: () => _toggleSelectAll(filtered),
                  ),
                  AppButton(
                    label: '移动文件夹',
                    icon: Icons.drive_file_move_outline,
                    variant: AppButtonVariant.secondary,
                    size: AppButtonSize.compact,
                    onPressed: _selectedArticleIds.isEmpty
                        ? null
                        : _batchMoveFolder,
                  ),
                  AppButton(
                    label: '添加标签',
                    icon: Icons.label_outline,
                    variant: AppButtonVariant.secondary,
                    size: AppButtonSize.compact,
                    onPressed: _selectedArticleIds.isEmpty
                        ? null
                        : _batchAddTags,
                  ),
                  AppButton(
                    label: '批量删除',
                    icon: Icons.delete_outline,
                    variant: AppButtonVariant.danger,
                    size: AppButtonSize.compact,
                    onPressed: _selectedArticleIds.isEmpty
                        ? null
                        : _batchDelete,
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (continueItem != null &&
              _filter == _ArticleFilter.all &&
              query.isEmpty) ...[
            _ContinueCard(
              item: continueItem,
              onOpen: () => widget.onOpen(continueItem),
            ),
            const SizedBox(height: 12),
          ],
          Expanded(
            child: filtered.isEmpty
                ? _EmptyState(
                    onImport: widget.onImport,
                    onDiscover: widget.onDiscover,
                    hasArticles: articles.isNotEmpty,
                  )
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final item = filtered[index];
                      return _ArticleCard(
                        item: item,
                        selectionMode: _batchMode,
                        selected: _selectedArticleIds.contains(item.article.id),
                        onToggleSelected: () =>
                            _toggleArticleSelected(item.article.id),
                        onOpen: () {
                          if (_batchMode) {
                            _toggleArticleSelected(item.article.id);
                          } else {
                            widget.onOpen(item);
                          }
                        },
                        onAction: (action) => _handleAction(
                          context,
                          context.read<ReadingController>(),
                          item,
                          action,
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _toggleBatchMode() {
    setState(() {
      _batchMode = !_batchMode;
      if (!_batchMode) _selectedArticleIds.clear();
    });
  }

  void _toggleArticleSelected(String articleId) {
    setState(() {
      if (!_selectedArticleIds.remove(articleId)) {
        _selectedArticleIds.add(articleId);
      }
    });
  }

  void _toggleSelectAll(List<ArticleListItem> items) {
    setState(() {
      final allSelected =
          items.isNotEmpty &&
          items.every((item) => _selectedArticleIds.contains(item.article.id));
      if (allSelected) {
        for (final item in items) {
          _selectedArticleIds.remove(item.article.id);
        }
      } else {
        _selectedArticleIds.addAll(items.map((item) => item.article.id));
      }
    });
  }

  Future<void> _batchDelete() async {
    final controller = context.read<ReadingController>();
    final articleIds = _selectedArticleIds.toList(growable: false);
    if (articleIds.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('批量删除文章？'),
        content: Text('选中的 ${articleIds.length} 篇文章将移至回收站，可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.palette.danger,
              foregroundColor: context.palette.onDanger,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('删除到回收站'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await controller.deleteArticles(articleIds);
      if (!mounted) return;
      setState(_selectedArticleIds.clear);
      final messenger = ScaffoldMessenger.of(context);
      messenger.clearSnackBars();
      messenger.removeCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          content: Text('已将 ${articleIds.length} 篇文章移至回收站'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
          persist: false,
          action: SnackBarAction(
            label: '撤销',
            onPressed: () =>
                unawaited(_restoreArticles(controller, articleIds)),
          ),
        ),
      );
    } catch (error) {
      _showError('批量删除失败：$error');
    }
  }

  Future<void> _restoreArticles(
    ReadingController controller,
    List<String> articleIds,
  ) async {
    try {
      await controller.restoreArticles(articleIds);
    } catch (error) {
      _showError('批量恢复失败：$error');
    }
  }

  Future<void> _batchMoveFolder() async {
    final controller = context.read<ReadingController>();
    final folder = await showDialog<String>(
      context: context,
      builder: (_) =>
          const _TextInputDialog(title: '移动至文件夹', hint: '输入文件夹名称，留空表示移出文件夹'),
    );
    if (folder == null || !mounted) return;
    try {
      await controller.organizeArticles(_selectedArticleIds, folder: folder);
      _showMessage('已移动 ${_selectedArticleIds.length} 篇文章。');
    } catch (error) {
      _showError('批量移动失败：$error');
    }
  }

  Future<void> _batchAddTags() async {
    final controller = context.read<ReadingController>();
    final rawTags = await showDialog<String>(
      context: context,
      builder: (_) =>
          const _TextInputDialog(title: '添加标签', hint: '使用逗号分隔，例如：考研, 环境, 精读'),
    );
    if (rawTags == null || !mounted) return;
    final tags = rawTags
        .split(RegExp(r'[,，]'))
        .map((tag) => tag.trim())
        .where((tag) => tag.isNotEmpty)
        .toList(growable: false);
    if (tags.isEmpty) {
      _showError('请至少输入一个标签。');
      return;
    }
    try {
      await controller.organizeArticles(
        _selectedArticleIds,
        tags: tags,
        appendTags: true,
      );
      _showMessage('已为 ${_selectedArticleIds.length} 篇文章添加标签。');
    } catch (error) {
      _showError('批量添加标签失败：$error');
    }
  }

  Future<void> _openRecycleBin() async {
    final controller = context.read<ReadingController>();
    try {
      await controller.loadDeletedArticles();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (_) => _RecycleBinDialog(controller: controller),
      );
    } catch (error) {
      _showError('打开回收站失败：$error');
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _handleDataAction(_DataAction action) async {
    final controller = context.read<ReadingController>();
    try {
      switch (action) {
        case _DataAction.clearAiCache:
          await _clearAiCache(controller);
        case _DataAction.backup:
          await _backupData(controller);
        case _DataAction.restore:
          await _restoreData(controller);
        case _DataAction.openDirectory:
          await controller.openDataDirectory();
      }
    } catch (error) {
      _showError('数据操作失败：$error');
    }
  }

  Future<void> _clearAiCache(ReadingController controller) async {
    if (controller.aiCacheEntries == 0) {
      _showMessage('AI 缓存已为空。');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('清理 AI 缓存？'),
        content: Text(
          '将删除 ${controller.aiCacheEntries} 条缓存，约 ${_formatBytes(controller.aiCacheBytes)}。文章、笔记与生词不会受影响。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('清理'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await controller.clearAiCache();
    _showMessage('AI 缓存已清理。');
  }

  Future<void> _backupData(ReadingController controller) async {
    final location = await getSaveLocation(
      confirmButtonText: '备份阅读数据',
      suggestedName:
          'reading-backup-${DateTime.now().millisecondsSinceEpoch}.json',
      acceptedTypeGroups: const [
        XTypeGroup(label: 'JSON 备份', extensions: ['json']),
      ],
    );
    if (location == null || !mounted) return;
    final raw = await controller.exportAllData();
    await File(location.path).writeAsString(raw, flush: true);
    _showMessage('阅读数据已备份到 ${location.path}');
  }

  Future<void> _restoreData(ReadingController controller) async {
    final file = await openFile(
      acceptedTypeGroups: const [
        XTypeGroup(label: 'JSON 备份', extensions: ['json']),
      ],
    );
    if (file == null || !mounted) return;
    if (await file.length() > ReadingBackupDocument.maxBytes) {
      _showError('备份文件超过 100MB，无法导入。');
      return;
    }
    final raw = await file.readAsString();
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('恢复阅读数据？'),
        content: const Text('恢复会替换当前文章、进度、标注、生词、订阅源、设置与统计。建议先备份当前数据。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('确认恢复'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await controller.importAllData(raw);
    _showMessage('阅读数据已恢复。');
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  Future<void> _handleAction(
    BuildContext context,
    ReadingController controller,
    ArticleListItem item,
    _ArticleAction action,
  ) async {
    switch (action) {
      case _ArticleAction.delete:
        await showDeleteArticleDialog(context, controller, item);
      case _ArticleAction.rename:
      case _ArticleAction.organize:
        await showEditArticleMetadataDialog(context, controller, item);
      case _ArticleAction.editContent:
        await showEditArticleContentDialog(context, controller, item);
    }
  }
}

class _TextInputDialog extends StatefulWidget {
  const _TextInputDialog({required this.title, required this.hint});

  final String title;
  final String hint;

  @override
  State<_TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<_TextInputDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: InputDecoration(hintText: widget.hint),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('确定'),
        ),
      ],
    );
  }
}

class _RecycleBinDialog extends StatefulWidget {
  const _RecycleBinDialog({required this.controller});

  final ReadingController controller;

  @override
  State<_RecycleBinDialog> createState() => _RecycleBinDialogState();
}

class _RecycleBinDialogState extends State<_RecycleBinDialog> {
  Future<void> _restore(String id) async {
    try {
      await widget.controller.restoreArticle(id);
      if (mounted) setState(() {});
    } catch (error) {
      _showError('恢复文章失败：$error');
    }
  }

  Future<void> _permanentlyDelete(ArticleListItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('彻底清除这篇文章？'),
        content: Text('「${item.article.title}」及其阅读进度、笔记和语境生词将被永久删除，无法恢复。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.palette.danger,
              foregroundColor: context.palette.onDanger,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('彻底清除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.controller.permanentlyDeleteArticle(item.article.id);
      if (mounted) setState(() {});
    } catch (error) {
      _showError('彻底清除失败：$error');
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final articles = widget.controller.deletedArticles;
    final dialogWidth = (MediaQuery.sizeOf(context).width - 96).clamp(
      280.0,
      620.0,
    );
    return AlertDialog(
      title: const Text('回收站'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620, maxHeight: 420),
        child: SizedBox(
          width: dialogWidth,
          height: 420,
          child: articles.isEmpty
              ? const Center(child: Text('回收站为空'))
              : ListView.separated(
                  itemCount: articles.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final item = articles[index];
                    final deletedAt = item.article.deletedAt;
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        item.article.title,
                        maxLines: 2,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: context.palette.ink,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        deletedAt == null
                            ? '已删除'
                            : '删除于 ${deletedAt.toLocal().toString().split('.').first}',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.palette.muted,
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AppButton(
                            label: '恢复',
                            variant: AppButtonVariant.ghost,
                            size: AppButtonSize.compact,
                            onPressed: () =>
                                unawaited(_restore(item.article.id)),
                          ),
                          const SizedBox(width: 4),
                          AppIconButton(
                            icon: Icons.delete_forever,
                            size: AppControlSizes.iconButtonCompact,
                            iconSize: 17,
                            danger: true,
                            tooltip: '彻底清除',
                            onPressed: () =>
                                unawaited(_permanentlyDelete(item)),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
      actions: [
        AppButton(
          label: '关闭',
          variant: AppButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _LibraryFilterOption<T> {
  const _LibraryFilterOption({
    required this.value,
    required this.label,
    this.trailing,
    this.dividerAfter = false,
  });

  final T value;
  final String label;
  final String? trailing;
  final bool dividerAfter;
}

class _LibraryFilterMenu<T> extends StatelessWidget {
  const _LibraryFilterMenu({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.active = false,
    this.tooltip,
    this.minWidth = 164,
    this.maxWidth = 280,
  });

  final String label;
  final T value;
  final List<_LibraryFilterOption<T>> options;
  final ValueChanged<T> onChanged;
  final bool active;
  final String? tooltip;
  final double minWidth;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<int>(
      // 使用选项索引作为菜单值，避免 nullable 选项（如“全部难度”）返回 null 被误判为取消关闭。
      tooltip: '',
      position: PopupMenuPosition.under,
      offset: const Offset(0, 6),
      color: context.palette.panel,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: context.palette.isDark
          ? const Color(0x88000000)
          : const Color(0x261F2819),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.lg),
        side: BorderSide(color: context.palette.borderStrong),
      ),
      constraints: BoxConstraints(minWidth: minWidth, maxWidth: maxWidth),
      onSelected: (index) {
        if (index >= 0 && index < options.length) {
          onChanged(options[index].value);
        }
      },
      itemBuilder: (context) => [
        for (var i = 0; i < options.length; i++) ...[
          PopupMenuItem<int>(
            value: i,
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: Builder(
              builder: (_) {
                final option = options[i];
                final selected = option.value == value;
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: selected ? context.palette.greenSoft : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadii.sm),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 16,
                        child: selected
                            ? Icon(
                                Icons.check_rounded,
                                size: 15,
                                color: context.palette.greenDeep,
                              )
                            : null,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          option.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: 12.5,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: selected
                                ? context.palette.greenDeep
                                : context.palette.ink,
                          ),
                        ),
                      ),
                      if (option.trailing != null) ...[
                        const SizedBox(width: 12),
                        Text(
                          option.trailing!,
                          style: TextStyle(
                            fontFamily: AppTypography.fontFamily,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: selected
                                ? context.palette.greenDeep
                                : context.palette.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
          if (options[i].dividerAfter && i != options.length - 1)
            const PopupMenuDivider(height: 9),
        ],
      ],
      child: AppDropdownTrigger(
        label: label,
        active: active,
        compact: true,
        tooltip: tooltip ?? label,
      ),
    );
  }
}

class _TodayReadingCardHost extends StatelessWidget {
  const _TodayReadingCardHost();

  @override
  Widget build(BuildContext context) {
    final stats = context.select<ReadingController, ReadingDailyStats>(
      (c) => c.todayReadingStats,
    );
    return _TodayReadingCard(stats: stats);
  }
}

class _TodayReadingCard extends StatelessWidget {
  const _TodayReadingCard({required this.stats});

  final ReadingDailyStats stats;

  @override
  Widget build(BuildContext context) {
    final checkedIn = stats.activeSeconds >= 600;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 10),
      decoration: BoxDecoration(
        color: context.palette.greenSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: context.palette.greenBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.timer_outlined,
                    size: 16,
                    color: context.palette.greenDeep,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    '今日阅读',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: context.palette.greenDeep,
                    ),
                  ),
                  const SizedBox(width: 14),
                  _ReadingMetric(value: '${stats.activeMinutes}', label: '分钟'),
                  const SizedBox(width: 14),
                  _ReadingMetric(value: '${stats.wordsRead}', label: '阅读词数'),
                  const SizedBox(width: 14),
                  _ReadingMetric(
                    value: '${stats.articlesCompleted}',
                    label: '读完文章',
                  ),
                ],
              ),
              Text(
                checkedIn ? '已达成 10 分钟打卡' : '满 10 分钟自动打卡',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: context.palette.greenDeep,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: (stats.activeSeconds / 600).clamp(0.0, 1.0).toDouble(),
              minHeight: 4,
              backgroundColor: context.palette.panel,
              color: context.palette.green,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReadingMetric extends StatelessWidget {
  const _ReadingMetric({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: context.palette.ink,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 12, color: context.palette.inkSoft),
        ),
      ],
    );
  }
}

class _ContinueCard extends StatefulWidget {
  const _ContinueCard({required this.item, required this.onOpen});

  final ArticleListItem item;
  final VoidCallback onOpen;

  @override
  State<_ContinueCard> createState() => _ContinueCardState();
}

class _ContinueCardState extends State<_ContinueCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: _focused
            ? Border.all(color: context.palette.focusRing, width: 2.0)
            : Border.all(color: context.palette.greenBorder),
      ),
      child: Material(
        color: context.palette.greenSoft,
        borderRadius: BorderRadius.circular(AppRadii.card),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadii.card),
          onFocusChange: (focused) {
            if (_focused != focused) setState(() => _focused = focused);
          },
          onTap: widget.onOpen,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: context.palette.panel,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: context.palette.greenBorder),
                  ),
                  child: Icon(
                    Icons.menu_book_outlined,
                    color: context.palette.greenDeep,
                  ),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '继续阅读',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: context.palette.greenDeep,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.article.title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: context.palette.ink,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '已读 ${(item.percent * 100).round()}% · ${item.savedWordCount} 个语境生词',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.palette.inkSoft,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.arrow_forward_rounded,
                  color: context.palette.greenDeep,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ArticleCard extends StatefulWidget {
  const _ArticleCard({
    required this.item,
    required this.onOpen,
    required this.onAction,
    this.selectionMode = false,
    this.selected = false,
    required this.onToggleSelected,
  });

  final ArticleListItem item;
  final VoidCallback onOpen;
  final ValueChanged<_ArticleAction> onAction;
  final bool selectionMode;
  final bool selected;
  final VoidCallback onToggleSelected;

  @override
  State<_ArticleCard> createState() => _ArticleCardState();
}

class _ArticleCardState extends State<_ArticleCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final article = item.article;
    final selected = widget.selected;
    return Material(
      color: selected ? context.palette.greenSoft : context.palette.panel,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onFocusChange: (focused) {
          if (_focused != focused) setState(() => _focused = focused);
        },
        onTap: widget.selectionMode ? widget.onToggleSelected : widget.onOpen,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _focused
                  ? context.palette.focusRing
                  : (selected ? context.palette.greenDeep : context.palette.border),
              width: _focused ? 2.0 : 1.0,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.selectionMode)
                Checkbox(
                  value: selected,
                  onChanged: (_) => widget.onToggleSelected(),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            article.title,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: context.palette.ink,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (item.isCompleted)
                          _Tag(text: '已读完', color: context.palette.greenDeep),
                        if (article.difficulty !=
                            ArticleDifficulty.unknown) ...[
                          const SizedBox(width: 6),
                          _Tag(
                            text: article.difficulty.label,
                            color: context.palette.greenDeep,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${article.wordCount} 词 · 约 ${estimateReadingMinutesForWords(article.wordCount)} 分钟 · ${article.difficulty.label} · ${article.difficulty.examLabel} · ${article.sourceType.label}',
                      style: TextStyle(
                        fontSize: 12,
                        color: context.palette.muted,
                      ),
                    ),
                    if (item.isStarted) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: item.percent,
                          minHeight: 4,
                          backgroundColor: context.palette.panelTint,
                          color: context.palette.green,
                        ),
                      ),
                    ],
                    if (article.folder?.isNotEmpty == true ||
                        article.tags.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 5,
                        runSpacing: 4,
                        children: [
                          if (article.folder?.isNotEmpty == true)
                            _Tag(
                              text: article.folder!,
                              color: context.palette.greenDeep,
                            ),
                          for (final tag in article.tags)
                            _Tag(text: tag, color: context.palette.inkSoft),
                        ],
                      ),
                    ],
                    if (item.annotationCount > 0 ||
                        item.savedWordCount > 0) ...[
                      const SizedBox(height: 6),
                      Text(
                        '${item.annotationCount} 条笔记/书签 · ${item.savedWordCount} 个语境生词',
                        style: TextStyle(
                          fontSize: 12,
                          color: context.palette.inkSoft,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (!widget.selectionMode)
                PopupMenuButton<_ArticleAction>(
                  tooltip: '文章操作',
                  color: context.palette.panel,
                  icon: Icon(
                    Icons.more_horiz,
                    size: 19,
                    color: context.palette.muted,
                  ),
                  onSelected: widget.onAction,
                  itemBuilder: (context) => [
                    const PopupMenuItem(
                      value: _ArticleAction.rename,
                      child: Text('重命名与分类'),
                    ),
                    const PopupMenuItem(
                      value: _ArticleAction.editContent,
                      child: Text('编辑正文'),
                    ),
                    const PopupMenuItem(
                      value: _ArticleAction.delete,
                      child: Text('删除文章'),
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

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: context.palette.greenSoft,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.onImport,
    required this.onDiscover,
    required this.hasArticles,
  });

  final VoidCallback onImport;
  final VoidCallback onDiscover;
  final bool hasArticles;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const MascotCatSticker(size: 80),
          const SizedBox(height: 8),
          Text(
            hasArticles ? '没有符合条件的文章' : '还没有阅读文章',
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w600,
              color: context.palette.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            hasArticles ? '试试调整搜索词或筛选条件' : '导入一篇英文文章，开始沉浸式阅读',
            style: TextStyle(fontSize: 12.5, color: context.palette.muted),
          ),
          if (!hasArticles) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                AppButton(
                  label: '发现精选文章',
                  icon: Icons.explore_outlined,
                  variant: AppButtonVariant.primary,
                  onPressed: onDiscover,
                ),
                AppButton(
                  label: '导入第一篇文章',
                  icon: Icons.add,
                  onPressed: onImport,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
