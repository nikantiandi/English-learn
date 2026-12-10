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
  final _searchController = TextEditingController();
  _ArticleFilter _filter = _ArticleFilter.all;
  _ArticleSort _sort = _ArticleSort.recentRead;
  ArticleDifficulty? _difficulty;
  String? _folderFilter;
  String? _tagFilter;
  bool _batchMode = false;
  final Set<String> _selectedArticleIds = {};

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ReadingController>();
    final query = _searchController.text.trim().toLowerCase();
    final folders = {
      for (final item in controller.articles)
        if (item.article.folder?.isNotEmpty == true) item.article.folder!,
    }.toList()..sort();
    final tags = {
      for (final item in controller.articles) ...item.article.tags,
    }.toList()..sort();
    final effectiveFolder = folders.contains(_folderFilter)
        ? _folderFilter
        : null;
    final effectiveTag = tags.contains(_tagFilter) ? _tagFilter : null;
    final filtered =
        controller.articles
            .where((item) {
              if (query.isNotEmpty && !item.searchText.contains(query)) {
                return false;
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
    final continueItem = controller.articles
        .where((item) => item.isStarted && !item.isCompleted)
        .firstOrNull;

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
          _TodayReadingCard(stats: controller.todayReadingStats),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: '搜索标题或正文',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            tooltip: '清除搜索',
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                            icon: const Icon(Icons.close, size: 16),
                          )
                        : null,
                    border: const OutlineInputBorder(),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                key: const ValueKey('reading-batch-mode'),
                onPressed: _toggleBatchMode,
                icon: Icon(
                  _batchMode ? Icons.check : Icons.checklist,
                  size: 16,
                ),
                label: Text(_batchMode ? '完成批量' : '批量管理'),
              ),
              const SizedBox(width: 6),
              PopupMenuButton<_DataAction>(
                tooltip: '数据管理',
                icon: const Icon(Icons.dataset_outlined, size: 19),
                onOpened: () => unawaited(
                  context.read<ReadingController>().refreshAiCacheStats(),
                ),
                onSelected: _handleDataAction,
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: _DataAction.clearAiCache,
                    child: Text('清理 AI 缓存（${controller.aiCacheEntries} 条）'),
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
                ],
              ),
              const SizedBox(width: 6),
              OutlinedButton.icon(
                onPressed: _openRecycleBin,
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('回收站'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: widget.onImport,
                icon: const Icon(Icons.add, size: 16),
                label: const Text('导入文章'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final filter in _ArticleFilter.values)
                ChoiceChip(
                  label: Text(filter.label),
                  selected: _filter == filter,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(() => _filter = filter),
                ),
              _FilterDropdownPill(
                child: DropdownButton<ArticleDifficulty?>(
                  value: _difficulty,
                  hint: const Text('全部难度'),
                  isDense: true,
                  underline: const SizedBox.shrink(),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.inkSoft,
                  ),
                  items: [
                    const DropdownMenuItem<ArticleDifficulty?>(
                      value: null,
                      child: Text('全部难度'),
                    ),
                    for (final difficulty in ArticleDifficulty.values)
                      DropdownMenuItem<ArticleDifficulty?>(
                        value: difficulty,
                        child: Text(difficulty.label),
                      ),
                  ],
                  onChanged: (value) => setState(() => _difficulty = value),
                ),
              ),
              _FilterDropdownPill(
                child: DropdownButton<_ArticleSort>(
                  value: _sort,
                  isDense: true,
                  underline: const SizedBox.shrink(),
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.inkSoft,
                  ),
                  items: [
                    for (final sort in _ArticleSort.values)
                      DropdownMenuItem(value: sort, child: Text(sort.label)),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _sort = value);
                  },
                ),
              ),
              if (folders.isNotEmpty || effectiveFolder != null)
                _FilterDropdownPill(
                  child: DropdownButton<String?>(
                    value: effectiveFolder,
                    hint: const Text('全部文件夹'),
                    isDense: true,
                    underline: const SizedBox.shrink(),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.inkSoft,
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('全部文件夹'),
                      ),
                      for (final folder in folders)
                        DropdownMenuItem(value: folder, child: Text(folder)),
                    ],
                    onChanged: (value) => setState(() => _folderFilter = value),
                  ),
                ),
              if (tags.isNotEmpty || effectiveTag != null)
                _FilterDropdownPill(
                  child: DropdownButton<String?>(
                    value: effectiveTag,
                    hint: const Text('全部标签'),
                    isDense: true,
                    underline: const SizedBox.shrink(),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.inkSoft,
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('全部标签'),
                      ),
                      for (final tag in tags)
                        DropdownMenuItem(value: tag, child: Text(tag)),
                    ],
                    onChanged: (value) => setState(() => _tagFilter = value),
                  ),
                ),
              if (hasActiveFilters)
                TextButton.icon(
                  onPressed: () {
                    _searchController.clear();
                    setState(() {
                      _filter = _ArticleFilter.all;
                      _difficulty = null;
                      _folderFilter = null;
                      _tagFilter = null;
                    });
                  },
                  icon: const Icon(Icons.filter_alt_off_outlined, size: 14),
                  label: const Text('重置筛选'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.greenDeep,
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    textStyle: const TextStyle(fontSize: 11.5),
                  ),
                ),
            ],
          ),
          if (_batchMode) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.panelTint,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('已选 ${_selectedArticleIds.length} 篇'),
                  TextButton(
                    onPressed: () => _toggleSelectAll(filtered),
                    child: Text(
                      filtered.isNotEmpty &&
                              filtered.every(
                                (item) => _selectedArticleIds.contains(
                                  item.article.id,
                                ),
                              )
                          ? '取消全选'
                          : '全选当前',
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _selectedArticleIds.isEmpty
                        ? null
                        : _batchMoveFolder,
                    icon: const Icon(Icons.drive_file_move_outline, size: 16),
                    label: const Text('移动文件夹'),
                  ),
                  TextButton.icon(
                    onPressed: _selectedArticleIds.isEmpty
                        ? null
                        : _batchAddTags,
                    icon: const Icon(Icons.label_outline, size: 16),
                    label: const Text('添加标签'),
                  ),
                  TextButton.icon(
                    onPressed: _selectedArticleIds.isEmpty
                        ? null
                        : _batchDelete,
                    icon: const Icon(Icons.delete_outline, size: 16),
                    label: const Text('批量删除'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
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
                    hasArticles: controller.articles.isNotEmpty,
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
                        onAction: (action) =>
                            _handleAction(context, controller, item, action),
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
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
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
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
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
    return AlertDialog(
      title: const Text('回收站'),
      content: SizedBox(
        width: 620,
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
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      deletedAt == null
                          ? '已删除'
                          : '删除于 ${deletedAt.toLocal().toString().split('.').first}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: () => unawaited(_restore(item.article.id)),
                          child: const Text('恢复'),
                        ),
                        IconButton(
                          tooltip: '彻底清除',
                          onPressed: () => unawaited(_permanentlyDelete(item)),
                          icon: const Icon(Icons.delete_forever),
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('关闭'),
        ),
      ],
    );
  }
}

