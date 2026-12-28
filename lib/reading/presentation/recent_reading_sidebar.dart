import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../application/reading_controller.dart';
import '../domain/models.dart';
import '../../theme.dart';
import '../../widgets/ui_primitives.dart';
import 'widgets/article_action_dialogs.dart';

class RecentReadingSidebar extends StatefulWidget {
  const RecentReadingSidebar({super.key});

  @override
  State<RecentReadingSidebar> createState() => _RecentReadingSidebarState();
}

class _RecentReadingSidebarState extends State<RecentReadingSidebar> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void dispose() {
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
      color: context.palette.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: context.palette.border),
      ),
      constraints: const BoxConstraints(minWidth: 210),
      items: [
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
                '重命名与分类',
                style: TextStyle(fontSize: 12.5, color: context.palette.inkSoft),
              ),
            ],
          ),
        ),
        PopupMenuItem<String>(
          value: 'editContent',
          height: 38,
          child: Row(
            children: [
              Icon(
                Icons.edit_note_outlined,
                size: 15,
                color: context.palette.inkSoft,
              ),
              SizedBox(width: 8),
              Text(
                '编辑正文',
                style: TextStyle(fontSize: 12.5, color: context.palette.inkSoft),
              ),
            ],
          ),
        ),
        if (sourceUrl != null)
          PopupMenuItem<String>(
            value: 'copyUrl',
            height: 38,
            child: Row(
              children: [
                Icon(Icons.link_outlined, size: 15, color: context.palette.inkSoft),
                SizedBox(width: 8),
                Text(
                  '复制原文链接',
                  style: TextStyle(fontSize: 12.5, color: context.palette.inkSoft),
                ),
              ],
            ),
          ),
        PopupMenuDivider(height: 1, color: context.palette.cardBorder),
        PopupMenuItem<String>(
          value: 'delete',
          height: 38,
          child: Row(
            children: [
              Icon(Icons.delete_outline, size: 15, color: context.palette.danger),
              SizedBox(width: 8),
              Text(
                '删除',
                style: TextStyle(fontSize: 12.5, color: context.palette.danger),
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
                  child: Text(
                    '最近阅读',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.4,
                      color: context.palette.muted,
                    ),
                  ),
                ),
              ),
              if (controller.loading)
                const SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(strokeWidth: 1.5),
                )
              else
                Text(
                  query.isEmpty
                      ? '${controller.articles.length}'
                      : '${items.length}/${controller.articles.length}',
                  style: TextStyle(
                    fontSize: 12,
                    color: context.palette.muted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        if (controller.articles.isNotEmpty) ...[
          AppSearchField(
            key: const ValueKey('reading-search-field'),
            controller: _searchController,
            hintText: '搜索标题或正文',
            onChanged: (_) => setState(() {}),
            backgroundColor: context.palette.panel,
            focusRingColor: context.palette.focusRing,
          ),
          const SizedBox(height: 6),
        ],
        Expanded(
          child: controller.articles.isEmpty
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Text(
                    '暂无阅读文章',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: context.palette.muted,
                      height: 1.6,
                    ),
                  ),
                )
              : items.isEmpty
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(8, 10, 8, 0),
                  child: Text(
                    '没有找到匹配的文章',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: context.palette.muted,
                      height: 1.6,
                    ),
                  ),
                )
              : ListView.builder(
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
  bool _tileFocused = false;
  bool _hasFocusWithin = false;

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
    final showMore =
        (_hovered || _hasFocusWithin) && widget.onMorePressed != null;
    return Semantics(
      button: true,
      selected: selected,
      label: '${article.title}，$meta',
      child: Focus(
        skipTraversal: true,
        onFocusChange: (focused) {
          if (_hasFocusWithin != focused) {
            setState(() => _hasFocusWithin = focused);
          }
        },
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadii.sm),
              border: _tileFocused
                  ? Border.all(color: context.palette.focusRing, width: 2.0)
                  : null,
            ),
            child: Material(
              color: selected ? context.palette.navActive : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadii.sm),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadii.sm),
                hoverColor: context.palette.hover,
                onFocusChange: (focused) {
                  if (_tileFocused != focused) {
                    setState(() => _tileFocused = focused);
                  }
                },
                onTap: widget.onTap,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(
                              article.sourceType == ReadingSourceType.web
                                  ? Icons.public
                                  : Icons.description_outlined,
                              size: 14.5,
                              color: selected
                                  ? context.palette.greenDeep
                                  : context.palette.inkSoft,
                            ),
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              article.title,
                              maxLines: 2,
                              style: TextStyle(
                                fontSize: 12.5,
                                height: 1.4,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: selected
                                    ? context.palette.ink
                                    : context.palette.inkSoft,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 30),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                meta,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: context.palette.muted,
                                ),
                              ),
                            ),
                            if (showMore)
                              Builder(
                                builder: (buttonContext) => AppIconButton(
                                  key: ValueKey(
                                    'recent-reading-more-${article.id}',
                                  ),
                                  icon: Icons.more_horiz,
                                  size: 30,
                                  iconSize: 15,
                                  tooltip: '更多操作',
                                  semanticLabel: '更多操作',
                                  iconColor: context.palette.inkSoft,
                                  onPressed: () => _triggerMore(buttonContext),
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
                            backgroundColor: context.palette.border,
                            color: item.isCompleted
                                ? context.palette.greenDeep
                                : context.palette.green,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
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
