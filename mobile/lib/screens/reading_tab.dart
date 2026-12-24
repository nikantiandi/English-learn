import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/mobile_app_state.dart';
import '../theme/mobile_theme.dart';
import '../widgets/reader_annotation_dialogs.dart';
import '../widgets/sync_error_banner.dart';
import 'article_reader_screen.dart';
import 'import_article_sheet.dart';

enum _ReadingStatusFilter {
  all('全部'),
  reading('在读'),
  completed('已读完'),
  annotated('有笔记');

  const _ReadingStatusFilter(this.label);
  final String label;
}

enum _ReadingSort {
  recent('最近阅读'),
  imported('最新导入'),
  wordCount('文章词数');

  const _ReadingSort(this.label);
  final String label;
}

class ReadingTab extends StatefulWidget {
  const ReadingTab({super.key});

  @override
  State<ReadingTab> createState() => _ReadingTabState();
}

class _ReadingTabState extends State<ReadingTab> {
  final _searchCtrl = TextEditingController();
  Timer? _searchDebounce;
  String _query = '';
  String _sourceFilter = 'all';
  String _folderFilter = 'all';
  _ReadingStatusFilter _statusFilter = _ReadingStatusFilter.all;
  _ReadingSort _sort = _ReadingSort.recent;

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String raw) {
    _searchDebounce?.cancel();
    if (raw.isEmpty) {
      setState(() => _query = '');
      return;
    }
    setState(() {});
    _searchDebounce = Timer(const Duration(milliseconds: 180), () {
      if (mounted) setState(() => _query = raw);
    });
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchCtrl.clear();
    setState(() => _query = '');
  }

  void _resetFilters() {
    _searchDebounce?.cancel();
    _searchCtrl.clear();
    setState(() {
      _query = '';
      _sourceFilter = 'all';
      _folderFilter = 'all';
      _statusFilter = _ReadingStatusFilter.all;
    });
  }

  List<String> _parseTags(String raw) {
    if (raw.trim().isEmpty) return const [];
    return raw
        .split(RegExp(r'[,，;；\n]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  Future<void> _editArticleFromCard(MobileReadingArticle art) async {
    final result = await showEditArticleDialog(context: context, article: art);
    if (result == null || !mounted) return;
    await context.read<MobileAppState>().updateArticle(
          art,
          title: result.title,
          content: result.content,
          folder: result.folder,
          tags: result.tags,
        );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已保存文章修改')),
      );
    }
  }

  Future<void> _deleteArticleWithUndo(MobileReadingArticle art) async {
    final state = context.read<MobileAppState>();
    await state.deleteArticle(art.id);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text('已删除文章「${art.title}」'),
        action: SnackBarAction(
          label: '撤销',
          onPressed: () {
            state.restoreArticle(art);
          },
        ),
      ),
    );
  }

  String _sourceLabel(String src) => switch (src.toLowerCase()) {
        'sample' => '示例',
        'url' || 'web' => '网页',
        'manual' || 'paste' => '手动',
        'rss' => '订阅',
        'file' || 'txt' || 'markdown' || 'epub' || 'pdf' => '文档',
        'transcript' => '精听文稿',
        'practice' => '真题',
        _ => src,
      };

  String _difficultyLabel(String diff) => switch (diff.toLowerCase()) {
        'elementary' => '基础',
        'intermediate' => '中级',
        'advanced' => '高级',
        'expert' => '挑战',
        _ => '',
      };

  bool _matchesSourceFilter(String sourceType) {
    final s = sourceType.toLowerCase();
    return switch (_sourceFilter) {
      'all' => true,
      'sample' => s == 'sample',
      'manual' => s == 'manual' || s == 'paste',
      'url' => s == 'url' || s == 'web' || s == 'rss',
      'file' =>
        s == 'file' || s == 'txt' || s == 'markdown' || s == 'epub' || s == 'pdf',
      'transcript' => s == 'transcript',
      _ => s == _sourceFilter,
    };
  }

  Future<void> _openImportSheet() async {
    final created = await showModalBottomSheet<MobileReadingArticle>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => const ImportArticleSheet(),
    );
    if (created != null && mounted) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ArticleReaderScreen(article: created),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<MobileAppState>();
    final palette = MobileAppPalette.of(context);
    final q = _query.trim().toLowerCase();

    final completedCount = state.articles
        .where((a) => state.readingProgress[a.id]?.isCompleted == true)
        .length;
    final readingCount = state.articles.where((a) {
      final p = state.readingProgress[a.id];
      return p != null && p.percent > 0 && !p.isCompleted;
    }).length;

    MobileReadingArticle? continueArticle;
    String continueUpdatedAt = '';
    for (final a in state.articles) {
      final p = state.readingProgress[a.id];
      if (p != null && p.percent > 0 && !p.isCompleted) {
        if (continueArticle == null ||
            p.updatedAt.compareTo(continueUpdatedAt) > 0) {
          continueArticle = a;
          continueUpdatedAt = p.updatedAt;
        }
      }
    }

    final folderSet = <String>{
      for (final a in state.articles)
        if (a.folder.trim().isNotEmpty) a.folder.trim(),
    };
    final folderList = folderSet.toList()..sort();
    final activeFolder =
        folderSet.contains(_folderFilter) ? _folderFilter : 'all';

    final filtered = state.articles.where((a) {
      if (!_matchesSourceFilter(a.sourceType)) return false;
      if (activeFolder != 'all' && a.folder.trim() != activeFolder) {
        return false;
      }
      final prog = state.readingProgress[a.id];
      final annCount = state.annotationCounts[a.id] ?? 0;
      final statusOk = switch (_statusFilter) {
        _ReadingStatusFilter.all => true,
        _ReadingStatusFilter.reading =>
          prog != null && prog.percent > 0 && !prog.isCompleted,
        _ReadingStatusFilter.completed => prog?.isCompleted == true,
        _ReadingStatusFilter.annotated => annCount > 0,
      };
      if (!statusOk) return false;
      if (q.isEmpty) return true;
      return a.title.toLowerCase().contains(q) ||
          a.content.toLowerCase().contains(q) ||
          a.sourceName.toLowerCase().contains(q) ||
          a.folder.toLowerCase().contains(q) ||
          a.tags.toLowerCase().contains(q);
    }).toList();

    filtered.sort((a, b) {
      return switch (_sort) {
        _ReadingSort.recent =>
          (state.readingProgress[b.id]?.updatedAt ?? b.updatedAt)
              .compareTo(state.readingProgress[a.id]?.updatedAt ?? a.updatedAt),
        _ReadingSort.imported => b.createdAt.compareTo(a.createdAt),
        _ReadingSort.wordCount => b.wordCount.compareTo(a.wordCount),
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
            const Text('文章精读'),
          ],
        ),
        actions: [
          PopupMenuButton<_ReadingSort>(
            tooltip: '排序方式',
            initialValue: _sort,
            onSelected: (v) => setState(() => _sort = v),
            itemBuilder: (_) => [
              for (final s in _ReadingSort.values)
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
                          const SnackBar(content: Text('已同步最新文章书架')),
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openImportSheet,
        icon: const Icon(Icons.add),
        label: const Text('导入文章'),
      ),
      body: Column(
        children: [
          const SyncErrorBanner(),
          // 顶部搜索与阅读概览
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Column(
              children: [
                if (state.articles.isNotEmpty)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: palette.panel,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: palette.cardBorder),
                    ),
                    child: Row(
                      children: [
                        _MiniReadingStat(
                          label: '文章库',
                          value: '${state.articles.length}',
                          palette: palette,
                        ),
                        _VerticalHairline(palette: palette),
                        _MiniReadingStat(
                          label: '在读',
                          value: '$readingCount',
                          palette: palette,
                        ),
                        _VerticalHairline(palette: palette),
                        _MiniReadingStat(
                          label: '已读完',
                          value: '$completedCount',
                          palette: palette,
                        ),
                        if (continueArticle != null) ...[
                          const Spacer(),
                          OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => ArticleReaderScreen(
                                    article: continueArticle!,
                                  ),
                                ),
                              );
                            },
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              minimumSize: const Size(48, 48),
                              tapTargetSize: MaterialTapTargetSize.padded,
                              backgroundColor: palette.greenSoft,
                              foregroundColor: palette.greenDeep,
                              side: BorderSide(color: palette.greenBorder),
                            ),
                            icon: const Icon(Icons.play_arrow_rounded, size: 16),
                            label: const Text(
                              '继续阅读',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                TextField(
                  key: const ValueKey('reading_search_field'),
                  controller: _searchCtrl,
                  onChanged: _onSearchChanged,
                  decoration: InputDecoration(
                    hintText: '搜索文章标题、正文或标签…',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            tooltip: '清空搜索',
                            constraints: const BoxConstraints(
                              minWidth: 48,
                              minHeight: 48,
                            ),
                            onPressed: _clearSearch,
                            icon: const Icon(Icons.close, size: 18),
                          )
                        : null,
                  ),
                ),
              ],
            ),
          ),
          // 来源筛选与状态筛选
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                for (final (key, label) in const [
                  ('all', '全部'),
                  ('sample', '精选示例'),
                  ('manual', '手动粘贴'),
                  ('url', '网页导入'),
                  ('file', '文档'),
                  ('transcript', '精听文稿'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      selected: _sourceFilter == key,
                      label: Text(label),
                      onSelected: (_) => setState(() => _sourceFilter = key),
                    ),
                  ),
                Container(
                  width: 1,
                  height: 18,
                  margin: const EdgeInsets.only(right: 8),
                  color: palette.border,
                ),
                for (final st in _ReadingStatusFilter.values.skip(1))
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      selected: _statusFilter == st,
                      label: Text(st.label),
                      onSelected: (sel) => setState(
                        () => _statusFilter =
                            sel ? st : _ReadingStatusFilter.all,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (folderList.isNotEmpty)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: Icon(
                        Icons.folder_outlined,
                        size: 15,
                        color: activeFolder == 'all'
                            ? palette.greenDeep
                            : palette.muted,
                      ),
                      selected: activeFolder == 'all',
                      label: const Text('全部文件夹'),
                      onSelected: (_) =>
                          setState(() => _folderFilter = 'all'),
                    ),
                  ),
                  for (final folder in folderList)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        avatar: Icon(
                          Icons.folder_outlined,
                          size: 15,
                          color: activeFolder == folder
                              ? palette.greenDeep
                              : palette.muted,
                        ),
                        selected: activeFolder == folder,
                        label: Text(folder),
                        onSelected: (_) =>
                            setState(() => _folderFilter = folder),
                      ),
                    ),
                ],
              ),
            ),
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
                        const SizedBox(height: 50),
                        Icon(
                          Icons.menu_book_outlined,
                          size: 52,
                          color: palette.muted,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          '还没有匹配的文章',
                          textAlign: TextAlign.center,
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '点击右下角「导入文章」粘贴英文文本或网址，或下拉同步电脑端书架。',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: palette.muted, height: 1.45),
                        ),
                        if (state.articles.isNotEmpty &&
                            (_query.trim().isNotEmpty ||
                                _sourceFilter != 'all' ||
                                activeFolder != 'all' ||
                                _statusFilter != _ReadingStatusFilter.all)) ...[
                          const SizedBox(height: 16),
                          Center(
                            child: OutlinedButton.icon(
                              onPressed: _resetFilters,
                              icon: const Icon(Icons.filter_alt_off_outlined,
                                  size: 18),
                              label: const Text('重置筛选'),
                            ),
                          ),
                        ],
                      ],
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 92),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final art = filtered[index];
                        final prog = state.readingProgress[art.id];
                        final pct = prog?.percent ?? 0.0;
                        final annCount = state.annotationCounts[art.id] ?? 0;
                        final diffLabel = _difficultyLabel(art.difficulty);
                        final mins = math.max(1, (art.wordCount / 180).ceil());
                        final artTags = _parseTags(art.tags);

                        return Card(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      ArticleReaderScreen(article: art),
                                ),
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(14, 12, 8, 14),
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
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          border: Border.all(
                                            color: palette.greenBorder,
                                          ),
                                        ),
                                        child: Text(
                                          _sourceLabel(art.sourceType),
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: palette.greenDeep,
                                          ),
                                        ),
                                      ),
                                      if (diffLabel.isNotEmpty) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 2.5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: palette.highlight,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                            border: Border.all(
                                              color: palette.highlightBorder,
                                            ),
                                          ),
                                          child: Text(
                                            diffLabel,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w600,
                                              color: palette.starActive,
                                            ),
                                          ),
                                        ),
                                      ],
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          '${art.wordCount} 词 · $mins 分钟',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: palette.muted,
                                          ),
                                        ),
                                      ),
                                      const Spacer(),
                                      if (annCount > 0) ...[
                                        Icon(
                                          Icons.sticky_note_2_outlined,
                                          size: 13.5,
                                          color: palette.greenDeep,
                                        ),
                                        const SizedBox(width: 2),
                                        Text(
                                          '$annCount',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: palette.greenDeep,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      if (prog?.isCompleted == true)
                                        Icon(
                                          Icons.check_circle,
                                          size: 16,
                                          color: palette.green,
                                        )
                                      else if (pct > 0)
                                        Text(
                                          '${(pct * 100).round()}%',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                            color: palette.greenDeep,
                                          ),
                                        ),
                                      PopupMenuButton<String>(
                                        tooltip: '文章操作',
                                        style: IconButton.styleFrom(
                                          minimumSize: const Size(48, 48),
                                          tapTargetSize:
                                              MaterialTapTargetSize.padded,
                                        ),
                                        icon: Icon(
                                          Icons.more_vert,
                                          size: 18,
                                          color: palette.muted,
                                        ),
                                        onSelected: (action) {
                                          if (action == 'edit') {
                                            _editArticleFromCard(art);
                                          } else if (action == 'delete') {
                                            _deleteArticleWithUndo(art);
                                          }
                                        },
                                        itemBuilder: (_) => [
                                          const PopupMenuItem(
                                            value: 'edit',
                                            child: Row(
                                              children: [
                                                Icon(Icons.edit_outlined,
                                                    size: 18),
                                                SizedBox(width: 8),
                                                Text('编辑文章'),
                                              ],
                                            ),
                                          ),
                                          PopupMenuItem(
                                            value: 'delete',
                                            child: Row(
                                              children: [
                                                Icon(
                                                  Icons.delete_outline,
                                                  size: 18,
                                                  color: palette.danger,
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  '删除文章',
                                                  style: TextStyle(
                                                    color: palette.danger,
                                                  ),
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
                                      art.title,
                                      style: TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w700,
                                        color: palette.ink,
                                        height: 1.35,
                                      ),
                                    ),
                                  ),
                                  if (art.folder.trim().isNotEmpty ||
                                      artTags.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          if (art.folder.trim().isNotEmpty)
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: palette.panelTint,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                border: Border.all(
                                                  color: palette.cardBorder,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    Icons.folder_outlined,
                                                    size: 12,
                                                    color: palette.muted,
                                                  ),
                                                  const SizedBox(width: 3),
                                                  Text(
                                                    art.folder.trim(),
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      color: palette.inkSoft,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          for (final tag in artTags.take(4))
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: palette.panelTint,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                '#$tag',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  color: palette.muted,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                  if (art.summary.isNotEmpty) ...[
                                    const SizedBox(height: 5),
                                    Padding(
                                      padding: const EdgeInsets.only(right: 6),
                                      child: Text(
                                        art.summary,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: palette.muted,
                                          height: 1.45,
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (pct > 0) ...[
                                    const SizedBox(height: 10),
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
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniReadingStat extends StatelessWidget {
  const _MiniReadingStat({
    required this.label,
    required this.value,
    required this.palette,
  });

  final String label;
  final String value;
  final MobileAppPalette palette;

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
            color: palette.greenDeep,
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 11.5, color: palette.muted),
        ),
      ],
    );
  }
}

class _VerticalHairline extends StatelessWidget {
  const _VerticalHairline({required this.palette});

  final MobileAppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 16,
      margin: const EdgeInsets.symmetric(horizontal: 10),
      color: palette.cardBorder,
    );
  }
}