class _FilterDropdownPill extends StatelessWidget {
  const _FilterDropdownPill({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.panelTint,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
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
        color: AppColors.greenSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFC4D39D)),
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
                  const Icon(
                    Icons.timer_outlined,
                    size: 16,
                    color: AppColors.greenDeep,
                  ),
                  const SizedBox(width: 6),
                  const Text(
                    '今日阅读',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.greenDeep,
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
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: AppColors.greenDeep,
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
              backgroundColor: Colors.white,
              color: AppColors.green,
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
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: AppColors.ink,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.inkSoft),
        ),
      ],
    );
  }
}

class _ContinueCard extends StatelessWidget {
  const _ContinueCard({required this.item, required this.onOpen});

  final ArticleListItem item;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.greenSoft,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: const Color(0xFFB7C68F)),
                ),
                child: const Icon(
                  Icons.menu_book_outlined,
                  color: AppColors.greenDeep,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '继续阅读',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.greenDeep,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      item.article.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '已读 ${(item.percent * 100).round()}% · ${item.savedWordCount} 个语境生词',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.arrow_forward_rounded,
                color: AppColors.greenDeep,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArticleCard extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final article = item.article;
    return Material(
      color: selected ? AppColors.greenSoft : AppColors.panel,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: selectionMode ? onToggleSelected : onOpen,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppColors.greenDeep : AppColors.border,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (selectionMode)
                Checkbox(value: selected, onChanged: (_) => onToggleSelected()),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            article.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (item.isCompleted)
                          const _Tag(text: '已读完', color: AppColors.greenDeep),
                        if (article.difficulty !=
                            ArticleDifficulty.unknown) ...[
                          const SizedBox(width: 6),
                          _Tag(
                            text: article.difficulty.label,
                            color: AppColors.greenDeep,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '${article.wordCount} 词 · 约 ${estimateReadingMinutesForWords(article.wordCount)} 分钟 · ${article.difficulty.label} · ${article.difficulty.examLabel} · ${article.sourceType.label}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.muted,
                      ),
                    ),
                    if (item.isStarted) ...[
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: item.percent,
                          minHeight: 4,
                          backgroundColor: AppColors.panelTint,
                          color: AppColors.green,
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
                              color: AppColors.greenDeep,
                            ),
                          for (final tag in article.tags)
                            _Tag(text: tag, color: AppColors.inkSoft),
                        ],
                      ),
                    ],
                    if (item.annotationCount > 0 ||
                        item.savedWordCount > 0) ...[
                      const SizedBox(height: 6),
                      Text(
                        '${item.annotationCount} 条笔记/书签 · ${item.savedWordCount} 个语境生词',
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: AppColors.inkSoft,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (!selectionMode)
                PopupMenuButton<_ArticleAction>(
                  tooltip: '文章操作',
                  color: AppColors.panel,
                  icon: const Icon(
                    Icons.more_horiz,
                    size: 19,
                    color: AppColors.muted,
                  ),
                  onSelected: onAction,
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
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.greenSoft,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10,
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
          const Icon(
            Icons.menu_book_outlined,
            size: 42,
            color: AppColors.muted,
          ),
          const SizedBox(height: 12),
          Text(
            hasArticles ? '没有符合条件的文章' : '还没有阅读文章',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            hasArticles ? '试试调整搜索词或筛选条件' : '导入一篇英文文章，开始沉浸式阅读',
            style: const TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          if (!hasArticles) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  onPressed: onDiscover,
                  icon: const Icon(Icons.explore_outlined, size: 16),
                  label: const Text('发现精选文章'),
                ),
                OutlinedButton.icon(
                  onPressed: onImport,
                  icon: const Icon(Icons.add, size: 16),
                  label: const Text('导入第一篇文章'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
