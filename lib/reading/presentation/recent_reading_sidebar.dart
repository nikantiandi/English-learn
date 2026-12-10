import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../application/reading_controller.dart';
import '../domain/models.dart';
import '../../theme.dart';
import 'widgets/article_action_dialogs.dart';

class RecentReadingSidebar extends StatefulWidget {
  const RecentReadingSidebar({super.key});

  @override
  State<RecentReadingSidebar> createState() => _RecentReadingSidebarState();
}

class _RecentReadingSidebarState extends State<RecentReadingSidebar> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final _searchFocus = FocusNode();
  bool _searchFocused = false;

  @override
  void initState() {
    super.initState();
    _searchFocus.addListener(_onSearchFocusChanged);
  }

  void _onSearchFocusChanged() {
    if (_searchFocused != _searchFocus.hasFocus) {
      setState(() => _searchFocused = _searchFocus.hasFocus);
    }
  }

  @override
  void dispose() {
    _searchFocus
      ..removeListener(_onSearchFocusChanged)
      ..dispose();
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _open(ArticleListItem item) async {
    try {
      await context.read<ReadingController>().openArticle(item.article.id);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('打开文章失败：$error'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  String? _webSourceUrl(ArticleListItem item) {
    final sourceName = item.article.sourceName?.trim() ?? '';
    if (sourceName.startsWith('http://') || sourceName.startsWith('https://')) {
      return sourceName;
    }
    return null;
  }

  Future<void> _showArticleMenu(
    BuildContext context,
    Offset globalPosition,
    ArticleListItem item,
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
    final sourceUrl = _webSourceUrl(item);

    final action = await showMenu<String>(
      context: context,
      position: position,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppColors.border),
      ),
      constraints: const BoxConstraints(minWidth: 210),
      items: [
        const PopupMenuItem<String>(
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
                '重命名与分类',
                style: TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
              ),
            ],
          ),
        ),
        const PopupMenuItem<String>(
          value: 'editContent',
          height: 38,
          child: Row(
            children: [
              Icon(
                Icons.edit_note_outlined,
                size: 15,
                color: AppColors.inkSoft,
              ),
              SizedBox(width: 8),
              Text(
                '编辑正文',
                style: TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
              ),
            ],
          ),
        ),
        if (sourceUrl != null)
          const PopupMenuItem<String>(
            value: 'copyUrl',
            height: 38,
            child: Row(
              children: [
                Icon(Icons.link_outlined, size: 15, color: AppColors.inkSoft),
                SizedBox(width: 8),
                Text(
                  '复制原文链接',
                  style: TextStyle(fontSize: 12.5, color: AppColors.inkSoft),
                ),
              ],
            ),
          ),
        const PopupMenuDivider(height: 1, color: AppColors.cardBorder),
        const PopupMenuItem<String>(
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

    if (!mounted || !context.mounted || action == null) return;
    final controller = context.read<ReadingController>();
    switch (action) {
      case 'rename':
        await showEditArticleMetadataDialog(context, controller, item);
      case 'editContent':
        await showEditArticleContentDialog(context, controller, item);
      case 'copyUrl':
        if (sourceUrl != null) {
          await Clipboard.setData(ClipboardData(text: sourceUrl));
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('已复制原文链接'),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      case 'delete':
        await showDeleteArticleDialog(context, controller, item);
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<ReadingController>();
    final query = _searchController.text.trim().toLowerCase();
    final items = controller.articles
        .where((item) {
          if (query.isEmpty) return true;
          return item.searchText.contains(query);
        })
        .toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: const Text(
                    '最近阅读',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.4,
                      color: AppColors.muted,
                    ),
                  ),
                ),
              ),
              if (controller.loading)
                const SizedBox(
                  width: 11,
                  height: 11,
                  child: CircularProgressIndicator(strokeWidth: 1.4),
                )
              else
                Text(
                  query.isEmpty
                      ? '${controller.articles.length}'
                      : '${items.length}/${controller.articles.length}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.muted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (controller.articles.isNotEmpty) ...[
          AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            height: 32,
            padding: const EdgeInsets.fromLTRB(8, 0, 4, 0),
            decoration: BoxDecoration(
              color: _searchFocused
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.78),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: _searchFocused ? AppColors.greenDeep : AppColors.border,
                width: _searchFocused ? 1.2 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.search,
                  size: 14,
                  color: _searchFocused ? AppColors.greenDeep : AppColors.muted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    key: const ValueKey('reading-search-field'),
                    focusNode: _searchFocus,
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.ink,
                    ),
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      isCollapsed: true,
                      hintText: '搜索标题或正文',
                      hintStyle: TextStyle(
                        fontSize: 11.5,
                        color: AppColors.muted,
                      ),
                    ),
                  ),
                ),
                if (_searchController.text.isNotEmpty)
                  Semantics(
                    button: true,
                    label: '清除搜索',
                    child: Tooltip(
                      message: '清除搜索',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(5),
                        onTap: () {
                          _searchController.clear();
                          setState(() {});
                        },
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            Icons.close,
                            size: 13,
                            color: AppColors.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
        ],
        Expanded(
          child: controller.articles.isEmpty
              ? const Padding(
                  padding: EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Text(
                    '暂无阅读文章',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                      height: 1.6,
                    ),
                  ),
                )
              : items.isEmpty
              ? const Padding(
                  padding: EdgeInsets.fromLTRB(8, 10, 8, 0),
                  child: Text(
                    '没有找到匹配的文章',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.muted,
                      height: 1.6,
                    ),
                  ),
                )
              : Scrollbar(
                  controller: _scrollController,
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: EdgeInsets.zero,
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return Listener(
                        key: ValueKey('recent-reading-row-${item.article.id}'),
                        onPointerDown: (event) {
                          if ((event.buttons & kSecondaryMouseButton) != 0) {
                            _showArticleMenu(context, event.position, item);
                          }
                        },
                        child: _RecentReadingTile(
                          item: item,
                          selected:
                              controller.activeArticle?.id == item.article.id,
                          onTap: () => _open(item),
                          onMorePressed: (position) =>
                              _showArticleMenu(context, position, item),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}

class _RecentReadingTile extends StatefulWidget {
  const _RecentReadingTile({
    required this.item,
    required this.selected,
    required this.onTap,
    this.onMorePressed,
  });

  final ArticleListItem item;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onMorePressed;

  @override
  State<_RecentReadingTile> createState() => _RecentReadingTileState();
}

class _RecentReadingTileState extends State<_RecentReadingTile> {
  bool _hovered = false;

  void _triggerMore(BuildContext buttonContext) {
    final box = buttonContext.findRenderObject();
    if (box is! RenderBox) return;
    final pos = box.localToGlobal(Offset(box.size.width / 2, box.size.height));
    widget.onMorePressed?.call(pos);
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final selected = widget.selected;
    final article = item.article;
    final meta = '${_formatDate(item.lastReadAt)} · ${article.sourceType.label}';
    return Semantics(
      button: true,
      selected: selected,
      label: '${article.title}，$meta',
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: Material(
          color: selected ? AppColors.navActive : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            hoverColor: AppColors.hover,
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        article.sourceType == ReadingSourceType.web
                            ? Icons.public
                            : Icons.description_outlined,
                        size: 14,
                        color: selected
                            ? AppColors.greenDeep
                            : AppColors.inkSoft,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          article.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: selected ? AppColors.ink : AppColors.inkSoft,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  SizedBox(
                    height: 18,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            meta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10.5,
                              color: AppColors.muted,
                            ),
                          ),
                        ),
                        if (_hovered && widget.onMorePressed != null)
                          Builder(
                            builder: (buttonContext) => Tooltip(
                              message: '更多操作',
                              child: InkWell(
                                key: ValueKey(
                                  'recent-reading-more-${article.id}',
                                ),
                                borderRadius: BorderRadius.circular(5),
                                hoverColor: AppColors.navActive,
                                onTap: () => _triggerMore(buttonContext),
                                child: const Padding(
                                  padding: EdgeInsets.all(2),
                                  child: Icon(
                                    Icons.more_horiz,
                                    size: 14,
                                    color: AppColors.inkSoft,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (item.isStarted) ...[
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: item.percent,
                        minHeight: 2.5,
                        backgroundColor: const Color(0xFFE2DFCC),
                        color: item.isCompleted
                            ? AppColors.greenDeep
                            : AppColors.green,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    return '${local.month}月${local.day}日';
  }
}
